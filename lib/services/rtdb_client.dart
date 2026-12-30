import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

const String kLinkballRtdbUrl =
    'https://sharedix-default-rtdb.europe-west1.firebasedatabase.app';

FirebaseDatabase linkballRtdb({FirebaseApp? app}) =>
    FirebaseDatabase.instanceFor(
      app: app ?? Firebase.app(),
      databaseURL: kLinkballRtdbUrl,
    );

/// Tracks active online match screens and toggles RTDB offline/online safely
/// when the app rests in the background.
class RtdbLifecycleGuard {
  RtdbLifecycleGuard._();

  static int _activeOnlineMatches = 0;

  @visibleForTesting
  static Future<void> Function()? goOfflineOverride;

  @visibleForTesting
  static Future<void> Function()? goOnlineOverride;

  static bool get hasActiveOnlineMatch => _activeOnlineMatches > 0;

  static void enterOnlineMatch() {
    _activeOnlineMatches += 1;
  }

  static void leaveOnlineMatch() {
    if (_activeOnlineMatches > 0) _activeOnlineMatches -= 1;
  }

  static Future<void> goOffline() async {
    final override = goOfflineOverride;
    if (override != null) {
      await override();
      return;
    }
    if (Firebase.apps.isEmpty) return;
    try {
      await linkballRtdb().goOffline();
    } catch (_) {}
    try {
      await FirebaseDatabase.instance.goOffline();
    } catch (_) {}
  }

  static Future<void> goOnline() async {
    final override = goOnlineOverride;
    if (override != null) {
      await override();
      return;
    }
    if (Firebase.apps.isEmpty) return;
    try {
      await linkballRtdb().goOnline();
    } catch (_) {}
    try {
      await FirebaseDatabase.instance.goOnline();
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTest() {
    _activeOnlineMatches = 0;
    goOfflineOverride = null;
    goOnlineOverride = null;
  }
}
