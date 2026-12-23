import 'dart:math';

import '../../../../core/error/failures.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/account_user.dart';
import '../../domain/repositories/account_repository.dart';

class DemoAccountRepository implements AccountRepository {
  DemoAccountRepository({required this.enabled});

  final bool enabled;
  final _names = <String, String>{};
  final _accounts = <String, int>{};
  final _salt = Random.secure().nextInt(1 << 30);
  AccountUser? _currentUser;

  static const _unavailable = NetworkFailure('Вход и регистрация пока недоступны');

  // A process-local comparison for the demo. No credentials are persisted.
  int _passwordFingerprint(String email, String password) =>
      Object.hash(_salt, email, password);

  @override
  Future<Result<AccountUser>> signIn(String email, String password) async {
    if (!enabled) return const Error(_unavailable);
    if (_accounts[email] != _passwordFingerprint(email, password)) {
      return const Error(ParsingFailure('Неверный email или пароль'));
    }
    return _setCurrentUser(email);
  }

  @override
  Future<Result<AccountUser>> signUp(String email, String password) async {
    if (!enabled) return const Error(_unavailable);
    if (_accounts.containsKey(email)) {
      return const Error(ParsingFailure('Аккаунт с таким email уже существует'));
    }
    _accounts[email] = _passwordFingerprint(email, password);
    return _setCurrentUser(email);
  }

  @override
  Future<Result<AccountUser>> updateProfile(String displayName) async {
    final email = _currentUser?.email;
    if (email == null) return const Error(_unavailable);
    _names[email] = displayName;
    return _setCurrentUser(email);
  }

  Result<AccountUser> _setCurrentUser(String email) {
    final user = AccountUser(email: email, displayName: _names[email]);
    _currentUser = user;
    return Success(user);
  }

  @override
  Future<Result<void>> signOut() async {
    _currentUser = null;
    return const Success(null);
  }

  @override
  Future<Result<AccountUser?>> getCurrentUser() async => Success(_currentUser);
}
