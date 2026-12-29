import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../services/bot_duel_data_service.dart';
import '../utils/letter_duel_matcher.dart';
import 'vs_bot_controller.dart' show VsBotDifficulty;

enum VsBotLetterPhase { setup, loading, playing, paused, finished, error }

@immutable
class LetterDifficultyConfig {
  const LetterDifficultyConfig({
    required this.difficulty,
    required this.label,
    required this.pickMs,
    required this.guessMs,
    required this.botMaxRank,
    required this.botMinDelayMs,
    required this.botMaxDelayMs,
    required this.skipChance,
    required this.wrongGuessChance,
    required this.strategicPick,
    required this.summary,
  });

  final VsBotDifficulty difficulty;
  final String label;
  final int pickMs;
  final int guessMs;
  final int botMaxRank;
  final int botMinDelayMs;
  final int botMaxDelayMs;
  final double skipChance;
  final double wrongGuessChance;
  final bool strategicPick;
  final String summary;

  static LetterDifficultyConfig forDifficulty(VsBotDifficulty d) => switch (d) {
    VsBotDifficulty.easy => const LetterDifficultyConfig(
      difficulty: VsBotDifficulty.easy,
      label: 'Kolay',
      pickMs: 10000,
      guessMs: 20000,
      botMaxRank: 1500,
      botMinDelayMs: 9000,
      botMaxDelayMs: 17000,
      skipChance: 0.35,
      wrongGuessChance: 0.35,
      strategicPick: false,
      summary: '10 sn seçim / 20 sn tahmin · rahat bot (ilk 1.500)',
    ),
    VsBotDifficulty.medium => const LetterDifficultyConfig(
      difficulty: VsBotDifficulty.medium,
      label: 'Orta',
      pickMs: 8000,
      guessMs: 15000,
      botMaxRank: 3500,
      botMinDelayMs: 6000,
      botMaxDelayMs: 12000,
      skipChance: 0.22,
      wrongGuessChance: 0.0,
      strategicPick: false,
      summary: '8 sn seçim / 15 sn tahmin · dengeli bot (ilk 3.500)',
    ),
    VsBotDifficulty.hard => const LetterDifficultyConfig(
      difficulty: VsBotDifficulty.hard,
      label: 'Zor',
      pickMs: 7000,
      guessMs: 12000,
      botMaxRank: 5000,
      botMinDelayMs: 3500,
      botMaxDelayMs: 8000,
      skipChance: 0.10,
      wrongGuessChance: 0.0,
      strategicPick: true,
      summary: '7 sn seçim / 12 sn tahmin · sert bot (ilk 5.000, zor harf)',
    ),
  };
}

class _LetterRoundRecord {
  _LetterRoundRecord({
    required this.round,
    required this.myLetter,
    required this.botLetter,
    required this.winnerUid,
    required this.draw,
    this.elapsedMs,
    this.player,
    this.examples = const [],
  });

  final int round;
  final String myLetter;
  final String botLetter;
  final String? winnerUid;
  final bool draw;
  final int? elapsedMs;
  BotLetterPlayer? player;
  List<BotLetterPlayer> examples;

  Map<String, dynamic> toMap() => {
    'round': round,
    'myLetter': myLetter,
    'opponentLetter': botLetter,
    'winnerUid': winnerUid,
    'draw': draw,
    'elapsedMs': elapsedMs,
    'elapsedSeconds': elapsedMs == null
        ? null
        : double.parse((elapsedMs! / 1000.0).toStringAsFixed(1)),
    'player': player?.toCardMap(),
    'examples': [for (final ex in examples) ex.toCardMap()],
  };
}

/// Offline solo Harf Düellosu controller (first to 3 wins, max 7 rounds).
class VsBotLetterDuelController extends ChangeNotifier {
  VsBotLetterDuelController({
    BotDuelDataSource? dataSource,
    math.Random? random,
    int Function()? nowMs,
    this.useTimers = true,
    VsBotDifficulty initialDifficulty = VsBotDifficulty.medium,
  }) : _dataSource = dataSource ?? V4BotDuelDataSource.instance,
       _random = random ?? math.Random(),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _difficulty = initialDifficulty;

  static const int targetWins = 3;
  static const int maxRounds = 7;
  static const int revealMs = 2500;
  static const int wrongThrottleMs = 500;
  static const int maxPauses = 2;
  static const String userUid = 'user';
  static const String botUid = 'bot';
  static const String botName = 'Linkball Bot';

