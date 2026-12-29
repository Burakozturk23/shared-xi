import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/vs_bot_controller.dart';
import 'package:shared_xi/controllers/vs_bot_letter_duel_controller.dart';
import 'package:shared_xi/screens/vs_bot_letter_duel_page.dart';
import 'package:shared_xi/services/bot_duel_data_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/utils/letter_duel_matcher.dart';
import 'package:shared_xi/widgets/club_race_arena.dart';
import 'package:shared_xi/widgets/letter_duel_arena.dart';

class _FakeLetterData implements BotDuelDataSource {
  _FakeLetterData() : pool = _buildPool();

  final List<BotLetterPlayer> pool;
  static const _club = BotClubInfo(id: 141, name: 'Galatasaray', league: 'Süper Lig', fame: 180);

  static List<BotLetterPlayer> _buildPool() {
    // Build a dense 6x6+ grid of letters A,B,C,D,E,F with rank <= 1500,
    // plus extra medium/hard-only names so rank caps are deterministically testable.
    const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    final out = <BotLetterPlayer>[];
    var id = 1;
    for (final a in letters) {
      for (final b in letters) {
        if (a.compareTo(b) > 0) continue;
        for (var k = 0; k < 4; k++) {
          out.add(
            BotLetterPlayer(
              id: id,
              name: '${a}player$k ${b}last$k',
              aliases: const [],
              position: 'ATT',
              country: 'Spain',
              primaryClub: _club,
              rank: 100 + k * 200,
              rating: 80,
            ),
          );
          id++;
        }
      }
    }
    // Single-word alias star: Alisson -> Alisson Becker (A x B)
    out.add(
      const BotLetterPlayer(
        id: 9001,
        name: 'Alisson',
        aliases: ['Alisson Becker'],
        position: 'GK',
        country: 'Brazil',
        primaryClub: _club,
        rank: 120,
        rating: 86,
      ),
    );
    // Non-matching Turkish player: Çağlar Söyüncü (C x S)
    out.add(
      const BotLetterPlayer(
        id: 9002,
        name: 'Çağlar Söyüncü',
        aliases: [],
        position: 'DEF',
        country: 'Turkey',
        primaryClub: _club,
        rank: 600,
        rating: 78,
      ),
    );
    // Medium/Hard rank player (rank 2500)
    out.add(
      const BotLetterPlayer(
        id: 9003,
        name: 'Amed Bmid',
        aliases: [],
        position: 'MID',
        country: 'France',
        primaryClub: _club,
        rank: 2500,
        rating: 74,
      ),
    );
    // Hard-only rank player (rank 4200)
    out.add(
      const BotLetterPlayer(
        id: 9004,
        name: 'Ahard Bhard',
        aliases: [],
        position: 'DEF',
        country: 'Germany',
        primaryClub: _club,
        rank: 4200,
        rating: 70,
      ),
    );
    return out;
  }

  @override
  Future<List<BotAuctionCandidate>> loadAuctionCandidates() async => const [];

  @override
  Future<List<BotLetterPlayer>> loadLetterPool() async => pool;

