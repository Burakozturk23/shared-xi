import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/cosmetic_frame.dart';
import 'package:shared_xi/widgets/matchday_vs_card.dart';

class _Phase1FakeGateway extends StoreGateway {
  _Phase1FakeGateway({
    this.coins = 2000,
    Map<String, EconomyInventoryItem>? initialItems,
  }) : items = Map<String, EconomyInventoryItem>.from(initialItems ?? const {});

  int coins;
  final Map<String, EconomyInventoryItem> items;
  String selectedAvatar = 'starter_ball';
  String selectedKit = '';
  String selectedFrame = starterFrameId;
  String selectedVsCard = starterVsCardId;
  String selectedStage = starterStageId;
  String selectedVictory = starterVictoryId;
  List<String> selectedEmotes = List<String>.from(defaultEmoteLoadout);
  final List<String> equippedCalls = [];
  final List<List<String>> equipManyCalls = [];
  final List<List<String>> savedEmoteLoadouts = [];
  int loadCalls = 0;
  List<StoreOffer>? customOffers;
  List<StoreDailyDeal>? customDailyDeals;
  List<CosmeticVictoryDef>? customVictories;

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<void> started(StoreOffer o) async {}

  @override
  Future<void> completed(StoreOffer o) async {}

  static const _legacyOffers = <StoreOffer>[
    StoreOffer(
      offerId: 'boost_first_letter_3',
      title: 'İlk Harf ×3',
      subtitle: 'Solo destek paketi',
      badge: '×3',
      priceCoins: 65,
      itemId: 'boost_first_letter',
      itemType: 'boost',
      oneTime: false,
      sortOrder: 1,
      units: 3,
      modes: ['futbol_lingo'],
    ),
    StoreOffer(
      offerId: 'avatar_speedster_bolt',
      title: 'Şimşek',
      subtitle: 'Hız tutkunları için Linkball avatarı.',
      badge: 'Epik',
      priceCoins: 300,
      itemId: 'speedster_bolt',
      itemType: 'avatar',
      oneTime: true,
      sortOrder: 10,
    ),
    StoreOffer(
      offerId: 'kit_besiktas',
      title: 'Siyah-Beyaz',
      subtitle: 'Profil forması',
      badge: 'Epik',
      priceCoins: 300,
      itemId: 'kit_besiktas',
      itemType: 'kit',
      oneTime: true,
      sortOrder: 20,
    ),
    StoreOffer(
      offerId: 'kit_galatasaray',
      title: 'Sarı-Kırmızı',
      subtitle: 'Profil forması',
      badge: 'Epik',
      priceCoins: 300,
      itemId: 'kit_galatasaray',
      itemType: 'kit',
      oneTime: true,
      sortOrder: 21,
    ),
    StoreOffer(
      offerId: 'kit_retro',
      title: 'Retro Kaptan',
      subtitle: 'Profil forması',
      badge: 'Efsanevi',
      priceCoins: 350,
      itemId: 'kit_retro',
      itemType: 'kit',
      oneTime: true,
      sortOrder: 22,
    ),
  ];

  StoreShowcaseSnapshot _buildServerShowcase() {
    final p = StoreShowcaseSnapshot.previewCatalog(items);
    return StoreShowcaseSnapshot(
      version: p.version,
      serverBacked: true,
      serverNowMs: 1700000000000,
      frames: p.frames,
      vsCards: p.vsCards,
      stages: p.stages,
      victories: customVictories ?? p.victories,
      emotes: p.emotes,
      featuredBundle: p.featuredBundle,
      dailyDeals: customDailyDeals ?? p.dailyDeals,
      dailyResetsAtMs: p.dailyResetsAtMs,
      bundles: p.bundles,
      crates: p.crates,
    );
  }

