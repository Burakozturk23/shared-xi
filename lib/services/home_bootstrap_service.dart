import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/daily_streak.dart';
import '../models/match_crate_models.dart';
import '../models/meta_boost_models.dart';
import '../models/mission_models.dart';
import '../models/season_pass.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';

class HomeBootstrapPayload {
  const HomeBootstrapPayload({
    required this.linked,
    this.energy,
    this.dailyStreak,
    this.missions,
    this.matchCrates,
    this.metaBoosts,
    this.seasonPass,
  });

  final bool linked;
  final Map<String, dynamic>? energy;
  final DailyStreak? dailyStreak;
  final MissionProfile? missions;
  final MatchCratesSnapshot? matchCrates;
  final MetaBoostsSnapshot? metaBoosts;
  final SeasonPass? seasonPass;

  static HomeBootstrapPayload fromMap(Map<String, dynamic> data) {
    final rawEnergy = data['energy'];
    final rawStreak = data['dailyStreak'];
    final rawMissions = data['missions'];
    final rawCrates = data['matchCrates'];
    final rawBoosts = data['metaBoosts'];
    final rawSeason = data['seasonPass'];

    DailyStreak? streak;
    if (rawStreak is Map && rawStreak['ok'] == true) {
      try {
        streak = DailyStreak.fromMap(Map<String, dynamic>.from(rawStreak));
      } catch (_) {}
    }

    MissionProfile? missions;
    if (rawMissions is Map && rawMissions['ok'] == true) {
      final profile = rawMissions['profile'];
      if (profile is Map) {
        try {
          missions = MissionProfile.fromMap(Map<String, dynamic>.from(profile));
        } catch (_) {}
      }
    }

    MatchCratesSnapshot? crates;
    if (rawCrates is Map && rawCrates['ok'] == true) {
      try {
        crates = MatchCratesSnapshot.fromMap(
          Map<String, dynamic>.from(rawCrates),
        );
      } catch (_) {}
    }

    MetaBoostsSnapshot? boosts;
    if (rawBoosts is Map && rawBoosts['ok'] == true) {
      try {
        boosts = MetaBoostsSnapshot.fromMap(
          Map<String, dynamic>.from(rawBoosts),
        );
      } catch (_) {}
    }

    SeasonPass? season;
    if (rawSeason is Map) {
      try {
        season = SeasonPass.fromMap(Map<String, dynamic>.from(rawSeason));
      } catch (_) {}
    }

    return HomeBootstrapPayload(
      linked: data['linked'] == true,
      energy: rawEnergy is Map && rawEnergy['ok'] == true
          ? Map<String, dynamic>.from(rawEnergy)
          : null,
      dailyStreak: streak,
      missions: missions,
      matchCrates: crates,
      metaBoosts: boosts,
      seasonPass: season,
    );
  }
}

class HomeBootstrapService {
  HomeBootstrapService._();

  static FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
    app: Firebase.app(),
    region: 'europe-west1',
  );

  /// Calls the unified `getHomeBootstrap` callable.
  /// Returns `null` when the backend endpoint is not yet deployed so callers
  /// can fall back cleanly to the individual endpoints.
  static Future<HomeBootstrapPayload?> fetch() async {
    await CloudBootstrap.ensureInitialized();
    await AuthService.ensureGuestSignedIn();
    try {
      final res = await _functions.httpsCallable('getHomeBootstrap').call();
      final data = res.data;
      if (data is! Map || data['ok'] != true) {
        throw StateError('Ana ekran özeti yüklenemedi.');
      }
      return HomeBootstrapPayload.fromMap(Map<String, dynamic>.from(data));
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'unauthenticated') {
        await AuthService.currentUser?.getIdToken(true);
        final retry = await _functions.httpsCallable('getHomeBootstrap').call();
        final data = retry.data;
        if (data is! Map || data['ok'] != true) {
          throw StateError('Ana ekran özeti yüklenemedi.');
        }
        return HomeBootstrapPayload.fromMap(Map<String, dynamic>.from(data));
      }
      if (e.code == 'not-found' || e.code == 'unimplemented') {
        return null;
      }
      rethrow;
    }
  }
}
