import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/security/app_check_service.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/account_user.dart';
import '../../domain/repositories/account_repository.dart';

class RemoteAccountRepository implements AccountRepository {
  RemoteAccountRepository(this._dio, this._appCheck, this._storage);

  final Dio _dio;
  final AppCheckService _appCheck;
  final FlutterSecureStorage _storage;

  static const _sessionKey = 'account_session_v1';
  AccountUser? _user;
  String? _accessToken;
  Future<AccountUser?>? _refreshing;

  String? get accountEmail => _user?.email;

  Future<Object?> accountRequest(
    String method,
    String path, {
    required String owner,
    Map<String, dynamic>? data,
    String? operationId,
    int? revision,
  }) async {
    _checkTransport();
    Future<Object?> send() {
      if (_accessToken == null || owner != accountEmail) {
        throw const NetworkFailure('Войдите в аккаунт повторно');
      }
      return _request(method, path, bearer: _accessToken, data: data,
          operationId: operationId, revision: revision);
    }

    final previous = _accessToken;
    try {
      return await send();
    } on DioException catch (error) {
      final body = error.response?.data;
      if (error.response?.statusCode != 401 ||
          (body is Map && body['code'].toString().startsWith('APP_CHECK_')) ||
          owner != accountEmail) {
        rethrow;
      }
      if (_accessToken == previous) await _refresh();
      return send();
    }
  }

  Future<AccountUser?> _refresh() =>
      _refreshing ??= _restore().whenComplete(() => _refreshing = null);

  @override
  Future<Result<AccountUser>> signIn(String email, String password) =>
      _authenticate(email, password, register: false);

  @override
  Future<Result<AccountUser>> signUp(String email, String password) =>
      _authenticate(email, password, register: true);

