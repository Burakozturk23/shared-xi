import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/game_catalog.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/daily_streak.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/mission_models.dart';
import 'package:shared_xi/models/pro_crate.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/screens/daily_hub_page.dart';
import 'package:shared_xi/screens/games_catalog_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/experience/pro_gateway.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/matchday_rarity.dart';
import 'package:shared_xi/widgets/pitch_tile.dart';
import 'package:shared_xi/widgets/pro_crate_card.dart';
import 'package:shared_xi/widgets/stadium_backdrop.dart';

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
        coins: 1200,
        lifetimeEarned: 1200,
        lifetimeSpent: 0,
      )
      ..energy = const {'available': 5, 'capacity': 5, 'enabled': true}
      ..streak = streak
      ..missions = missions;

class _FakeStoreGateway extends StoreGateway {
  _FakeStoreGateway({required this.offers});

  final List<StoreOffer> offers;

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<void> started(StoreOffer o) async {}

  @override
  Future<void> completed(StoreOffer o) async {}

  @override
  Future<StoreCatalogSnapshot> load() async => StoreCatalogSnapshot(
    catalogVersion: 2,
    wallet: const EconomyWallet(
      coins: 1200,
      lifetimeEarned: 1200,
      lifetimeSpent: 0,
    ),
    offers: offers,
    inventory: const {},
    selectedKitId: '',
    boostGuide: const [],
    legacyConverted: const {},
    hintsVersion: 2,
  );
}

class _FakeProGateway extends ProGateway {
  @override
  bool get connected => true;

