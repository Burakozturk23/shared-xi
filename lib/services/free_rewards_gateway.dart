import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/free_rewards_models.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';

abstract interface class FreeRewardsGateway {
  bool get connected;
  Future<FreeRewardsSnapshot> status();
  Future<PiggyClaimResult> claimPiggy();
  Future<WheelSpinResult> spinWheel();
}

class FirebaseFreeRewardsGateway implements FreeRewardsGateway {
  const FirebaseFreeRewardsGateway();

  @override
  bool get connected => AuthService.isGoogleAccount;

  String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
    app: Firebase.app(),
    region: 'europe-west1',
  );

  Future<Map<String, dynamic>> _call(
    String name, {
    required bool requireLinked,
  }) async {
    await CloudBootstrap.ensureInitialized();
    final user = await AuthService.ensureGuestSignedIn();
    if (requireLinked && !AuthService.isGoogleAccount) {
      throw StateError('Ödülleri almak için Google hesabını bağlaman gerekir.');
    }
    Future<HttpsCallableResult<dynamic>> invoke() => _functions
        .httpsCallable(
          name,
          options: HttpsCallableOptions(timeout: const Duration(seconds: 20)),
        )
        .call(<String, dynamic>{'platform': _platform});
    HttpsCallableResult<dynamic> response;
    try {
      response = await invoke();
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'unauthenticated' || AuthService.uid != user.uid) rethrow;
      try {
        await user.getIdToken(true);
      } catch (_) {
        throw e;
      }
      response = await invoke();
    }
    final raw = response.data;
    if (raw is! Map || raw['ok'] != true) {
      throw StateError('Ödül bilgisi alınamadı.');
    }
    return Map<String, dynamic>.from(raw);
  }

  @override
  Future<FreeRewardsSnapshot> status() async => FreeRewardsSnapshot.fromMap(
    await _call('getFreeRewardsStatus', requireLinked: false),
  );

  @override
  Future<PiggyClaimResult> claimPiggy() async => PiggyClaimResult.fromMap(
    await _call('claimPiggyBank', requireLinked: true),
  );

  @override
  Future<WheelSpinResult> spinWheel() async => WheelSpinResult.fromMap(
    await _call('spinDailyWheel', requireLinked: true),
  );
}
