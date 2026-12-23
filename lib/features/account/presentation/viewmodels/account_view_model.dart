import 'package:flutter/foundation.dart';

import '../../../../core/utils/result.dart';
import '../../domain/entities/account_user.dart';
import '../../domain/usecases/account_actions.dart';

class AccountViewModel extends ChangeNotifier {
  AccountViewModel(this._actions);

  final AccountActions _actions;
  AccountUser? _user;
  String? _errorMessage;
  bool _busy = false;
  bool _disposed = false;

  AccountUser? get user => _user;
  String? get errorMessage => _errorMessage;
  bool get busy => _busy;

  Future<bool> load() => _run(_actions.getCurrentUser, (user) => _user = user);

  Future<bool> signIn(String email, String password) => _run(
    () => _actions.signIn(email.trim().toLowerCase(), password),
    (user) => _user = user,
  );

  Future<bool> signUp(String email, String password) => _run(
    () => _actions.signUp(email.trim().toLowerCase(), password),
    (user) => _user = user,
  );

  Future<bool> updateProfile(String displayName) => _run(
    () => _actions.updateProfile(displayName.trim()),
    (user) => _user = user,
  );

  Future<bool> signOut() =>
      _run(_actions.signOut, (_) => _user = null);

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> _run<T>(
    Future<Result<T>> Function() action,
    void Function(T) onSuccess,
  ) async {
    if (_busy || _disposed) return false;
    _busy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await action();
      if (_disposed) return false;
      switch (result) {
        case Success(:final value):
          onSuccess(value);
          return true;
        case Error(:final failure):
          _errorMessage = failure.message;
          return false;
      }
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
