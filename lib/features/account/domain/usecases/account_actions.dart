import '../../../../core/utils/result.dart';
import '../entities/account_user.dart';
import '../repositories/account_repository.dart';

class AccountActions {
  const AccountActions(this._repository);

  final AccountRepository _repository;

  Future<Result<AccountUser>> signIn(String email, String password) =>
      _repository.signIn(email, password);

  Future<Result<AccountUser>> signUp(String email, String password) =>
      _repository.signUp(email, password);

  Future<Result<AccountUser>> updateProfile(String displayName) =>
      _repository.updateProfile(displayName);

  Future<Result<void>> signOut() => _repository.signOut();

  Future<Result<AccountUser?>> getCurrentUser() => _repository.getCurrentUser();
}
