import 'package:dio/dio.dart';

import '../error/failures.dart';
import '../security/app_check_service.dart';
import 'guest_session_storage.dart';

class GuestSessionManager {
  GuestSessionManager({
    required Dio rawDio,
    required AppCheckService appCheckService,
    required GuestSessionStorage storage,
  })  : _rawDio = rawDio,
        _appCheckService = appCheckService,
        _storage = storage;

  static const _refreshBefore = Duration(minutes: 1);

  final Dio _rawDio;
  final AppCheckService _appCheckService;
  final GuestSessionStorage _storage;

  String? _accessToken;
  DateTime? _accessExpiresAt;

  Future<String>? _inFlightAccessRequest;

  Future<String> getValidAccessToken({
    bool forceRefresh = false,
  }) {
    final inFlight = _inFlightAccessRequest;

    if (inFlight != null) {
      return inFlight;
    }

    if (!forceRefresh && _hasValidAccessToken()) {
      return Future.value(_accessToken!);
    }

    final request = _resolveAccessToken();

    _inFlightAccessRequest = request;

    return request.whenComplete(() {
      _inFlightAccessRequest = null;
    });
  }

  Future<String> refreshAccessToken({String? rejectedAuthorization}) {
    if (rejectedAuthorization == null ||
        rejectedAuthorization == 'Bearer $_accessToken') {
      _accessToken = null;
      _accessExpiresAt = null;
    }
    return getValidAccessToken();
  }

  Future<String> recreateSession() async {
    _accessToken = null;
    _accessExpiresAt = null;

    await _storage.clear();

    return getValidAccessToken(
      forceRefresh: true,
    );
  }

  bool _hasValidAccessToken() {
    final token = _accessToken;
    final expiresAt = _accessExpiresAt;

    if (token == null || expiresAt == null) {
      return false;
    }

    return expiresAt.isAfter(
      DateTime.now().toUtc().add(_refreshBefore),
    );
  }

  Future<String> _resolveAccessToken() async {
    final storedSession = await _storage.read();
    final now = DateTime.now().toUtc();

    if (storedSession != null &&
        storedSession.sessionExpiresAt.isAfter(
          now.add(_refreshBefore),
        )) {
      try {
        return await _refreshSession(
          storedSession,
        );
      } on ApiFailure catch (failure) {
        if (failure.statusCode == 401 &&
            failure.code == 'GUEST_REFRESH_INVALID') {
          await _storage.clear();

          return _openSession();
        }

        rethrow;
      }
    }

    if (storedSession != null) {
      await _storage.clear();
    }

    return _openSession();
  }

  Future<String> _openSession() async {
    final response = await _requestWithAppCheckRetry(
          (appCheckToken) {
        return _rawDio.post<dynamic>(
          '/api/v1/guest-sessions',
          options: Options(
            headers: {
              'X-Firebase-AppCheck': appCheckToken,
            },
          ),
        );
      },
    );

    final data = _asJsonMap(response.data);

    final accessToken =
    _requiredString(data, 'accessToken');

    final refreshToken =
    _requiredString(data, 'refreshToken');

    final accessExpiresAt =
    _requiredDate(data, 'accessExpiresAt');

    final sessionExpiresAt =
    _requiredDate(data, 'sessionExpiresAt');

    await _storage.write(
      refreshToken: refreshToken,
      sessionExpiresAt: sessionExpiresAt,
    );
    _accessToken = accessToken;
    _accessExpiresAt = accessExpiresAt;

    return accessToken;
  }

