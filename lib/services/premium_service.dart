import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/premium_models.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';

class PremiumService {
  PremiumService._();

  static String? _purchaseAccountIdUid;
  static String? _purchaseAccountId;
  static bool _salesEnabled = false;

  static bool get salesEnabled => _salesEnabled;

  static FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
        app: Firebase.app(),
        region: 'europe-west1',
      );

  static DatabaseReference? get _entitlementRef {
    final uid = AuthService.uid;
    if (uid == null || uid.isEmpty) return null;

    return FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: 'https://sharedix-default-rtdb.europe-west1.firebasedatabase.app',
    ).ref('premiumEntitlements/$uid');
  }

  static Future<Map<String, dynamic>> _callWithTokenRetry(
    String name, [
    Map<String, dynamic>? payload,
  ]) async {
    await CloudBootstrap.ensureInitialized();
    _requireGoogleAccount();
    final user = AuthService.currentUser;
    Future<HttpsCallableResult<dynamic>> invoke() =>
        _functions.httpsCallable(name).call(payload);
    HttpsCallableResult<dynamic> response;
    try {
      response = await invoke();
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'unauthenticated' ||
          user == null ||
          AuthService.uid != user.uid) {
        rethrow;
      }
      try {
        await user.getIdToken(true);
      } catch (_) {
        throw e;
      }
      response = await invoke();
    }
    return _map(response.data);
  }

  static Future<PremiumEntitlement> fetchStatus() async {
    final data = await _callWithTokenRetry('getMyPremiumStatus');

    if (data['ok'] != true || data['entitlement'] is! Map) {
      throw StateError('Linkball Pro durumu yüklenemedi.');
    }

    _salesEnabled = data['salesEnabled'] == true;

    final uid = AuthService.uid;
    final accountId = data['accountId']?.toString().trim() ?? '';
    if (uid != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(accountId)) {
      _purchaseAccountIdUid = uid;
      _purchaseAccountId = accountId;
    }

    return PremiumEntitlement.fromMap(
      Map<String, dynamic>.from(data['entitlement'] as Map),
    );
  }

  static Stream<PremiumEntitlement> watchStatus() async* {
    await CloudBootstrap.ensureInitialized();
    _requireGoogleAccount();

    final ref = _entitlementRef;
    if (ref == null) {
      yield const PremiumEntitlement.inactive();
      return;
    }

    await fetchStatus();

    yield* ref.onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) {
        return const PremiumEntitlement.inactive();
      }

      return PremiumEntitlement.fromMap(
        Map<String, dynamic>.from(raw),
      );
    });
  }

  static Future<String> purchaseAccountId() async {
    await CloudBootstrap.ensureInitialized();
    _requireGoogleAccount();

    final uid = AuthService.uid!;
    final cached = _purchaseAccountId;
    if (_purchaseAccountIdUid == uid &&
        cached != null &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(cached)) {
      return cached;
    }

    await fetchStatus();

    final resolved = _purchaseAccountId;
    if (_purchaseAccountIdUid != uid ||
        resolved == null ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(resolved)) {
      throw StateError('Google Play hesap bağı hazırlanamadı.');
    }

    return resolved;
  }

  static Future<PremiumEntitlement> verifyGooglePlayPurchase({
    required String productId,
    required String purchaseToken,
  }) async {
    final token = purchaseToken.trim();
    if (productId.trim().isEmpty || token.isEmpty) {
      throw ArgumentError('Google Play purchase data is incomplete.');
    }

    final data = await _callWithTokenRetry('verifyPremiumPurchase', <String, dynamic>{
      'productId': productId.trim(),
      'purchaseToken': token,
    });

    if (data['ok'] != true || data['entitlement'] is! Map) {
      throw StateError('Linkball Pro satın alma doğrulanamadı.');
    }

    return PremiumEntitlement.fromMap(
      Map<String, dynamic>.from(data['entitlement'] as Map),
    );
  }

  static void _requireGoogleAccount() {
    if (!AuthService.isGoogleAccount || AuthService.uid == null) {
      throw StateError(
        'Linkball Pro için Google hesabına bağlı profil gerekli.',
      );
    }
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }
}
