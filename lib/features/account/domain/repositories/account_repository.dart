import '../../../../core/utils/result.dart';
import '../entities/account_user.dart';

abstract class AccountRepository {
  Future<Result<AccountUser>> signIn(String email, String password);
  Future<Result<AccountUser>> signUp(String email, String password);
  Future<Result<void>> signOut();
  Future<Result<AccountUser?>> getCurrentUser();
}
