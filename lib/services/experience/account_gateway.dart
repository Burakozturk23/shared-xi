import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../auth_service.dart';
import '../account_deletion_service.dart';
import '../profile_service.dart';

class AccountGateway {
  const AccountGateway();
  User? get user => AuthService.currentUser;
  bool get connected => AuthService.isGoogleAccount;
  Future<String?> loadProfileNickname() async {
    final current = user;
    if (current == null) return null;
    if (Firebase.apps.isEmpty) return current.displayName;
    try {
      final profile = await ProfileService.fetchMyProfile();
      final name = profile?.displayName.trim();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}
    return current.displayName;
  }

  Future<AccountDeletionResult> delete() =>
      AccountDeletionService.deleteCurrentAccount();
}