  final BotDuelDataSource _dataSource;
  final math.Random _random;
  final int Function() _nowMs;
  final bool useTimers;

  Timer? _timer;
  bool _disposed = false;

  VsBotDifficulty _difficulty;
  VsBotLetterPhase _phase = VsBotLetterPhase.setup;
  String _subPhase = 'pick';

  final Map<int, BotLetterPlayer> _byId = {};
  final Map<String, List<int>> _allByPair = {};
  final Map<String, List<int>> _popularByPair = {};
  List<String> _alphabet = const [];
  List<({List<String> user, List<String> bot})> _boards = const [];

  int _round = 0;
  int _myScore = 0;
  int _botScore = 0;
  int _myWrong = 0;
  int _botWrong = 0;
  final Set<int> _usedIds = {};
  final List<_LetterRoundRecord> _rounds = [];
  _LetterRoundRecord? _currentReveal;

  String? _myLetter;
  String? _botLetter;
  bool _myPicked = false;
  bool _botPicked = false;

  int _phaseStartsAtMs = 0;
  int _phaseDeadlineMs = 0;
  int _phaseTotalMs = 8000;
  int? _botPickAtMs;
  int? _botAnswerAtMs;
  int? _botWrongAtMs;
  int _lastSubmitMs = -10000;

  int _pausesLeft = maxPauses;
  int _pausedPhaseRemainingMs = 0;
  int? _pausedBotPickRemainingMs;
  int? _pausedBotAnswerRemainingMs;
  int? _pausedBotWrongRemainingMs;
  int _lastShownSeconds = -1;

  String? _feedback;
  String? _liveNotice;
  String? _error;

  VsBotDifficulty get difficulty => _difficulty;
  LetterDifficultyConfig get config =>
      LetterDifficultyConfig.forDifficulty(_difficulty);
  VsBotLetterPhase get phase => _phase;
  String get subPhase => _subPhase;
  bool get isInMatch =>
      _phase == VsBotLetterPhase.playing || _phase == VsBotLetterPhase.paused;
  int get round => _round;
  int get myScore => _myScore;
  int get botScore => _botScore;
  int get myWrong => _myWrong;
  int get botWrong => _botWrong;
  int get pausesLeft => _pausesLeft;
  String? get myLetter => _myLetter;
  String? get botLetter => _botLetter;
  bool get myPicked => _myPicked;
  bool get botPicked => _botPicked;
  String? get feedback => _feedback;
  String? get liveNotice => _liveNotice;
  String? get error => _error;
  Set<int> get usedPlayerIds => Set.unmodifiable(_usedIds);
  List<String> get currentMyBoard =>
      _round < _boards.length ? _boards[_round].user : const [];
  List<String> get currentBotBoard =>
      _round < _boards.length ? _boards[_round].bot : const [];

  int get totalSeconds => (_phaseTotalMs / 1000).round().clamp(1, 999);

  int get secondsLeft {
    if (_phase == VsBotLetterPhase.paused) {
      return ((_pausedPhaseRemainingMs + 999) ~/ 1000).clamp(0, 999);
    }
    if (_phase != VsBotLetterPhase.playing) return 0;
    final left = _phaseDeadlineMs - _nowMs();
    if (left <= 0) return 0;
    return ((left + 999) ~/ 1000).clamp(0, 999);
  }

  /// Tie-break: score -> total elapsed time of won rounds -> fewer wrongs -> draw.
  String? get winnerUid {
    if (_myScore != _botScore) return _myScore > _botScore ? userUid : botUid;
    final myWins = _rounds.where((r) => r.winnerUid == userUid).toList();
    final botWins = _rounds.where((r) => r.winnerUid == botUid).toList();
    if (myWins.length != botWins.length) {
      return myWins.length > botWins.length ? userUid : botUid;
    }
    if (myWins.isNotEmpty) {
      final myMs = myWins.fold<int>(
        0,
        (s, r) => s + (r.elapsedMs ?? config.guessMs),
      );
      final botMs = botWins.fold<int>(
        0,
        (s, r) => s + (r.elapsedMs ?? config.guessMs),
      );
      if (myMs != botMs) return myMs < botMs ? userUid : botUid;
    }
    if (_myWrong != _botWrong) return _myWrong < _botWrong ? userUid : botUid;
    return null;
  }

