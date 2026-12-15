import 'dart:async';

import 'package:firebase_core/firebase_core.dart';

import 'energy_service.dart';

/// Wakes cold server functions ahead of play (Isınma). With few players each game
/// function sleeps after a quiet spell and its next call waits for a fresh start;
/// a `{warm: true}` call opens the function and its catalog without touching
/// account data, while the player is still choosing. Fire-and-forget: failures
/// are ignored, and each function is woken at most once per [window].
class WarmUp {
  WarmUp._();

  static const window = Duration(minutes: 10);
  static final Map<String, DateTime> _last = {};

  /// Test hook; the default calls the real callable.
  static Future<void> Function(String name)? caller;
  static DateTime Function() now = DateTime.now;

  /// Every solo mode's first call (status), woken when the games catalog opens.
  static const menu = [
    'getBotSupport', 'getGridSupport', 'getArcade', 'getChoice', 'getCareerTransfer', 'getMysteryChain',
    'getThreeMode', 'getFakeClub', 'getDailyWords', 'getMySquadChallenge',
  ];

  static void functions(Iterable<String> names) {
    if (caller == null && Firebase.apps.isEmpty) return;
    final time = now();
    final pending = <String>[];
    for (final name in names) {
      final last = _last[name];
      if (last != null && time.difference(last) < window) continue;
      _last[name] = time;
      pending.add(name);
    }
    if (pending.isEmpty) return;
    // Test hooks and small targeted warm-ups run immediately; large menu sweeps
    // stagger in small waves so they never contend with the user's first tap.
    if (caller != null || pending.length <= 3) {
      for (final name in pending) {
        unawaited(_call(name));
      }
      return;
    }
    for (var i = 0; i < pending.length; i++) {
      final name = pending[i];
      final wave = i ~/ 3;
      if (wave == 0) {
        unawaited(_call(name));
      } else {
        unawaited(
          Future<void>.delayed(Duration(milliseconds: wave * 250)).then(
            (_) => _call(name),
          ),
        );
      }
    }
  }

  static Future<void> _call(String name) async {
    try {
      final hook = caller;
      if (hook != null) return await hook(name);
      // Widget tests run without Firebase: nothing to wake.
      if (Firebase.apps.isEmpty) return;
      await EnergyService().call(name, {'warm': true});
    } catch (_) {
      // A missed warm-up only means the first move starts cold, as before.
    }
  }

  static void reset() => _last.clear();
}
