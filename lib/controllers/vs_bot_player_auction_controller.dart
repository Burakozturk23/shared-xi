import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../services/bot_duel_data_service.dart';
import 'vs_bot_controller.dart' show VsBotDifficulty;

enum VsBotAuctionPhase { setup, loading, playing, paused, finished, error }

@immutable
class AuctionDifficultyConfig {
  const AuctionDifficultyConfig({
    required this.difficulty,
    required this.label,
    required this.openWindowMs,
    required this.valuationNoise,
    required this.bluffChance,
    required this.minDelayMs,
    required this.maxDelayMs,
    required this.readsRivalPressure,
    required this.summary,
  });

  final VsBotDifficulty difficulty;
  final String label;
  final int openWindowMs;
  final double valuationNoise;
  final double bluffChance;
  final int minDelayMs;
  final int maxDelayMs;
  final bool readsRivalPressure;
  final String summary;

  static AuctionDifficultyConfig forDifficulty(VsBotDifficulty d) => switch (d) {
    VsBotDifficulty.easy => const AuctionDifficultyConfig(
      difficulty: VsBotDifficulty.easy,
      label: 'Kolay',
      openWindowMs: 10000,
      valuationNoise: 4.0,
      bluffChance: 0.10,
      minDelayMs: 2500,
      maxDelayMs: 4500,
      readsRivalPressure: false,
      summary: '10 sn teklif · rahat bot (±4 sapma, %10 blöf)',
    ),
    VsBotDifficulty.medium => const AuctionDifficultyConfig(
      difficulty: VsBotDifficulty.medium,
      label: 'Orta',
      openWindowMs: 8000,
      valuationNoise: 2.0,
      bluffChance: 0.20,
      minDelayMs: 1500,
      maxDelayMs: 3000,
      readsRivalPressure: false,
      summary: '8 sn teklif · dengeli bot (±2 sapma, %20 blöf)',
    ),
    VsBotDifficulty.hard => const AuctionDifficultyConfig(
      difficulty: VsBotDifficulty.hard,
      label: 'Zor',
      openWindowMs: 7000,
      valuationNoise: 0.8,
      bluffChance: 0.25,
      minDelayMs: 800,
      maxDelayMs: 1800,
      readsRivalPressure: true,
      summary: '7 sn teklif · taktiksel bot (±0.8 sapma, bütçe baskısı)',
    ),
  };
}

class _AuctionSquadEntry {
  const _AuctionSquadEntry({
    required this.candidate,
    required this.price,
    required this.lot,
  });

  final BotAuctionCandidate candidate;
  final int price;
  final int lot;

  Map<String, dynamic> toMap({required bool revealValue}) => {
    'player': candidate.toCardMap(revealValue: revealValue),
    'price': price,
    'lot': lot,
  };
}

class _AuctionLotOutcome {
  const _AuctionLotOutcome({
    required this.lot,
    required this.candidate,
    required this.winnerUid,
    required this.price,
    required this.unsold,
    required this.auto,
  });

  final int lot;
  final BotAuctionCandidate candidate;
  final String? winnerUid;
  final int price;
  final bool unsold;
  final bool auto;

  Map<String, dynamic> toMap({required bool revealValue}) => {
    'lot': lot,
    'playerId': '${candidate.id}',
    'player': candidate.toCardMap(revealValue: revealValue),
    'winnerUid': winnerUid,
    'price': price,
    'unsold': unsold,
    if (auto) 'auto': true,
  };
}

/// Offline solo Açık Artırma controller (20 budget, 14 tiered players, 5-player squad).
class VsBotPlayerAuctionController extends ChangeNotifier {
  VsBotPlayerAuctionController({
    BotDuelDataSource? dataSource,
    math.Random? random,
    int Function()? nowMs,
    this.useTimers = true,
    VsBotDifficulty initialDifficulty = VsBotDifficulty.medium,
  }) : _dataSource = dataSource ?? V4BotDuelDataSource.instance,
       _random = random ?? math.Random(),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _difficulty = initialDifficulty;

  static const int budgetStart = 20;
  static const int squadTarget = 5;
  static const int deckSize = 14;
  static const List<int> tierCounts = [4, 5, 5];
  static const int minExtensionMs = 5000;
  static const int soldBannerMs = 1800;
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
  VsBotAuctionPhase _phase = VsBotAuctionPhase.setup;
  String _subPhase = 'bid';
  List<BotAuctionCandidate> _deck = const [];
  int _lotIndex = 0;