  String? get tieBreakReason {
    if (_myScore != _botScore || _phase != VsBotLetterPhase.finished) return null;
    final w = winnerUid;
    if (w == null) return 'Tüm ölçütler eşit · beraberlik.';
    final myWins = _rounds.where((r) => r.winnerUid == userUid).toList();
    final botWins = _rounds.where((r) => r.winnerUid == botUid).toList();
    final myMs = myWins.fold<int>(0, (s, r) => s + (r.elapsedMs ?? config.guessMs));
    final botMs = botWins.fold<int>(0, (s, r) => s + (r.elapsedMs ?? config.guessMs));
    if (myMs != botMs) {
      return 'Eşit skor — toplam cevap hızı daha iyi olan kazandı.';
    }
    return 'Eşit skor — daha az yanlış deneyen kazandı.';
  }

  Map<String, dynamic> get roomSnapshot {
    final inPick = _subPhase == 'pick' && _phase != VsBotLetterPhase.finished;
    return {
      'mode': 'letter_duel',
      'phase': _subPhase,
      'round': _round,
      'targetWins': targetWins,
      'myBoard': currentMyBoard,
      'myLetter': _myLetter,
      'myPicked': _myPicked,
      'opponentReady': _botPicked,
      'opponentPicked': _botPicked,
      if (!inPick && _myLetter != null && _botLetter != null)
        'pair': [_myLetter!, _botLetter!],
      if (!inPick && _botLetter != null) 'opponentLetter': _botLetter,
      'phaseTotalMs': _phaseTotalMs,
      'rounds': [for (final r in _rounds) r.toMap()],
      'currentReveal': _currentReveal?.toMap(),
    };
  }

  void setDifficulty(VsBotDifficulty d) {
    if (isInMatch || _phase == VsBotLetterPhase.loading) return;
    if (_difficulty == d) return;
    _difficulty = d;
    _notify();
  }

  void resetToSetup() {
    _stopTimer();
    _phase = VsBotLetterPhase.setup;
    _feedback = null;
    _liveNotice = null;
    _error = null;
    _notify();
  }

  void _buildIndex(List<BotLetterPlayer> pool) {
    _byId.clear();
    _allByPair.clear();
    _popularByPair.clear();
    final alpha = <String>{};

    for (final p in pool) {
      final pairs = letterPlayerPairs(p.name, p.aliases);
      if (pairs.isEmpty) continue;
      _byId[p.id] = p;
      final isPopular = p.rank <= 3500 || p.rating >= 72;
      for (final k in pairs) {
        (_allByPair[k] ??= []).add(p.id);
        if (isPopular) {
          (_popularByPair[k] ??= []).add(p.id);
          if (k.length == 2) {
            alpha.add(k[0]);
            alpha.add(k[1]);
          }
        }
      }
    }
    int byRank(int a, int b) {
      final ra = _byId[a]!.rank;
      final rb = _byId[b]!.rank;
      if (ra != rb) return ra.compareTo(rb);
      return a.compareTo(b);
    }

    for (final list in _allByPair.values) {
      list.sort(byRank);
    }
    for (final list in _popularByPair.values) {
      list.sort(byRank);
    }
    _alphabet = alpha.toList()..sort();
  }

  Future<void> startMatch([VsBotDifficulty? overrideDifficulty]) async {
    if (overrideDifficulty != null) _difficulty = overrideDifficulty;
    _stopTimer();
    _phase = VsBotLetterPhase.loading;
    _error = null;
    _feedback = null;
    _liveNotice = null;
    _notify();

    try {
      final pool = await _dataSource.loadLetterPool();
      if (_disposed) return;
      _buildIndex(pool);
      final generated = <({List<String> user, List<String> bot})>[];
      for (var i = 0; i < maxRounds; i++) {
        final b = buildLetterBoards(
          popularByPair: _popularByPair,
          alphabet: _alphabet,
          usedIds: const {},
          random: _random,
        );
        if (b != null) generated.add(b);
      }
      if (generated.isEmpty) {
        _phase = VsBotLetterPhase.error;
        _error = 'Harf düellosu tahtası oluşturulamadı.';
        _notify();
        return;
      }
      _boards = generated;
      _round = 0;
      _myScore = 0;
      _botScore = 0;
      _myWrong = 0;
      _botWrong = 0;
      _usedIds.clear();
      _rounds.clear();
      _currentReveal = null;
      _pausesLeft = maxPauses;
      _lastSubmitMs = -10000;
      _phase = VsBotLetterPhase.playing;
      _openPickRound(_nowMs());
      _startTimer();
      _notify();
    } catch (_) {
      if (_disposed) return;
      _phase = VsBotLetterPhase.error;
      _error = 'Yerel futbolcu verisi okunamadı. Tekrar deneyebilirsin.';
      _notify();
    }
  }

