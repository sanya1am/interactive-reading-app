import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/core/security/app_check_service.dart';
import 'package:interactive_reading_app/features/account/data/repositories/remote_account_repository.dart';

class _AppCheck extends AppCheckService {
  @override
  Future<String> getToken({bool forceRefresh = false}) async => 'app-check';
}

void main() {
  test('restores a session and reuses the refresh operation ID on timeout',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      'account_session_v1': '{"token":"old-refresh"}',
    });
    final dio = Dio(BaseOptions(baseUrl: 'https://reader.example'));
    final requests = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      requests.add(request);
      if (requests.length == 1) {
        handler.reject(DioException(
          requestOptions: request,
          type: DioExceptionType.receiveTimeout,
        ));
        return;
      }
      handler.resolve(Response(
        requestOptions: request,
        statusCode: 200,
        data: {
          'user': {'email': 'reader@example.test'},
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
        },
      ));
    }));
    const storage = FlutterSecureStorage();
    final repository = RemoteAccountRepository(dio, _AppCheck(), storage);

    final result = await repository.getCurrentUser();

    expect(result.valueOrNull?.email, 'reader@example.test');
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/sessions/refresh');
      expect(request.headers['X-Firebase-AppCheck'], 'app-check');
      expect(request.headers['Authorization'], 'Bearer old-refresh');
    }
    final key = requests.first.headers['Idempotency-Key'];
    expect(key, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(requests.last.headers['Idempotency-Key'], key);
    expect(
      await storage.read(key: 'account_session_v1'),
      '{"token":"new-refresh","operationId":null}',
    );
  });
}