  int _myBudget = budgetStart;
  int _botBudget = budgetStart;
  final List<_AuctionSquadEntry> _mySquad = [];
  final List<_AuctionSquadEntry> _botSquad = [];
  final List<_AuctionLotOutcome> _history = [];
  _AuctionLotOutcome? _lastOutcome;

  int _highBid = 0;
  String? _highBidder;
  int? _myBid;
  int? _botBid;
  bool _myPassed = false;
  bool _botPassed = false;

  int _phaseDeadlineMs = 0;
  int _phaseTotalMs = 8000;
  int? _nextBotAtMs;
  int _pausesLeft = maxPauses;
  int _pausedPhaseRemainingMs = 0;
  int? _pausedBotRemainingMs;
  int _lastShownSeconds = -1;

  double _lotNoise = 0.0;
  double _lotBluffRoll = 1.0;
  bool _lotBluffExtra = false;
  bool _lotJumpRoll = false;
  bool _lotPressureRoll = false;

  String? _feedback;
  String? _liveNotice;
  String? _error;

  VsBotDifficulty get difficulty => _difficulty;
  AuctionDifficultyConfig get config =>
      AuctionDifficultyConfig.forDifficulty(_difficulty);
  VsBotAuctionPhase get phase => _phase;
  String get subPhase => _subPhase;
  bool get isInMatch =>
      _phase == VsBotAuctionPhase.playing || _phase == VsBotAuctionPhase.paused;
  int get lotIndex => _lotIndex;
  int get totalLots => _deck.isEmpty ? deckSize : _deck.length;
  int get myBudget => _myBudget;
  int get botBudget => _botBudget;
  int get pausesLeft => _pausesLeft;
  int get highBid => _highBid;
  String? get highBidder => _highBidder;
  bool get myPassed => _myPassed;
  bool get botPassed => _botPassed;
  String? get feedback => _feedback;
  String? get liveNotice => _liveNotice;
  String? get error => _error;
  List<BotAuctionCandidate> get deck => List.unmodifiable(_deck);
  int get mySquadLength => _mySquad.length;
  int get botSquadLength => _botSquad.length;

  int get totalSeconds => (_phaseTotalMs / 1000).round().clamp(1, 999);

  int get secondsLeft {
    if (_phase == VsBotAuctionPhase.paused) {
      return ((_pausedPhaseRemainingMs + 999) ~/ 1000).clamp(0, 999);
    }
    if (_phase != VsBotAuctionPhase.playing) return 0;
    final left = _phaseDeadlineMs - _nowMs();
    if (left <= 0) return 0;
    return ((left + 999) ~/ 1000).clamp(0, 999);
  }

  int get myTotalValue =>
      _mySquad.fold<int>(0, (sum, e) => sum + e.candidate.value);
  int get botTotalValue =>
      _botSquad.fold<int>(0, (sum, e) => sum + e.candidate.value);

  bool get budgetTieBreak =>
      myTotalValue == botTotalValue && _myBudget != _botBudget;

  String? get winnerUid {
    if (myTotalValue != botTotalValue) {
      return myTotalValue > botTotalValue ? userUid : botUid;
    }
    if (_myBudget != _botBudget) {
      return _myBudget > _botBudget ? userUid : botUid;
    }
    return null;
  }

  int remainingSlots(String uid) {
    final len = uid == userUid ? _mySquad.length : _botSquad.length;
    return math.max(0, squadTarget - len);
  }

  int maxBidFor(String uid) {
    final rem = remainingSlots(uid);
    if (rem <= 0) return 0;
    final budget = uid == userUid ? _myBudget : _botBudget;
    return math.max(0, budget - (rem - 1));
  }

  int get minBid => math.max(1, _highBid + 1);

  bool mustBidFor(String uid) {
    if (_subPhase != 'bid' || _phase != VsBotAuctionPhase.playing) return false;
    final other = uid == userUid ? botUid : userUid;
    final remainingLots = math.max(0, totalLots - _lotIndex);
    final needMe = remainingSlots(uid);
    final needOther = remainingSlots(other);
    if (needMe <= 0) return false;
    if (remainingLots <= needMe) return true;
    if (needOther > 0 && needMe + needOther >= remainingLots && _highBidder == null) {
      return true;
    }
    return false;
  }

  bool canPassFor(String uid) {
    if (_subPhase != 'bid' || _phase != VsBotAuctionPhase.playing) return false;
    final passed = uid == userUid ? _myPassed : _botPassed;
    if (passed || remainingSlots(uid) <= 0 || _highBidder == uid) return false;
    if (minBid > maxBidFor(uid)) return true;
    return !mustBidFor(uid);
  }

