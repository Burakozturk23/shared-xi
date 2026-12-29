import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'cloud_bootstrap.dart';

class AccountDeletionResult {
  final int leaderboardEntriesRemoved;
  final int sharedRecordsScrubbed;

  const AccountDeletionResult({
    this.leaderboardEntriesRemoved = 0,
    this.sharedRecordsScrubbed = 0,
  });
}

/// Server-authoritative Linkball account deletion.
///
/// The Cloud Function removes the Firebase Auth user, deletes direct profile /
/// leaderboard / session / queue data, and de-identifies shared match records.
class AccountDeletionService {
  AccountDeletionService._();

  static FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
        app: Firebase.app(),
        region: 'europe-west1',
      );

  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static const Set<String> _exactLocalCacheKeys = {
    'achievement_seen_unlocks_v1',
    'player_journey_completed_ids',
    'sc_practice_records_v2',
    'sc_assisted_practice_records_v1',
    'grid_club_pool_v1',
    'daily_last_played_date',
    'daily_last_score',
    'daily_streak',
    'daily_hints',
    'daily_badges',
    'daily_last_success_rate',
    'daily_points',
    'daily_completed_dates',
    'daily_unlocked_dates',
    'linkball.anagram.session.v1',
    'linkball.anagram.session.v1.migratedOwner',
    'linkball.dailyFootballer.round.v1',
  };

  static const List<String> _localCachePrefixes = [
    'club_manager_career_',
    'player_journey.',
    'sc_stars_',
    'sc_draft_',
    'pvp.v1.',
    'career_transfer.',
    'arcade.',
    'endless_',
    'choice.',
    'daily_words.',
    'derby_day.',
    'dynasties.',
    'football_docu.',
    'international_glory.',
    'turkish_nostalgia.',
    'ucl_moments.',
    'what_if.',
    'three_modes.',
    'story_support.',
    'energy.',
    'linkball.anagram.',
    'linkball.dailyFootballer.',
    'store.',
    'daily_rewards_',
  ];

  static const Set<String> _devicePreferenceKeys = {
    'linkball.theme_mode',
    'linkball.language',
    'linkball.sound',
    'linkball.music',
    'linkball.music_volume',
    'linkball.sfx_volume',
    'linkball.haptics',
    'linkball.haptic_strength',
    'linkball.onboarding_version',
    'linkball.entry_gate_done',
    'linkball.whats_new_version',
    'linkball.account_card_snooze',
  };

  @visibleForTesting
  static Future<void> clearLocalAccountCaches({String? uid}) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().toList(growable: false);
    for (final key in keys) {
      if (_devicePreferenceKeys.contains(key) ||
          key.startsWith('linkball.notify.')) {
        continue;
      }
      final matchesExact = _exactLocalCacheKeys.contains(key);
      final matchesPrefix = _localCachePrefixes.any(key.startsWith);
      final matchesUid = uid != null && uid.isNotEmpty && key.contains(uid);
      if (matchesExact || matchesPrefix || matchesUid) {
        await prefs.remove(key);
      }
    }
  }

  static Future<AccountDeletionResult> deleteCurrentAccount() async {
    await CloudBootstrap.ensureInitialized();

    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Silinecek aktif Linkball hesabı bulunamadı.');
    }
    final deletedUid = user.uid;

    debugPrint('[AccountDelete] callable_start');

    final callable = _functions.httpsCallable('deleteMyAccount');
    final response = await callable.call(<String, dynamic>{});

    debugPrint('[AccountDelete] callable_response');

    final raw = response.data;
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};

    if (data['ok'] != true) {
      debugPrint('[AccountDelete] callable_not_ok');
      throw StateError('Hesap silme işlemi tamamlanamadı.');
    }

    debugPrint('[AccountDelete] server_delete_ok');

    try {
      await clearLocalAccountCaches(uid: deletedUid);
      debugPrint('[AccountDelete] local_cache_clear_ok');
    } catch (error) {
      debugPrint('[AccountDelete] local_cache_clear_ignored: $error');
    }

    try {
      await AuthService.signOut();
      debugPrint('[AccountDelete] local_signout_ok');
    } catch (error) {
      debugPrint('[AccountDelete] local_signout_ignored: $error');
    }

    debugPrint('[AccountDelete] completed');

    return AccountDeletionResult(
      leaderboardEntriesRemoved:
          int.tryParse('${data['leaderboardEntriesRemoved'] ?? 0}') ?? 0,
      sharedRecordsScrubbed:
          int.tryParse('${data['sharedRecordsScrubbed'] ?? 0}') ?? 0,
    );
  }
}