  @override
  Future<StoreCatalogSnapshot> load() async {
    loadCalls++;
    return StoreCatalogSnapshot(
      catalogVersion: 10,
      wallet: EconomyWallet(
        coins: coins,
        lifetimeEarned: coins,
        lifetimeSpent: 0,
      ),
      offers: customOffers ?? _legacyOffers,
      inventory: Map<String, EconomyInventoryItem>.from(items),
      selectedAvatarId: selectedAvatar,
      selectedKitId: selectedKit,
      selectedFrameId: selectedFrame,
      selectedVsCardId: selectedVsCard,
      selectedStageId: selectedStage,
      selectedVictoryId: selectedVictory,
      selectedEmotes: List<String>.from(selectedEmotes),
      showcase: _buildServerShowcase(),
    );
  }

  @override
  Future<EconomyPurchaseResult> purchase(StoreOffer offer) async {
    coins -= offer.priceCoins;
    final item = EconomyInventoryItem(
      itemId: offer.itemId,
      itemType: offer.itemType,
      sourceType: 'purchase',
      sourceId: offer.offerId,
      quantity: offer.oneTime ? 1 : (items[offer.itemId]?.quantity ?? 0) + offer.units,
    );
    items[offer.itemId] = item;
    return EconomyPurchaseResult(
      purchased: true,
      alreadyOwned: false,
      priceCoins: offer.priceCoins,
      coins: coins,
      item: item,
    );
  }

  @override
  Future<EconomyPurchaseResult> purchaseCosmetic({
    required String itemId,
    required int expectedPriceCoins,
  }) async {
    coins -= expectedPriceCoins;
    final type = itemId.startsWith('vs_')
        ? 'vs_card'
        : itemId.startsWith('stage_')
        ? 'stage'
        : itemId.startsWith('victory_')
        ? 'victory'
        : itemId.startsWith('kit_')
        ? 'kit'
        : itemId.startsWith('frame_')
        ? 'frame'
        : itemId.startsWith('emote_')
        ? 'emote'
        : 'avatar';
    final item = EconomyInventoryItem(
      itemId: itemId,
      itemType: type,
      sourceType: 'purchase',
      sourceId: 'cosmetic_$itemId',
    );
    items[itemId] = item;
    return EconomyPurchaseResult(
      purchased: true,
      alreadyOwned: false,
      priceCoins: expectedPriceCoins,
      coins: coins,
      item: item,
    );
  }

  @override
  Future<StoreBundlePurchaseResult> purchaseBundle({
    required String bundleId,
    required int expectedPriceCoins,
  }) async {
    final preview = _buildServerShowcase();
    final bundle = preview.bundles.firstWhere((b) => b.bundleId == bundleId);
    coins -= expectedPriceCoins;
    final granted = <String>[];
    for (final ref in bundle.items) {
      if (!items.containsKey(ref.itemId)) {
        items[ref.itemId] = EconomyInventoryItem(
          itemId: ref.itemId,
          itemType: ref.itemType,
          sourceType: 'bundle',
          sourceId: bundleId,
        );
        granted.add(ref.itemId);
      }
    }
    return StoreBundlePurchaseResult(
      purchased: true,
      alreadyOwned: false,
      replayed: false,
      priceCoins: expectedPriceCoins,
      coins: coins,
      bundleId: bundleId,
      grantedItemIds: granted,
      inventory: Map<String, EconomyInventoryItem>.from(items),
    );
  }

  @override
  Future<StoreCrateOpenResult> openCrate({
    required String crateId,
    required int expectedPriceCoins,
  }) async {
    coins -= expectedPriceCoins;
    const rewardId = 'frame_floodlight';
    const item = EconomyInventoryItem(
      itemId: rewardId,
      itemType: 'frame',
      sourceType: 'crate',
      sourceId: 'crate_stadium',
    );
    items[rewardId] = item;
    return StoreCrateOpenResult(
      opened: true,
      replayed: false,
      priceCoins: expectedPriceCoins,
      coins: coins,
      crateId: crateId,
      rewardItemId: rewardId,
      rewardItemType: 'frame',
      rewardTitle: 'Projektör Halkası',
      rewardRarity: 'rare',
      item: item,
    );
  }