  bool canBidFor(String uid) {
    if (_subPhase != 'bid' || _phase != VsBotAuctionPhase.playing) return false;
    final passed = uid == userUid ? _myPassed : _botPassed;
    if (passed || remainingSlots(uid) <= 0 || _highBidder == uid) return false;
    return minBid <= maxBidFor(uid);
  }

  Map<String, dynamic> get roomSnapshot {
    final reveal = _phase == VsBotAuctionPhase.finished;
    final cur = _lotIndex < _deck.length ? _deck[_lotIndex] : null;
    final myCanBid = canBidFor(userUid);
    final myCanPass = canPassFor(userUid);
    return {
      'mode': 'player_auction',
      'phase': _subPhase,
      'lotIndex': _lotIndex,
      'totalLots': totalLots,
      'squadTarget': squadTarget,
      'myBudget': _myBudget,
      'rivalBudget': _botBudget,
      'mySquad': [for (final e in _mySquad) e.toMap(revealValue: reveal)],
      'rivalSquad': [for (final e in _botSquad) e.toMap(revealValue: reveal)],
      'currentPlayer': cur?.toCardMap(revealValue: false),
      'highBid': _highBid,
      'highBidder': _highBidder,
      'myBid': _myBid,
      'rivalBid': _botBid,
      'myPassed': _myPassed,
      'rivalPassed': _botPassed,
      'minBid': minBid,
      'maxBid': maxBidFor(userUid),
      'canBid': myCanBid,
      'canPass': myCanPass,
      'mustBid': mustBidFor(userUid) && myCanBid,
      'phaseTotalMs': _phaseTotalMs,
      'lastOutcome': _lastOutcome?.toMap(revealValue: reveal),
      'history': [for (final h in _history) h.toMap(revealValue: reveal)],
    };
  }

  void setDifficulty(VsBotDifficulty d) {
    if (isInMatch || _phase == VsBotAuctionPhase.loading) return;
    if (_difficulty == d) return;
    _difficulty = d;
    _notify();
  }

  void resetToSetup() {
    _stopTimer();
    _phase = VsBotAuctionPhase.setup;
    _feedback = null;
    _liveNotice = null;
    _error = null;
    _notify();
  }

  List<BotAuctionCandidate> _shuffle(List<BotAuctionCandidate> src) {
    final copy = List<BotAuctionCandidate>.from(src);
    for (var i = copy.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final tmp = copy[i];
      copy[i] = copy[j];
      copy[j] = tmp;
    }
    return copy;
  }

  List<BotAuctionCandidate> _buildDeck(List<BotAuctionCandidate> pool) {
    final elite = _shuffle(
      pool
          .where((p) => p.value >= 85 && (p.rank <= 3000 || p.peakM >= 50))
          .toList(),
    );
    final strong = _shuffle(
      pool
          .where(
            (p) =>
                p.value >= 78 &&
                p.value < 85 &&
                (p.rank <= 3500 || p.peakM >= 35),
          )
          .toList(),
    );
    final mid = _shuffle(
      pool
          .where(
            (p) =>
                p.value >= 68 &&
                p.value < 78 &&
                (p.rank <= 4500 || p.peakM >= 20),
          )
          .toList(),
    );
    final fallback = _shuffle(
      pool
          .where((p) => (p.rank <= 6000 || p.peakM >= 20) && p.value >= 65)
          .toList(),
    );

    final chosen = <BotAuctionCandidate>[];
    final seen = <int>{};
    void take(List<BotAuctionCandidate> src, int n) {
      var left = n;
      for (final p in src) {
        if (chosen.length >= deckSize || left <= 0) break;
        if (seen.add(p.id)) {
          chosen.add(p);
          left--;
        }
      }
    }

    take(elite, tierCounts[0]);
    take(strong, tierCounts[1]);
    take(mid, tierCounts[2]);
    if (chosen.length < deckSize) take(fallback, deckSize - chosen.length);
    if (chosen.length < deckSize) take(_shuffle(pool), deckSize - chosen.length);
    return _shuffle(chosen);
  }

