import 'package:dio/dio.dart';

import '../auth/guest_session_manager.dart';
import '../security/app_check_service.dart';

class GuestAuthInterceptor extends Interceptor {
  GuestAuthInterceptor({
    required Dio dio,
    required GuestSessionManager guestSessionManager,
    required AppCheckService appCheckService,
  })  : _dio = dio,
        _guestSessionManager = guestSessionManager,
        _appCheckService = appCheckService;

  static const _retryFlag =
      'guest_auth_retry';

  final Dio _dio;

  final GuestSessionManager
  _guestSessionManager;

  final AppCheckService
  _appCheckService;

  @override
  void onRequest(
      RequestOptions options,
      RequestInterceptorHandler handler,
      ) async {
    if (options.extra[_retryFlag] == true) {
      handler.next(options);
      return;
    }

    try {
      final accessToken = await _guestSessionManager.getValidAccessToken();
      final appCheckToken =
      await _appCheckService.getToken();

      options.headers[
      'X-Firebase-AppCheck'] =
          appCheckToken;

      options.headers[
      'Authorization'] =
      'Bearer $accessToken';

      handler.next(options);
    } catch (error, stackTrace) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
          type:
          DioExceptionType.unknown,
        ),
      );
    }
  }

  @override
  void onError(
      DioException error,
      ErrorInterceptorHandler handler,
      ) async {
    final request =
        error.requestOptions;

    if (request.extra[_retryFlag] ==
        true ||
        error.response?.statusCode !=
            401) {
      handler.next(error);
      return;
    }

    final code =
    _problemCode(
      error.response?.data,
    );

    try {
      String? accessToken;
      String? appCheckToken;

      if (code ==
          'APP_CHECK_REQUIRED' ||
          code ==
              'APP_CHECK_INVALID') {
        appCheckToken =
        await _appCheckService
            .getToken(
          forceRefresh: true,
        );

        accessToken =
        await _guestSessionManager
            .getValidAccessToken();
      } else if (code ==
          'GUEST_ACCESS_INVALID') {
        accessToken =
        await _guestSessionManager
            .refreshAccessToken(
          rejectedAuthorization: request.headers['Authorization'] as String?,
        );

        appCheckToken =
        await _appCheckService
            .getToken();
      } else if (code ==
          'GUEST_REFRESH_INVALID') {
        accessToken =
        await _guestSessionManager
            .recreateSession();

        appCheckToken =
        await _appCheckService
            .getToken();
      } else {
        handler.next(error);
        return;
      }

      request.extra[_retryFlag] =
      true;

      request.headers[
      'Authorization'] =
      'Bearer $accessToken';

      request.headers[
      'X-Firebase-AppCheck'] =
          appCheckToken;

      final response =
      await _dio.fetch<dynamic>(
        request,
      );

      handler.resolve(response);
    } on DioException catch (retryError) {
      handler.next(retryError);
    } catch (failure, stackTrace) {
      handler.next(error.copyWith(error: failure, stackTrace: stackTrace));
    }
  }

  String? _problemCode(
      dynamic data,
      ) {
    if (data is! Map) {
      return null;
    }

    final code = data['code'];

    return code is String
        ? code
        : null;
  }
}