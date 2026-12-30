import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/meta_boost_models.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';

abstract class MetaBoostGateway {
  const MetaBoostGateway();

  bool get connected;

  Future<MetaBoostsSnapshot> fetch();

  Future<ActivateMetaBoostResult> activate({
    required String boostId,
    required String requestId,
    int? slotIndex,
  });
}

class FirebaseMetaBoostGateway extends MetaBoostGateway {
  const FirebaseMetaBoostGateway();

  static FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
    app: Firebase.app(),
    region: 'europe-west1',
  );

  @override
  bool get connected => AuthService.isGoogleAccount && AuthService.uid != null;

  Future<Map<String, dynamic>> _call(
    String name, [
    Map<String, dynamic> payload = const <String, dynamic>{},
  ]) async {
    await CloudBootstrap.ensureInitialized();
    if (!connected) {
      throw StateError('Takviyeler için Google hesabınla giriş yapmalısın.');
    }
    try {
      final res = await _functions.httpsCallable(name).call(payload);
      return res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'unauthenticated') {
        await AuthService.currentUser?.getIdToken(true);
        final retry = await _functions.httpsCallable(name).call(payload);
        return retry.data is Map
            ? Map<String, dynamic>.from(retry.data as Map)
            : <String, dynamic>{};
      }
      rethrow;
    }
  }

  @override
  Future<MetaBoostsSnapshot> fetch() async {
    final data = await _call('getMetaBoosts');
    if (data['ok'] != true) {
      throw StateError('Takviye bilgileri yüklenemedi.');
    }
    final snapshot = MetaBoostsSnapshot.fromMap(data);
    MetaBoostService.instance.applySnapshot(snapshot);
    return snapshot;
  }

  @override
  Future<ActivateMetaBoostResult> activate({
    required String boostId,
    required String requestId,
    int? slotIndex,
  }) async {
    final data = await _call('activateMetaBoost', <String, dynamic>{
      'boostId': boostId,
      'requestId': requestId,
      'slotIndex': ?slotIndex,
    });
    if (data['ok'] != true) {
      throw StateError('Takviye etkinleştirilemedi.');
    }
    final snapshot = MetaBoostsSnapshot.fromMap(data);
    MetaBoostService.instance.applySnapshot(snapshot);
    final warning = data['proWarning']?.toString().trim();
    final rawCrate = data['crateResult'];
    return ActivateMetaBoostResult(
      activated: data['activated'] == true,
      replayed: data['replayed'] == true,
      boostId: data['boostId']?.toString() ?? boostId,
      proWarning: warning == null || warning.isEmpty ? null : warning,
      crateResult: rawCrate is Map ? Map<String, dynamic>.from(rawCrate) : null,
      snapshot: snapshot,
    );
  }
}

/// Shared client cache & central ad-suppression gate for active Meta Takviyeler.
class MetaBoostService extends ChangeNotifier {
  MetaBoostService._();

  static final MetaBoostService instance = MetaBoostService._();

  MetaBoostsSnapshot? _snapshot;
  DateTime? _lastUpdatedAt;

  MetaBoostsSnapshot? get snapshot => _snapshot;

  bool isFresh(Duration maxAge, {DateTime? now}) {
    final updated = _lastUpdatedAt;
    if (_snapshot == null || updated == null) return false;
    return (now ?? DateTime.now()).difference(updated) < maxAge;
  }

  void applySnapshot(MetaBoostsSnapshot value, {DateTime? at}) {
    _snapshot = value;
    _lastUpdatedAt = at ?? DateTime.now();
    notifyListeners();
  }

  void clear() {
    _lastUpdatedAt = null;
    if (_snapshot == null) return;
    _snapshot = null;
    notifyListeners();
  }

  bool isBoostActive(String boostId, {DateTime? now}) {
    final snap = _snapshot;
    if (snap == null) return false;
    return snap.isActive(boostId, now ?? DateTime.now());
  }

  bool get isAdFreeDayActive => isBoostActive('meta_ad_free_day');

  int get activeCoinMultiplier => isBoostActive('meta_double_coin') ? 2 : 1;

  int get activeWheelMultiplier => isBoostActive('meta_double_wheel') ? 2 : 1;

  int get activeSeasonXpMultiplier =>
      isBoostActive('meta_double_season_xp') ? 2 : 1;

  /// Suppresses interstitial & banner ads whenever Linkball Pro or Reklamsız Gün is active.
  /// Optional rewarded ads remain available by player choice.
  bool shouldSuppressNonRewardedAds({bool isPro = false, DateTime? now}) =>
      isPro ||
      (_snapshot?.proActive ?? false) ||
      isBoostActive('meta_ad_free_day', now: now);

  Future<MetaBoostsSnapshot?> refresh({
    MetaBoostGateway gateway = const FirebaseMetaBoostGateway(),
  }) async {
    if (!gateway.connected) {
      clear();
      return null;
    }
    try {
      final fresh = await gateway.fetch();
      applySnapshot(fresh);
      return fresh;
    } catch (_) {
      return _snapshot;
    }
  }

  static String newRequestId() {
    final rng = Random.secure();
    return List.generate(
      16,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