  Future<void> startMatch([VsBotDifficulty? overrideDifficulty]) async {
    if (overrideDifficulty != null) _difficulty = overrideDifficulty;
    _stopTimer();
    _phase = VsBotAuctionPhase.loading;
    _error = null;
    _feedback = null;
    _liveNotice = null;
    _notify();

    try {
      final pool = await _dataSource.loadAuctionCandidates();
      if (_disposed) return;
      final built = _buildDeck(pool);
      if (built.length < math.min(deckSize, squadTarget * 2)) {
        _phase = VsBotAuctionPhase.error;
        _error = 'Açık artırma oyuncu havuzu hazırlanamadı.';
        _notify();
        return;
      }

      _deck = built;
      _lotIndex = 0;
      _myBudget = budgetStart;
      _botBudget = budgetStart;
      _mySquad.clear();
      _botSquad.clear();
      _history.clear();
      _lastOutcome = null;
      _pausesLeft = maxPauses;
      _pausedPhaseRemainingMs = 0;
      _pausedBotRemainingMs = null;

      _phase = VsBotAuctionPhase.playing;
      _openLot(_nowMs());
      _startTimer();
      _notify();
    } catch (_) {
      if (_disposed) return;
      _phase = VsBotAuctionPhase.error;
      _error = 'Yerel futbolcu verisi okunamadı. Tekrar deneyebilirsin.';
      _notify();
    }
  }

  void _openLot(int now) {
    _subPhase = 'bid';
    _phaseTotalMs = config.openWindowMs;
    _phaseDeadlineMs = now + _phaseTotalMs;
    _highBid = 0;
    _highBidder = null;
    _myBid = null;
    _botBid = null;
    _myPassed = _mySquad.length >= squadTarget;
    _botPassed = _botSquad.length >= squadTarget;
    _feedback = null;

    final cfg = config;
    _lotNoise = (_random.nextDouble() * 2.0 - 1.0) * cfg.valuationNoise;
    _lotBluffRoll = _random.nextDouble();
    _lotBluffExtra = _random.nextBool();
    _lotJumpRoll = _random.nextDouble() < 0.25;
    _lotPressureRoll = _random.nextDouble() < 0.60;

    _scheduleBot(now);
    _lastShownSeconds = secondsLeft;
  }

  void _scheduleBot(int now) {
    if (_botPassed || _highBidder == botUid || _botSquad.length >= squadTarget) {
      _nextBotAtMs = null;
      return;
    }
    final cfg = config;
    final span = math.max(1, cfg.maxDelayMs - cfg.minDelayMs);
    final delay = cfg.minDelayMs + _random.nextInt(span + 1);
    _nextBotAtMs = now + delay;
  }

  bool placeBid(int amount) {
    if (_phase != VsBotAuctionPhase.playing || _subPhase != 'bid') return false;
    if (_mySquad.length >= squadTarget) {
      _feedback = 'Kadron (5/5) tamamlandı.';
      _notify();
      return false;
    }
    if (_myPassed) {
      _feedback = 'Bu futbolcu için pas geçtin.';
      _notify();
      return false;
    }
    if (_highBidder == userUid) {
      _feedback = 'En yüksek teklif zaten sende.';
      _notify();
      return false;
    }
    final min = minBid;
    final max = maxBidFor(userUid);
    if (max < min) {
      _feedback = 'Kalan boş slot rezervi nedeniyle daha yüksek teklif veremezsin.';
      _notify();
      return false;
    }
    if (amount < min) {
      _feedback = 'Teklif en az $min olmalı.';
      _notify();
      return false;
    }
    if (amount > max) {
      _feedback = 'Kalan boş slot rezerviyle en fazla $max teklif verebilirsin.';
      _notify();
      return false;
    }

    final now = _nowMs();
    _highBid = amount;
    _highBidder = userUid;
    _myBid = amount;
    _feedback = null;

    if (_botPassed) {
      _closeLot(now);
    } else {
      if (_phaseDeadlineMs - now < minExtensionMs) {
        _phaseTotalMs = minExtensionMs;
        _phaseDeadlineMs = now + minExtensionMs;
      }
      _scheduleBot(now);
    }
    _notify();
    return true;
  }

  bool passLot() {
    if (_phase != VsBotAuctionPhase.playing || _subPhase != 'bid') return false;
    if (_highBidder == userUid) {
      _feedback = 'En yüksek teklif sendeyken pas geçemezsin.';
      _notify();
      return false;
    }
    if (!canPassFor(userUid)) {
      _feedback = 'Kadronu tamamlamak için bu tur pas geçemezsin; en az 1 teklif ver.';
      _notify();
      return false;
    }

    final now = _nowMs();
    _myPassed = true;
    _feedback = null;
    if (_highBidder == botUid || _botPassed) {
      _closeLot(now);
    } else {
      _scheduleBot(now);
    }
    _notify();
    return true;
  }

