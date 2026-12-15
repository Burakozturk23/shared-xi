import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_feedback.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/app/game_audio.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/online/online_mode_catalog.dart';
import 'package:shared_xi/online/pvp_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/pvp_service.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/matchday_emote.dart';
import 'package:shared_xi/widgets/matchday_victory_overlay.dart';

class _OfflineImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(StateError('No network images in widget tests'));
}

class _Phase6AudioLog implements AudioBackend {
  final List<Sfx?> sfxEnums = [];
  final List<String> sfxAssets = [];

  @override
  Future<void> playMusic(String asset, double volume) async {}

  @override
  Future<void> setMusicVolume(double volume) async {}

  @override
  Future<void> pauseMusic() async {}

  @override
  Future<void> resumeMusic() async {}

  @override
  Future<void> stopMusic() async {}

  @override
  Future<void> playSfx(String asset, double volume, {Sfx? sfx}) async {
    sfxEnums.add(sfx);
    sfxAssets.add(asset);
  }

  @override
  Future<void> dispose() async {}

  void clear() {
    sfxEnums.clear();
    sfxAssets.clear();
  }
}

class _Phase6FakeStoreGateway extends StoreGateway {
  _Phase6FakeStoreGateway({this.coins = 2500, Map<String, EconomyInventoryItem>? initialItems})
    : items = Map<String, EconomyInventoryItem>.from(initialItems ?? const {});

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

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<void> started(StoreOffer o) async {}

  @override
  Future<void> completed(StoreOffer o) async {}

  StoreShowcaseSnapshot _serverShowcase() {
    final p = StoreShowcaseSnapshot.previewCatalog(items);
    return StoreShowcaseSnapshot(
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
    );
  }

  @override
  Future<StoreCatalogSnapshot> load() async => StoreCatalogSnapshot(
    catalogVersion: 14,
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
    showcase: _serverShowcase(),
  );

  @override
  Future<EconomyPurchaseResult> purchase(StoreOffer offer) =>
      throw UnimplementedError();

  @override
  Future<void> equip(String itemId) async {
    equippedCalls.add(itemId);
    if (itemId == 'frame_none' || itemId.startsWith('frame_')) {
      selectedFrame = itemId == 'frame_none' ? starterFrameId : itemId;
    } else if (itemId == 'vs_none' || itemId.startsWith('vs_')) {
      selectedVsCard = itemId == 'vs_none' ? starterVsCardId : itemId;
    } else if (itemId == 'stage_none' || itemId.startsWith('stage_')) {
      selectedStage = itemId == 'stage_none' ? starterStageId : itemId;
    } else if (itemId == 'victory_none' || itemId.startsWith('victory_')) {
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
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    selectedEmotes = List<String>.from(emoteLoadout.take(maxEmoteLoadout));
    return selectedEmotes;
  }
}

class _Phase6PvpService extends PvpService {
  final List<String> sentEmotes = [];
  int _seq = 0;
  int _revision = 5;
  Map<String, dynamic>? lastEmote;
  String status = 'playing';
  String? result;
  int aliceScore = 2;
  int bobScore = 1;

  Map<String, dynamic> _player(int i) => {
    'id': '${300000 + i}',
    'name': ['Lionel Messi', 'Kevin De Bruyne', 'Cristiano Ronaldo'][i % 3],
    'country': 'Argentina',
    'position': 'MID',
    'rating': 84,
    'cost': 10,
  };

  Map<String, dynamic> _criterion(int i) => {
    'id': 'club:$i',
    'label': ['Galatasaray', 'Fenerbahçe', 'Beşiktaş'][i % 3],
  };