  Future<String> _refreshSession(
      StoredGuestSession storedSession,
      ) async {
    final response = await _requestWithAppCheckRetry(
          (appCheckToken) {
        return _rawDio.post<dynamic>(
          '/api/v1/guest-sessions/refresh',
          options: Options(
            headers: {
              'X-Firebase-AppCheck': appCheckToken,
              'Authorization':
              'Bearer ${storedSession.refreshToken}',
            },
          ),
        );
      },
    );

    final data = _asJsonMap(response.data);

    final accessToken =
    _requiredString(data, 'accessToken');

    final accessExpiresAt =
    _requiredDate(data, 'accessExpiresAt');

    final refreshedRefreshToken =
    _optionalString(data, 'refreshToken');

    final refreshedSessionExpiresAt =
    _optionalDate(data, 'sessionExpiresAt');

    if (refreshedRefreshToken != null ||
        refreshedSessionExpiresAt != null) {
      await _storage.write(
        refreshToken:
        refreshedRefreshToken ??
            storedSession.refreshToken,
        sessionExpiresAt:
        refreshedSessionExpiresAt ??
            storedSession.sessionExpiresAt,
      );
    }

    _accessToken = accessToken;
    _accessExpiresAt = accessExpiresAt;
    return accessToken;
  }

  Future<Response<dynamic>> _requestWithAppCheckRetry(
      Future<Response<dynamic>> Function(String token) request,
      ) async {
    try {
      return await request(await _appCheckService.getToken());
    } on DioException catch (error) {
      final code =
      _problemCode(error.response?.data);

      if (error.response?.statusCode == 401 &&
          (code == 'APP_CHECK_REQUIRED' ||
              code == 'APP_CHECK_INVALID')) {
        final token = await _appCheckService.getToken(forceRefresh: true);

        try {
          return await request(token);
        } on DioException catch (retryError) {
          throw _mapDioException(
            retryError,
          );
        }
      }

      throw _mapDioException(error);
    }
  }

  ApiFailure _mapDioException(
      DioException error,
      ) {
    final statusCode =
        error.response?.statusCode;

    final data =
        error.response?.data;

    final code =
    _problemCode(data);

    final detail =
    _problemString(data, 'detail');

    final requestId =
    _problemString(data, 'requestId');

    final retryAfter =
    int.tryParse(
      error.response?.headers.value(
        'retry-after',
      ) ??
          '',
    );

    return ApiFailure(
      detail ??
          error.message ??
          'Ошибка гостевой сессии',
      statusCode: statusCode,
      code: code,
      requestId: requestId,
      retryAfterSeconds: retryAfter,
    );
  }

  Map<String, dynamic> _asJsonMap(
      dynamic data,
      ) {
    if (data is Map) {
      return Map<String, dynamic>.from(
        data,
      );
    }

    throw const ParsingFailure(
      'Сервер вернул некорректный ответ гостевой сессии',
    );
  }

  String _requiredString(
      Map<String, dynamic> data,
      String key,
      ) {
    final value = data[key];

    if (value is String &&
        value.trim().isNotEmpty) {
      return value.trim();
    }

    throw ParsingFailure(
      'В ответе гостевой сессии отсутствует $key',
    );
  }

  String? _optionalString(
      Map<String, dynamic> data,
      String key,
      ) {
    final value = data[key];

    if (value is String &&
        value.trim().isNotEmpty) {
      return value.trim();
    }

    return null;
  }

  DateTime _requiredDate(
      Map<String, dynamic> data,
      String key,
      ) {
    final value =
    _requiredString(data, key);

    final parsed =
    DateTime.tryParse(value);

    if (parsed == null) {
      throw ParsingFailure(
        'Некорректная дата $key в ответе сервера',
      );
    }

    return parsed.toUtc();
  }

  DateTime? _optionalDate(
      Map<String, dynamic> data,
      String key,
      ) {
    final value =
    _optionalString(data, key);

    if (value == null) {
      return null;
    }

    return DateTime.tryParse(
      value,
    )?.toUtc();
  }

  String? _problemCode(
      dynamic data,
      ) {
    return _problemString(
      data,
      'code',
    );
  }

  String? _problemString(
      dynamic data,
      String key,
      ) {
    if (data is! Map) {
      return null;
    }

    final value = data[key];

    if (value is String &&
        value.trim().isNotEmpty) {
      return value.trim();
    }

    return null;
  }
}