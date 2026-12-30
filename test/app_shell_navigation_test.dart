import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/matchday_bottom_nav.dart';
import 'package:shared_xi/app/game_catalog.dart';
import 'package:shared_xi/main.dart';
import 'package:shared_xi/screens/app_settings_page.dart';
import 'package:shared_xi/screens/app_shell.dart';
import 'package:shared_xi/screens/games_catalog_page.dart';
import 'package:shared_xi/screens/entry_gate_page.dart';
import 'package:shared_xi/screens/onboarding_page.dart';
import 'package:shared_xi/screens/sign_in_page.dart';
import 'package:shared_xi/widgets/pitch_tile.dart';

Future<AppPreferences> openApp(
  WidgetTester tester, {
  bool firstLaunch = false,
}) async {
  tester.view.physicalSize = const Size(416, 896);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final prefs = await AppPreferences.load();
  if (!firstLaunch) await prefs.finishOnboarding();
  addTearDown(prefs.dispose);
  await tester.pumpWidget(SharedXIApp(preferences: prefs));
  await tester.pumpAndSettle();
  return prefs;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'User-approved groups contain every game once in the requested order',
    () {
      const expected = {
        'Kadro & Yönetim': [
          'Club Manager',
          'Squad Challenge',
          'Kadro Kasası',
          'Harf 11',
        ],
        'Kariyer & Oyuncu': [
          'Günün Futbolcusu',
          'Career Puzzle',
          'Transfer Detective',
          'Gizemli Futbolcu',
          'Kariyer Zinciri',
          'Sahte Kulüp',
        ],
        'Harf & Kelime': [
          'Futbol Lingo',
          'Passaparola',
          'Anagram',
        ],
        'Hız & Eşleştirme': ['Burst', 'Pyramid', 'Matching'],
        'Seçim & Sıralama': ['O mu Bu mu?', 'Higher or Lower', 'Blind Ranking'],
        'Hikâye': ['Story Mode'],
      };
      expect(GameCatalog.groups.map((group) => group.title), expected.keys);
      for (final group in expected.entries) {
        expect(
          GameCatalog.games
              .where((game) => game.category == group.key)
              .map((game) => game.title),
          group.value,
          reason: group.key,
        );
      }
      expect(GameCatalog.games.where((game) => game.category.isEmpty), [
        GameCatalog.vsBot,
      ]);
      expect(GameCatalog.games.length, 21);
      expect(GameCatalog.games.map((game) => game.title).toSet().length, 21);
      expect(GameCatalog.letterDuel.category, isEmpty);
      expect(GameCatalog.playerAuction.category, isEmpty);
      expect(GameCatalog.missionRoute('letter_duel'), GameCatalog.letterDuel);
      expect(
        GameCatalog.missionRoute('player_auction'),
        GameCatalog.playerAuction,
      );
    },
  );

  testWidgets('Android back revisits onboarding steps without completing it', (
    tester,
  ) async {
    final prefs = await openApp(tester, firstLaunch: true);
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    expect(find.text('Bağlantıyı\nsen seç.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Her gün\nyeni bir meydan okuma.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('İki kulüp.\nTek bağlantı.'), findsOneWidget);
    expect(prefs.onboardingComplete, isFalse);
    await tester.tap(find.text('Atla'));
    await tester.pumpAndSettle();
    // A fresh install meets the entry gate after the slides; guest play is one tap.
    expect(find.byType(EntryGatePage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('entry-guest')));
    await tester.pumpAndSettle();
    expect(find.byType(MatchdayBottomNav), findsOneWidget);
    final restored = await AppPreferences.load();
    addTearDown(restored.dispose);
    expect(restored.onboardingComplete, isTrue);
    expect(restored.entryGateComplete, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(SharedXIApp(preferences: restored));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.byType(EntryGatePage), findsNothing);
    expect(find.byType(MatchdayBottomNav), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every tab keeps coins and energy in the app bar only', (
    tester,
  ) async {
    await openApp(tester);
    for (final tab in ['Mağaza', 'Modlar', 'ARENA', 'Günlük', 'Profil']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(HubEconomyPills),
        ),
        findsOneWidget,
        reason: tab,
      );
      expect(find.byType(HubEconomyPills), findsOneWidget, reason: tab);
    }
    // Allow staggered WarmUp waves from GamesCatalogPage to settle cleanly.
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Groups open their own list and global search survives tab back',
    (tester) async {
      await openApp(tester);
      await tester.tap(find.text('Modlar').last);
      await tester.pumpAndSettle();
      expect(find.text('Botla oyna'), findsOneWidget);
      expect(find.byType(PitchTile), findsNWidgets(6));
      expect(find.text('Club Manager'), findsNothing);
      // The category tile, not its shortcut chip above the bot hero.
      await tester.ensureVisible(find.text('Kadro & Yönetim').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kadro & Yönetim').last);
      await tester.pumpAndSettle();
      expect(find.text('Club Manager'), findsOneWidget);
      expect(find.text('Vs Bot'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Harf 11'), findsOneWidget);
      expect(find.text('Squad Challenge'), findsOneWidget);
      expect(find.text('Hoca 11'), findsNothing);
      expect(find.text('Kadro Kasası'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // The list keeps its scroll offset; return to the top to see the hero.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('Botla oyna'), findsOneWidget);
      expect(find.byType(PitchTile), findsNWidgets(6));
      await tester.enterText(find.byType(TextField), 'lingo');
      await tester.pumpAndSettle();
      expect(find.text('Futbol Lingo'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MatchdayBottomNav>(find.byType(MatchdayBottomNav))
            .selectedIndex,
        AppShell.arenaTabIndex,
      );
      await tester.tap(find.text('Modlar').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'lingo',
      );
      expect(find.text('Futbol Lingo'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'vs bot');
      await tester.pumpAndSettle();
      expect(find.text('Vs Bot'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'botla oyna');
      await tester.pumpAndSettle();
      expect(find.text('Vs Bot'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Both online play actions retain the persistent-account gate', (
    tester,
  ) async {
    final prefs = await openApp(tester);
    await prefs.setTheme(ThemeMode.light);
    await tester.pumpAndSettle();

    // Arena defaults to 1v1 Online: SAHAYA ÇIK requires a persistent account.
    await tester.tap(find.byKey(const ValueKey('arena-play-cta')));
    await tester.pumpAndSettle();
    expect(find.byType(LinkballSignInPage), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(LinkballSignInPage))).brightness,
      Brightness.light,
    );
    expect(
      tester
          .widget<LinkballSignInPage>(find.byType(LinkballSignInPage))
          .allowSkip,
      isFalse,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Switching to Arkadaşla preserves the gate for SAHAYA ÇIK, Oda Aç and Kodu Gir.
    await tester.tap(find.text('Arkadaşla'));
    await tester.pumpAndSettle();
    for (final label in ['SAHAYA ÇIK', 'Oda Aç', 'Kodu Gir']) {
      Scrollable.ensureVisible(
        tester.element(find.text(label)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(LinkballSignInPage), findsOneWidget, reason: label);
      expect(
        Theme.of(tester.element(find.byType(LinkballSignInPage))).brightness,
        Brightness.light,
      );
      expect(
        tester
            .widget<LinkballSignInPage>(find.byType(LinkballSignInPage))
            .allowSkip,
        isFalse,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LinkballSignInPage), findsNothing);
      expect(
        tester
            .widget<MatchdayBottomNav>(find.byType(MatchdayBottomNav))
            .selectedIndex,
        AppShell.arenaTabIndex,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Theme updates live and onboarding replay returns to settings', (
    tester,
  ) async {
    final prefs = await openApp(tester);
    await tester.tap(find.text('Modlar').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ayarlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tema'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Açık'));
    await tester.pumpAndSettle();
    expect(prefs.themeMode, ThemeMode.light);
    expect(
      Theme.of(tester.element(find.byType(AppSettingsPage))).brightness,
      Brightness.light,
    );
    await tester.scrollUntilVisible(
      find.text('Oyunları tanı'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Oyunları tanı'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oyunları tanı'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('İki kulüp.\nTek bağlantı.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.byType(AppSettingsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(GamesCatalogPage))).brightness,
      Brightness.light,
    );
    final restored = await AppPreferences.load();
    addTearDown(restored.dispose);
    expect(restored.themeMode, ThemeMode.light);
    expect(restored.onboardingComplete, isTrue);
    expect(tester.takeException(), isNull);
  });
}
