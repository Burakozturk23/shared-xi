import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/main.dart';
import 'package:shared_xi/screens/matchday_splash_page.dart';
import 'package:shared_xi/screens/welcome_page.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/brand_mark.dart';
import 'package:shared_xi/widgets/matchday_bottom_nav.dart';
import 'package:shared_xi/widgets/stadium_backdrop.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final (family, asset) in const [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('PitchColors provides new Matchday tokens, copyWith, and lerp', () {
    expect(PitchColors.limeDeep, const Color(0xFF72C900));
    expect(PitchColors.goldBright, const Color(0xFFFFD86B));

    expect(PitchColors.dark.gold, const Color(0xFFE5B94C));
    expect(PitchColors.dark.goldSoft, const Color(0xFF2B2412));
    expect(PitchColors.dark.pitchTurf, const Color(0xFF0F2B1D));
    expect(PitchColors.dark.stadiumTop, const Color(0xFF0A1916));
    expect(PitchColors.dark.glass, const Color(0xCC101E19));

    expect(PitchColors.light.gold, const Color(0xFF9E6B00));
    expect(PitchColors.light.goldSoft, const Color(0xFFFBF3DC));
    expect(PitchColors.light.pitchTurf, const Color(0xFFE2F1E6));
    expect(PitchColors.light.stadiumTop, const Color(0xFFE9F2EC));
    expect(PitchColors.light.glass, const Color(0xEBFFFFFF));

    final custom = PitchColors.dark.copyWith(
      gold: PitchColors.goldBright,
      glass: Colors.black,
    );
    expect(custom.gold, PitchColors.goldBright);
    expect(custom.glass, Colors.black);
    expect(custom.background, PitchColors.dark.background);

    final mid = PitchColors.dark.lerp(PitchColors.light, 0.5);
    expect(mid.gold, Color.lerp(PitchColors.dark.gold, PitchColors.light.gold, 0.5));
    expect(
      mid.pitchTurf,
      Color.lerp(PitchColors.dark.pitchTurf, PitchColors.light.pitchTurf, 0.5),
    );
    expect(PitchColors.dark.lerp(null, 0.5), PitchColors.dark);
  });

  testWidgets(
    'MatchdaySplashPage renders across themes, viewports, and 2x text scale',
    (tester) async {
      final prefs = await AppPreferences.load();
      addTearDown(prefs.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final dark in const [true, false]) {
        for (final size in const [Size(360, 640), Size(700, 400)]) {
          for (final scale in const [1.0, 2.0]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            await tester.pumpWidget(
              PreferencesScope(
                preferences: prefs,
                child: MaterialApp(
                  key: UniqueKey(),
                  theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: true,
                    ),
                    child: child!,
                  ),
                  home: MatchdaySplashPage(
                    tipIndex: 0,
                    minDuration: Duration.zero,
                    onReady: () {},
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('LINKBALL'), findsOneWidget);
            expect(find.text('ORTAK SAHA · FUTBOL ARENASI'), findsOneWidget);
            expect(find.text('SAHAYA ÇIKILIYOR...'), findsOneWidget);
            expect(find.text('MAÇ NOTU'), findsOneWidget);
            expect(find.byType(BrandMark), findsOneWidget);
            expect(
              tester.takeException(),
              isNull,
              reason: 'dark=$dark size=$size scale=$scale',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'MatchdaySplashPage waits for minDuration and bootstrap before single onReady',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final boot = Completer<void>();
      var readyCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: MatchdaySplashPage(
            minDuration: const Duration(milliseconds: 200),
            maxWait: const Duration(seconds: 2),
            bootstrap: () => boot.future,
            onReady: () => readyCalls++,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 120));
      expect(readyCalls, 0);

      // Even after minDuration passes, boot is still pending.
      await tester.pump(const Duration(milliseconds: 150));
      expect(readyCalls, 0);

      // Once bootstrap completes, final sweep finishes and invokes onReady once.
      boot.complete();
      await tester.pumpAndSettle();
      expect(readyCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MatchdaySplashPage survives throwing bootstrap and still calls onReady once',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var readyCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: MatchdaySplashPage(
            minDuration: const Duration(milliseconds: 80),
            bootstrap: () async => throw StateError('offline boot failure'),
            onReady: () => readyCalls++,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(readyCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MatchdaySplashPage settles quickly when disableAnimations is true',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var readyCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: MatchdaySplashPage(
            minDuration: const Duration(seconds: 10),
            bootstrap: () async {},
            onReady: () => readyCalls++,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(readyCalls, 1);
      expect(find.text('%100'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SharedXIApp with showSplash: true transitions cleanly to WelcomePage',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final prefs = await AppPreferences.load();
      await prefs.finishOnboarding();
      addTearDown(prefs.dispose);

      await tester.pumpWidget(
        SharedXIApp(
          preferences: prefs,
          showSplash: true,
          splashMinDuration: const Duration(milliseconds: 50),
          splashBootstrap: () async {},
        ),
      );

      expect(find.byType(MatchdaySplashPage), findsOneWidget);
      expect(find.byType(WelcomePage), findsNothing);

      await tester.pumpAndSettle();

      expect(find.byType(MatchdaySplashPage), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
      expect(find.byType(MatchdayBottomNav), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MatchdayActionButton fires onPressed, blocks busy/disabled taps, works in light & dark',
    (tester) async {
      for (final dark in const [true, false]) {
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  MatchdayActionButton(
                    key: const ValueKey('btn-active'),
                    label: 'SAHAYA ÇIK',
                    leadingIcon: Icons.sports_soccer_rounded,
                    trailingIcon: Icons.arrow_forward_rounded,
                    onPressed: () => taps++,
                  ),
                  MatchdayActionButton(
                    key: const ValueKey('btn-busy'),
                    label: 'BAĞLANIYOR',
                    busy: true,
                    onPressed: () => taps++,
                  ),
                  const MatchdayActionButton(
                    key: ValueKey('btn-disabled'),
                    label: 'PASİF',
                    onPressed: null,
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('btn-active')));
        await tester.tap(find.byKey(const ValueKey('btn-busy')));
        await tester.tap(find.byKey(const ValueKey('btn-disabled')));
        await tester.pump();
        expect(taps, 1);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
