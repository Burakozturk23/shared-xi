import 'dart:ui';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Production telemetry bootstrap.
///
/// Normal debug builds keep telemetry collection disabled.
/// For a one-off local verification use:
///   --dart-define=LINKBALL_TELEMETRY_DEBUG=true
///
/// To send the dedicated non-fatal/Analytics smoke marker as well:
///   --dart-define=LINKBALL_TELEMETRY_SMOKE=true
class TelemetryService {
  TelemetryService._();

  static const bool _debugTelemetry = bool.fromEnvironment(
    'LINKBALL_TELEMETRY_DEBUG',
    defaultValue: false,
  );

  static const bool _smokeTest = bool.fromEnvironment(
    'LINKBALL_TELEMETRY_SMOKE',
    defaultValue: false,
  );

  static bool _enabled = false;

  /// Records an unexpected error that the app handled (non-fatal), so a
  /// generic "İşlem tamamlanamadı" on screen still leaves a trace. Prints in
  /// debug; sends nothing until telemetry is enabled.
  static void recordNonFatal(Object error, StackTrace stack, {required String reason}) {
    debugPrint('[Telemetry] $reason: $error');
    if (!_enabled) return;
    FirebaseCrashlytics.instance
        .recordError(error, stack, reason: reason, fatal: false)
        .catchError((Object _) {});
  }

  /// Attaches the active game context to Crashlytics reports so closed-test
  /// crashes and non-fatal errors carry the exact mode, session and revision.
  static void setGameContext({
    required String mode,
    String? sessionId,
    Object? revision,
  }) {
    if (!_enabled) return;
    final crashlytics = FirebaseCrashlytics.instance;
    crashlytics.setCustomKey('active_mode', mode).catchError((Object _) {});
    crashlytics
        .setCustomKey('active_session_id', sessionId ?? '')
        .catchError((Object _) {});
    crashlytics
        .setCustomKey('active_revision', '${revision ?? ''}')
        .catchError((Object _) {});
  }

  /// Records closed-test latency timings (`mode_open_ms`, `search_ms`,
  /// `move_rtt_ms`). Always prints in debug; when telemetry is enabled and
  /// the call exceeds 1500 ms, attaches the slow operation to Crashlytics keys.
  static void recordLatency(String op, int elapsedMs, {String? mode}) {
    final tag = mode == null || mode.isEmpty ? op : '$op($mode)';
    debugPrint('[Perf] $tag: ${elapsedMs}ms');
    if (!_enabled || elapsedMs < 1500) return;
    final crashlytics = FirebaseCrashlytics.instance;
    crashlytics.setCustomKey('last_slow_op', tag).catchError((Object _) {});
    crashlytics.setCustomKey('last_slow_ms', elapsedMs).catchError((Object _) {});
  }

  static bool get _supportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!_supportedPlatform) {
      return;
    }

    final enabled = kReleaseMode || _debugTelemetry;

    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);

    if (!enabled) {
      debugPrint(
        '[Telemetry] disabled for debug build '
        '(use LINKBALL_TELEMETRY_DEBUG=true to verify locally)',
      );
      return;
    }

    FlutterError.onError = (details) {
      if (!kReleaseMode) {
        FlutterError.presentError(details);
      }
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        fatal: true,
      );
      return true;
    };

    _enabled = true;
    await FirebaseAnalytics.instance.logAppOpen();

    debugPrint(
      '[Telemetry] Crashlytics + Analytics enabled '
      '(release=$kReleaseMode)',
    );

    if (_smokeTest) {
      await FirebaseCrashlytics.instance.recordError(
        StateError('Linkball STEP 07A telemetry smoke test'),
        StackTrace.current,
        reason: 'STEP 07A non-fatal verification',
        fatal: false,
      );

      await FirebaseAnalytics.instance.logEvent(
        name: 'telemetry_smoke',
        parameters: <String, Object>{
          'step': '07a',
          'runtime': 'flutter',
        },
      );

      debugPrint(
        '[Telemetry] STEP 07A smoke event submitted',
      );
    }
  }
}
