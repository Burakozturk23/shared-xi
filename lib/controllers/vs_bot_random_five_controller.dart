import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/club.dart';
import '../models/player.dart';
import '../services/random_five_session.dart';
import '../services/search_service.dart';
import 'vs_bot_controller.dart' show VsBotDifficulty;

enum VsBotRandomFiveTurn { user, bot, gameOver }

enum FiveMatchPhase {
  loading,
  ready,
  playing,
  roundResult,
  paused,
  finished,
  error,
}

class FiveMove {
  FiveMove({this.player, List<Club> matchedClubs = const []})
    : matchedClubs = List.unmodifiable(matchedClubs);
  final Player? player;
  final List<Club> matchedClubs;
  bool get passed => player == null;
  int get matchCount => matchedClubs.length;
  int get score =>
      VsBotRandomFiveController.scoreTable[matchedClubs.length.clamp(0, 5)];
}

class FiveRoundResult {
  const FiveRoundResult({
    required this.board,
    required this.user,
    required this.bot,
    this.bestAnswers = const [],
  });
  final FiveRound board;
  final FiveMove user, bot;
  final List<FiveMove> bestAnswers;
}

/// Five shared boards, simultaneous locked answers and 1/2/4/6/8 scoring.
class VsBotRandomFiveController extends ChangeNotifier {
  VsBotRandomFiveController({
    RandomFiveSessionLoader? loadSession,
    Random? random,
    this.difficulty = VsBotDifficulty.medium,
  }) : _loadSession = loadSession ?? RandomFiveSession.load,
       _random = random ?? Random();

  static const maxTurnsEach = 5;
  static const maxWrongAttempts = 3;
  static const List<int> scoreTable = [0, 1, 2, 4, 6, 8];
  final RandomFiveSessionLoader _loadSession;
  final Random _random;
  RandomFiveSession? session;
  List<FiveRound> _rounds = const [];
  final List<FiveRoundResult> _history = [];
  final Set<int> _usedPlayerIds = {};
  final Set<int> _botUsedPlayerIds = {};
  List<FiveRoundResult> get history => List.unmodifiable(_history);
  Set<int> get usedPlayerIds => Set.unmodifiable(_usedPlayerIds);
  List<Player> suggestions = const [];
  FiveMatchPhase phase = FiveMatchPhase.loading;
  VsBotRandomFiveTurn turn = VsBotRandomFiveTurn.user;
  VsBotDifficulty difficulty;
  int roundIndex = 0;
  int wrongAttempts = 0;
  int get wrongLeft => max(0, maxWrongAttempts - wrongAttempts);
  int get roundNumber => roundIndex + 1;
  FiveRound? get board => _rounds.isEmpty ? null : _rounds[roundIndex];
  List<Club> get clubs => board?.clubs ?? const [];
  FiveMove? userMove, botMove, _lockedBotMove;
  List<FiveMove> get currentBestAnswers =>
      phase == FiveMatchPhase.roundResult && _history.isNotEmpty
          ? _history.last.bestAnswers
          : const [];
  bool get botReady =>
      _lockedBotMove != null &&
      phase == FiveMatchPhase.playing &&
      turn == VsBotRandomFiveTurn.user;
  String? feedback;
  bool feedbackSuccess = true;
  int _generation = 0;
  bool _disposed = false;

  int get userScore =>
      _history.fold<int>(0, (s, e) => s + e.user.score) +
      (phase == FiveMatchPhase.roundResult || phase == FiveMatchPhase.finished
          ? 0
          : userMove?.score ?? 0);
  int get botScore => _history.fold(0, (s, e) => s + e.bot.score);
  bool get isInMatch =>
      phase == FiveMatchPhase.playing ||
      phase == FiveMatchPhase.paused ||
      phase == FiveMatchPhase.roundResult;
  bool get canAnswer =>
      !_disposed &&
      phase == FiveMatchPhase.playing &&
      turn == VsBotRandomFiveTurn.user;

  Future<void> initialize() async {
    if (_disposed) return;
    final generation = ++_generation;
    phase = FiveMatchPhase.loading;
    session = null;
    _rounds = const [];
    _history.clear();
    _usedPlayerIds.clear();
    _botUsedPlayerIds.clear();
    suggestions = const [];
    roundIndex = 0;
    wrongAttempts = 0;
    userMove = botMove = _lockedBotMove = null;
    feedback = null;
    feedbackSuccess = true;
    turn = VsBotRandomFiveTurn.user;
    notifyListeners();
    try {
      final loaded = await _loadSession();
      if (_disposed || generation != _generation) return;
      final rounds = <FiveRound>[];
      final usedClubs = <int>{};
      for (var i = 0; i < maxTurnsEach; i++) {
        final round = loaded.createRound(
          random: _random,
          previous: Set<int>.of(usedClubs),
        );
        rounds.add(round);
        usedClubs.addAll(round.clubs.map((c) => c.id));
        // Yield between boards so loading and disposal remain responsive.
        await Future<void>.delayed(Duration.zero);
        if (_disposed || generation != _generation) return;
      }
      session = loaded;
      _rounds = List.unmodifiable(rounds);
      phase = FiveMatchPhase.ready;
    } catch (error, stack) {
      if (_disposed || generation != _generation) return;
      phase = FiveMatchPhase.error;
      feedback = 'Kulüpler hazırlanamadı. Yeniden deneyebilirsin.';
      if (kDebugMode) debugPrint('[RandomFive] $error\n$stack');
    }
    notifyListeners();
  }

  void setDifficulty(VsBotDifficulty value) {
    if (_disposed || phase != FiveMatchPhase.ready) return;
    difficulty = value;
    notifyListeners();
  }

