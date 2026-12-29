import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/club.dart';
import '../models/player.dart';
import '../models/random_grid_state.dart';
import 'random_grid_controller.dart';
import 'vs_bot_controller.dart';

enum VsBotRandomTurn { user, bot, gameOver }

class VsBotRandomGridController extends ChangeNotifier {
  VsBotRandomGridController({
    RandomGridController? grid,
    VsBotDifficulty difficulty = VsBotDifficulty.medium,
    Random? random,
  })  : grid = grid ?? RandomGridController(),
        _difficulty = difficulty,
        _random = random ?? Random() {
    this.grid.addListener(_safeNotify);
  }

  final RandomGridController grid;
  final Random _random;
  VsBotDifficulty _difficulty;
  VsBotDifficulty get difficulty => _difficulty;

  VsBotRandomTurn turn = VsBotRandomTurn.user;
  final List<int> owners = List.filled(9, 0);
  int userScore = 0;
  int botScore = 0;
  int lineWinner = 0;
  String? feedback;
  bool feedbackOk = true;

  Timer? _botTimer;
  Timer? _feedbackTimer;
  bool _disposed = false;
  bool _paused = false;
  bool busy = false;

  bool get isLoading => grid.state.isLoading;
  RandomGridState get puzzle => grid.state;
  bool get canChangeDifficulty =>
      !isLoading &&
      owners.every((o) => o == 0) &&
      !puzzle.hasPendingPair &&
      turn == VsBotRandomTurn.user;
  bool get isInMatch => !isLoading && turn != VsBotRandomTurn.gameOver;

  void setDifficulty(VsBotDifficulty value) {
    if (_disposed || !canChangeDifficulty || _difficulty == value) return;
    _difficulty = value;
    _safeNotify();
  }

  void pause() {
    if (_disposed || !isInMatch) return;
    _paused = true;
    _botTimer?.cancel();
    _botTimer = null;
    _safeNotify();
  }

  void resume() {
    if (_disposed || !_paused) return;
    _paused = false;
    _safeNotify();
    if (turn == VsBotRandomTurn.bot) _passToBot();
  }

  void initialize() {
    grid.initialize();
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _botTimer?.cancel();
    _feedbackTimer?.cancel();
    grid.removeListener(_safeNotify);
    grid.dispose();
    super.dispose();
  }

  
  List<Player> get suggestions => grid.suggestions;

