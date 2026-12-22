import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/app/game_catalog.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/daily_streak.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/mission_models.dart';
import 'package:shared_xi/models/season_pass.dart';
import 'package:shared_xi/screens/app_shell.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/screens/bot_game_detail_page.dart';
import 'package:shared_xi/screens/daily_hub_page.dart';
import 'package:shared_xi/screens/meta_boosts_page.dart';
import 'package:shared_xi/screens/progression_center_page.dart';
import 'package:shared_xi/screens/season_pass_page.dart';
import 'package:shared_xi/services/experience/season_gateway.dart';
import 'package:shared_xi/services/profile_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/brand_mark.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/matchday_bottom_nav.dart';
import 'package:shared_xi/widgets/matchday_top_hud.dart';
import 'package:shared_xi/widgets/stadium_backdrop.dart';

class _FakeSeasonGateway extends SeasonGateway {
  const _FakeSeasonGateway(this._pass);

  final SeasonPass _pass;

  @override
  bool get connected => true;

  @override
  Future<SeasonPass> load() async => _pass;
}

HomeResourcesController _resources({
  DailyStreak? streak,
  MissionProfile? missions,
}) =>
    HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'u', linked: true),
        readEnergy: () async => {},
        watchWallet: () => const Stream.empty(),
      )
      ..account = (uid: 'u', linked: true)
      ..wallet = const EconomyWallet(
        coins: 1450,
        lifetimeEarned: 1450,
        lifetimeSpent: 0,
      )
      ..energy = const {'available': 5, 'capacity': 5, 'enabled': true}
      ..streak = streak
      ..missions = missions;

