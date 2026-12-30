import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/classic_grid_bot_controller.dart';
import 'package:shared_xi/controllers/loto_bot_controller.dart';
import 'package:shared_xi/controllers/random_grid_controller.dart';
import 'package:shared_xi/controllers/reverse_grid_controller.dart';
import 'package:shared_xi/controllers/team_race_controller.dart';
import 'package:shared_xi/controllers/vs_bot_controller.dart';
import 'package:shared_xi/controllers/vs_bot_random_grid_controller.dart';
import 'package:shared_xi/controllers/vs_bot_reverse_grid_controller.dart';
import 'package:shared_xi/models/club.dart';
import 'package:shared_xi/models/grid_criterion.dart';
import 'package:shared_xi/models/grid_state.dart';
import 'package:shared_xi/models/loto_models.dart';
import 'package:shared_xi/models/player.dart';
import 'package:shared_xi/models/random_grid_state.dart';
import 'package:shared_xi/models/reverse_grid_state.dart';
import 'package:shared_xi/screens/team_race_page.dart';
import 'package:shared_xi/services/classic_grid_session.dart';
import 'package:shared_xi/services/loto_bot_session.dart';
import 'package:shared_xi/services/search_service.dart';
import 'package:shared_xi/services/team_race_session.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

class _FixedRandom implements Random {
  _FixedRandom(this._doubles, [this._ints = const [0]]);
  final List<double> _doubles;
  final List<int> _ints;
  int _di = 0;
  int _ii = 0;

  @override
  bool nextBool() => nextDouble() < 0.5;

  @override
  double nextDouble() => _doubles[_di++ % _doubles.length];

  @override
  int nextInt(int max) => _ints[_ii++ % _ints.length] % max;
}

final _clubA = Club(id: 11, name: 'Arsenal', league: 'Premier League', country: 'England');
final _clubB = Club(id: 131, name: 'Barcelona', league: 'LaLiga', country: 'Spain');

Player _player(int id, String name, List<int> clubs) => Player.fromJson({
  'id': id,
  'name': name,
  'position': 'Attack',
  'countries': ['France'],
  'clubIds': clubs,
});

LotoBotSession _lotoFixture(LotoDifficulty difficulty) {
  final players = <int, Player>{
    for (var i = 1; i <= 16; i++) i: _player(i, 'Loto Player $i', [11]),
  };
  final board = LotoBoard(
    cells: List.generate(
      16,
      (i) => LotoCriterion(
        cellIndex: i,
        type: LotoCriterionType.club,
        label: _clubA.name,
        subtitle: _clubA.country,
        key: 'club:${_clubA.id}',
      ),
    ),
    playerQueue: List.generate(16, (i) => i + 1),
    validCellsForPlayer: {
      for (var i = 1; i <= 16; i++) i: {i - 1},
    },
    difficulty: difficulty,
  );
  return LotoBotSession(board: board, players: players);
}

class _FakeReverseGrid extends ReverseGridController {
  final rowCorrect = List<bool>.filled(3, false);

  @override
  void initialize() {}

  @override
  void submitRowGuess(int row, String text) {
    rowCorrect[row] = true;
    notifyListeners();
  }

  @override
  ReverseGridState get state => ReverseGridState(
    isLoading: false,
    cellPlayers: List.generate(9, (i) => _player(i + 1, 'Rev $i', [11, 131])),
    rowCriteria: List.generate(3, (_) => GridCriterion.club(_clubA)),
    colCriteria: List.generate(3, (_) => GridCriterion.club(_clubB)),
    rowCorrect: rowCorrect,
  );
}

class _FakeRandomGrid extends RandomGridController {
  _FakeRandomGrid({
    required this.matches,
    RandomGridState? initialState,
    super.playersProvider,
  }) : _current = initialState ?? const RandomGridState(isLoading: false);

  final Map<String, List<Player>> matches;
  RandomGridState _current;
  final Map<int, Player> assigned = {};