  Map<String, dynamic> roomSnapshot() => {
    'id': 'FA060001',
    'mode': 'grid_classic',
    'playKind': 'friend',
    'myUid': 'alice',
    'revision': _revision,
    'host': 'alice',
    'guest': 'bob',
    'names': {'alice': 'KaptanAlice', 'bob': 'RakipBob'},
    'cosmetics': {
      'alice': {
        'avatarId': 'champion_cup',
        'frameId': 'frame_sezon_elit',
        'vsCardId': 'vs_sezon_arena',
        'kitId': 'kit_galatasaray',
        'stageId': 'stage_sezon_kupa',
        'victoryId': 'victory_gs_tribun',
        'emoteLoadout': [
          'emote_gg',
          'emote_helal',
          'emote_var_inceleme',
          'emote_sezon_atesi',
        ],
      },
      'bob': {
        'avatarId': 'speedster_bolt',
        'frameId': 'frame_fb_tribun',
        'vsCardId': 'vs_fb_tribun',
        'kitId': 'kit_fenerbahce',
        'stageId': 'stage_fb_tribun',
        'victoryId': 'victory_fb_tribun',
        'emoteLoadout': ['emote_gg', 'emote_hadi'],
      },
    },
    'status': status,
    if (result != null) 'result': result,
    'ready': {'alice': true, 'bob': true},
    'choices': {'left': 'club:0', 'right': 'club:1'},
    'scores': {'alice': aliceScore, 'bob': bobScore},
    'owners': {},
    'used': {},
    'gridRules': 2,
    'gridWrong': {'alice': 0, 'bob': 0},
    'wrongMoves': {'alice': 0, 'bob': 0},
    'serverNow': 100000,
    'startsAt': 5000,
    'endsAt': 195000,
    'turnDeadline': 195000,
    'turnUid': status == 'playing' ? 'alice' : null,
    'rows': List.generate(3, _criterion),
    'cols': List.generate(3, _criterion),
    'criteria': List.generate(2, _criterion),
    'players': List.generate(9, _player),
    'ruleVersion': 'PVP_RULES_V1',
    'dataRevision': 'pvp-phase6-test',
    if (lastEmote != null) 'lastEmote': lastEmote,
  };

  void pushRivalEmote(String emoteId) {
    _revision++;
    lastEmote = {
      'seq': ++_seq,
      'uid': 'bob',
      'emoteId': emoteId,
      'at': 101000 + _seq * 1000,
    };
  }

  void finishWithAliceWin() {
    _revision++;
    status = 'finished';
    result = 'win';
    aliceScore = 5;
    bobScore = 2;
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'pvp-phase6-test',
    'linked': true,
    'availability': {'friendEnabled': true, 'rankedEnabled': true},
    'clubs': List.generate(3, _criterion),
    'countries': [
      {'id': 'country:turkey', 'label': 'Türkiye'},
    ],
  };

  @override
  Future<Map<String, dynamic>> enter(
    String mode,
    String kind,
    String action, {
    String? code,
    bool series = false,
    String profile = 'standard',
  }) async => {'room': roomSnapshot()};