  void begin() {
    if (_disposed || phase != FiveMatchPhase.ready) return;
    phase = FiveMatchPhase.playing;
    wrongAttempts = 0;
    _lockBotMove();
    notifyListeners();
  }

  void updateSuggestions(String query) {
    if (!canAnswer) return;
    suggestions = SearchService.suggestions(
      players: session!.players,
      query: query,
      excludedPlayerIds: _usedPlayerIds,
      useGlobalIndex: false,
    );
    feedback = null;
    notifyListeners();
  }

  bool submitGuess(String answer) {
    if (!canAnswer || answer.trim().isEmpty) return false;
    final resolved = SearchService.resolve(
      players: session!.players,
      answer: answer,
    );
    if (!resolved.isFound) {
      suggestions = resolved.status == ResolveStatus.ambiguous
          ? resolved.candidates
          : const [];
      _reject(
        resolved.status == ResolveStatus.ambiguous
            ? 'Birden fazla oyuncu var. Listeden seç.'
            : 'Oyuncu bulunamadı. Adını düzenleyebilirsin.',
      );
      return false;
    }
    return submitPlayer(resolved.player!);
  }

  bool submitPlayer(Player player) {
    if (!canAnswer) return false;
    final canonical = session!.playersById[player.id];
    if (canonical == null) {
      _reject('Bu oyuncu cevap havuzunda bulunamadı.');
      return false;
    }
    if (_usedPlayerIds.contains(canonical.id)) {
      _reject('Bu oyuncu bu maçta zaten kullanıldı. Başka bir isim seç.');
      return false;
    }
    final matched = board!.matchedClubs(canonical.id);
    if (matched.isEmpty) {
      wrongAttempts++;
      if (wrongAttempts < maxWrongAttempts) {
        _reject(
          '${canonical.name} bu beş kulübe uymuyor. $wrongLeft deneme hakkın kaldı.',
        );
        return false;
      }
      _revealRound(
        FiveMove(),
        feedbackText: 'Üç isim de uymadı; bu tur pas sayıldı.',
      );
      return false;
    }
    _usedPlayerIds.add(canonical.id);
    _revealRound(FiveMove(player: canonical, matchedClubs: matched));
    return true;
  }

  void _reject(String message) {
    feedback = message;
    feedbackSuccess = false;
    notifyListeners();
  }

  bool pass() {
    if (!canAnswer) return false;
    _revealRound(FiveMove());
    return true;
  }

  void _lockBotMove() {
    final currentBoard = board;
    if (currentBoard == null) {
      _lockedBotMove = FiveMove();
      return;
    }
    final (passChance, caps) = switch (difficulty) {
      VsBotDifficulty.easy => (.2, const [1, 2, 2]),
      VsBotDifficulty.medium => (.0, const [2, 2, 2, 2, 3, 3, 3, 3, 4]),
      VsBotDifficulty.hard => (.0, const [5]),
    };
    if (_random.nextDouble() < passChance) {
      _lockedBotMove = FiveMove();
      return;
    }
    final cap = caps[_random.nextInt(caps.length)];
    final candidates = currentBoard.matches.keys
        .where((id) => !_botUsedPlayerIds.contains(id))
        .toList();
    final within = candidates
        .where((id) => currentBoard.matches[id]!.length <= cap)
        .toList();
    if (within.isEmpty) {
      _lockedBotMove = FiveMove();
      return;
    }
    final best = within
        .map((id) => currentBoard.matches[id]!.length)
        .reduce(max);
    final tied = within
        .where((id) => currentBoard.matches[id]!.length == best)
        .toList();
    final id = tied[_random.nextInt(tied.length)];
    _lockedBotMove = FiveMove(
      player: session!.playersById[id]!,
      matchedClubs: currentBoard.matchedClubs(id),
    );
  }

  List<FiveMove> _bestAnswers(FiveRound currentBoard) {
    final entries = currentBoard.matches.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.length.compareTo(a.value.length);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return entries.take(3).map((e) {
      final p = session!.playersById[e.key];
      return p == null
          ? null
          : FiveMove(player: p, matchedClubs: currentBoard.matchedClubs(e.key));
    }).whereType<FiveMove>().toList(growable: false);
  }

  void _revealRound(FiveMove move, {String? feedbackText}) {
    final locked = _lockedBotMove ?? FiveMove();
    _lockedBotMove = null;
    if (locked.player != null) _botUsedPlayerIds.add(locked.player!.id);
    userMove = move;
    botMove = locked;
    suggestions = const [];
    feedback = feedbackText;
    feedbackSuccess = feedbackText == null;
    _history.add(
      FiveRoundResult(
        board: board!,
        user: move,
        bot: locked,
        bestAnswers: _bestAnswers(board!),
      ),
    );
    phase = FiveMatchPhase.roundResult;
    notifyListeners();
  }

  void nextRound() {
    if (_disposed || phase != FiveMatchPhase.roundResult) return;
    if (_history.length == maxTurnsEach) {
      phase = FiveMatchPhase.finished;
      turn = VsBotRandomFiveTurn.gameOver;
    } else {
      roundIndex++;
      wrongAttempts = 0;
      userMove = botMove = null;
      feedback = null;
      suggestions = const [];
      phase = FiveMatchPhase.playing;
      turn = VsBotRandomFiveTurn.user;
      _lockBotMove();
    }
    notifyListeners();
  }

  void pause() {
    if (_disposed || phase != FiveMatchPhase.playing) return;
    phase = FiveMatchPhase.paused;
    notifyListeners();
  }

  void resume() {
    if (_disposed || phase != FiveMatchPhase.paused) return;
    phase = FiveMatchPhase.playing;
    notifyListeners();
  }

  void newMatch() => unawaited(initialize());

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
