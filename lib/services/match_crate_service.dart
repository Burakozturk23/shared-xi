import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/match_crate_models.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';

abstract class MatchCrateGateway {
  const MatchCrateGateway();

  bool get connected;

  Future<MatchCratesSnapshot> fetch();

  Future<MatchCratesSnapshot> startUnlock(int slotIndex);

  Future<MatchCrateOpenResponse> open({
    required int slotIndex,
    required String requestId,
  });

  Future<MatchCrateOpenResponse> instantOpen({
    required int slotIndex,
    required int expectedPriceCoins,
    required String requestId,
  });

  Future<MatchCrateAdSpeedupResponse> speedupWithAd({
    required String ticketId,
    required int slotIndex,
  });
}

class FirebaseMatchCrateGateway extends MatchCrateGateway {
  const FirebaseMatchCrateGateway();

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
      throw StateError('Maç kasaları için Google hesabınla giriş yapmalısın.');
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
  Future<MatchCratesSnapshot> fetch() async {
    final data = await _call('getMatchCrates');
    if (data['ok'] != true) {
      throw StateError('Maç kasaları yüklenemedi.');
    }
    final snap = MatchCratesSnapshot.fromMap(data);
    MatchCrateService.instance.applySnapshot(snap);
    return snap;
  }

  @override
  Future<MatchCratesSnapshot> startUnlock(int slotIndex) async {
    final data = await _call('startMatchCrateUnlock', <String, dynamic>{
      'slotIndex': slotIndex,
    });
    if (data['ok'] != true) {
      throw StateError('Kasa açılışı başlatılamadı.');
    }
    final snap = MatchCratesSnapshot.fromMap(data);
    MatchCrateService.instance.applySnapshot(snap);
    return snap;
  }

  @override
  Future<MatchCrateOpenResponse> open({
    required int slotIndex,
    required String requestId,
  }) async {
    final data = await _call('openMatchCrate', <String, dynamic>{
      'slotIndex': slotIndex,
      'requestId': requestId,
    });
    if (data['ok'] != true) {
      throw StateError('Kasa açılamadı.');
    }
    final snap = MatchCratesSnapshot.fromMap(data);
    MatchCrateService.instance.applySnapshot(snap);
    final rawReward = data['reward'] is Map
        ? Map<String, dynamic>.from(data['reward'] as Map)
        : <String, dynamic>{};
    return MatchCrateOpenResponse(
      opened: data['opened'] == true,
      replayed: data['replayed'] == true,
      crateId: data['crateId']?.toString() ?? '',
      reward: MatchCrateReward.fromMap(rawReward),
      snapshot: snap,
    );
  }

  @override
  Future<MatchCrateOpenResponse> instantOpen({
    required int slotIndex,
    required int expectedPriceCoins,
    required String requestId,
  }) async {
    final data = await _call('instantOpenMatchCrate', <String, dynamic>{
      'slotIndex': slotIndex,
      'expectedPriceCoins': expectedPriceCoins,
      'requestId': requestId,
    });
    if (data['ok'] != true) {
      throw StateError('Kasa anında açılamadı.');
    }
    final snap = MatchCratesSnapshot.fromMap(data);
    MatchCrateService.instance.applySnapshot(snap);
    final rawReward = data['reward'] is Map
        ? Map<String, dynamic>.from(data['reward'] as Map)
        : <String, dynamic>{};
    return MatchCrateOpenResponse(
      opened: data['opened'] == true,
      replayed: data['replayed'] == true,
      crateId: data['crateId']?.toString() ?? '',
      priceCoins: (data['priceCoins'] as num?)?.toInt() ?? expectedPriceCoins,
      reward: MatchCrateReward.fromMap(rawReward),
      snapshot: snap,
    );
  }

  @override
  Future<MatchCrateAdSpeedupResponse> speedupWithAd({
    required String ticketId,
    required int slotIndex,
  }) async {
    final data = await _call('speedupMatchCrateWithAd', <String, dynamic>{
      'ticketId': ticketId,
      'slotIndex': slotIndex,
    });
    if (data['ok'] != true) {
      throw StateError('Reklamla süre kısaltma tamamlanamadı.');
    }
    final snap = MatchCratesSnapshot.fromMap(data);
    MatchCrateService.instance.applySnapshot(snap);
    return MatchCrateAdSpeedupResponse(
      slotIndex: (data['slotIndex'] as num?)?.toInt() ?? slotIndex,
      reducedMs: (data['reducedMs'] as num?)?.toInt() ?? 0,
      replayed: data['replayed'] == true,
      snapshot: snap,
    );
  }
}

/// Shared client cache for the 4-slot Match Crate shelf across Lobby, Meta Boosts & PvP.
class MatchCrateService extends ChangeNotifier {
  MatchCrateService._();

  static final MatchCrateService instance = MatchCrateService._();

  MatchCratesSnapshot? _snapshot;
  DateTime? _lastUpdatedAt;

  MatchCratesSnapshot? get snapshot => _snapshot;

  bool isFresh(Duration maxAge, {DateTime? now}) {
    final updated = _lastUpdatedAt;
    if (_snapshot == null || updated == null) return false;
    return (now ?? DateTime.now()).difference(updated) < maxAge;
  }

  void applySnapshot(MatchCratesSnapshot value, {DateTime? at}) {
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

  Future<MatchCratesSnapshot?> refresh({
    MatchCrateGateway gateway = const FirebaseMatchCrateGateway(),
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