  @override
  void initialize() {}

  @override
  RandomGridState get state => _current;

  void setState(RandomGridState next) {
    _current = next;
    notifyListeners();
  }

  @override
  List<Player> matchingPlayersForClubs(
    int clubA,
    int clubB, {
    Set<int> excluded = const <int>{},
  }) {
    final key = clubA < clubB ? '$clubA:$clubB' : '$clubB:$clubA';
    return (matches[key] ?? const <Player>[])
        .where((p) => !excluded.contains(p.id))
        .toList();
  }

  @override
  Player? submitGuess(int index, String answer) {
    final row = _current.rowClubs[index ~/ 3];
    final col = _current.colClubs[index % 3];
    if (row == null || col == null) return null;
    final list = matchingPlayersForClubs(row.id, col.id, excluded: _current.usedPlayerIds);
    for (final p in list) {
      if (p.name.toLowerCase() == answer.trim().toLowerCase()) return p;
    }
    return null;
  }

  @override
  void assignPlayer(int index, Player player) {
    assigned[index] = player;
    final cells = List<GridCellState>.from(_current.cells);
    cells[index] = GridCellState(player: player);
    _current = _current.copyWith(cells: cells);
    notifyListeners();
  }

  @override
  Future<void> generatePair() async {
    _current = _current.copyWith(pendingClubA: _clubA, pendingClubB: _clubB);
    notifyListeners();
  }

  @override
  void confirmPendingPlayer(Player player) {
    _current = _current.copyWith(pendingPlayer: player);
    notifyListeners();
  }

  @override
  Future<bool> placeAtAnchor(
    int anchorIndex, {
    required Club rowClub,
    required Club colClub,
  }) async {
    final player = _current.pendingPlayer;
    if (player == null) return false;
    final rows = List<Club?>.from(_current.rowClubs)..[anchorIndex ~/ 3] = rowClub;
    final cols = List<Club?>.from(_current.colClubs)..[anchorIndex % 3] = colClub;
    final cells = List<GridCellState>.from(_current.cells)
      ..[anchorIndex] = GridCellState(player: player);
    _current = _current.copyWith(
      rowClubs: rows,
      colClubs: cols,
      cells: cells,
      roundsUsed: _current.roundsUsed + 1,
      clearPending: true,
    );
    notifyListeners();
    return true;
  }
}

