import 'package:firebase_app_check/firebase_app_check.dart';

import '../error/failures.dart';

class AppCheckService {
  AppCheckService([this._appCheck]);

  final FirebaseAppCheck? _appCheck;

  Future<String> getToken({bool forceRefresh = false}) async {
    try {
      final token = await (_appCheck ?? FirebaseAppCheck.instance)
          .getToken(forceRefresh);

      if (token == null || token.trim().isEmpty) {
        throw const NetworkFailure(
          'Не удалось получить Firebase App Check токен',
        );
      }

      return token;
    } on Failure {
      rethrow;
    } catch (error) {
      throw NetworkFailure(
        'Ошибка Firebase App Check: $error',
      );
    }
  }
}