  @override
  Future<Map<String, dynamic>> act(
    Map<String, dynamic> room,
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async => {'room': roomSnapshot()};

  @override
  Future<Map<String, dynamic>> sendEmote(
    Map<String, dynamic> room,
    String emoteId,
  ) async {
    sentEmotes.add(emoteId);
    _revision++;
    lastEmote = {
      'seq': ++_seq,
      'uid': 'alice',
      'emoteId': emoteId,
      'at': 100500 + _seq * 1000,
    };
    return {
      'ok': true,
      'room': roomSnapshot(),
      'receipt': {'accepted': true, 'emote': lastEmote},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String query, {
    String? roomId,
  }) async => [_player(0), _player(1)];
}

Future<void> _pumpHarness(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool settle = true,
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
        ),
        child: inner!,
      ),
      home: child,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _showFinder(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final verticalScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      finder,
      240,
      scrollable: verticalScrollable.first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _showFinder(tester, finder);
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

  group('Faz 6 Kozmetik WebP Assetleri', () {
    const expectedAssets = <String>[
      'assets/cosmetics/frames/frame_sezon_elit.webp',
      'assets/cosmetics/vs_cards/vs_sezon_arena.webp',
      'assets/cosmetics/stages/stage_sezon_kupa.webp',
      'assets/cosmetics/emotes/emote_sezon_atesi.webp',
      'assets/cosmetics/emotes/emote_gg.webp',
      'assets/cosmetics/emotes/emote_hadi.webp',
      'assets/cosmetics/emotes/emote_helal.webp',
      'assets/cosmetics/emotes/emote_yok_artik.webp',
      'assets/cosmetics/emotes/emote_eyvah.webp',
    ];

    const flagshipEmotes = <String>{
      'emote_sezon_atesi',
      'emote_gg',
      'emote_hadi',
      'emote_helal',
      'emote_yok_artik',
      'emote_eyvah',
    };

    test('all 9 Faz 6 WebP files load from rootBundle with valid RIFF/WEBP header', () async {
      for (final path in expectedAssets) {
        final data = await rootBundle.load(path);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        expect(bytes.length, greaterThan(100), reason: '$path non-empty');
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF', reason: path);
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WEBP', reason: path);
      }
    });

    test('catalog & fromMap resolve the 9 new WebPs while preserving 13 vector emotes', () {
      expect(
        cosmeticFrameById('frame_sezon_elit')?.assetPath,
        'assets/cosmetics/frames/frame_sezon_elit.webp',
      );
      expect(
        cosmeticVsCardById('vs_sezon_arena')?.assetPath,
        'assets/cosmetics/vs_cards/vs_sezon_arena.webp',
      );
      expect(
        cosmeticStageById('stage_sezon_kupa')?.assetPath,
        'assets/cosmetics/stages/stage_sezon_kupa.webp',
      );

      for (final id in flagshipEmotes) {
        expect(
          cosmeticEmoteById(id)?.assetPath,
          'assets/cosmetics/emotes/$id.webp',
          reason: id,
        );
      }

      final vectorEmotes = [
        for (final e in allCosmeticEmotes)
          if (!flagshipEmotes.contains(e.itemId)) e,
      ];
      expect(vectorEmotes.length, 13);
      for (final e in vectorEmotes) {
        expect(e.assetPath, isNull, reason: '${e.itemId} stays vector');
      }

      // Server JSON omitting assetPath resolves via default*AssetPath helpers.
      expect(
        CosmeticFrameDef.fromMap(const {
          'itemId': 'frame_sezon_elit',
          'title': 'Sezon Elit',
          'rarity': 'legendary',
          'priceCoins': 0,
        }).assetPath,
        'assets/cosmetics/frames/frame_sezon_elit.webp',
      );
      expect(
        CosmeticVsCardDef.fromMap(const {
          'itemId': 'vs_sezon_arena',
          'title': 'Sezon Arena',
          'rarity': 'legendary',
          'priceCoins': 0,
        }).assetPath,
        'assets/cosmetics/vs_cards/vs_sezon_arena.webp',
      );
      expect(
        CosmeticStageDef.fromMap(const {
          'itemId': 'stage_sezon_kupa',
          'title': 'Sezon Kupa',
          'rarity': 'legendary',
          'priceCoins': 0,
        }).assetPath,
        'assets/cosmetics/stages/stage_sezon_kupa.webp',
      );
      expect(
        CosmeticEmoteDef.fromMap(const {
          'itemId': 'emote_sezon_atesi',
          'title': 'Sezon Ateşi!',
          'rarity': 'epic',
          'priceCoins': 0,
        }).assetPath,
        'assets/cosmetics/emotes/emote_sezon_atesi.webp',
      );
      expect(
        CosmeticEmoteDef.fromMap(const {
          'itemId': 'emote_var_inceleme',
          'title': 'VAR!',
          'rarity': 'rare',
          'priceCoins': 180,
        }).assetPath,
        isNull,
      );
    });

    testWidgets('MatchdayEmoteArtwork renders both WebP and vector emotes cleanly', (tester) async {
      await _pumpHarness(
        tester,
        Scaffold(
          body: Row(
            children: [
              MatchdayEmoteArtwork(
                emote: cosmeticEmoteById('emote_sezon_atesi')!,
                size: 56,
              ),
              MatchdayEmoteArtwork(
                emote: cosmeticEmoteById('emote_var_inceleme')!,
                size: 56,
              ),
            ],
          ),
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('Faz 6 Vitrin <-> Sezon Rotası Köprüsü', () {
    for (final cfg in const [
      (label: 'dark 390x844 @1.0x', dark: true, size: Size(390, 844), scale: 1.0),
      (label: 'light 390x844 @1.0x', dark: false, size: Size(390, 844), scale: 1.0),
      (label: 'compact 320x640 @1.8x', dark: true, size: Size(320, 640), scale: 1.8),
    ]) {
      testWidgets('renders Season Pass exclusives strip cleanly in ${cfg.label}', (tester) async {
        final fake = _Phase6FakeStoreGateway();
        await _pumpHarness(
          tester,
          StorePage(gateway: fake),
          dark: cfg.dark,
          size: cfg.size,
          textScale: cfg.scale,
        );

        final strip = find.byKey(const ValueKey('store-season-exclusives-strip'));
        await _showFinder(tester, strip);

        expect(strip, findsOneWidget);
        expect(find.text('BU SEZONUN ÖZEL ÖDÜLLERİ'), findsOneWidget);
        expect(find.byKey(const ValueKey('store-season-strip-cta')), findsOneWidget);

        for (final id in const [
          'emote_sezon_atesi',
          'frame_sezon_elit',
          'vs_sezon_arena',
          'stage_sezon_kupa',
        ]) {
          final tile = find.byKey(ValueKey('store-season-item-$id'));
          await _showFinder(tester, tile);
          expect(tile, findsOneWidget, reason: '$id in ${cfg.label}');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('strip CTA and unowned item sheet CTA route via onOpenSeasonPass; owned item equips', (tester) async {
      var seasonPassOpens = 0;
      final fakeUnowned = _Phase6FakeStoreGateway();
      await _pumpHarness(
        tester,
        StorePage(
          gateway: fakeUnowned,
          onOpenSeasonPass: () => seasonPassOpens++,
        ),
      );

      await _tapVisible(tester, find.byKey(const ValueKey('store-season-strip-cta')));
      expect(seasonPassOpens, 1);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('store-season-item-frame_sezon_elit')),
      );
      expect(find.text('Sezon Rotası Özel Ödülü'), findsOneWidget);
      expect(find.byKey(const ValueKey('sheet-season-pass-btn')), findsOneWidget);

      await _tapVisible(tester, find.byKey(const ValueKey('sheet-season-pass-btn')));
      expect(seasonPassOpens, 2);
      expect(tester.takeException(), isNull);

      // Owned Season Pass reward equips instead of routing to Season Pass.
      final fakeOwned = _Phase6FakeStoreGateway(
        initialItems: {
          'frame_sezon_elit': const EconomyInventoryItem(
            itemId: 'frame_sezon_elit',
            itemType: 'frame',
            sourceType: 'season_pass',
            sourceId: 'step_10_pro',
          ),
        },
      );
      await _pumpHarness(
        tester,
        StorePage(
          key: const ValueKey('store-owned-season-item'),
          gateway: fakeOwned,
          onOpenSeasonPass: () => seasonPassOpens++,
        ),
      );

      final frameTile = find.byKey(const ValueKey('store-season-item-frame_sezon_elit'));
      await _showFinder(tester, frameTile);
      expect(
        find.descendant(of: frameTile, matching: find.text('✓ Dolabında')),
        findsOneWidget,
      );

      await _tapVisible(tester, frameTile);
      expect(find.byKey(const ValueKey('sheet-equip-item-btn')), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('sheet-equip-item-btn')));
      expect(fakeOwned.equippedCalls, contains('frame_sezon_elit'));
      expect(fakeOwned.selectedFrame, 'frame_sezon_elit');
      expect(seasonPassOpens, 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Faz 6 Ses ve Haptik Cilası', () {
    late _Phase6AudioLog log;
    late GameAudio audio;
    late AppPreferences prefs;
    late List<String> pulses;
    var now = DateTime(2026, 12, 8, 12, 0);

    setUp(() async {
      now = now.add(const Duration(minutes: 1));
      pulses = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              pulses.add('${call.arguments}'.split('.').last);
            }
            return null;
          });
      prefs = await AppPreferences.load();
      await prefs.setSound(true);
      await prefs.setHaptics(true);
      AppFeedback.preferences = prefs;
      AppFeedback.clock = () => now;
      log = _Phase6AudioLog();
      audio = GameAudio(preferences: prefs, backend: log, clock: () => now);
      GameAudio.instance = audio;
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      GameAudio.instance = null;
      AppFeedback.preferences = null;
      AppFeedback.clock = DateTime.now;
      await audio.dispose();
    });

    test('sfxForEmote & sfxForVictory map curated SFX cues', () {
      expect(AppFeedback.sfxForEmote('emote_var_inceleme', isMine: false), Sfx.whistle);
      expect(AppFeedback.sfxForEmote('emote_kirmizi_kart', isMine: true), Sfx.whistle);
      expect(AppFeedback.sfxForEmote('emote_doksandan', isMine: true), Sfx.streak);
      expect(AppFeedback.sfxForEmote('emote_tam_isabet', isMine: false), Sfx.streak);
      expect(AppFeedback.sfxForEmote('emote_sezon_atesi', isMine: false), Sfx.cardSwipe);
      expect(AppFeedback.sfxForEmote('emote_aslan_kukrer', isMine: true), Sfx.cardSwipe);
      expect(AppFeedback.sfxForEmote('emote_gg', isMine: true), Sfx.cardFlip);
      expect(AppFeedback.sfxForEmote('emote_gg', isMine: false), Sfx.softConfirm);

      expect(AppFeedback.sfxForVictory('victory_gs_tribun', viewerWon: false), Sfx.whistle);
      expect(AppFeedback.sfxForVictory('victory_gs_tribun', viewerWon: true), Sfx.goal);
      expect(AppFeedback.sfxForVictory('victory_fb_tribun', viewerWon: true), Sfx.goal);
      expect(AppFeedback.sfxForVictory('victory_bjk_tribun', viewerWon: true), Sfx.goal);
      expect(AppFeedback.sfxForVictory('victory_ts_tribun', viewerWon: true), Sfx.perfectCombo);
      expect(AppFeedback.sfxForVictory('victory_emerald_night', viewerWon: true), Sfx.perfectCombo);
      expect(AppFeedback.sfxForVictory('victory_pitch_default', viewerWon: true), Sfx.levelUp);
      expect(AppFeedback.sfxForVictory('victory_ay_yildiz', viewerWon: true), Sfx.champion);
      expect(AppFeedback.sfxForVictory('victory_champion_gold', viewerWon: true), Sfx.champion);
      expect(AppFeedback.sfxForVictory(null, viewerWon: true), Sfx.champion);
    });

    test('emoteCue & victoryCelebration dedupe by eventId and respect preferences + recent answer haptic', () async {
      await AppFeedback.emoteCue(
        emoteId: 'emote_sezon_atesi',
        isMine: true,
        eventId: 'ev:emote:1',
      );
      expect(log.sfxEnums, [Sfx.cardSwipe]);
      expect(pulses, ['selectionClick']);

      // Duplicate eventId suppresses SFX replay.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      await AppFeedback.emoteCue(
        emoteId: 'emote_sezon_atesi',
        isMine: true,
        eventId: 'ev:emote:1',
      );
      expect(log.sfxEnums, isEmpty);

      // Sound & haptics off keep audio and pulses silent.
      await prefs.setSound(false);
      await prefs.setHaptics(false);
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      await AppFeedback.emoteCue(
        emoteId: 'emote_doksandan',
        isMine: false,
        eventId: 'ev:emote:2',
      );
      expect(log.sfxEnums, isEmpty);
      expect(pulses, isEmpty);

      // Re-enable preferences and test victoryCelebration + recent-answer haptic skip.
      await prefs.setSound(true);
      await prefs.setHaptics(true);
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();

      await AppFeedback.victoryCelebration(
        victoryId: 'victory_gs_tribun',
        viewerWon: false,
        eventId: 'ev:win:loss',
      );
      expect(log.sfxEnums, [Sfx.whistle]);
      expect(pulses, isEmpty);

      // Answer haptic just fired -> victoryCelebration plays audio but skips double buzz.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      await AppFeedback.answer(correct: true);
      log.clear();
      pulses.clear();
      await AppFeedback.victoryCelebration(
        victoryId: 'victory_gs_tribun',
        viewerWon: true,
        eventId: 'ev:win:gs',
      );
      expect(log.sfxEnums, [Sfx.goal]);
      expect(pulses, isEmpty);

      // Deduped duplicate win event stays silent.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      await AppFeedback.victoryCelebration(
        victoryId: 'victory_gs_tribun',
        viewerWon: true,
        eventId: 'ev:win:gs',
      );
      expect(log.sfxEnums, isEmpty);

      // After recent window passes, winner celebration buzzes.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      await AppFeedback.victoryCelebration(
        victoryId: 'victory_ts_tribun',
        viewerWon: true,
        eventId: 'ev:win:ts',
      );
      expect(log.sfxEnums, [Sfx.perfectCombo]);
      expect(pulses, ['lightImpact']);
    });

    testWidgets('MatchdayVictoryScene triggers audio only when playAudio is true and dedupes rebuilds', (tester) async {
      await _pumpHarness(
        tester,
        const Scaffold(
          body: MatchdayVictoryScene(
            victoryId: 'victory_gs_tribun',
            winnerName: 'Kaptan',
            avatarId: 'starter_ball',
            frameId: 'frame_sezon_elit',
            viewerWon: true,
          ),
        ),
        settle: false,
      );
      await tester.pump();
      expect(log.sfxEnums, isEmpty);

      now = now.add(const Duration(seconds: 2));
      await _pumpHarness(
        tester,
        const Scaffold(
          body: MatchdayVictoryScene(
            key: ValueKey('victory-audio-scene'),
            victoryId: 'victory_ts_tribun',
            winnerName: 'Kaptan',
            avatarId: 'starter_ball',
            frameId: 'frame_sezon_elit',
            viewerWon: true,
            playAudio: true,
            audioEventId: 'scene:test:ts',
          ),
        ),
        settle: false,
      );
      await tester.pump();
      expect(log.sfxEnums, [Sfx.perfectCombo]);

      // Rebuild with identical audioEventId does not replay SFX.
      await _pumpHarness(
        tester,
        const Scaffold(
          body: MatchdayVictoryScene(
            key: ValueKey('victory-audio-scene'),
            victoryId: 'victory_ts_tribun',
            winnerName: 'Kaptan',
            avatarId: 'starter_ball',
            frameId: 'frame_sezon_elit',
            viewerWon: true,
            playAudio: true,
            audioEventId: 'scene:test:ts',
          ),
        ),
        settle: false,
      );
      await tester.pump();
      expect(log.sfxEnums, [Sfx.perfectCombo]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('PvpPage plays curated emote/victory cues, suppresses muted rival cues, and dedupes victory end SFX', (tester) async {
      final pvp = _Phase6PvpService();
      await _pumpHarness(
        tester,
        PvpPage(
          key: const ValueKey('pvp-phase6-live'),
          mode: OnlinePlayMode.gridClassic,
          playKind: 'friend',
          joinCode: 'FA060001',
          service: pvp,
        ),
        settle: false,
      );

      // Clear startup matchStart cue before testing emotes.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();

      // Open emote picker (selection audio + haptic) & send emote_sezon_atesi.
      await tester.tap(find.byKey(const ValueKey('match-emote-btn')));
      await tester.pump();
      expect(log.sfxEnums, [Sfx.uiTap]);
      expect(pulses, ['selectionClick']);
      log.clear();
      pulses.clear();

      await tester.tap(find.byKey(const ValueKey('match-emote-pick-emote_sezon_atesi')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(log.sfxEnums, [Sfx.cardSwipe]);
      expect(pulses, ['selectionClick']);

      // Receive rival VAR emote via poll -> whistle + selectionClick.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      pvp.pushRivalEmote('emote_var_inceleme');
      await tester.tap(find.byTooltip('Yenile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey('match-emote-bubble')), findsOneWidget);
      expect(log.sfxEnums, [Sfx.whistle]);
      expect(pulses, ['selectionClick']);

      // Toggle mute -> selection haptic, then rival emote stays completely silent (visual + audio + haptic).
      now = now.add(const Duration(seconds: 2));
      await tester.tap(find.byKey(const ValueKey('match-emote-btn')));
      await tester.pump();
      pulses.clear();
      await tester.tap(find.byKey(const ValueKey('match-emote-mute-btn')));
      await tester.pump();
      expect(pulses, ['selectionClick']);
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pump();

      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      pvp.pushRivalEmote('emote_hadi');
      await tester.tap(find.byTooltip('Yenile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey('match-emote-bubble')), findsNothing);
      expect(log.sfxEnums, isEmpty);
      expect(pulses, isEmpty);

      // Finish match with winner alice owning victory_gs_tribun -> Sfx.goal plays exactly once.
      now = now.add(const Duration(seconds: 2));
      log.clear();
      pulses.clear();
      pvp.finishWithAliceWin();
      await tester.tap(find.byTooltip('Yenile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const ValueKey('pvp-victory-overlay')), findsOneWidget);
      expect(log.sfxEnums, [Sfx.goal]);
      expect(pulses, ['lightImpact']);

      // Unmount cleans up all timers and drains GameAudio duck timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });
  });
}