  Future<Result<AccountUser>> _authenticate(
    String email,
    String password, {
    required bool register,
  }) => _run(() async {
    _checkTransport();
    final auth = FirebaseAuth.instance;
    final credentials = register
        ? await auth.createUserWithEmailAndPassword(email: email, password: password)
        : await auth.signInWithEmailAndPassword(email: email, password: password);
    final idToken = await credentials.user?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const NetworkFailure('Firebase не вернул токен входа');
    }
    try {
      final reply = await _request(
        'POST',
        '/api/v1/sessions/login',
        data: {'idToken': idToken},
        operationId: const Uuid().v4(),
      );
      return await _saveSession(reply);
    } on Failure {
      if (register) {
        throw const NetworkFailure(
          'Аккаунт создан. Не удалось открыть сессию. Попробуйте войти.',
        );
      }
      rethrow;
    } on DioException {
      if (register) {
        throw const NetworkFailure(
          'Аккаунт создан. Не удалось открыть сессию. Попробуйте войти.',
        );
      }
      rethrow;
    }
  });

  @override
  Future<Result<AccountUser?>> getCurrentUser() => _run(() async {
    if (_user != null) return _user;
    return _refresh();
  });

  Future<AccountUser?> _restore() async {
    final stored = await _readSession();
    if (stored == null) return null;
    _checkTransport();

    final operationId = stored.operationId ?? const Uuid().v4();
    if (stored.operationId == null) {
      await _writeSession(stored.token, operationId: operationId);
    }
    final reply = await _request(
      'POST',
      '/api/v1/sessions/refresh',
      bearer: stored.token,
      operationId: operationId,
    );
    return _saveSession(reply);
  }

  @override
  Future<Result<void>> signOut() => _run(() async {
    try {
      await _refreshing;
    } catch (_) {
      // The server also accepts the last access token for logout.
    }
    final stored = await _readSession();
    final token = _accessToken ?? stored?.token;
    if (token != null) {
      _checkTransport();
      await _request('DELETE', '/api/v1/sessions/current', bearer: token);
    }
    await _storage.delete(key: _sessionKey);
    await FirebaseAuth.instance.signOut();
    _user = null;
    _accessToken = null;
  });

  Future<({String token, String? operationId})?> _readSession() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (token: json['token'] as String, operationId: json['operationId'] as String?);
  }

  Future<void> _writeSession(String token, {String? operationId}) =>
      _storage.write(
        key: _sessionKey,
        value: jsonEncode({'token': token, 'operationId': operationId}),
      );

  Future<AccountUser> _saveSession(Object? data) async {
    final profile = data is Map ? data['user'] : null;
    final email = profile is Map ? profile['email'] : null;
    final refresh = data is Map ? data['refreshToken'] : null;
    final access = data is Map ? data['accessToken'] : null;
    if (email is! String || email.isEmpty ||
        refresh is! String || refresh.isEmpty ||
        access is! String || access.isEmpty) {
      throw const ParsingFailure('Сервер вернул неполные данные сессии');
    }
    await _writeSession(refresh);
    _accessToken = access;
    return _user = AccountUser(email: email, displayName: profile['displayName'] as String?);
  }

  @override
  Future<Result<AccountUser>> updateProfile(String displayName) => _run(() async {
    final owner = accountEmail;
    if (owner == null) throw const NetworkFailure('Войдите в аккаунт повторно');
    final profile = await accountRequest(
      'PATCH', '/api/v1/me', owner: owner, data: {'displayName': displayName},
    );
    if (owner != accountEmail || profile is! Map || profile['email'] != owner) {
      throw const ParsingFailure('Некорректный ответ сервера');
    }
    return _user = AccountUser(email: owner, displayName: profile['displayName'] as String?);
  });

  void _checkTransport() {
    final uri = Uri.tryParse(_dio.options.baseUrl);
    if (uri?.scheme != 'https' && !(kDebugMode && uri?.scheme == 'http')) {
      throw const NetworkFailure('Для входа требуется защищённый адрес сервера');
    }
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? data,
    int? revision,
    String? bearer,
    String? operationId,
  }) async {
    Future<Object?> send({bool forceRefresh = false}) async {
      final token = await _appCheck.getToken(forceRefresh: forceRefresh);
      final result = await _dio.request<Object?>(
        path,
        data: data,
        options: Options(
          method: method,
          followRedirects: false,
          headers: {
            'X-Firebase-AppCheck': token,
            if (bearer != null) 'Authorization': 'Bearer $bearer',
            'Idempotency-Key': ?operationId,
            if (revision != null) 'If-Match': '"$revision"',
          },
        ),
      );
      return result.data;
    }

    try {
      return await send();
    } on DioException catch (error) {
      final body = error.response?.data;
      final code = body is Map ? body['code'] : null;
      if (code == 'APP_CHECK_INVALID' || code == 'APP_CHECK_REQUIRED') {
        return send(forceRefresh: true);
      }
      if (operationId != null && switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionError => true,
        _ => false,
      }) {
        return send();
      }
      rethrow;
    }
  }

  Future<Result<T>> _run<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } on Failure catch (failure) {
      return Error(failure);
    } on FirebaseAuthException catch (error) {
      final message = switch (error.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Неверный email или пароль',
        'email-already-in-use' => 'Аккаунт с таким email уже существует',
        'weak-password' => 'Пароль не соответствует требованиям Firebase',
        'invalid-email' => 'Введите корректный email',
        'operation-not-allowed' => 'Вход по email пока недоступен',
        'too-many-requests' => 'Слишком много попыток. Попробуйте позже.',
        'network-request-failed' => 'Проверьте подключение к интернету',
        _ => 'Не удалось выполнить вход через Firebase',
      };
      return Error(ApiFailure(message, code: error.code));
    } on DioException catch (error) {
      final response = error.response;
      final body = response?.data;
      final code = body is Map ? body['code'] : null;
      final requestId = body is Map ? body['requestId'] : null;
      final message = switch (response?.statusCode) {
        401 || 403 => 'Сервер отклонил сессию. Попробуйте войти снова.',
        429 => 'Слишком много попыток. Попробуйте позже.',
        null => 'Не удалось связаться с сервером',
        _ => 'Сервер не смог обработать запрос аккаунта',
      };
      return Error(ApiFailure(
        message,
        statusCode: response?.statusCode,
        code: code is String ? code : null,
        requestId: requestId is String ? requestId : null,
      ));
    } on FormatException {
      return const Error(ParsingFailure('Не удалось прочитать данные сессии'));
    } catch (_) {
      return const Error(StorageFailure('Не удалось обработать сессию аккаунта'));
    }
  }
}