MissionProfile _claimableMissions() => const MissionProfile(
  dateKey: '2026-12-05',
  dailyClaimLimit: 3,
  dailyCompletedCount: 1,
  generalCompletedCount: 0,
  general: [],
  daily: [
    MissionItem(
      id: 'm1',
      kind: MissionKind.daily,
      title: 'Bilgi',
      description: '',
      progress: 1,
      rawProgress: 1,
      target: 1,
      rewardCoins: 75,
      claimable: true,
      claimed: false,
      chainId: '',
      stage: 0,
      stageCount: 0,
    ),
    MissionItem(
      id: 'm2',
      kind: MissionKind.daily,
      title: 'Rekabet',
      description: '',
      progress: 1,
      rawProgress: 1,
      target: 1,
      rewardCoins: 75,
      claimable: true,
      claimed: false,
      chainId: '',
      stage: 0,
      stageCount: 0,
    ),
  ],
);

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

  testWidgets(
    'MatchdayBottomNav renders 5 tabs, gold ARENA crest, daily dot, and fits 320px at 2x scale',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const labels = ['Mağaza', 'Modlar', 'ARENA', 'Günlük', 'Profil'];

      for (final dark in const [true, false]) {
        for (final (size, scale) in const [
          (Size(416, 896), 1.0),
          (Size(320, 640), 2.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          var selected = 2;
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                bottomNavigationBar: StatefulBuilder(
                  builder: (context, setState) => MatchdayBottomNav(
                    selectedIndex: selected,
                    labels: labels,
                    dailyBadgeCount: 3,
                    onSelected: (index) => setState(() => selected = index),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          for (var i = 0; i < 5; i++) {
            expect(find.byKey(ValueKey('nav-tab-$i')), findsOneWidget);
            expect(find.text(labels[i]), findsOneWidget);
          }
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('nav-tab-2')),
              matching: find.byType(BrandMark),
            ),
            findsOneWidget,
          );

          await tester.tap(find.byKey(const ValueKey('nav-tab-0')));
          await tester.pumpAndSettle();
          expect(selected, 0);

          await tester.tap(find.byKey(const ValueKey('nav-tab-3')));
          await tester.pumpAndSettle();
          expect(selected, 3);

          await tester.tap(find.byKey(const ValueKey('nav-tab-2')));
          await tester.pumpAndSettle();
          expect(selected, 2);

          expect(
            tester.takeException(),
            isNull,
            reason: 'dark=$dark size=$size scale=$scale',
          );
        }
      }
    },
  );

  testWidgets(
    'MatchdayTopHud distinguishes guest fallback from linked ELO tier crest',
    (tester) async {
      final res = _resources();
      addTearDown(res.dispose);
      var profileTaps = 0;

      // Guest state (profile == null) shows LINKBALL + subtitle without fake ELO.
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            appBar: AppBar(
              toolbarHeight: 76,
              title: MatchdayTopHud(
                tabSubtitle: 'ARENA',
                onProfileTap: () => profileTaps++,
                economy: HubEconomyPills(
                  resources: res,
                  stacked: true,
                  onCoins: () {},
                  onEnergy: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('LINKBALL'), findsOneWidget);
      expect(find.text('ARENA'), findsOneWidget);
      expect(find.textContaining('ELO'), findsNothing);
      expect(find.text('1.450'), findsOneWidget);
      expect(find.text('5/5'), findsOneWidget);

      await tester.tap(find.text('LINKBALL'));
      expect(profileTaps, 1);

      // Linked UserProfile shows displayName, formatted ELO, and league tier.
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            appBar: AppBar(
              toolbarHeight: 76,
              title: MatchdayTopHud(
                tabSubtitle: 'ARENA',
                profile: const UserProfile(
                  uid: 'u1',
                  displayName: 'Burak',
                  elo: 1240,
                ),
                onProfileTap: () => profileTaps++,
                economy: HubEconomyPills(
                  resources: res,
                  stacked: true,
                  onCoins: () {},
                  onEnergy: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Burak'), findsOneWidget);
      expect(find.text('1.240 ELO'), findsOneWidget);
      expect(find.text('ALTIN'), findsNWidgets(2));
      await tester.tap(find.text('Burak'));
      expect(profileTaps, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ArenaLobbyPage Hibrit J/E canopy bar, hero arrows, 7-mode rail, pillars and crate shelf fit 416x896 and wire targets',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final res = _resources(
        streak: const DailyStreak(
          streak: 7,
          best: 9,
          played: ['daily_lingo', 'daily_question', 'daily_match'],
        ),
        missions: _claimableMissions(),
      );
      addTearDown(res.dispose);

      const sampleSeason = SeasonPass(
        id: '2026-12',
        endsOn: '2026-12-31',
        sp: 460,
        todaySp: 60,
        level: 4,
        daysLeft: 10,
        pro: false,
        tiers: <SeasonTier>[],
      );

      GameEntry? openedGame;
      Widget? openedPage;
      var dailyTabCalls = 0;
      var freeRewardsCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: ArenaLobbyPage(
              resources: res,
              loadResources: false,
              seasonGateway: const _FakeSeasonGateway(sampleSeason),
              onOpen: (g) => openedGame = g,
              onOpenPage: (p) => openedPage = p,
              onOpenDailyTab: () => dailyTabCalls++,
              onOpenFreeRewards: () => freeRewardsCalls++,
              now: () => DateTime.utc(2026, 12, 5, 15, 0, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Canopy telemetry bar displays Season Pass level, Streak 3/6, Çark, Takviyeler and Missions.
      expect(find.byKey(const ValueKey('arena-canopy-bar')), findsOneWidget);
      expect(find.text('SEZON · Sv. 4'), findsOneWidget);
      expect(find.text('3/6'), findsOneWidget);
      expect(find.text('Çark'), findsOneWidget);
      expect(find.text('Takviyeler'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('arena-season-canopy-pill')));
      await tester.pumpAndSettle();
      expect(openedPage, isA<SeasonPassPage>());

      await tester.ensureVisible(
        find.byKey(const ValueKey('arena-meta-boosts-card')),
      );
      await tester.tap(find.byKey(const ValueKey('arena-meta-boosts-card')));
      await tester.pumpAndSettle();
      expect(openedPage, isA<MetaBoostsPage>());

      await tester.ensureVisible(
        find.byKey(const ValueKey('arena-free-rewards-card')),
      );
      await tester.tap(find.byKey(const ValueKey('arena-free-rewards-card')));
      await tester.pumpAndSettle();
      expect(freeRewardsCalls, 1);

      await tester.ensureVisible(
        find.byKey(const ValueKey('arena-daily-streak-card')),
      );
      await tester.tap(find.byKey(const ValueKey('arena-daily-streak-card')));
      await tester.pumpAndSettle();
      expect(dailyTabCalls, 1);

      await tester.ensureVisible(
        find.byKey(const ValueKey('arena-missions-crate-card')),
      );
      await tester.tap(find.byKey(const ValueKey('arena-missions-crate-card')));
      await tester.pumpAndSettle();
      expect(openedPage, isA<ProgressionCenterPage>());

      // Default hero shows Grid Düellosu & SAHAYA ÇIK launches persistent online ranked mode.
      expect(find.text('GRİD DÜELLOSU'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('arena-play-cta')));
      await tester.pumpAndSettle();
      expect(openedGame, isNotNull);
      expect(openedGame!.requiresPersistentAccount, isTrue);

      // Step hero with ">" arrow -> ÇİNKO 5×5, then "<" back -> GRİD DÜELLOSU.
      await tester.tap(find.byKey(const ValueKey('arena-hero-next')));
      await tester.pumpAndSettle();
      expect(find.text('ÇİNKO 5×5'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('arena-hero-prev')));
      await tester.pumpAndSettle();
      expect(find.text('GRİD DÜELLOSU'), findsOneWidget);

      // Select Çinko 5×5 chip from 7-mode horizontal rail and switch to Botla Kapış.
      expect(find.byKey(const ValueKey('arena-mode-rail')), findsOneWidget);
      await tester.tap(find.text('Çinko 5×5'));
      await tester.pumpAndSettle();
      expect(find.text('ÇİNKO 5×5'), findsOneWidget);

      await tester.tap(find.text('Botla Kapış'));
      await tester.pumpAndSettle();
      expect(find.textContaining('bota karşı'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('arena-play-cta')));
      await tester.pumpAndSettle();
      expect(openedGame!.requiresPersistentAccount, isFalse);
      expect(openedGame!.page, isA<BotGameDetailPage>());

      // Switch to Arkadaşla -> persistent account gate applies and Oda Aç/Kodu Gir appear.
      await tester.tap(find.text('Arkadaşla'));
      await tester.pumpAndSettle();
      expect(find.text('Oda Aç'), findsOneWidget);
      expect(find.text('Kodu Gir'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('arena-play-cta')));
      await tester.pumpAndSettle();
      expect(openedGame!.requiresPersistentAccount, isTrue);

      expect(find.byKey(const ValueKey('match-crate-shelf')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Hibrit J/E assets use expected cacheWidth and hero float respects disableAnimations',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final res = _resources();
      addTearDown(res.dispose);

      // Verify tunnel_hub_bg.webp uses cacheWidth 900 inside StadiumBackdrop(skyboxFrame: true).
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: StadiumBackdrop(
              skyboxFrame: true,
              child: ArenaLobbyPage(
                resources: res,
                loadResources: false,
                enableHeroFloat: true,
                now: () => DateTime.utc(2026, 12, 21, 12, 0),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      bool hasResizedAsset(String assetName, int width) {
        final images = tester.widgetList<Image>(find.byType(Image));
        for (final img in images) {
          final provider = img.image;
          if (provider is ResizeImage && provider.width == width) {
            final inner = provider.imageProvider;
            if (inner is AssetImage && inner.assetName == assetName) {
              return true;
            }
          }
        }
        return false;
      }

      expect(
        hasResizedAsset('assets/arena_je/tunnel_hub_bg.webp', 900),
        isTrue,
      );
      expect(hasResizedAsset('assets/arena_je/mode_grid.webp', 512), isTrue);

      // Hero float animates smoothly when enabled and animations are allowed.
      final floatFinder = find.byKey(const ValueKey('arena-hero-float-grid'));
      expect(floatFinder, findsOneWidget);
      final dyBefore = tester
          .widget<Transform>(floatFinder)
          .transform
          .getTranslation()
          .y;
      await tester.pump(const Duration(milliseconds: 900));
      final dyAfter = tester
          .widget<Transform>(floatFinder)
          .transform
          .getTranslation()
          .y;
      expect(dyAfter, isNot(equals(dyBefore)));

      // Stepping to Çinko loads mode_cinko.webp with cacheWidth 512.
      await tester.tap(find.byKey(const ValueKey('arena-hero-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(hasResizedAsset('assets/arena_je/mode_cinko.webp', 512), isTrue);

      // Respect MediaQuery.disableAnimationsOf(context): float remains pinned at 0.0.
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: OrtakSahaTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(416, 896),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: StadiumBackdrop(
                skyboxFrame: true,
                child: ArenaLobbyPage(
                  resources: res,
                  loadResources: false,
                  enableHeroFloat: true,
                  now: () => DateTime.utc(2026, 12, 21, 12, 0),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      final dyDisabled = tester
          .widget<Transform>(
            find.byKey(const ValueKey('arena-hero-float-grid')),
          )
          .transform
          .getTranslation()
          .y;
      expect(dyDisabled, 0.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DailyHubPage renders all 6 daily games, streak repair sheet, and opens chosen game',
    (tester) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final res = _resources(
        streak: const DailyStreak(
          streak: 7,
          best: 9,
          played: ['daily_lingo', 'daily_question', 'daily_match'],
        ),
        missions: _claimableMissions(),
      );
      addTearDown(res.dispose);

      GameEntry? opened;
      Widget? openedPage;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: DailyHubPage(
              resources: res,
              onOpen: (g) => opened = g,
              onOpenPage: (p) => openedPage = p,
              now: () => DateTime.utc(2026, 12, 5, 15, 42, 6),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('05:17:54'), findsOneWidget);
      expect(find.text('7 günlük seri · 3/6'), findsOneWidget);
      for (final game in GameCatalog.dailyGames) {
        await tester.scrollUntilVisible(find.text(game.title), 180);
        await tester.pumpAndSettle();
        expect(find.text(game.title), findsOneWidget);
      }

      // Open streak sheet from badge and tap a daily game inside sheet.
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 günlük seri · 3/6'));
      await tester.pumpAndSettle();
      expect(find.text('Bugün 3/6'), findsOneWidget);
      expect(find.text('En uzun serin: 9 gün'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(GameCatalog.dailyAnagram.title),
        ),
      );
      await tester.pumpAndSettle();
      expect(opened, GameCatalog.dailyAnagram);

      await tester.scrollUntilVisible(find.text('Günlük ödül ve görevler'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük ödül ve görevler'));
      expect(openedPage, isA<ProgressionCenterPage>());

      // Verify repair state opens GameCatalog.daily via Serimi koru.
      final repairRes = _resources(
        streak: const DailyStreak(streak: 0, repairStreak: 4),
        missions: _claimableMissions(),
      );
      addTearDown(repairRes.dispose);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: DailyHubPage(
              resources: repairRes,
              onOpen: (g) => opened = g,
              onOpenPage: (p) => openedPage = p,
              now: () => DateTime.utc(2026, 12, 5, 15, 42, 6),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seriyi kurtar · 4 gün'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Serimi koru'));
      await tester.pumpAndSettle();
      expect(opened, GameCatalog.daily);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AppShell adapts cleanly across 320px, 360px, landscape 700x400, dark/light, and 2x scale on ARENA, Günlük, Mağaza',
    (tester) async {
      final prefs = await AppPreferences.load();
      addTearDown(prefs.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final dark in const [true, false]) {
        for (final (size, scale) in const [
          (Size(320, 640), 1.0),
          (Size(360, 640), 2.0),
          (Size(700, 400), 2.0),
          (Size(416, 896), 1.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          await tester.pumpWidget(
            PreferencesScope(
              preferences: prefs,
              child: MaterialApp(
                key: UniqueKey(),
                theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const AppShell(observeAuth: false),
              ),
            ),
          );
          await tester.pumpAndSettle();

          for (final tabIndex in const [
            AppShell.arenaTabIndex,
            AppShell.dailyTabIndex,
            AppShell.storeTabIndex,
          ]) {
            await tester.tap(find.byKey(ValueKey('nav-tab-$tabIndex')));
            await tester.pumpAndSettle();
            expect(
              tester.widget<StadiumBackdrop>(find.byType(StadiumBackdrop)).variant,
              tabIndex == AppShell.arenaTabIndex
                  ? StadiumBackdropVariant.arena
                  : StadiumBackdropVariant.hub,
              reason: 'backdrop variant tab=$tabIndex dark=$dark size=$size',
            );
            expect(
              tester.takeException(),
              isNull,
              reason: 'tab=$tabIndex dark=$dark size=$size scale=$scale',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'StadiumBackdrop arena/hub use tunnel_hub_bg and match uses skybox_vip_bg (cacheWidth 900) in Dark and Light',
    (tester) async {
      for (final dark in const [true, false]) {
        for (final variant in StadiumBackdropVariant.values) {
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
              home: Scaffold(
                body: StadiumBackdrop(
                  variant: variant,
                  imageOpacity: variant == StadiumBackdropVariant.match
                      ? 0.26
                      : variant == StadiumBackdropVariant.hub
                      ? 0.35
                      : 0.44,
                  showPitchLines: variant == StadiumBackdropVariant.arena,
                  child: const Center(child: Text('İçerik')),
                ),
              ),
            ),
          );
          await tester.pump();
          final expectedAsset =
              variant == StadiumBackdropVariant.arena ||
                  variant == StadiumBackdropVariant.hub
              ? 'assets/arena_je/tunnel_hub_bg.webp'
              : 'assets/arena_je/skybox_vip_bg.webp';
          final images = tester.widgetList<Image>(find.byType(Image));
          final hasExpected900 = images.any((img) {
            final p = img.image;
            return p is ResizeImage &&
                p.width == 900 &&
                p.imageProvider is AssetImage &&
                (p.imageProvider as AssetImage).assetName == expectedAsset;
          });
          expect(
            hasExpected900,
            isTrue,
            reason: 'dark=$dark variant=$variant expected=$expectedAsset',
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'AppShell ARENA on 390x844 keeps canopy bar single-line and all 4 match crate slots in one visible row',
    (tester) async {
      final prefs = await AppPreferences.load();
      addTearDown(prefs.dispose);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        PreferencesScope(
          preferences: prefs,
          child: MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: const AppShell(observeAuth: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Canopy bar stays on a single row at 390px width.
      final seasonRect = tester.getRect(
        find.byKey(const ValueKey('arena-season-canopy-pill')),
      );
      final boostsRect = tester.getRect(
        find.byKey(const ValueKey('arena-meta-boosts-card')),
      );
      expect(seasonRect.center.dy, moreOrLessEquals(boostsRect.center.dy, epsilon: 4.0));

      // All 4 match crate slots sit side-by-side in one row and fit inside the 844px screen.
      final slot0 = tester.getRect(
        find.byKey(const ValueKey('match-crate-slot-0')),
      );
      final slot1 = tester.getRect(
        find.byKey(const ValueKey('match-crate-slot-1')),
      );
      final slot2 = tester.getRect(
        find.byKey(const ValueKey('match-crate-slot-2')),
      );
      final slot3 = tester.getRect(
        find.byKey(const ValueKey('match-crate-slot-3')),
      );
      expect(slot0.top, moreOrLessEquals(slot1.top, epsilon: 1.0));
      expect(slot1.top, moreOrLessEquals(slot2.top, epsilon: 1.0));
      expect(slot2.top, moreOrLessEquals(slot3.top, epsilon: 1.0));
      expect(slot0.right, lessThan(slot1.left));
      expect(slot1.right, lessThan(slot2.left));
      expect(slot2.right, lessThan(slot3.left));

      final shelfRect = tester.getRect(
        find.byKey(const ValueKey('match-crate-shelf')),
      );
      final bottomNavRect = tester.getRect(find.byType(MatchdayBottomNav));
      expect(shelfRect.bottom, lessThanOrEqualTo(bottomNavRect.top + 18));
      expect(tester.takeException(), isNull);
    },
  );
}
