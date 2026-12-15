import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/season_pass.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/screens/season_pass_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/experience/season_gateway.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/cosmetic_frame.dart';
import 'package:shared_xi/widgets/matchday_emote.dart';
import 'package:shared_xi/widgets/matchday_victory_stage.dart';
import 'package:shared_xi/widgets/matchday_vs_card.dart';
import 'package:shared_xi/widgets/store_dolabim_view.dart';

class _OfflineImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(StateError('No network images in widget tests'));
}

class _Phase5FakeStoreGateway extends StoreGateway {
  _Phase5FakeStoreGateway();

  final int coins = 1500;
  final Map<String, EconomyInventoryItem> items = {};
  String selectedAvatar = 'starter_ball';
  String selectedKit = '';
  String selectedFrame = starterFrameId;
  String selectedVsCard = starterVsCardId;
  String selectedStage = starterStageId;
  String selectedVictory = starterVictoryId;
  List<String> selectedEmotes = List<String>.from(defaultEmoteLoadout);

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<void> started(StoreOffer o) async {}

  @override
  Future<void> completed(StoreOffer o) async {}

  @override
  Future<StoreCatalogSnapshot> load() async {
    final p = StoreShowcaseSnapshot.previewCatalog(items);
    return StoreCatalogSnapshot(
      catalogVersion: 13,
      wallet: EconomyWallet(coins: coins, lifetimeEarned: coins, lifetimeSpent: 0),
      offers: const [],
      inventory: Map<String, EconomyInventoryItem>.from(items),
      selectedAvatarId: selectedAvatar,
      selectedKitId: selectedKit,
      selectedFrameId: selectedFrame,
      selectedVsCardId: selectedVsCard,
      selectedStageId: selectedStage,
      selectedVictoryId: selectedVictory,
      selectedEmotes: List<String>.from(selectedEmotes),
      showcase: StoreShowcaseSnapshot(
        version: p.version,
        serverBacked: true,
        serverNowMs: 1700000000000,
        frames: p.frames,
        vsCards: p.vsCards,
        stages: p.stages,
        victories: p.victories,
        emotes: p.emotes,
        featuredBundle: p.featuredBundle,
        dailyDeals: p.dailyDeals,
        dailyResetsAtMs: p.dailyResetsAtMs,
        bundles: p.bundles,
        crates: p.crates,
      ),
    );
  }

  @override
  Future<EconomyPurchaseResult> purchase(StoreOffer offer) =>
      throw UnimplementedError();

  @override
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    selectedEmotes = List<String>.from(emoteLoadout.take(maxEmoteLoadout));
    return selectedEmotes;
  }
}

class _Phase5FakeSeasonGateway extends SeasonGateway {
  _Phase5FakeSeasonGateway({this.pro = true, this.level = 20});

  bool pro;
  int level;
  final Set<String> claimed = {};
  final Set<String> ownedCosmetics = {};

  @override
  bool get connected => true;

  SeasonCosmeticReward? _freeCosmetic(int step) => step == 5
      ? SeasonCosmeticReward(
          itemId: 'emote_sezon_atesi',
          itemType: 'emote',
          title: 'Sezon Ateşi!',
          rarity: 'epic',
          owned: ownedCosmetics.contains('emote_sezon_atesi'),
        )
      : null;

  SeasonCosmeticReward? _proCosmetic(int step) => switch (step) {
    10 => SeasonCosmeticReward(
      itemId: 'frame_sezon_elit',
      itemType: 'frame',
      title: 'Sezon Elit Halesi',
      rarity: 'legendary',
      owned: ownedCosmetics.contains('frame_sezon_elit'),
    ),
    15 => SeasonCosmeticReward(
      itemId: 'vs_sezon_arena',
      itemType: 'vs_card',
      title: 'Sezon Finali Arenası',
      rarity: 'legendary',
      owned: ownedCosmetics.contains('vs_sezon_arena'),
    ),
    20 => SeasonCosmeticReward(
      itemId: 'stage_sezon_kupa',
      itemType: 'stage',
      title: 'Sezon Kupa Kürsüsü',
      rarity: 'legendary',
      owned: ownedCosmetics.contains('stage_sezon_kupa'),
    ),
    _ => null,
  };

  @override
  Future<SeasonPass> load() async => SeasonPass(
    id: '2026-12',
    endsOn: '2026-12-31',
    sp: level * 100,
    todaySp: 150,
    level: level,
    daysLeft: 18,
    pro: pro,
    tiers: List.generate(20, (i) {
      final step = i + 1;
      return SeasonTier(
        step: step,
        requiredSp: step * 100,
        unlocked: step <= level,
        freeCoins: step % 5 == 0 ? 60 : 20,
        proCoins: step % 5 == 0 ? 100 : 40,
        freeClaimed: claimed.contains('${step}_free'),
        proClaimed: claimed.contains('${step}_pro'),
        freeCosmetic: _freeCosmetic(step),
        proCosmetic: _proCosmetic(step),
      );
    }),
  );