  bool pause() {
    if (_phase != VsBotAuctionPhase.playing || _pausesLeft <= 0) return false;
    final now = _nowMs();
    _pausesLeft -= 1;
    _pausedPhaseRemainingMs = math.max(0, _phaseDeadlineMs - now);
    _pausedBotRemainingMs =
        _nextBotAtMs == null ? null : math.max(0, _nextBotAtMs! - now);
    _phase = VsBotAuctionPhase.paused;
    _notify();
    return true;
  }

  bool resume() {
    if (_phase != VsBotAuctionPhase.paused) return false;
    final now = _nowMs();
    _phaseDeadlineMs = now + _pausedPhaseRemainingMs;
    _nextBotAtMs =
        _pausedBotRemainingMs == null ? null : now + _pausedBotRemainingMs!;
    _phase = VsBotAuctionPhase.playing;
    _lastShownSeconds = secondsLeft;
    _notify();
    return true;
  }

  /// Advances timers deterministically (called periodically in live play and directly in tests).
  void step(int now) {
    if (_phase != VsBotAuctionPhase.playing) return;
    var changed = false;

    if (_subPhase == 'bid') {
      if (_nextBotAtMs != null &&
          now >= _nextBotAtMs! &&
          now < _phaseDeadlineMs &&
          !_botPassed &&
          _highBidder != botUid &&
          _botSquad.length < squadTarget) {
        _executeBotDecision(now);
        changed = true;
      }

      if (_phase == VsBotAuctionPhase.playing && _subPhase == 'bid') {
        if ((_highBidder != null &&
                ((_highBidder == userUid && _botPassed) ||
                    (_highBidder == botUid && _myPassed))) ||
            (_myPassed && _botPassed)) {
          _closeLot(math.min(now, _phaseDeadlineMs));
          changed = true;
        } else if (now >= _phaseDeadlineMs) {
          if (_highBidder != null) {
            _closeLot(_phaseDeadlineMs);
          } else {
            final remainingLots = math.max(0, totalLots - _lotIndex);
            final needMe = remainingSlots(userUid);
            final needBot = remainingSlots(botUid);
            String? autoUid;
            if (needMe >= remainingLots && needBot < remainingLots) {
              autoUid = userUid;
            } else if (needBot >= remainingLots && needMe < remainingLots) {
              autoUid = botUid;
            } else if (needMe > 0 && needBot > 0 && needMe + needBot >= remainingLots) {
              if (needBot > needMe || (needBot == needMe && _botBudget > _myBudget)) {
                autoUid = botUid;
              } else {
                autoUid = userUid;
              }
            }
            _closeLot(_phaseDeadlineMs, autoUid: autoUid);
          }
          changed = true;
        }
      }
    } else if (_subPhase == 'sold' && now >= _phaseDeadlineMs) {
      _lotIndex += 1;
      if (_lotIndex >= totalLots) {
        _finishMatch();
      } else {
        _openLot(_phaseDeadlineMs);
      }
      changed = true;
    }

    final sec = secondsLeft;
    if (sec != _lastShownSeconds) {
      _lastShownSeconds = sec;
      changed = true;
    }
    if (changed) _notify();
  }

