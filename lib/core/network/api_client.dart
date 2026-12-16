import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../auth/guest_session_manager.dart';
import '../security/app_check_service.dart';
import 'api_config.dart';
import 'guest_auth_interceptor.dart';

class ApiClient {
  const ApiClient._();

  static BaseOptions _baseOptions() {
    return BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout:
      const Duration(seconds: 10),
      sendTimeout:
      const Duration(seconds: 10),
      receiveTimeout:
      const Duration(seconds: 60),
      headers: const {
        'Accept': 'application/json',
      },
    );
  }

  /// Только guest-session endpoints
  ///
  /// На этот Dio нельзя вешать GuestAuthInterceptor,
  /// иначе при создании сессии получится рекурсия
  static Dio createRaw() {
    final dio = Dio(_baseOptions());
    _addDebugLogging(dio);
    return dio;
  }

  /// Для analyses / illustrations
  static Dio createAuthorized({
    required GuestSessionManager
    guestSessionManager,
    required AppCheckService
    appCheckService,
  }) {
    final dio =
    Dio(_baseOptions());

    dio.interceptors.add(
      GuestAuthInterceptor(
        dio: dio,
        guestSessionManager:
        guestSessionManager,
        appCheckService:
        appCheckService,
      ),
    );

    _addDebugLogging(dio);
    return dio;
  }

  static void _addDebugLogging(Dio dio) {
    if (!kDebugMode) return;

    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          debugPrint('${response.requestOptions.method} '
              '${response.requestOptions.path} → ${response.statusCode}');
          handler.next(response);
        },
        onError: (error, handler) {
          final response = error.response;
          final data = response?.data;
          final code = data is Map ? data['code'] : null;
          final requestId = data is Map ? data['requestId'] : null;
          debugPrint('${error.requestOptions.method} '
              '${error.requestOptions.path} → ${response?.statusCode ?? error.type.name} '
              'code=$code requestId=$requestId '
              'retryAfter=${response?.headers.value('retry-after')}');
          handler.next(error);
        },
      ),
    );
  }
}