  void _openPickRound(int now) {
    _subPhase = 'pick';
    _myLetter = null;
    _botLetter = null;
    _myPicked = false;
    _botPicked = false;
    _currentReveal = null;
    _feedback = null;
    _phaseStartsAtMs = now;
    _phaseTotalMs = config.pickMs;
    _phaseDeadlineMs = now + _phaseTotalMs;
    _botAnswerAtMs = null;
    _botWrongAtMs = null;
    _botPickAtMs = now + 1200 + _random.nextInt(1601);
    _lastShownSeconds = secondsLeft;
  }

  bool pickLetter(String rawLetter) {
    if (_phase != VsBotLetterPhase.playing || _subPhase != 'pick') return false;
    if (_myPicked) return false;
    final letter = rawLetter.trim().toUpperCase();
    if (!currentMyBoard.contains(letter)) {
      _feedback = 'Tahtandaki 6 harften birini seç.';
      _notify();
      return false;
    }
    _myLetter = letter;
    _myPicked = true;
    _feedback = null;
    if (_botPicked) {
      _enterGuessPhase(_nowMs());
    }
    _notify();
    return true;
  }

  String _chooseBotLetter() {
    final botBoard = currentBotBoard;
    if (!config.strategicPick) {
      return botBoard[_random.nextInt(botBoard.length)];
    }
    final userBoard = currentMyBoard;
    final scored = <(String letter, double avgEasy)>[];
    for (final b in botBoard) {
      var easySum = 0;
      var playable = 0;
      for (final a in userBoard) {
        final ids = _allByPair[letterPairKey(a, b)] ?? const [];
        final unused = ids.where((id) => !_usedIds.contains(id));
        if (unused.any((id) => (_byId[id]?.rank ?? 999999) <= config.botMaxRank)) {
          playable++;
        }
        easySum += unused.where((id) => (_byId[id]?.rank ?? 999999) <= 1500).length;
      }
      if (playable > 0) {
        scored.add((b, easySum / math.max(1, userBoard.length)));
      }
    }
    if (scored.isEmpty) {
      return botBoard[_random.nextInt(botBoard.length)];
    }
    scored.sort((x, y) => x.$2.compareTo(y.$2));
    final pickPool = scored.take(math.min(2, scored.length)).toList();
    return pickPool[_random.nextInt(pickPool.length)].$1;
  }

  void _enterGuessPhase(int now) {
    _subPhase = 'guess';
    _phaseStartsAtMs = now;
    _phaseTotalMs = config.guessMs;
    _phaseDeadlineMs = now + _phaseTotalMs;
    _botPickAtMs = null;
    _feedback = null;
    _liveNotice = 'Harfler açıldı: $_myLetter × $_botLetter';
    _planBotGuess(now);
    _lastShownSeconds = secondsLeft;
  }

  void _planBotGuess(int now) {
    final cfg = config;
    final skip = _random.nextDouble() < cfg.skipChance;
    final span = math.max(1, cfg.botMaxDelayMs - cfg.botMinDelayMs);
    final answerDelay = cfg.botMinDelayMs + _random.nextInt(span + 1);

    if (cfg.wrongGuessChance > 0 && _random.nextDouble() < cfg.wrongGuessChance) {
      final wrongDelay = math.min(
        math.max(2500, answerDelay - 2500),
        cfg.guessMs - 3000,
      );
      if (wrongDelay > 1000) {
        _botWrongAtMs = now + wrongDelay;
      } else {
        _botWrongAtMs = null;
      }
    } else {
      _botWrongAtMs = null;
    }

    _botAnswerAtMs = skip ? null : (now + answerDelay);
  }

  List<BotLetterPlayer> _unusedCandidates(String a, String b, {int? maxRank}) {
    final ids = _allByPair[letterPairKey(a, b)] ?? const [];
    final out = <BotLetterPlayer>[];
    for (final id in ids) {
      if (_usedIds.contains(id)) continue;
      final p = _byId[id];
      if (p == null) continue;
      if (maxRank != null && p.rank > maxRank) continue;
      out.add(p);
    }
    return out;
  }

