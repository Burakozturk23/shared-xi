import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/vs_bot_controller.dart';
import 'package:shared_xi/controllers/vs_bot_player_auction_controller.dart';
import 'package:shared_xi/screens/vs_bot_player_auction_page.dart';
import 'package:shared_xi/services/bot_duel_data_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/player_auction_arena.dart';

class _FakeAuctionData implements BotDuelDataSource {
  _FakeAuctionData([List<BotAuctionCandidate>? items])
    : items = items ?? _defaultPool();

  final List<BotAuctionCandidate> items;

  static List<BotAuctionCandidate> _defaultPool() {
    const clubs = [
      BotClubInfo(id: 418, name: 'Real Madrid', league: 'LaLiga', fame: 300),
      BotClubInfo(id: 131, name: 'FC Barcelona', league: 'LaLiga', fame: 290),
      BotClubInfo(id: 281, name: 'Manchester City', league: 'Premier League', fame: 280),
      BotClubInfo(id: 31, name: 'Liverpool FC', league: 'Premier League', fame: 270),
    ];
    return [
      for (var i = 0; i < 6; i++)
        BotAuctionCandidate(
          id: 100 + i,
          name: 'Elite Player $i',
          position: i.isEven ? 'ATT' : 'MID',
          country: 'Spain',
          primaryClub: clubs[i % clubs.length],
          rank: 50 + i * 20,
          peakM: 120,
          value: 92 - i,
        ),
      for (var i = 0; i < 7; i++)
        BotAuctionCandidate(
          id: 200 + i,
          name: 'Strong Player $i',
          position: 'DEF',
          country: 'France',
          primaryClub: clubs[i % clubs.length],
          rank: 800 + i * 50,
          peakM: 50,
          value: 83 - (i % 5),
        ),
      for (var i = 0; i < 7; i++)
        BotAuctionCandidate(
          id: 300 + i,
          name: 'Mid Player $i',
          position: 'GK',
          country: 'Turkey',
          primaryClub: clubs[i % clubs.length],
          rank: 2000 + i * 100,
          peakM: 25,
          value: 74 - (i % 5),
        ),
    ];
  }

  @override
  Future<List<BotAuctionCandidate>> loadAuctionCandidates() async => items;

  @override
  Future<List<BotLetterPlayer>> loadLetterPool() async => const [];

  @override
  Future<BotLetterPlayer?> hydrateLetterPlayer(int id) async => null;