  void updateSuggestions(String query) {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) {
      grid.clearSuggestions();
      _safeNotify();
      return;
    }
    grid.updateSuggestions(query);
    _safeNotify();
  }

  void clearSuggestions() {
    grid.clearSuggestions();
    _safeNotify();
  }

  bool userSubmitPendingPlayerObj(Player player) {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return false;
    // pending pair doğrula isim üzerinden
    final ok = userSubmitPendingPlayer(player.name);
    clearSuggestions();
    return ok;
  }

  bool userSubmitCellPlayer(int index, Player player) {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return false;
    if (index < 0 || index >= 9 || owners[index] != 0) return false;
    final resolved = grid.submitGuess(index, player.name);
    if (resolved == null) {
      _setFeedback('Yanlış.', false);
      clearSuggestions();
      _safeNotify();
      _schedulePassToBot();
      return false;
    }
    grid.assignPlayer(index, resolved);
    owners[index] = 1;
    userScore++;
    if (_hasLine(1)) {
      lineWinner = 1;
      turn = VsBotRandomTurn.gameOver;
      feedback = 'Üçlü tamam! Kazandın 🏆';
      feedbackOk = true;
      _safeNotify();
      return true;
    }
    clearSuggestions();
    _setFeedback('Doğru! +1', true);
    _safeNotify();
    if (_boardFull() || _isDeadlocked()) {
      turn = VsBotRandomTurn.gameOver;
      _safeNotify();
      return true;
    }
    _schedulePassToBot();
    return true;
  }

  Future<void> userGeneratePair() async {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return;
    busy = true;
    _safeNotify();
    try {
      await grid.generatePair();
      if (!_disposed && !puzzle.hasPendingPair) _setFeedback('Uygun çift bulunamadı. Tekrar dene.', false);
    } catch (_) {
      if (!_disposed) _setFeedback('Çift yüklenemedi. Tekrar dene.', false);
    } finally {
      busy = false;
      _safeNotify();
    }
  }

  bool userSubmitPendingPlayer(String answer) {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return false;
    final player = grid.submitPendingPlayerGuess(answer);
    if (player == null) {
      _setFeedback('Oyuncu uymuyor.', false);
      grid.cancelPending();
      _safeNotify();
      _schedulePassToBot();
      return false;
    }
    grid.confirmPendingPlayer(player);
    _safeNotify();
    return true;
  }

  Future<void> userPlaceAtAnchor(int anchorIndex,
      {required Club rowClub, required Club colClub}) async {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return;
    if (anchorIndex < 0 || anchorIndex >= 9 || owners[anchorIndex] != 0) return;
    busy = true;
    _safeNotify();
    bool placed = false;
    try {
      placed = await grid.placeAtAnchor(anchorIndex, rowClub: rowClub, colClub: colClub);
    } catch (_) {
      if (!_disposed) _setFeedback('Yerleştirme tamamlanamadı. Tekrar dene.', false);
    } finally {
      busy = false;
      _safeNotify();
    }
    if (_disposed || !placed) return;
    owners[anchorIndex] = 1;
    userScore++;
    if (_hasLine(1)) {
      lineWinner = 1;
      turn = VsBotRandomTurn.gameOver;
      feedback = 'Üçlü tamam! Kazandın 🏆';
      feedbackOk = true;
      _safeNotify();
      return;
    }
    _setFeedback('Yerleştirildi! +1', true);
    _safeNotify();
    if (_boardFull() || _isDeadlocked()) {
      turn = VsBotRandomTurn.gameOver;
      _safeNotify();
      return;
    }
    _schedulePassToBot();
  }

  bool userSubmitCell(int index, String answer) {
    if (_disposed || busy || isLoading || turn != VsBotRandomTurn.user) return false;
    if (index < 0 || index >= 9 || owners[index] != 0) return false;

    final player = grid.submitGuess(index, answer);
    if (player == null) {
      _setFeedback('Yanlış.', false);
      _safeNotify();
      _schedulePassToBot();
      return false;
    }
    grid.assignPlayer(index, player);
    owners[index] = 1;
    userScore++;
    if (_hasLine(1)) {
      lineWinner = 1;
      turn = VsBotRandomTurn.gameOver;
      feedback = 'Üçlü tamam! Kazandın 🏆';
      feedbackOk = true;
      _safeNotify();
      return true;
    }
    _setFeedback('Doğru! +1', true);
    _safeNotify();
    if (_boardFull() || _isDeadlocked()) {
      turn = VsBotRandomTurn.gameOver;
      _safeNotify();
      return true;
    }
    _schedulePassToBot();
    return true;
  }

  void userCancelPending() {
    if (_disposed || busy || turn != VsBotRandomTurn.user) return;
    grid.cancelPending();
    _safeNotify();
  }

  void _schedulePassToBot() {
    // Lock input immediately; the delay is only for the visual handover.
    turn = VsBotRandomTurn.bot;
    _safeNotify();
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 250), _passToBot);
  }

  void _passToBot() {
    if (_disposed || turn == VsBotRandomTurn.gameOver) return;
    turn = VsBotRandomTurn.bot;
    _safeNotify();

    _botTimer?.cancel();
    _botTimer = Timer(
      Duration(milliseconds: 900 + _random.nextInt(900)),
      _botMove,
    );
  }

  Future<void> _botMove() async {
    if (_disposed || _paused || turn != VsBotRandomTurn.bot) return;

    if (_random.nextDouble() > _botAccuracy) {
      _setFeedback('Bot pas.', true);
      turn = VsBotRandomTurn.user;
      _safeNotify();
      return;
    }

    final playableCells = <int>[];
    for (var i = 0; i < 9; i++) {
      if (owners[i] != 0) continue;
      final row = puzzle.rowClubs[i ~/ 3];
      final col = puzzle.colClubs[i % 3];
      if (row == null || col == null) continue;
      if (_anyMatch(row.id, col.id) != null) playableCells.add(i);
    }

    final winCells = _prioritizedTargets(playableCells, owner: 2);
    final blockCells = winCells.isEmpty && _random.nextDouble() < _botBlockChance
        ? _prioritizedTargets(playableCells, owner: 1)
        : const <int>[];
    final urgentCell = winCells.isNotEmpty
        ? winCells.first
        : (blockCells.isNotEmpty ? blockCells.first : null);

    if (urgentCell != null && _claimBotCell(urgentCell)) return;

    if (puzzle.roundsUsed < 3 && puzzle.availableAnchors.isNotEmpty) {
      final anchors = puzzle.availableAnchors;
      final winAnchors = _prioritizedTargets(anchors, owner: 2);
      final blockAnchors =
          winAnchors.isEmpty && _random.nextDouble() < _botBlockChance
              ? _prioritizedTargets(anchors, owner: 1)
              : const <int>[];
      final urgentAnchor = winAnchors.isNotEmpty
          ? winAnchors.first
          : (blockAnchors.isNotEmpty ? blockAnchors.first : null);
      if (urgentAnchor != null) {
        final placed = await _playAnchor(urgentAnchor);
        if (placed || _disposed || _paused) return;
      }
    }

    if (playableCells.isNotEmpty) {
      final fallbackCell = playableCells[_random.nextInt(playableCells.length)];
      if (_claimBotCell(fallbackCell)) return;
    }

    if (puzzle.roundsUsed < 3) {
      final placed = await _playAnchor(null);
      if (placed || _disposed || _paused) return;
    }

    if (_isDeadlocked()) {
      turn = VsBotRandomTurn.gameOver;
      _setFeedback('Oynanabilir hamle kalmadı.', true);
      _safeNotify();
      return;
    }

    _setFeedback('Bot pas.', true);
    turn = VsBotRandomTurn.user;
    _safeNotify();
  }

  bool _claimBotCell(int cellIndex) {
    final row = puzzle.rowClubs[cellIndex ~/ 3];
    final col = puzzle.colClubs[cellIndex % 3];
    if (row == null || col == null) return false;
    final player = _anyMatch(row.id, col.id);
    if (player == null) return false;
    grid.assignPlayer(cellIndex, player);
    owners[cellIndex] = 2;
    botScore++;
    if (_hasLine(2)) {
      lineWinner = 2;
      turn = VsBotRandomTurn.gameOver;
      _setFeedback('Bot üçlü yaptı: ${player.name}', false);
      _safeNotify();
      return true;
    }
    _setFeedback('Bot doldurdu: ${player.name}', false);
    _finishBotTurn();
    return true;
  }

  Future<bool> _playAnchor(int? preferredAnchor) async {
    try {
      await grid.generatePair();
    } catch (_) {
      return false;
    }
    if (_disposed || _paused) return false;
    final a = puzzle.pendingClubA;
    final b = puzzle.pendingClubB;
    if (a != null && b != null) {
      final player = _anyMatch(a.id, b.id);
      if (player != null) {
        grid.confirmPendingPlayer(player);
        final anchors = puzzle.availableAnchors;
        if (anchors.isNotEmpty) {
          final anchor = preferredAnchor != null &&
                  anchors.contains(preferredAnchor)
              ? preferredAnchor
              : _chooseAnchor(anchors);
          final asRow = _random.nextBool();
          bool placed;
          try {
            placed = await grid.placeAtAnchor(
              anchor,
              rowClub: asRow ? a : b,
              colClub: asRow ? b : a,
            );
          } catch (_) {
            grid.cancelPending();
            return false;
          }
          if (_disposed) return false;
          if (!placed) {
            grid.cancelPending();
            return false;
          }
          owners[anchor] = 2;
          botScore++;
          _setFeedback('Bot çapa: ${player.name}', false);
          _finishBotTurn();
          return true;
        }
      }
      grid.cancelPending();
    }
    return false;
  }

  List<int> _prioritizedTargets(List<int> candidates, {required int owner}) =>
      candidates.where((i) => _wouldCompleteLine(i, owner)).toList()
        ..shuffle(_random);

  int _chooseAnchor(List<int> anchors) {
    final win = _prioritizedTargets(anchors, owner: 2);
    if (win.isNotEmpty) return win.first;
    if (_random.nextDouble() < _botBlockChance) {
      final block = _prioritizedTargets(anchors, owner: 1);
      if (block.isNotEmpty) return block.first;
    }
    return anchors[_random.nextInt(anchors.length)];
  }

  bool _wouldCompleteLine(int index, int owner) => _lines.any((line) {
        if (!line.contains(index)) return false;
        return line.where((i) => i != index).every((i) => owners[i] == owner);
      });

  bool _isDeadlocked() {
    if (puzzle.roundsUsed < 3) return false;
    for (var i = 0; i < 9; i++) {
      if (owners[i] != 0) continue;
      final row = puzzle.rowClubs[i ~/ 3];
      final col = puzzle.colClubs[i % 3];
      if (row == null || col == null) continue;
      if (_anyMatch(row.id, col.id) != null) return false;
    }
    return true;
  }

  void _finishBotTurn() {
    if (_hasLine(2)) {
      lineWinner = 2;
      turn = VsBotRandomTurn.gameOver;
      _safeNotify();
      return;
    }
    turn = (_boardFull() || _isDeadlocked())
        ? VsBotRandomTurn.gameOver
        : VsBotRandomTurn.user;
    _safeNotify();
  }

  Player? _anyMatch(int clubA, int clubB) {
    final list = grid.matchingPlayersForClubs(
      clubA,
      clubB,
      excluded: puzzle.usedPlayerIds,
    );
    if (list.isEmpty) return null;
    return list[_random.nextInt(list.length)];
  }

  double get _botAccuracy => switch (difficulty) {
        VsBotDifficulty.easy => .60,
        VsBotDifficulty.medium => .78,
        VsBotDifficulty.hard => .92,
      };

  double get _botBlockChance => switch (difficulty) {
        VsBotDifficulty.easy => .0,
        VsBotDifficulty.medium => .50,
        VsBotDifficulty.hard => 1.0,
      };


  static const _lines = <List<int>>[
    [0, 1, 2], [3, 4, 5], [6, 7, 8],
    [0, 3, 6], [1, 4, 7], [2, 5, 8],
    [0, 4, 8], [2, 4, 6],
  ];

  bool _hasLine(int owner) {
    for (final line in _lines) {
      if (line.every((i) => owners[i] == owner)) return true;
    }
    return false;
  }

  bool _boardFull() => owners.every((o) => o != 0) || puzzle.isFinished;

  void _setFeedback(String msg, bool ok) {
    if (_disposed) return;
    _feedbackTimer?.cancel();
    feedback = msg;
    feedbackOk = ok;
    _safeNotify();
    _feedbackTimer = Timer(const Duration(seconds: 2), () {
      if (_disposed) return;
      feedback = null;
      _safeNotify();
    });
  }
}
