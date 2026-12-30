import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/reverse_grid_state.dart';
import 'reverse_grid_controller.dart';
import 'vs_bot_controller.dart';

enum VsBotReverseTurn { user, bot, gameOver }

class VsBotReverseGridController extends ChangeNotifier {
  VsBotReverseGridController({
    ReverseGridController? grid,
    VsBotDifficulty difficulty = VsBotDifficulty.medium,
    Random? random,
  })  : grid = grid ?? ReverseGridController(),
        _difficulty = difficulty,
        _random = random ?? Random() {
    this.grid.addListener(_safeNotify);
  }

  final ReverseGridController grid;
  final Random _random;
  VsBotDifficulty _difficulty;
  VsBotDifficulty get difficulty => _difficulty;

  VsBotReverseTurn turn = VsBotReverseTurn.user;
  final List<int> owners = List.filled(6, 0);
  int userScore = 0;
  int botScore = 0;
  String? feedback;
  bool feedbackOk = true;
  bool _paused = false;

  Timer? _botTimer;
  Timer? _feedbackTimer;
  bool _disposed = false;

  bool get isLoading => grid.state.isLoading;
  ReverseGridState get puzzle => grid.state;
  bool get _hasMoves => owners.any((o) => o != 0);
  bool get canChangeDifficulty => !isLoading && !_hasMoves && turn == VsBotReverseTurn.user;
  bool get isInMatch => !isLoading && turn != VsBotReverseTurn.gameOver;

  void initialize() {
    grid.initialize();
    _safeNotify();
  }

  void setDifficulty(VsBotDifficulty value) {
    if (_disposed || _hasMoves || _difficulty == value) return;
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
    if (turn == VsBotReverseTurn.bot) _passToBot();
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

  bool isAxisOpen(int axis) => axis >= 0 && axis < 6 && owners[axis] == 0;

  bool submitUserGuess(int axis, String guess) {
    if (_disposed || isLoading || turn != VsBotReverseTurn.user) return false;
    if (!isAxisOpen(axis)) return false;

    final text = guess.trim();
    if (text.isEmpty) return false;

    bool ok = false;
    if (axis < 3) {
      grid.submitRowGuess(axis, text);
      ok = grid.state.rowCorrect[axis];
    } else {
      grid.submitColGuess(axis - 3, text);
      ok = grid.state.colCorrect[axis - 3];
    }

    if (ok) {
      owners[axis] = 1;
      userScore++;
      _setFeedback('Doğru! +1', true);
      _safeNotify();
      if (_allTaken()) {
        turn = VsBotReverseTurn.gameOver;
        _safeNotify();
        return true;
      }
      _schedulePassToBot();
      return true;
    }

    _setFeedback('Yanlış.', false);
    _safeNotify();
    _schedulePassToBot();
    return false;
  }

  void _schedulePassToBot() {
    // Lock input immediately; the delay is only for the visual handover.
    turn = VsBotReverseTurn.bot;
    _safeNotify();
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 250), _passToBot);
  }

  void _passToBot() {
    if (_disposed || turn == VsBotReverseTurn.gameOver) return;
    turn = VsBotReverseTurn.bot;
    _safeNotify();

    _botTimer?.cancel();
    _botTimer = Timer(
      Duration(milliseconds: 800 + _random.nextInt(1000)),
      _botMove,
    );
  }

  void _botMove() {
    if (_disposed || _paused || turn != VsBotReverseTurn.bot) return;

    final open = <int>[];
    for (var i = 0; i < 6; i++) {
      if (owners[i] == 0) open.add(i);
    }
    if (open.isEmpty) {
      turn = VsBotReverseTurn.gameOver;
      _safeNotify();
      return;
    }

    if (_random.nextDouble() > _botAccuracy) {
      turn = VsBotReverseTurn.user;
      _setFeedback('Bot pas.', true);
      return;
    }

    final rows = puzzle.rowCriteria;
    final cols = puzzle.colCriteria;
    if (rows.length < 3 || cols.length < 3) {
      turn = VsBotReverseTurn.user;
      _safeNotify();
      return;
    }

    final axis = open[_random.nextInt(open.length)];
    final label = axis < 3 ? rows[axis].label : cols[axis - 3].label;

    if (axis < 3) {
      grid.submitRowGuess(axis, label);
    } else {
      grid.submitColGuess(axis - 3, label);
    }

    final accepted = axis < 3 ? grid.state.rowCorrect[axis] : grid.state.colCorrect[axis - 3];
    if (!accepted) {
      turn = VsBotReverseTurn.user;
      _setFeedback('Bot pas.', true);
      return;
    }
    owners[axis] = 2;
    botScore++;
    _setFeedback('Bot: $label', false);

    turn = _allTaken() ? VsBotReverseTurn.gameOver : VsBotReverseTurn.user;
    _safeNotify();
  }

  bool _allTaken() => owners.every((o) => o != 0);

  double get _botAccuracy => switch (difficulty) {
        VsBotDifficulty.easy => .60,
        VsBotDifficulty.medium => .78,
        VsBotDifficulty.hard => .92,
      };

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