  @override
  Future<SeasonPass> claim(String id, int step, String lane) async {
    claimed.add('${step}_$lane');
    final free = _freeCosmetic(step);
    final proItem = _proCosmetic(step);
    if (lane == 'free' && free != null) ownedCosmetics.add(free.itemId);
    if (lane == 'pro' && proItem != null) ownedCosmetics.add(proItem.itemId);
    return load();
  }
}

Future<void> _pumpPhase5Harness(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool disableAnimations = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: OrtakSahaTheme.light,
      darkTheme: OrtakSahaTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: inner!,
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
  CachedNetworkImageProvider.defaultCacheManager = _OfflineImageCache();

  setUpAll(() async {
    for (final (family, path) in const [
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

  group('Faz 5 Sezon Bileti, Sıralama ve Sürükle-Bırak Deste', () {
    test('defines all 4 season_pass exclusives with 0 Coin price and proper slot metadata', () {
      final f = cosmeticFrameById('frame_sezon_elit')!;
      final v = cosmeticVsCardById('vs_sezon_arena')!;
      final s = cosmeticStageById('stage_sezon_kupa')!;
      final e = cosmeticEmoteById('emote_sezon_atesi')!;

      expect(f.isSeasonPass, isTrue);
      expect(f.priceCoins, 0);
      expect((f.seasonStep, f.seasonLane), (10, 'pro'));

      expect(v.isSeasonPass, isTrue);
      expect(v.priceCoins, 0);
      expect((v.seasonStep, v.seasonLane), (15, 'pro'));

      expect(s.isSeasonPass, isTrue);
      expect(s.priceCoins, 0);
      expect((s.seasonStep, s.seasonLane), (20, 'pro'));

      expect(e.isSeasonPass, isTrue);
      expect(e.priceCoins, 0);
      expect((e.seasonStep, e.seasonLane), (5, 'free'));
    });

    testWidgets(
      'Dolabım renders Bilet badge on season exclusives, opens Sezon Rotası CTA, and sorts by rarity',
      (tester) async {
        var openedSeasonPass = false;
        final snap = await _Phase5FakeStoreGateway().load();

        await _pumpPhase5Harness(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StoreDolabimView(
                data: snap,
                showcase: snap.showcase,
                displayName: 'KaptanTest',
                identitySubtitle: 'Ortak Saha',
                busy: false,
                onEquip: (_) async {},
                onBuyCosmetic: (_, __) async {},
                onBuyOffer: (_) async {},
                onOpenBundle: (_) {},
                onOpenSeasonPass: () => openedSeasonPass = true,
              ),
            ),
          ),
        );

        // Locked Season Pass exclusives show 'Bilet' badge instead of '0 Coin'.
        final frameBadge = find.byKey(const ValueKey('dolabim-pass-badge-frame_sezon_elit'));
        await tester.ensureVisible(frameBadge);
        await tester.pumpAndSettle();
        expect(frameBadge, findsOneWidget);
        expect(find.descendant(of: frameBadge, matching: find.text('Bilet')), findsOneWidget);

        // Cycle sort toggle: default -> Sıradan önce -> Efsanevi önce -> Sırala
        final sortBtn = find.byKey(const ValueKey('dolabim-sort-btn'));
        await _tapVisible(tester, sortBtn);
        expect(find.text('Sıradan önce'), findsOneWidget);

        final starterPosAsc = tester.getTopLeft(find.byKey(const ValueKey('dolabim-item-frame_stadium_ring')));
        final legendaryPosAsc = tester.getTopLeft(find.byKey(const ValueKey('dolabim-item-frame_gs_tribun')));
        expect(
          starterPosAsc.dy < legendaryPosAsc.dy ||
              (starterPosAsc.dy == legendaryPosAsc.dy && starterPosAsc.dx < legendaryPosAsc.dx),
          isTrue,
        );

        await _tapVisible(tester, sortBtn);
        expect(find.text('Efsanevi önce'), findsOneWidget);

        final starterPosDesc = tester.getTopLeft(find.byKey(const ValueKey('dolabim-item-frame_stadium_ring')));
        final legendaryPosDesc = tester.getTopLeft(find.byKey(const ValueKey('dolabim-item-frame_gs_tribun')));
        expect(
          legendaryPosDesc.dy < starterPosDesc.dy ||
              (legendaryPosDesc.dy == starterPosDesc.dy && legendaryPosDesc.dx < starterPosDesc.dx),
          isTrue,
        );

        await _tapVisible(tester, sortBtn);
        expect(find.text('Sırala'), findsOneWidget);

        // Switch to Tepkiler tab and verify Bilet badge + Sezon Rotası'na Git CTA on emote_sezon_atesi.
        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-emote')));
        final emoteTile = find.byKey(const ValueKey('dolabim-item-emote_sezon_atesi'));
        await _tapVisible(tester, emoteTile);

        final seasonCta = find.byKey(const ValueKey('sheet-season-pass-btn'));
        expect(seasonCta, findsOneWidget);
        expect(find.text('Sezon Rotası Özel Ödülü'), findsOneWidget);
        await tester.tap(seasonCta);
        await tester.pumpAndSettle();
        expect(openedSeasonPass, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MatchdayEmoteDeckPanel supports long-press drag-and-drop reordering across slots',
      (tester) async {
        List<String>? savedOrder;
        await _pumpPhase5Harness(
          tester,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: MatchdayEmoteDeckPanel(
                loadout: const ['emote_gg', 'emote_hadi', 'emote_helal', 'emote_yok_artik'],
                emotes: allCosmeticEmotes,
                busy: false,
                onSaveLoadout: (next) async => savedOrder = next,
              ),
            ),
          ),
        );

        final fromCenter = tester.getCenter(find.byKey(const ValueKey('emote-slot-0')));
        final toCenter = tester.getCenter(find.byKey(const ValueKey('emote-slot-2')));
        final gesture = await tester.startGesture(fromCenter);
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.moveTo(toCenter);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(savedOrder, ['emote_hadi', 'emote_helal', 'emote_gg', 'emote_yok_artik']);
        expect(tester.takeException(), isNull);
      },
    );

    for (final (label, dark, size, scale, reduceMotion) in const [
      ('dark', true, Size(390, 844), 1.0, false),
      ('light', false, Size(390, 844), 1.0, false),
      ('narrow 320x640 1.8x', true, Size(320, 640), 1.8, false),
      ('reduce-motion', true, Size(390, 844), 1.0, true),
    ]) {
      testWidgets(
        'renders all 19 emotes and Season Pass exclusive artworks cleanly under $label',
        (tester) async {
          await _pumpPhase5Harness(
            tester,
            Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Center(
                    child: CosmeticAvatarFrame(
                      avatarId: 'starter_ball',
                      frameId: 'frame_sezon_elit',
                      radius: 36,
                    ),
                  ),
                  const SizedBox(height: 10),
                  MatchdayVsCardArtwork(
                    card: cosmeticVsCardById('vs_sezon_arena')!,
                    width: 140,
                    height: 92,
                  ),
                  const SizedBox(height: 10),
                  MatchdayVictoryStageArtwork(
                    stage: cosmeticStageById('stage_sezon_kupa')!,
                    width: 160,
                    height: 92,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in allCosmeticEmotes)
                        MatchdayEmoteArtwork(emote: e, size: 48),
                    ],
                  ),
                ],
              ),
            ),
            dark: dark,
            size: size,
            textScale: scale,
            disableAnimations: reduceMotion,
          );

          expect(find.byType(MatchdayEmoteArtwork), findsNWidgets(19));
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final (label, dark, size, scale) in const [
      ('dark', true, Size(390, 844), 1.0),
      ('light', false, Size(390, 844), 1.0),
      ('narrow 320x640 1.8x', true, Size(320, 640), 1.8),
    ]) {
      testWidgets(
        'SeasonPassPage renders milestone cosmetic preview chips cleanly under $label',
        (tester) async {
          final gateway = _Phase5FakeSeasonGateway(pro: true, level: 20);
          await _pumpPhase5Harness(
            tester,
            SeasonPassPage(gateway: gateway),
            dark: dark,
            size: size,
            textScale: scale,
          );

          final step5Cosmetic = find.byKey(const ValueKey('season-cosmetic-5-free'));
          await tester.scrollUntilVisible(step5Cosmetic, 260);
          await tester.pumpAndSettle();
          expect(step5Cosmetic, findsOneWidget);

          final step10Cosmetic = find.byKey(const ValueKey('season-cosmetic-10-pro'));
          await tester.scrollUntilVisible(step10Cosmetic, 260);
          await tester.pumpAndSettle();
          expect(step10Cosmetic, findsOneWidget);

          final step20Cosmetic = find.byKey(const ValueKey('season-cosmetic-20-pro'));
          await tester.scrollUntilVisible(step20Cosmetic, 260);
          await tester.pumpAndSettle();
          expect(step20Cosmetic, findsOneWidget);

          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('SeasonPassPage claiming step 5 free announces unlocked Sezon Ateşi! in SnackBar', (tester) async {
      final gateway = _Phase5FakeSeasonGateway(pro: false, level: 5);
      await _pumpPhase5Harness(tester, SeasonPassPage(gateway: gateway));

      final btn = find.byKey(const ValueKey('season-5-free'));
      await tester.scrollUntilVisible(btn, 260);
      await tester.pumpAndSettle();
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(gateway.ownedCosmetics, contains('emote_sezon_atesi'));
      expect(find.textContaining('Sezon Ateşi!'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('StorePage Dolabım tab renders cleanly with Season Pass catalog items', (tester) async {
      final storeFake = _Phase5FakeStoreGateway();
      await _pumpPhase5Harness(tester, StorePage(gateway: storeFake));

      await _tapVisible(tester, find.byKey(const ValueKey('store-mode-dolabim')));
      expect(find.byKey(const ValueKey('dolabim-sort-btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