  void _executeBotDecision(int now) {
    _nextBotAtMs = null;
    if (_botPassed || _highBidder == botUid || _botSquad.length >= squadTarget) {
      return;
    }
    final cfg = config;
    final maxBid = maxBidFor(botUid);
    final min = minBid;
    if (min > maxBid) {
      if (canPassFor(botUid)) {
        _botPassed = true;
        _liveNotice = '$botName pas geçti.';
        if (_highBidder == userUid || _myPassed) _closeLot(now);
      }
      return;
    }

    final candidate = _deck[_lotIndex];
    final val = candidate.value;
    final q = ((val - 68) / 24.0).clamp(0.0, 1.15);
    final need = remainingSlots(botUid);
    final avgPerSlot = _botBudget / math.max(1, need);
    var ceiling = math.max(
      1,
      (avgPerSlot * (0.45 + q * 1.35) + _lotNoise).round(),
    );

    if (_lotIndex < 4) {
      final capFactor = _difficulty == VsBotDifficulty.easy ? 0.48 : 0.38;
      ceiling = math.min(ceiling, math.max(2, (_botBudget * capFactor).floor()));
    }

    // Occasional bluff push on low bids.
    if (_highBid < 3 && ceiling < min && _lotBluffRoll < cfg.bluffChance) {
      final bluffCap = _highBid + 1 + (_lotBluffExtra ? 1 : 0);
      ceiling = math.max(ceiling, bluffCap);
    }

    final remainingLots = math.max(1, totalLots - _lotIndex);
    if (remainingLots <= need + 2) {
      ceiling = math.max(ceiling, (avgPerSlot * 1.35).ceil());
    }

    // Hard difficulty reads user's remaining slots & budget pressure.
    if (cfg.readsRivalPressure) {
      final userMax = maxBidFor(userUid);
      final userNeed = remainingSlots(userUid);
      if (userMax < min) {
        // Rival cannot counter-bid: never overpay.
        ceiling = math.min(ceiling, min);
      } else if (userNeed > 0 &&
          remainingLots <= userNeed + 1 &&
          _highBid < userMax &&
          _botBudget > need + 2 &&
          _lotPressureRoll) {
        final drainCap = math.min(maxBid, userMax - 1);
        if (drainCap >= min) {
          ceiling = math.max(ceiling, math.min(drainCap, min));
        }
      } else if (val >= 86 && userMax >= ceiling && _botBudget >= need + 2) {
        ceiling = math.min(maxBid, ceiling + 1);
      }
    }

    ceiling = math.min(maxBid, ceiling);
    if (mustBidFor(botUid)) {
      ceiling = math.max(ceiling, math.min(maxBid, min));
    }

    if (min <= ceiling) {
      final canJump = q >= 0.85 && min + 1 <= ceiling && _lotJumpRoll;
      final bid =
          (cfg.readsRivalPressure && maxBidFor(userUid) < min)
              ? min
              : (canJump ? min + 1 : min);
      _highBid = bid;
      _highBidder = botUid;
      _botBid = bid;
      _liveNotice = '$botName $bid birim teklif verdi.';
      if (_myPassed) {
        _closeLot(now);
      } else if (_phaseDeadlineMs - now < minExtensionMs) {
        _phaseTotalMs = minExtensionMs;
        _phaseDeadlineMs = now + minExtensionMs;
      }
      return;
    }

    if (canPassFor(botUid)) {
      _botPassed = true;
      _liveNotice = '$botName pas geçti.';
      if (_highBidder == userUid || _myPassed) _closeLot(now);
    } else {
      _highBid = min;
      _highBidder = botUid;
      _botBid = min;
      _liveNotice = '$botName $min birim teklif verdi.';
      if (_myPassed) _closeLot(now);
    }
  }

  void _closeLot(int closedAt, {String? autoUid}) {
    final candidate = _deck[_lotIndex];
    final winner = _highBidder ?? autoUid;
    final price = _highBidder != null ? _highBid : (autoUid != null ? 1 : 0);
    final auto = _highBidder == null && autoUid != null;

    if (winner == userUid) {
      _myBudget = math.max(0, _myBudget - price);
      _mySquad.add(_AuctionSquadEntry(candidate: candidate, price: price, lot: _lotIndex));
      _liveNotice = '${candidate.name} kadrona katıldı ($price birim).';
    } else if (winner == botUid) {
      _botBudget = math.max(0, _botBudget - price);
      _botSquad.add(_AuctionSquadEntry(candidate: candidate, price: price, lot: _lotIndex));
      _liveNotice = '$botName, ${candidate.name} transferini bitirdi ($price birim).';
    } else {
      _liveNotice = '${candidate.name} satılmadı.';
    }

    final outcome = _AuctionLotOutcome(
      lot: _lotIndex,
      candidate: candidate,
      winnerUid: winner,
      price: price,
      unsold: winner == null,
      auto: auto,
    );
    _history.add(outcome);
    _lastOutcome = outcome;
    _nextBotAtMs = null;

    final bothFull = _mySquad.length >= squadTarget && _botSquad.length >= squadTarget;
    final lastLot = _lotIndex >= totalLots - 1;
    if (bothFull || lastLot) {
      _finishMatch();
      return;
    }

    _subPhase = 'sold';
    _phaseTotalMs = soldBannerMs;
    _phaseDeadlineMs = closedAt + soldBannerMs;
    _lastShownSeconds = secondsLeft;
  }

  void _finishMatch() {
    _stopTimer();
    _nextBotAtMs = null;
    _phase = VsBotAuctionPhase.finished;
  }

  void _startTimer() {
    _stopTimer();
    if (!useTimers) return;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_disposed && _phase == VsBotAuctionPhase.playing) {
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