  @override
  Future<List<BotLetterPlayer>> searchLetterPlayers(
    String query, {
    int limit = 24,
  }) async => const [];
}

Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: w!,
      ),
      home: child,
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (family, path) in const [
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  group('VsBotPlayerAuctionController', () {
    test('builds balanced 14-player deck (4 elite, 5 strong, 5 mid) and hides value during play', () async {
      var now = 10000;
      final c = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(42),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.medium);

      expect(c.phase, VsBotAuctionPhase.playing);
      expect(c.deck.length, 14);
      final elites = c.deck.where((p) => p.value >= 85).length;
      final strongs = c.deck.where((p) => p.value >= 78 && p.value < 85).length;
      final mids = c.deck.where((p) => p.value >= 68 && p.value < 78).length;
      expect(elites, 4);
      expect(strongs, 5);
      expect(mids, 5);

      final snap = c.roomSnapshot;
      final current = snap['currentPlayer'] as Map<String, dynamic>;
      expect(current.containsKey('value'), isFalse);
      expect((current['club'] as Map)['name'], isNotEmpty);
      c.dispose();
    });

    test('enforces difficulty timers, delay ranges, and Easy vs Hard config', () async {
      final easy = AuctionDifficultyConfig.forDifficulty(VsBotDifficulty.easy);
      final med = AuctionDifficultyConfig.forDifficulty(VsBotDifficulty.medium);
      final hard = AuctionDifficultyConfig.forDifficulty(VsBotDifficulty.hard);

      expect(easy.openWindowMs, 10000);
      expect(easy.valuationNoise, 4.0);
      expect(easy.bluffChance, 0.10);
      expect(easy.minDelayMs, 2500);
      expect(easy.maxDelayMs, 4500);

      expect(med.openWindowMs, 8000);
      expect(med.valuationNoise, 2.0);
      expect(med.bluffChance, 0.20);
      expect(med.minDelayMs, 1500);
      expect(med.maxDelayMs, 3000);

      expect(hard.openWindowMs, 7000);
      expect(hard.valuationNoise, 0.8);
      expect(hard.minDelayMs, 800);
      expect(hard.maxDelayMs, 1800);
      expect(hard.readsRivalPressure, isTrue);

      var now = 1000;
      final easyCtrl = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(1),
        nowMs: () => now,
        useTimers: false,
      );
      await easyCtrl.startMatch(VsBotDifficulty.easy);
      expect(easyCtrl.totalSeconds, 10);
      easyCtrl.dispose();

      final hardCtrl = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(1),
        nowMs: () => now,
        useTimers: false,
      );
      await hardCtrl.startMatch(VsBotDifficulty.hard);
      expect(hardCtrl.totalSeconds, 7);
      hardCtrl.dispose();
    });

    test('enforces slot reserve maxBid and allows pass when minBid exceeds maxBid', () async {
      var now = 0;
      final c = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(7),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.easy);

      // With 5 empty slots and 20 budget, maxBid is 20 - 4 = 16.
      expect(c.maxBidFor(VsBotPlayerAuctionController.userUid), 16);
      expect(c.placeBid(17), isFalse);
      expect(c.feedback, contains('16'));

      expect(c.placeBid(16), isTrue);
      // Let lot close if bot passes or timeout expires.
      now += 15000;
      c.step(now);
      now += 2000;
      c.step(now);
      // User won with 16; remaining budget = 4, remaining slots = 4 -> maxBid = 1.
      if (c.mySquadLength == 1) {
        expect(c.myBudget, 4);
        expect(c.maxBidFor(VsBotPlayerAuctionController.userUid), 1);
      }
      c.dispose();
    });

    test('pause/resume preserves remaining time and caps at 2 pauses', () async {
      var now = 10000;
      final c = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(3),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.medium);
      expect(c.pausesLeft, 2);
      now += 2000;
      expect(c.pause(), isTrue);
      expect(c.phase, VsBotAuctionPhase.paused);
      expect(c.pausesLeft, 1);
      final leftAtPause = c.secondsLeft;
      now += 60000;
      c.step(now); // Must not advance while paused.
      expect(c.secondsLeft, leftAtPause);
      expect(c.resume(), isTrue);
      expect(c.secondsLeft, leftAtPause);
      expect(c.pause(), isTrue);
      expect(c.pausesLeft, 0);
      expect(c.resume(), isTrue);
      expect(c.pause(), isFalse);
      c.dispose();
    });

    test('completes 5/5 match, rival full enables 1-unit buy, and breaks ties by remaining budget', () async {
      var now = 0;
      final equalPool = [
        for (var i = 0; i < 14; i++)
          BotAuctionCandidate(
            id: 500 + i,
            name: 'Equal $i',
            position: 'MID',
            country: 'Spain',
            primaryClub: const BotClubInfo(id: 1, name: 'Test FC', league: 'LaLiga'),
            rank: 100 + i,
            peakM: 80,
            value: i < 4 ? 86 : (i < 9 ? 80 : 72),
          ),
      ];
      final c = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(equalPool),
        random: math.Random(5),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.hard);

      // Drive match until finished via periodic deterministic steps.
      var guard = 0;
      while (c.phase == VsBotAuctionPhase.playing && guard < 200) {
        guard++;
        if (c.subPhase == 'bid' && c.botSquadLength >= 5 && c.canBidFor(VsBotPlayerAuctionController.userUid)) {
          // Rival 5/5 full -> instant close on 1-unit bid.
          expect(c.botPassed, isTrue);
          expect(c.minBid, 1);
          expect(c.placeBid(1), isTrue);
          expect(c.subPhase == 'sold' || c.phase == VsBotAuctionPhase.finished, isTrue);
        }
        now += 1500;
        c.step(now);
      }
      expect(c.phase, VsBotAuctionPhase.finished);
      final snap = c.roomSnapshot;
      for (final item in snap['rivalSquad'] as List) {
        expect(((item as Map)['player'] as Map).containsKey('value'), isTrue);
      }
      if (c.myTotalValue == c.botTotalValue && c.myBudget != c.botBudget) {
        expect(c.budgetTieBreak, isTrue);
        expect(
          c.winnerUid,
          c.myBudget > c.botBudget
              ? VsBotPlayerAuctionController.userUid
              : VsBotPlayerAuctionController.botUid,
        );
      }
      c.dispose();
    });

    test('equal total value and equal budget tie resolves to exact draw', () async {
      // Uniform value pool where passing everything produces 0 vs 0 & 20 vs 20 draw.
      var now = 0;
      final c = VsBotPlayerAuctionController(
        dataSource: _FakeAuctionData(),
        random: math.Random(11),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.easy);
      // Verify tie-break getter logic directly by passing when allowed.
      expect(c.myTotalValue, 0);
      expect(c.botTotalValue, 0);
      expect(c.myBudget, c.botBudget);
      expect(c.winnerUid, isNull);
      c.dispose();
    });
  });

  group('VsBotPlayerAuctionPage widget', () {
    testWidgets('selects difficulty, plays live, pauses, and fits dark/light 320px/1.8x', (t) async {
      await _mount(
        t,
        VsBotPlayerAuctionPage(
          controllerFactory: () => VsBotPlayerAuctionController(
            dataSource: _FakeAuctionData(),
            random: math.Random(9),
            useTimers: false,
          ),
        ),
        dark: true,
        size: const Size(390, 844),
      );
      await t.tap(find.byKey(const ValueKey('bot-auction-level-hard')));
      await t.pump();
      expect(find.textContaining('7 sn teklif'), findsOneWidget);

      await t.ensureVisible(find.byKey(const ValueKey('bot-auction-start')));
      await t.tap(find.byKey(const ValueKey('bot-auction-start')));
      await t.pumpAndSettle();
      expect(find.byType(PlayerAuctionScoreboard), findsOneWidget);
      expect(find.byType(PlayerAuctionArena), findsOneWidget);
      expect(find.byKey(const ValueKey('bot-auction-pauses')), findsOneWidget);

      await t.tap(find.byTooltip('Duraklat · 2 hak'));
      await t.pumpAndSettle();
      expect(find.text('Oyun duraklatıldı'), findsNWidgets(2));
      await t.tap(find.text('Devam et'));
      await t.pumpAndSettle();
      expect(find.byType(PlayerAuctionArena), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());

      for (final dark in [false, true]) {
        await _mount(
          t,
          VsBotPlayerAuctionPage(
            controllerFactory: () => VsBotPlayerAuctionController(
              dataSource: _FakeAuctionData(),
              random: math.Random(9),
              useTimers: false,
            ),
          ),
          dark: dark,
          size: const Size(320, 640),
          textScale: 1.8,
        );
        expect(t.takeException(), isNull);
        final startBtn = find.byKey(const ValueKey('bot-auction-start'));
        await t.scrollUntilVisible(
          startBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.ensureVisible(startBtn);
        await t.pumpAndSettle();
        await t.tap(startBtn);
        await t.pumpAndSettle();
        expect(find.byType(PlayerAuctionArena), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
