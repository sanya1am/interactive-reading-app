import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/core/auth/guest_session_manager.dart';
import 'package:interactive_reading_app/core/auth/guest_session_storage.dart';
import 'package:interactive_reading_app/core/network/api_client.dart';
import 'package:interactive_reading_app/core/security/app_check_service.dart';
import 'package:interactive_reading_app/features/ai_analysis/data/datasources/ai_analysis_remote_datasource.dart';
import 'package:interactive_reading_app/features/ai_analysis/data/models/text_analysis_request_model.dart';

class _AppCheck extends AppCheckService {
  String token = 'initial-app-check';

  @override
  Future<String> getToken({bool forceRefresh = false}) async {
    if (forceRefresh) token = 'fresh-app-check';
    return token;
  }
}

void main() {
  test('opens one guest session and retries analysis with refreshed credentials',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    final appCheck = _AppCheck();
    final raw = Dio();
    final expires = DateTime.now().toUtc().add(const Duration(hours: 1));
    final guestRequests = <String>[];
    raw.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      guestRequests.add(request.path);
      final opening = request.path == '/api/v1/guest-sessions';
      expect(request.data, isNull);
      expect(request.headers['X-Firebase-AppCheck'],
          opening ? 'initial-app-check' : 'fresh-app-check');
      expect(request.headers['Authorization'],
          opening ? isNull : 'Bearer guest-refresh');
      handler.resolve(Response(
        requestOptions: request,
        statusCode: opening ? 201 : 200,
        data: {
          'accessToken': opening ? 'initial-access' : 'fresh-access',
          'accessExpiresAt': expires.toIso8601String(),
          if (opening) 'refreshToken': 'guest-refresh',
          if (opening) 'sessionExpiresAt': expires.toIso8601String(),
        },
      ));
    }));
    final dio = ApiClient.createAuthorized(
      guestSessionManager: GuestSessionManager(
        rawDio: raw,
        appCheckService: appCheck,
        storage: GuestSessionStorage(const FlutterSecureStorage()),
      ),
      appCheckService: appCheck,
    );
    final headers = <(Object?, Object?)>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      expect(request.path, '/api/v1/analyses');
      expect((request.data as Map)['selectedText'], 'castaway');
      headers.add((
        request.headers['X-Firebase-AppCheck'],
        request.headers['Authorization'],
      ));
      if (headers.length == 1 || headers.length == 3) {
        final response = Response(
          requestOptions: request,
          statusCode: 401,
          data: {
            'code': headers.length == 1
                ? 'APP_CHECK_INVALID'
                : 'GUEST_ACCESS_INVALID',
          },
        );
        handler.reject(
          DioException.badResponse(
            statusCode: 401,
            requestOptions: request,
            response: response,
          ),
          true,
        );
        return;
      }
      handler.resolve(Response(
        requestOptions: request,
        statusCode: 200,
        data: {'translation': 'Потерпевший крушение', 'explanation': 'Контекст'},
      ));
    }));

    final source = AiAnalysisRemoteDataSourceImpl(dio);
    final request = TextAnalysisRequestModel(
      book: 'The Little Prince',
      author: 'Antoine de Saint-Exupéry',
      edition: '',
      selectedText: 'castaway',
      context: 'a castaway on a raft',
    );
    final first = await source.analyzeText(request);
    final second = await source.analyzeText(request);

    expect(first.translation, 'Потерпевший крушение');
    expect(second.explanation, 'Контекст');
    expect(guestRequests, [
      '/api/v1/guest-sessions',
      '/api/v1/guest-sessions/refresh',
    ]);
    expect(headers, [
      ('initial-app-check', 'Bearer initial-access'),
      ('fresh-app-check', 'Bearer initial-access'),
      ('fresh-app-check', 'Bearer initial-access'),
      ('fresh-app-check', 'Bearer fresh-access'),
    ]);
  });
}