  @override
  Future<ProCrateStatus> crate() async => ProCrateStatus.fromMap({
    'enabled': true,
    'pro': true,
    'month': '2026-12',
    'endsOn': '2026-12-31',
    'daysLeft': 20,
    'remind': false,
    'opened': false,
    'canOpen': true,
    'openableAt': DateTime(2026, 12, 1, 9, 0).millisecondsSinceEpoch,
    'contents': {
      'boost_basic': 12,
      'boost_strong': 4,
      'boost_connection': 2,
      'boost_eliminate': 2,
      'avatarTier': 450,
    },
    'odds': {
      'count': 48,
      'tiers': [
        {'price': 450, 'count': 48, 'chance': 1, 'each': 0.020833},
      ],
    },
  });
}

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

  test('MatchdayRarityStyle.forStoreOffer maps every item type & tier accurately', () {
    for (final dark in const [true, false]) {
      final p = dark ? PitchColors.dark : PitchColors.light;

      // Preview offer stays standard regardless of type.
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: '',
            title: 'Önizleme',
            subtitle: '',
            badge: '',
            priceCoins: 500,
            itemId: 'night_owl',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 1,
            isPreview: true,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.standard,
      );

      // Avatars by coin tier.
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'a1',
            title: 'Std',
            subtitle: '',
            badge: '',
            priceCoins: 100,
            itemId: 'a1',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 1,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.standard,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'a2',
            title: 'Rare',
            subtitle: '',
            badge: '',
            priceCoins: 150,
            itemId: 'a2',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 2,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.rare,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'a3',
            title: 'Epic',
            subtitle: '',
            badge: '',
            priceCoins: 300,
            itemId: 'a3',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 3,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.epic,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'a4',
            title: 'Legend',
            subtitle: '',
            badge: '',
            priceCoins: 450,
            itemId: 'a4',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 4,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.legendary,
      );

      // Kits by coin tier.
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'k1',
            title: 'Kit Std',
            subtitle: '',
            badge: '',
            priceCoins: 80,
            itemId: 'kit_1',
            itemType: 'kit',
            oneTime: true,
            sortOrder: 1,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.standard,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'k2',
            title: 'Kit Rare',
            subtitle: '',
            badge: '',
            priceCoins: 120,
            itemId: 'kit_2',
            itemType: 'kit',
            oneTime: true,
            sortOrder: 2,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.rare,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'k3',
            title: 'Kit Epic',
            subtitle: '',
            badge: '',
            priceCoins: 240,
            itemId: 'kit_3',
            itemType: 'kit',
            oneTime: true,
            sortOrder: 3,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.epic,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'k4',
            title: 'Kit Legend',
            subtitle: '',
            badge: '',
            priceCoins: 360,
            itemId: 'kit_4',
            itemType: 'kit',
            oneTime: true,
            sortOrder: 4,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.legendary,
      );

      // Boosts by boostCategory and units.
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'b1',
            title: 'Basic',
            subtitle: '',
            badge: '',
            priceCoins: 25,
            itemId: 'boost_basic',
            itemType: 'boost',
            oneTime: false,
            sortOrder: 1,
            units: 1,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.standard,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'b2',
            title: 'Tact',
            subtitle: '',
            badge: '',
            priceCoins: 40,
            itemId: 'boost_eliminate',
            itemType: 'boost',
            oneTime: false,
            sortOrder: 2,
            units: 1,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.rare,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'b3',
            title: 'Strong',
            subtitle: '',
            badge: '',
            priceCoins: 50,
            itemId: 'boost_strong',
            itemType: 'boost',
            oneTime: false,
            sortOrder: 3,
            units: 1,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.epic,
      );
      expect(
        MatchdayRarityStyle.forStoreOffer(
          const StoreOffer(
            offerId: 'b4',
            title: 'Strong Pack',
            subtitle: '',
            badge: '',
            priceCoins: 130,
            itemId: 'boost_strong',
            itemType: 'boost',
            oneTime: false,
            sortOrder: 4,
            units: 3,
          ),
          p,
          dark: dark,
        ).rarity,
        MatchdayRarity.legendary,
      );
    }
  });

  testWidgets(
    'DailyHubPage renders 6-step streak timeline, fixture hero, puzzle grid, anagram banner, and adapts cleanly',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Verify bonus copy appears ONLY when rewardsEnabled is true.
      final resNoRewards = _resources(
        streak: const DailyStreak(
          streak: 4,
          best: 6,
          played: ['daily_footballer', 'daily_lingo'],
          rewardsEnabled: false,
        ),
      );
      addTearDown(resNoRewards.dispose);

      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: DailyHubPage(
              resources: resNoRewards,
              onOpen: (_) {},
              onOpenPage: (_) {},
              now: () => DateTime.utc(2026, 12, 6, 12, 0, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GÜNLÜK MAÇ GÜNÜ'), findsOneWidget);
      expect(find.text('0 ENERJİ'), findsOneWidget);
      expect(find.text('4 günlük seri · 2/6'), findsOneWidget);
      expect(find.text('2 / 6 Tamamlandı'), findsOneWidget);
      expect(find.text('6 oyun · 0 enerji'), findsOneWidget);
      expect(find.text('6/6 Bonus · +5 Coin · +10 XP'), findsNothing);
      expect(find.text('CANLI FİKSTÜR'), findsOneWidget);
      expect(find.text('Günün Maçları'), findsOneWidget);
      for (final game in GameCatalog.dailyGames) {
        await tester.scrollUntilVisible(find.text(game.title), 180);
        await tester.pumpAndSettle();
        expect(find.text(game.title), findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      // Verify rewardsEnabled=true shows real bonus label & zero overflow across responsive matrix.
      final resRewards = _resources(
        streak: const DailyStreak(
          streak: 4,
          best: 6,
          played: ['daily_footballer', 'daily_lingo'],
          rewardsEnabled: true,
        ),
      );
      addTearDown(resRewards.dispose);

      for (final dark in const [true, false]) {
        for (final (size, scale) in const [
          (Size(320, 640), 1.0),
          (Size(320, 640), 2.0),
          (Size(360, 640), 2.0),
          (Size(700, 400), 2.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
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
                body: DailyHubPage(
                  resources: resRewards,
                  onOpen: (_) {},
                  onOpenPage: (_) {},
                  now: () => DateTime.utc(2026, 12, 6, 12, 0, 0),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('6/6 Bonus · +5 Coin · +10 XP'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'DailyHubPage dark=$dark size=$size scale=$scale',
          );
        }
      }
    },
  );

  testWidgets(
    'GamesCatalogPage renders 6 Matchday PitchTiles, Story banner, drilled-in StadiumBackdrop, and adapts cleanly',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final dark in const [true, false]) {
        for (final (size, scale) in const [
          (Size(360, 640), 1.0),
          (Size(360, 640), 2.0),
          (Size(700, 400), 2.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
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
              home: const Scaffold(body: GamesCatalogPage()),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(MatchdayActionButton), findsNWidgets(2));
          expect(
            find.byKey(const ValueKey('games-online-arena-card')),
            findsOneWidget,
          );
          expect(find.text("Online Arena'ya Gir"), findsOneWidget);
          expect(find.text('Bota karşı oyna'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Hikâye Modu'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.byType(PitchTile), findsNWidgets(6));
          expect(find.text('8 EFSANE BÖLÜM'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'GamesCatalogPage dark=$dark size=$size scale=$scale',
          );
        }
      }

      // Drilled-in category page wraps inside StadiumBackdrop and renders MatchdayActionButton.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: GamesCatalogPage(group: GameCatalog.groups.first),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StadiumBackdrop), findsOneWidget);
      expect(find.text('Hemen Oyna'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StorePage displays MatchdayRarityCard + MatchdayRarityBadge tiers and ProCrateCard renders gold frame cleanly',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const mockBoosts = [
        StoreOffer(
          offerId: 'b_std',
          title: 'Temel Bilgi',
          subtitle: 'Tek ipucu',
          badge: '',
          priceCoins: 25,
          itemId: 'boost_basic',
          itemType: 'boost',
          oneTime: false,
          sortOrder: 1,
          units: 1,
        ),
        StoreOffer(
          offerId: 'b_rare',
          title: 'Şık Ele',
          subtitle: 'Bir şık eler',
          badge: '',
          priceCoins: 40,
          itemId: 'boost_eliminate',
          itemType: 'boost',
          oneTime: false,
          sortOrder: 2,
          units: 1,
        ),
        StoreOffer(
          offerId: 'b_epic',
          title: 'Güçlü Bilgi',
          subtitle: 'Güçlü ipucu',
          badge: '',
          priceCoins: 50,
          itemId: 'boost_strong',
          itemType: 'boost',
          oneTime: false,
          sortOrder: 3,
          units: 1,
        ),
        StoreOffer(
          offerId: 'b_leg',
          title: 'Güçlü Paket',
          subtitle: 'Üçlü paket',
          badge: '',
          priceCoins: 130,
          itemId: 'boost_strong',
          itemType: 'boost',
          oneTime: false,
          sortOrder: 4,
          units: 3,
        ),
      ];

      for (final dark in const [true, false]) {
        tester.view.physicalSize = const Size(416, 1200);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
            home: StorePage(
              gateway: _FakeStoreGateway(offers: mockBoosts),
              initialTab: 'boost',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StadiumBackdrop), findsOneWidget);
        expect(find.byType(MatchdayRarityCard), findsNWidgets(5));
        expect(find.byKey(const ValueKey('store-joker-teaser')), findsOneWidget);
        expect(find.text('STANDART'), findsOneWidget);
        expect(find.text('NADİR'), findsOneWidget);
        expect(find.text('EPİK'), findsOneWidget);
        expect(find.text('EFSANEVİ'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProCrateCard(gateway: _FakeProGateway()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('pro-crate-card')), findsOneWidget);
        expect(find.byType(MatchdayRarityCard), findsOneWidget);
        expect(find.text('EFSANEVİ'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