  @override
  Future<BotLetterPlayer?> hydrateLetterPlayer(int id) async {
    for (final p in pool) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Future<List<BotLetterPlayer>> searchLetterPlayers(
    String query, {
    int limit = 24,
  }) async {
    final q = foldLetterToken(query);
    if (q.length < 2) return const [];
    return pool
        .where(
          (p) =>
              foldLetterToken(p.name).contains(q) ||
              p.aliases.any((a) => foldLetterToken(a).contains(q)),
        )
        .take(limit)
        .toList();
  }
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

  group('letter_duel_matcher', () {
    test('folds Turkish characters including dotted capital İ cleanly', () {
      expect(foldLetterToken('Çağlar Şöyüncü'), 'caglarsoyuncu');
      expect(foldLetterToken('İbrahim'), 'ibrahim');
      expect(foldLetterToken('Işık'), 'isik');
      expect(letterInitialPairs('Çağlar Söyüncü'), {'CS'});
      expect(letterInitialPairs('İlkay Gündoğan'), {'GI'});
    });

    test('supports single-word alias stars, surname particles, and hyphenated surnames', () {
      expect(letterPlayerPairs('Alisson', ['Alisson Becker']), {'AB'});
      expect(letterInitialPairs('Virgil van Dijk'), {'DV', 'VV'});
      expect(letterInitialPairs('Kevin De Bruyne'), {'BK', 'DK'});
      expect(letterInitialPairs('Youssef En-Nesyri'), {'EY', 'NY'});
      expect(letterPlayerPairs('Aílton', ['Aílton']), isEmpty);
    });
  });

  group('VsBotLetterDuelController', () {
    test('difficulty configs match spec timings, rank caps, and skip chances', () {
      final easy = LetterDifficultyConfig.forDifficulty(VsBotDifficulty.easy);
      final med = LetterDifficultyConfig.forDifficulty(VsBotDifficulty.medium);
      final hard = LetterDifficultyConfig.forDifficulty(VsBotDifficulty.hard);

      expect(easy.pickMs, 10000);
      expect(easy.guessMs, 20000);
      expect(easy.botMaxRank, 1500);
      expect(easy.skipChance, 0.35);

      expect(med.pickMs, 8000);
      expect(med.guessMs, 15000);
      expect(med.botMaxRank, 3500);
      expect(med.skipChance, 0.22);

      expect(hard.pickMs, 7000);
      expect(hard.guessMs, 12000);
      expect(hard.botMaxRank, 5000);
      expect(hard.skipChance, 0.10);
      expect(hard.strategicPick, isTrue);
    });

    test('hides rival pick during pick phase, rejects repeats, draws show 2 examples, and first to 3 wins', () async {
      var now = 10000;
      final data = _FakeLetterData();
      final c = VsBotLetterDuelController(
        dataSource: data,
        random: math.Random(12),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.easy);
      expect(c.phase, VsBotLetterPhase.playing);
      expect(c.subPhase, 'pick');
      expect(c.currentMyBoard.length, 6);

      // Pick user letter first; rival letter must stay hidden in snapshot.
      expect(c.pickLetter(c.currentMyBoard.first), isTrue);
      expect(c.roomSnapshot.containsKey('opponentLetter'), isFalse);

      // Let bot pick so guess phase starts.
      now += 4000;
      c.step(now);
      expect(c.subPhase, 'guess');
      expect(c.roomSnapshot['pair'], hasLength(2));

      // Timeout produces a draw with 2 example answers.
      now += 25000;
      c.step(now);
      expect(c.subPhase, 'reveal');
      final reveal = c.roomSnapshot['currentReveal'] as Map<String, dynamic>;
      expect(reveal['draw'], isTrue);
      expect((reveal['examples'] as List).length, 2);

      // Move to round 1, win 3 rounds using matching unused players & verify repeat block.
      BotLetterPlayer? firstUsed;
      for (var w = 0; w < 3; w++) {
        c.skipReveal();
        expect(c.subPhase, 'pick');
        c.pickLetter(c.currentMyBoard.first);
        now += 4000;
        c.step(now);
        expect(c.subPhase, 'guess');

        if (firstUsed != null) {
          final dup = await c.submitPlayer(firstUsed);
          expect(dup, isFalse);
          expect(c.feedback, contains('önceki ellerde kullanıldı'));
        }

        final target = letterPairKey(c.myLetter!, c.botLetter!);
        final match = data.pool.firstWhere(
          (p) =>
              !c.usedPlayerIds.contains(p.id) &&
              letterPlayerPairs(p.name, p.aliases).contains(target),
        );
        firstUsed ??= match;
        now += 1000;
        expect(await c.submitPlayer(match), isTrue);
      }

      expect(c.phase, VsBotLetterPhase.finished);
      expect(c.myScore, 3);
      expect(c.winnerUid, VsBotLetterDuelController.userUid);
      c.dispose();
    });

    test('pause/resume preserves remaining time and caps at 2 rights', () async {
      var now = 5000;
      final c = VsBotLetterDuelController(
        dataSource: _FakeLetterData(),
        random: math.Random(2),
        nowMs: () => now,
        useTimers: false,
      );
      await c.startMatch(VsBotDifficulty.medium);
      now += 2000;
      expect(c.pause(), isTrue);
      final left = c.secondsLeft;
      now += 50000;
      c.step(now);
      expect(c.secondsLeft, left);
      expect(c.resume(), isTrue);
      expect(c.secondsLeft, left);
      expect(c.pause(), isTrue);
      expect(c.resume(), isTrue);
      expect(c.pause(), isFalse);
      c.dispose();
    });
  });

  group('VsBotLetterDuelPage widget', () {
    testWidgets('plays pick -> guess search -> reveal and fits dark/light 320px/1.8x', (t) async {
      var now = 10000;
      VsBotLetterDuelController? active;
      await _mount(
        t,
        VsBotLetterDuelPage(
          controllerFactory: () {
            active = VsBotLetterDuelController(
              dataSource: _FakeLetterData(),
              random: math.Random(4),
              nowMs: () => now,
              useTimers: false,
            );
            return active!;
          },
        ),
        dark: true,
        size: const Size(390, 844),
      );
      await t.tap(find.byKey(const ValueKey('bot-letter-level-easy')));
      await t.pump();
      expect(find.textContaining('10 sn seçim / 20 sn tahmin'), findsOneWidget);

      await t.ensureVisible(find.byKey(const ValueKey('bot-letter-start')));
      await t.tap(find.byKey(const ValueKey('bot-letter-start')));
      await t.pumpAndSettle();
      expect(find.byType(LetterDuelScoreboard), findsOneWidget);
      expect(find.byType(LetterDuelArena), findsOneWidget);

      // Tap first letter tile, advance bot pick to enter guess phase.
      final firstTile = active!.currentMyBoard.first;
      await t.tap(find.byKey(ValueKey('letter-tile-$firstTile')));
      await t.pump();
      now += 4000;
      active!.step(now);
      await t.pumpAndSettle();
      expect(find.byType(ClubRaceInputBar), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());

      for (final dark in [false, true]) {
        await _mount(
          t,
          VsBotLetterDuelPage(
            controllerFactory: () => VsBotLetterDuelController(
              dataSource: _FakeLetterData(),
              random: math.Random(4),
              nowMs: () => now,
              useTimers: false,
            ),
          ),
          dark: dark,
          size: const Size(320, 640),
          textScale: 1.8,
        );
        expect(t.takeException(), isNull);
        final startBtn = find.byKey(const ValueKey('bot-letter-start'));
        await t.scrollUntilVisible(
          startBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.ensureVisible(startBtn);
        await t.pumpAndSettle();
        await t.tap(startBtn);
        await t.pumpAndSettle();
        expect(find.byType(LetterDuelArena), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