void main() {
  setUp(SearchService.clearIndex);
  tearDown(SearchService.clearIndex);

  testWidgets('Team Race searches broad pool without leaking answers and enforces timer/endRound/pauses/tiebreak', (tester) async {
    final shared = [
      _player(1, 'Alpha Shared', [11, 131]),
      _player(2, 'Beta Shared', [11, 131]),
      _player(3, 'Gamma Shared', [11, 131]),
    ];
    final decoy = _player(99, 'Alpha Decoy', [11]);
    final c = TeamRaceController(
      userClub: _clubA,
      difficulty: VsBotDifficulty.easy,
      random: _FixedRandom([0.99], [0]),
      loadSession: (_) async => TeamRaceSession(
        userClub: _clubA,
        opponentClub: _clubB,
        matchingPlayers: shared,
        searchPool: [...shared, decoy],
        roundTarget: 3,
      ),
    );
    addTearDown(c.dispose);
    await c.prepare();
    await tester.pump(const Duration(seconds: 3));
    expect(c.phase, TeamRacePhase.racing);
    expect(c.roundSecondsLeft, TeamRaceController.roundDurationSeconds);

    // Autocomplete includes non-matching decoy player (no answer leak).
    c.updateSuggestions('Alpha');
    expect(c.suggestions.map((p) => p.name), containsAll(['Alpha Shared', 'Alpha Decoy']));
    expect(c.submitPlayer(decoy), isFalse);
    expect(c.userScore, 0);

    // Two pauses allowed per match; third is ignored.
    expect(c.pausesLeft, 2);
    c.pause();
    expect(c.phase, TeamRacePhase.paused);
    expect(c.pausesLeft, 1);
    c.resume();
    c.pause();
    expect(c.pausesLeft, 0);
    c.resume();
    c.pause();
    expect(c.phase, TeamRacePhase.racing);

    // Round timer ends round at 70s.
    await tester.pump(const Duration(seconds: 70));
    expect(c.phase, TeamRacePhase.roundOver);
    expect(c.roundSecondsLeft, 0);

    // End round early and verify 5-round cap + total found tie-break.
    c.nextRound();
    await tester.pump(const Duration(seconds: 3));
    expect(c.roundNumber, 2);
    c.submitPlayer(shared[0]);
    c.endRound();
    expect(c.phase, TeamRacePhase.roundOver);
    expect(c.userRoundWins, 1);
    expect(c.totalUserFound, 1);

    for (var r = 3; r <= 5; r++) {
      c.nextRound();
      await tester.pump(const Duration(seconds: 3));
      c.endRound();
    }
    expect(c.phase, TeamRacePhase.finished);
    expect(c.roundNumber, 5);
  });

  testWidgets('Legacy Team Race result shows round loss even when leading series', (tester) async {
    final shared = [
      _player(1, 'Shared One', [11, 131]),
      _player(2, 'Shared Two', [11, 131]),
      _player(3, 'Shared Three', [11, 131]),
    ];
    final c = TeamRaceController(
      userClub: _clubA,
      random: _FixedRandom([0.99], [0]),
      loadSession: (_) async => TeamRaceSession(
        userClub: _clubA,
        opponentClub: _clubB,
        matchingPlayers: shared,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: OrtakSahaTheme.dark,
        home: TeamRacePage(userClub: _clubA, controllerFactory: () => c),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    // Simulate user leading series 2-0, but losing current round 0-1.
    c.userRoundWins = 2;
    c.botRoundWins = 0;
    c.userScore = 0;
    c.botScore = 1;
    c.phase = TeamRacePhase.roundOver;
    c.notifyListeners();
    await tester.pump();
    expect(find.text('Bot turu kazandı'), findsOneWidget);
    expect(find.text('Turu kazandın!'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Classic Grid hard bot blocks user winning line and detects deadlock', (tester) async {
    final players = [
      for (var i = 1; i <= 5; i++) _player(i, 'Grid Player $i', [11]),
    ];
    final session = ClassicGridSession(
      rows: List.generate(3, (_) => GridCriterion.club(_clubA)),
      cols: List.generate(3, (_) => GridCriterion.club(_clubB)),
      players: players,
      validPlayerIdsByCell: {
        0: {1},
        1: {2},
        2: {3},
        3: {4},
        4: {5},
        5: {1},
        6: {1},
        7: {1},
        8: {1},
      },
    );
    final c = ClassicGridBotController(
      difficulty: VsBotDifficulty.hard,
      random: _FixedRandom([0.0], [0]),
      loadSession: () async => session,
    );
    addTearDown(c.dispose);
    await c.prepare();
    c.begin();
    // User claims 0 and 1 (threatening cell 2).
    expect(c.submitPlayerForCell(0, players[0]), isTrue);
    await tester.pump(const Duration(seconds: 1));
    // Bot took some cell; manually set up exact blocking scenario.
    c.pause();
    c.owners.setAll(0, [1, 1, 0, 2, 0, 0, 0, 0, 0]);
    c.cells.setAll(0, [players[0], players[1], null, players[3], null, null, null, null, null]);
    c.turn = ClassicGridTurn.user;
    c.resume();
    // User makes a non-winning move on cell 4; hard bot MUST block cell 2.
    expect(c.submitPlayerForCell(4, players[4]), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(c.owners[2], 2);
    // All remaining cells only accept already-used player 1 -> deadlock ends match.
    expect(c.phase, ClassicGridPhase.finished);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Reverse Grid easy bot can miss so human can win', (tester) async {
    final c = VsBotReverseGridController(
      grid: _FakeReverseGrid(),
      difficulty: VsBotDifficulty.easy,
      random: _FixedRandom([0.99], [0]), // > 0.60 -> bot misses!
    );
    addTearDown(c.dispose);
    c.initialize();
    expect(c.submitUserGuess(0, 'Arsenal'), isTrue);
    expect(c.userScore, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(c.botScore, 0);
    expect(c.feedback, 'Bot pas.');
    expect(c.turn, VsBotReverseTurn.user);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Random Grid hard bot blocks [2, 4, 6] anti-diagonal anchor and detects deadlock', (tester) async {
    final p1 = _player(1, 'One', [11, 131]);
    final p2 = _player(2, 'Two', [11, 131]);
    final p3 = _player(3, 'Three', [11, 131]);
    final inner = _FakeRandomGrid(
      matches: {'11:131': [p1, p2, p3]},
      initialState: RandomGridState(
        isLoading: false,
        roundsUsed: 2,
        rowClubs: [null, _clubA, _clubB],
        colClubs: [_clubB, _clubA, null],
      ),
    );
    final c = VsBotRandomGridController(
      grid: inner,
      difficulty: VsBotDifficulty.hard,
      random: _FixedRandom([0.0], [0]),
    );
    addTearDown(c.dispose);
    c.initialize();
    // User already owns 4 and 6 on the anti-diagonal; only anchor 2 is open.
    c.owners[4] = 1;
    c.owners[6] = 1;
    inner.assignPlayer(4, p1);
    inner.assignPlayer(6, p2);
    // Force user miss -> bot turn, picks anchor 2 (blocks [2, 4, 6]) and hits roundsUsed==3.
    expect(c.userSubmitCell(0, 'wrong'), isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(c.owners[2], 2);
    // With roundsUsed == 3 and no remaining unused players (p1, p2, p3 all used), deadlock finishes the match.
    expect(c.turn, VsBotRandomTurn.gameOver);
    await tester.pump(const Duration(seconds: 2));
  });

  test('Loto enforces 2-pause limit and hides currentPlayer while paused', () async {
    var elapsed = Duration.zero;
    final c = LotoBotController(
      loadSession: (_, d) async => _lotoFixture(d),
      random: _FixedRandom([0.0], [0]),
      clock: () => elapsed,
    );
    addTearDown(c.dispose);
    await c.prepare(difficulty: LotoDifficulty.easy);
    c.begin();
    expect(c.currentPlayer, isNotNull);
    expect(c.pausesLeft, 2);

    c.pause();
    expect(c.phase, LotoBotPhase.paused);
    expect(c.currentPlayer, isNull);
    expect(c.pausesLeft, 1);
    c.resume();
    expect(c.currentPlayer, isNotNull);

    c.pause();
    expect(c.pausesLeft, 0);
    expect(c.currentPlayer, isNull);
    c.resume();

    // Third pause attempt is ignored.
    c.pause();
    expect(c.phase, LotoBotPhase.playing);
    expect(c.currentPlayer, isNotNull);
  });

  test('Random Grid autocomplete does not leak pending pair answers', () {
    final matching = _player(1, 'Alpha Match', [11, 131]);
    final decoy = _player(2, 'Alpha Decoy', [11]);
    final inner = _FakeRandomGrid(
      matches: {'11:131': [matching]},
      playersProvider: () => [matching, decoy],
      initialState: RandomGridState(
        isLoading: false,
        pendingClubA: _clubA,
        pendingClubB: _clubB,
      ),
    );
    inner.updateSuggestions('Alpha');
    expect(
      inner.suggestions.map((p) => p.name),
      containsAll(['Alpha Match', 'Alpha Decoy']),
    );
  });
}