  Future<List<BotLetterPlayer>> searchPlayers(String query) =>
      _dataSource.searchLetterPlayers(query);

  Future<bool> submitPlayer(BotLetterPlayer player) async {
    if (_phase != VsBotLetterPhase.playing || _subPhase != 'guess') return false;
    final now = _nowMs();
    if (now >= _phaseDeadlineMs) {
      _feedback = 'Bu elin süresi doldu.';
      _notify();
      return false;
    }
    if (now - _lastSubmitMs < wrongThrottleMs) {
      _feedback = 'Çok hızlı deneme; kısa bekle.';
      _notify();
      return false;
    }
    if (_usedIds.contains(player.id)) {
      _feedback = 'Bu futbolcu önceki ellerde kullanıldı; başka bir isim dene.';
      _notify();
      return false;
    }

    _lastSubmitMs = now;
    final pairs = letterPlayerPairs(player.name, player.aliases);
    final targetKey = letterPairKey(_myLetter!, _botLetter!);
    if (!pairs.contains(targetKey)) {
      _myWrong += 1;
      _feedback = pairs.isEmpty
          ? 'Bu futbolcu tek kelimelik adla kayıtlı; ad ve soyadı olan bir isim seç.'
          : '${player.name}, $_myLetter × $_botLetter baş harfleriyle eşleşmiyor.';
      _notify();
      return false;
    }

    final elapsedMs = math.max(0, now - _phaseStartsAtMs);
    _usedIds.add(player.id);
    _myScore += 1;
    _feedback = null;
    _botAnswerAtMs = null;
    _botWrongAtMs = null;

    final record = _LetterRoundRecord(
      round: _round,
      myLetter: _myLetter!,
      botLetter: _botLetter!,
      winnerUid: userUid,
      draw: false,
      elapsedMs: elapsedMs,
      player: player,
    );
    _enterReveal(record, now);
    _notify();

    // Hydrate club badge asynchronously if missing.
    unawaited(_hydrateRecordPlayer(record, player.id));
    return true;
  }

  Future<void> _hydrateRecordPlayer(_LetterRoundRecord record, int id) async {
    final full = await _dataSource.hydrateLetterPlayer(id);
    if (_disposed || full == null) return;
    record.player = full;
    _notify();
  }

  Future<void> _hydrateExamples(
    _LetterRoundRecord record,
    List<int> ids,
  ) async {
    final hydrated = <BotLetterPlayer>[];
    for (final id in ids) {
      final full = await _dataSource.hydrateLetterPlayer(id);
      if (full != null) hydrated.add(full);
    }
    if (_disposed || hydrated.isEmpty) return;
    record.examples = hydrated;
    _notify();
  }

  void _enterReveal(_LetterRoundRecord record, int closedAt) {
    _rounds.add(record);
    _currentReveal = record;
    _subPhase = 'reveal';
    _phaseStartsAtMs = closedAt;
    _phaseTotalMs = revealMs;
    _phaseDeadlineMs = closedAt + revealMs;
    _botPickAtMs = null;
    _botAnswerAtMs = null;
    _botWrongAtMs = null;
    _lastShownSeconds = secondsLeft;

    if (_myScore >= targetWins ||
        _botScore >= targetWins ||
        _round >= maxRounds - 1) {
      _finishMatch();
    }
  }

  void skipReveal() {
    if (_phase != VsBotLetterPhase.playing || _subPhase != 'reveal') return;
    _advanceToNextRound(_nowMs());
    _notify();
  }

  void _advanceToNextRound(int now) {
    _round += 1;
    if (_round >= _boards.length) {
      final extra = buildLetterBoards(
        popularByPair: _popularByPair,
        alphabet: _alphabet,
        usedIds: _usedIds,
        random: _random,
      );
      if (extra == null) {
        _finishMatch();
        return;
      }
      _boards = [..._boards, extra];
    }
    _openPickRound(now);
  }

  bool pause() {
    if (_phase != VsBotLetterPhase.playing || _pausesLeft <= 0) return false;
    final now = _nowMs();
    _pausesLeft -= 1;
    _pausedPhaseRemainingMs = math.max(0, _phaseDeadlineMs - now);
    _pausedBotPickRemainingMs =
        _botPickAtMs == null ? null : math.max(0, _botPickAtMs! - now);
    _pausedBotAnswerRemainingMs =
        _botAnswerAtMs == null ? null : math.max(0, _botAnswerAtMs! - now);
    _pausedBotWrongRemainingMs =
        _botWrongAtMs == null ? null : math.max(0, _botWrongAtMs! - now);
    _phase = VsBotLetterPhase.paused;
    _notify();
    return true;
  }

