import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/welcome_page.dart';
import 'screens/entry_gate_page.dart';
import 'screens/matchday_splash_page.dart';
import 'screens/onboarding_page.dart';
import 'app/app_preferences.dart';
import 'app/app_feedback.dart';
import 'app/game_audio.dart';
import 'app/route_appearance.dart';
import 'services/cloud_bootstrap.dart';
import 'services/ads_consent_service.dart';
import 'services/coin_billing_service.dart';
import 'services/pro_purchase_listener.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final startupWatch = Stopwatch()..start();
  // Small local appearance preferences are resolved before the first frame;
  // Firebase and the player database remain outside this critical path.
  final preferences = await AppPreferences.load();
  AppFeedback.preferences = preferences;
  GameAudio.instance = GameAudio(preferences: preferences, backend: AudioplayersBackend());

  // STEP 08D.7Q.2: do not block Welcome's first paint on Dart-side Firebase.
  // Firebase Core + App Check + telemetry start immediately after the first
  // rendered frame. AuthService joins the same concurrency-safe bootstrap if
  // the user enters an online/auth-required mode before background warmup ends.
  runApp(SharedXIApp(preferences: preferences, showSplash: true));

  WidgetsBinding.instance.addPostFrameCallback((_) {
    GameAudio.instance?.start();
    unawaited(AdsConsentService.refresh());
    // Pro listens first: the coin service's restore redelivers Pro purchases too.
    ProPurchaseListener.initialize();
    unawaited(CoinBillingService.initialize());
    debugPrint(
      '[Startup] Welcome first frame '
      '${startupWatch.elapsedMilliseconds}ms',
    );

    unawaited(
      CloudBootstrap.ensureInitialized(startupWatch: startupWatch).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint(
          '[CloudBootstrap] deferred bootstrap failed: '
          '$error\n$stackTrace',
        );
      }),
    );
  });
}

class SharedXIApp extends StatefulWidget {
  const SharedXIApp({
    super.key,
    required this.preferences,
    this.showSplash = false,
    this.splashBootstrap,
    this.splashMinDuration = const Duration(milliseconds: 1200),
  });
  final AppPreferences preferences;
  final bool showSplash;
  final Future<void> Function()? splashBootstrap;
  final Duration splashMinDuration;
  @override
  State<SharedXIApp> createState() => _SharedXIAppState();
}

class _SharedXIAppState extends State<SharedXIApp> {
  final _appearance = RouteAppearanceObserver();
  late bool _showSplash;
  late bool _showOnboarding;

  /// The entry gate follows the slides on a fresh install only; players who
  /// finished the slides before keep going straight to the app.
  bool _showGate = false;
  @override
  void initState() {
    super.initState();
    _showSplash = widget.showSplash;
    _showOnboarding = !widget.preferences.onboardingComplete;
  }

  @override
  void dispose() {
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PreferencesScope(
      preferences: widget.preferences,
      child: ListenableBuilder(
        listenable: widget.preferences,
        builder: (context, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Linkball',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: widget.preferences.themeMode,
          // A Theme boundary keeps pre-17C mode routes readable in either app theme.
          builder: (context, child) => ValueListenableBuilder<bool>(
            valueListenable: _appearance.legacy,
            builder: (context, legacy, _) {
              final theme = legacy ? AppTheme.legacyDarkTheme : Theme.of(context);
              final dark = theme.brightness == Brightness.dark;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                  statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                  systemNavigationBarColor: theme.scaffoldBackgroundColor,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                  systemNavigationBarContrastEnforced: false,
                ),
                child: Theme(data: theme, child: child!),
              );
            },
          ),
          navigatorObservers: [_appearance],
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: _showSplash
                ? MatchdaySplashPage(
                    key: const ValueKey('matchday-splash'),
                    minDuration: widget.splashMinDuration,
                    bootstrap:
                        widget.splashBootstrap ??
                        () => CloudBootstrap.ensureInitialized().catchError((_) {}),
                    onReady: () {
                      if (mounted) setState(() => _showSplash = false);
                    },
                  )
                : _showOnboarding
                ? OnboardingPage(
                    key: const ValueKey('onboarding'),
                    onComplete: () => setState(() {
                      _showOnboarding = false;
                      _showGate = !widget.preferences.entryGateComplete;
                    }),
                  )
                : _showGate
                ? EntryGatePage(
                    key: const ValueKey('entry-gate'),
                    onDone: () => setState(() => _showGate = false),
                  )
                : const WelcomePage(key: ValueKey('welcome')),
          ),
        ),
      ),
    );
  }
}