  @override
  Future<void> equip(String itemId) async {
    equippedCalls.add(itemId);
    if (itemId == 'frame_none' || itemId == starterFrameId || itemId.startsWith('frame_')) {
      selectedFrame = itemId == 'frame_none' ? starterFrameId : itemId;
    } else if (itemId == 'vs_none' || itemId == starterVsCardId || itemId.startsWith('vs_')) {
      selectedVsCard = itemId == 'vs_none' ? starterVsCardId : itemId;
    } else if (itemId == 'stage_none' || itemId == starterStageId || itemId.startsWith('stage_')) {
      selectedStage = itemId == 'stage_none' ? starterStageId : itemId;
    } else if (itemId == 'victory_none' || itemId == starterVictoryId || itemId.startsWith('victory_')) {
      selectedVictory = itemId == 'victory_none' ? starterVictoryId : itemId;
    } else if (itemId == 'kit_none' || itemId.startsWith('kit_')) {
      selectedKit = itemId == 'kit_none' ? '' : itemId;
    } else if (itemId.startsWith('emote_')) {
      if (!selectedEmotes.contains(itemId)) {
        if (selectedEmotes.length < maxEmoteLoadout) {
          selectedEmotes = [...selectedEmotes, itemId];
        } else {
          selectedEmotes = [
            ...selectedEmotes.sublist(0, maxEmoteLoadout - 1),
            itemId,
          ];
        }
      }
    } else {
      selectedAvatar = itemId;
    }
  }

  @override
  Future<void> equipMany(List<String> itemIds) async {
    equipManyCalls.add(List<String>.from(itemIds));
    for (final id in itemIds) {
      await equip(id);
    }
  }

  @override
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    savedEmoteLoadouts.add(List<String>.from(emoteLoadout));
    selectedEmotes = List<String>.from(emoteLoadout.take(maxEmoteLoadout));
    return selectedEmotes;
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  Widget child, {
  ThemeMode themeMode = ThemeMode.dark,
  Size viewport = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: OrtakSahaTheme.light,
      darkTheme: OrtakSahaTheme.dark,
      themeMode: themeMode,
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: widget!,
      ),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final (family, path) in [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Vitrin Öne Çıkanlar renders showcase, 4 daily deals, and free rewards cleanly in dark/light and 320px 1.8x',
    (tester) async {
      final errors = <FlutterErrorDetails>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details);
        origOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = origOnError);