  bool resume() {
    if (_phase != VsBotLetterPhase.paused) return false;
    final now = _nowMs();
    _phaseDeadlineMs = now + _pausedPhaseRemainingMs;
    _botPickAtMs =
        _pausedBotPickRemainingMs == null ? null : now + _pausedBotPickRemainingMs!;
    _botAnswerAtMs = _pausedBotAnswerRemainingMs == null
        ? null
        : now + _pausedBotAnswerRemainingMs!;
    _botWrongAtMs =
        _pausedBotWrongRemainingMs == null ? null : now + _pausedBotWrongRemainingMs!;
    _phase = VsBotLetterPhase.playing;
    _lastShownSeconds = secondsLeft;
    _notify();
    return true;
  }

  void step(int now) {
    if (_phase != VsBotLetterPhase.playing) return;
    var changed = false;

    if (_subPhase == 'pick') {
      if (!_botPicked && _botPickAtMs != null && now >= _botPickAtMs!) {
        _botLetter = _chooseBotLetter();
        _botPicked = true;
        _botPickAtMs = null;
        if (_myPicked) _enterGuessPhase(now);
        changed = true;
      }
      if (_subPhase == 'pick' && now >= _phaseDeadlineMs) {
        if (!_myPicked) {
          final board = currentMyBoard;
          _myLetter = board[_random.nextInt(board.length)];
          _myPicked = true;
        }
        if (!_botPicked) {
          _botLetter = _chooseBotLetter();
          _botPicked = true;
        }
        _enterGuessPhase(_phaseDeadlineMs);
        changed = true;
      }
    } else if (_subPhase == 'guess') {
      if (_botWrongAtMs != null && now >= _botWrongAtMs! && now < _phaseDeadlineMs) {
        _botWrongAtMs = null;
        _botWrong += 1;
        _liveNotice = '$botName yanlış tahmin yaptı!';
        changed = true;
      }
      if (_botAnswerAtMs != null && now >= _botAnswerAtMs! && now < _phaseDeadlineMs) {
        final candidates = _unusedCandidates(
          _myLetter!,
          _botLetter!,
          maxRank: config.botMaxRank,
        );
        if (candidates.isNotEmpty) {
          final pool = candidates.take(12).toList();
          final chosen = pool[_random.nextInt(pool.length)];
          final elapsedMs = math.max(0, now - _phaseStartsAtMs);
          _usedIds.add(chosen.id);
          _botScore += 1;
          final record = _LetterRoundRecord(
            round: _round,
            myLetter: _myLetter!,
            botLetter: _botLetter!,
            winnerUid: botUid,
            draw: false,
            elapsedMs: elapsedMs,
            player: chosen,
          );
          _liveNotice = '$botName buldu: ${chosen.name}!';
          _enterReveal(record, now);
          unawaited(_hydrateRecordPlayer(record, chosen.id));
          changed = true;
        } else {
          _botAnswerAtMs = null;
        }
      }
      if (_subPhase == 'guess' && now >= _phaseDeadlineMs) {
        final examples = _unusedCandidates(_myLetter!, _botLetter!).take(2).toList();
        final record = _LetterRoundRecord(
          round: _round,
          myLetter: _myLetter!,
          botLetter: _botLetter!,
          winnerUid: null,
          draw: true,
          examples: examples,
        );
        _liveNotice = 'Süre doldu · berabere.';
        _enterReveal(record, _phaseDeadlineMs);
        if (examples.isNotEmpty) {
          unawaited(
            _hydrateExamples(record, [for (final ex in examples) ex.id]),
          );
        }
        changed = true;
      }
    } else if (_subPhase == 'reveal' && now >= _phaseDeadlineMs) {
      _advanceToNextRound(_phaseDeadlineMs);
      changed = true;
    }

    final sec = secondsLeft;
    if (sec != _lastShownSeconds) {
      _lastShownSeconds = sec;
      changed = true;
    }
    if (changed) _notify();
  }

  void _finishMatch() {
    _stopTimer();
    _phase = VsBotLetterPhase.finished;
  }

  void _startTimer() {
    _stopTimer();
    if (!useTimers) return;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_disposed && _phase == VsBotLetterPhase.playing) {
        step(_nowMs());
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimer();
    super.dispose();
  }
}