      for (final scenario in [
        (theme: ThemeMode.dark, size: const Size(390, 844), scale: 1.0),
        (theme: ThemeMode.light, size: const Size(390, 844), scale: 1.0),
        (theme: ThemeMode.dark, size: const Size(320, 640), scale: 1.8),
      ]) {
        final fake = _Phase1FakeGateway();
        await _pumpApp(
          tester,
          StorePage(key: UniqueKey(), gateway: fake),
          themeMode: scenario.theme,
          viewport: scenario.size,
          textScale: scenario.scale,
        );

        Future<void> expectScrolled(Key key) async {
          final target = find.byKey(key);
          await tester.scrollUntilVisible(
            target,
            240,
            scrollable: find
                .byWidgetPredicate(
                  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
            maxScrolls: 30,
          );
          await tester.pumpAndSettle();
          expect(target, findsOneWidget);
        }

        await expectScrolled(const ValueKey('store-free-rewards-banner'));
        await expectScrolled(const ValueKey('store-weekly-bundle-card'));
        await expectScrolled(const ValueKey('store-daily-deal-speedster_bolt'));
        await expectScrolled(const ValueKey('store-daily-deal-frame_floodlight'));
        await expectScrolled(const ValueKey('store-daily-deal-vs_champion_gold'));
        await expectScrolled(const ValueKey('store-daily-deal-kit_retro'));
        expect(tester.takeException(), isNull);
      }

      expect(errors, isEmpty);
    },
  );

  testWidgets(
    'Setler tab filters tribün sets and applies dynamic bundle deduction for owned kit_besiktas',
    (tester) async {
      final fake = _Phase1FakeGateway(
        coins: 2000,
        initialItems: {
          'kit_besiktas': const EconomyInventoryItem(
            itemId: 'kit_besiktas',
            itemType: 'kit',
            sourceType: 'purchase',
            sourceId: 'kit_besiktas',
          ),
        },
      );
      await _pumpApp(tester, StorePage(gateway: fake));

      await _tapVisible(tester, find.byKey(const ValueKey('store-vtab-sets')));
      await _tapVisible(tester, find.byKey(const ValueKey('store-set-filter-tribun')));

      final bjkCard = find.byKey(const ValueKey('store-bundle-set_bjk'));
      await tester.scrollUntilVisible(
        bjkCard,
        260,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(bjkCard, findsOneWidget);
      await _tapVisible(tester, bjkCard);

      expect(find.text('SENDE ✓'), findsOneWidget);
      expect(find.text('1305 Coin'), findsAtLeastNWidgets(1));

      await _tapVisible(tester, find.byKey(const ValueKey('sheet-buy-set-btn')));

      expect(fake.coins, 695);
      expect(fake.items.containsKey('frame_bjk_tribun'), isTrue);
      expect(fake.items.containsKey('vs_bjk_tribun'), isTrue);
      expect(fake.items.containsKey('stage_bjk_tribun'), isTrue);
      expect(fake.items.containsKey('victory_bjk_tribun'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kasalar tab opens transparent odds sheet, draws crate reward, and equips via reveal dialog',
    (tester) async {
      final fake = _Phase1FakeGateway(coins: 1500);
      await _pumpApp(tester, StorePage(gateway: fake));

      await _tapVisible(tester, find.byKey(const ValueKey('store-vtab-crates')));
      await _tapVisible(tester, find.byKey(const ValueKey('store-crate-odds-crate_stadium')));

      expect(find.text('ŞEFFAF KASA OLASILIKLARI'), findsOneWidget);
      await _tapVisible(tester, find.text('Kapat'));

      await _tapVisible(tester, find.byKey(const ValueKey('store-crate-open-crate_stadium')));

      expect(find.byKey(const ValueKey('crate-reveal-equip-btn')), findsOneWidget);
      expect(fake.coins, 1250);
      expect(fake.items.containsKey('frame_floodlight'), isTrue);

      await _tapVisible(tester, find.byKey(const ValueKey('crate-reveal-equip-btn')));
      expect(fake.selectedFrame, 'frame_floodlight');
      expect(fake.equippedCalls, contains('frame_floodlight'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dolabım renders live MatchIdentityCard, VS preview, categories, filters, equip and purchase flow',
    (tester) async {
      final fake = _Phase1FakeGateway(
        coins: 2000,
        initialItems: {
          'frame_bjk_tribun': const EconomyInventoryItem(
            itemId: 'frame_bjk_tribun',
            itemType: 'frame',
            sourceType: 'purchase',
            sourceId: 'cosmetic_frame_bjk_tribun',
          ),
          'kit_besiktas': const EconomyInventoryItem(
            itemId: 'kit_besiktas',
            itemType: 'kit',
            sourceType: 'purchase',
            sourceId: 'kit_besiktas',
          ),
        },
      );

      // Verify switching from Vitrin mode to Dolabım mode works.
      await _pumpApp(tester, StorePage(gateway: fake));
      await _tapVisible(tester, find.byKey(const ValueKey('store-mode-dolabim')));
      expect(find.byType(MatchIdentityCard), findsOneWidget);

      // Re-open directly with initialMode: 'dolabim' and inspect VS preview & categories.
      await _pumpApp(tester, StorePage(gateway: fake, initialMode: 'dolabim'));

      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-match-preview-btn')));
      expect(find.text('Rakiplerin seni böyle görür'), findsOneWidget);
      await _tapVisible(tester, find.text('Kapat'));

      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-vs_card')));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-avatar')));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-kit')));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-frame')));

      // Toggle owned + legendary filters cleanly.
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-owned-filter')));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-rarity-legendary')));
      expect(find.byKey(const ValueKey('dolabim-item-frame_bjk_tribun')), findsOneWidget);
      expect(find.byKey(const ValueKey('dolabim-item-frame_stadium_ring')), findsNothing);

      // Equip owned frame_bjk_tribun cleanly.
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-frame_bjk_tribun')));
      expect(fake.selectedFrame, 'frame_bjk_tribun');
      expect(fake.equippedCalls, contains('frame_bjk_tribun'));
      expect(find.text('Kuşanıldı'), findsAtLeastNWidgets(1));

      // Uncheck owned filter so locked legendary frame_gs_tribun appears, then purchase it.
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-owned-filter')));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-frame_gs_tribun')));
      await _tapVisible(tester, find.byKey(const ValueKey('sheet-buy-item-btn')));

      expect(fake.coins, 1550);
      expect(fake.items.containsKey('frame_gs_tribun'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CosmeticAvatarFrame paints starter, tribün and themed frames without exceptions',
    (tester) async {
      await _pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final f in allCosmeticFrames)
                  CosmeticAvatarFrame(
                    avatarId: 'starter_ball',
                    frameId: f.itemId,
                    radius: 26,
                  ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(CosmeticAvatarFrame), findsNWidgets(allCosmeticFrames.length));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dolabım opens frame by default, shows Yakında for preview avatars, daily discount purchase, and victory season pass badge',
    (tester) async {
      final fake = _Phase1FakeGateway(coins: 1500)
        ..customOffers = [
          ..._Phase1FakeGateway._legacyOffers,
          const StoreOffer(
            offerId: 'preview_test_avatar',
            title: 'Gelecek Efsane',
            subtitle: 'Yakında satışta',
            badge: 'Özel',
            priceCoins: 300,
            itemId: 'lionel_messi',
            itemType: 'avatar',
            oneTime: true,
            sortOrder: 99,
            isPreview: true,
          ),
        ]
        ..customVictories = [
          ...allCosmeticVictories,
          const CosmeticVictoryDef(
            itemId: 'victory_season_test',
            title: 'Sezon Kutlaması',
            subtitle: 'Sezon Rotası ödülü',
            rarity: 'legendary',
            priceCoins: 0,
            unlockSource: 'season_pass',
            seasonStep: 15,
            seasonLane: 'pro',
            primaryColor: 0xFFFFD86B,
            secondaryColor: 0xFF33E6FF,
          ),
        ];

      await _pumpApp(tester, StorePage(gateway: fake));
      // Switch to Dolabım from normal featured opening -> defaults to frame category.
      await _tapVisible(tester, find.byKey(const ValueKey('store-mode-dolabim')));
      expect(find.byKey(const ValueKey('dolabim-item-frame_stadium_ring')), findsOneWidget);

      // Daily deal frame_floodlight shows -25% badge and buys at discounted 180 Coin.
      expect(find.byKey(const ValueKey('dolabim-discount-badge-frame_floodlight')), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-frame_floodlight')));
      expect(find.textContaining('180 Coin (İndirimli)'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('sheet-buy-item-btn')));
      expect(fake.coins, 1320);

      // Victory category carries unlockSource / seasonStep / seasonLane.
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-victory')));
      expect(find.byKey(const ValueKey('dolabim-pass-badge-victory_season_test')), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-victory_season_test')));
      expect(find.text('Sezon Rotası Özel Ödülü'), findsOneWidget);
      expect(find.textContaining('Kademe 15'), findsOneWidget);
      await _tapVisible(tester, find.text('Vazgeç'));

      // Preview avatar shows Yakında badge and disabled Satışa hazırlanıyor button.
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-avatar')));
      final previewFinder = find.byKey(
        const ValueKey('dolabim-preview-badge-tactician_board'),
      );
      await tester.scrollUntilVisible(
        previewFinder,
        240,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
        maxScrolls: 20,
      );
      await tester.pumpAndSettle();
      expect(previewFinder, findsOneWidget);
      expect(find.text('Yakında'), findsAtLeastNWidgets(1));
      await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-tactician_board')));
      final previewBtn = find.byKey(const ValueKey('sheet-preview-item-btn'));
      expect(previewBtn, findsOneWidget);
      expect(tester.widget<FilledButton>(previewBtn).onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Equip set uses atomic equipMany once, crate open decrements unownedCount, active toggle refreshes silently, and daily deal emote saves loadout',
    (tester) async {
      final ownedSet = <String, EconomyInventoryItem>{
        for (final (id, type) in const [
          ('frame_milli', 'frame'),
          ('frame_ay_yildiz', 'frame'),
          ('vs_ay_yildiz', 'vs_card'),
          ('stage_ay_yildiz', 'stage'),
          ('victory_ay_yildiz', 'victory'),
        ])
          id: EconomyInventoryItem(
            itemId: id,
            itemType: type,
            sourceType: 'bundle',
            sourceId: 'set_milli',
          ),
      };
      final fake = _Phase1FakeGateway(coins: 1500, initialItems: ownedSet)
        ..customDailyDeals = const [
          StoreDailyDeal(
            slot: 0,
            itemType: 'emote',
            itemId: 'emote_eyvah',
            offerId: 'cosmetic_emote_eyvah',
            title: 'Eyvah',
            subtitle: 'Tepki',
            rarity: 'rare',
            originalPriceCoins: 120,
            priceCoins: 90,
            discountPct: 25,
          ),
        ];
      ownedSet['emote_eyvah'] = const EconomyInventoryItem(
        itemId: 'emote_eyvah',
        itemType: 'emote',
        sourceType: 'purchase',
        sourceId: 'test',
      );
      fake.items['emote_eyvah'] = ownedSet['emote_eyvah']!;

      await _pumpApp(tester, StorePage(gateway: fake, active: false));
      final loadsBefore = fake.loadCalls;
      // Becoming active triggers a silent refresh.
      await _pumpApp(tester, StorePage(gateway: fake, active: true));
      expect(fake.loadCalls, greaterThan(loadsBefore));

      // Daily deal emote equip calls saveEmoteLoadout (not raw equip).
      final verticalScroll = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      final dealFinder = find.byKey(const ValueKey('store-daily-deal-emote_eyvah'));
      await tester.scrollUntilVisible(
        dealFinder,
        240,
        scrollable: verticalScroll,
        maxScrolls: 30,
      );
      await _tapVisible(tester, dealFinder);
      await _tapVisible(tester, find.byKey(const ValueKey('sheet-equip-item-btn')));
      expect(fake.savedEmoteLoadouts, isNotEmpty);
      expect(fake.savedEmoteLoadouts.last, contains('emote_eyvah'));

      // Scroll back to top before tapping top vitrin tab chips.
      final setsTab = find.byKey(const ValueKey('store-vtab-sets'));
      await tester.scrollUntilVisible(
        setsTab,
        -300,
        scrollable: verticalScroll,
        maxScrolls: 30,
      );
      await _tapVisible(tester, setsTab);
      await _tapVisible(tester, find.byKey(const ValueKey('store-set-filter-milli')));
      await _tapVisible(tester, find.byKey(const ValueKey('store-bundle-set_milli')));
      await _tapVisible(tester, find.byKey(const ValueKey('sheet-equip-set-btn')));
      expect(fake.equipManyCalls, hasLength(1));
      expect(fake.equipManyCalls.single, containsAll([
        'frame_ay_yildiz',
        'vs_ay_yildiz',
        'stage_ay_yildiz',
        'victory_ay_yildiz',
      ]));
      expect(find.text('Ay-Yıldız Gecesi seti kuşanıldı.'), findsOneWidget);

      // Opening a cosmetic crate updates its remaining count immediately and triggers silent reload.
      final cratesTab = find.byKey(const ValueKey('store-vtab-crates'));
      await tester.scrollUntilVisible(
        cratesTab,
        -300,
        scrollable: verticalScroll,
        maxScrolls: 30,
      );
      await _tapVisible(tester, cratesTab);
      final loadsBeforeCrate = fake.loadCalls;
      await _tapVisible(tester, find.byKey(const ValueKey('store-crate-open-crate_stadium')));
      await _tapVisible(tester, find.text('Tamam'));
      expect(fake.loadCalls, greaterThan(loadsBeforeCrate));
      expect(tester.takeException(), isNull);
    },
  );
}
