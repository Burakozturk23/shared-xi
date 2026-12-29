import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../models/rewarded_ad_models.dart';
import '../services/warm_up.dart';
import '../services/auth_service.dart';
import '../services/game_error.dart';
import '../services/story_support_service.dart';
import '../services/telemetry_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../widgets/club_race_arena.dart';
import '../widgets/data_issue_report.dart';
import '../widgets/five_slot_reel.dart';
import '../widgets/game_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/rewarded_coin_card.dart';
import '../widgets/hint_panel.dart';
import '../widgets/shared_grid_arena.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/hub_ui.dart' show hubAmber;

/// Account-owned Loto, Team Race, Çinko and Random Five sessions. The server
/// owns the board, the answers, the bot and every clock; the legacy route is
/// used only when the server explicitly reports that the pilot is closed.
class SupportedBotPage extends StatefulWidget {
  const SupportedBotPage({
    super.key,
    required this.mode,
    required this.legacy,
    this.difficulty,
    this.clubId,
    this.clubName,
    this.service,
    this.rewardCard,
    this.onChangeClub,
    @visibleForTesting this.nowMs,
  });
  final String mode;
  final String? difficulty, clubId, clubName;
  final Widget legacy;
  final StorySupportService? service;

  /// End-of-match coin bonus; defaults to the real ad card outside tests.
  final Widget Function(String placement)? rewardCard;

  /// Optional override when returning to club selection after Team Race ends.
  final VoidCallback? onChangeClub;

  /// Optional clock override for deterministic countdown tests.
  final int Function()? nowMs;
  @override
  State<SupportedBotPage> createState() => _SupportedBotPageState();
}

class _SupportedBotPageState extends State<SupportedBotPage>
    with WidgetsBindingObserver {
  late final StorySupportService _service;
  final _answer = TextEditingController();
  Map<String, dynamic> _data = {}, _run = {};
  List<Map<String, dynamic>> _suggestions = [];
  final Set<int> _cells = {};
  late String _difficulty = widget.difficulty ?? 'medium';
  bool _busy = false,
      _legacy = false,
      _accountChanged = false,
      _watching = false,
      _searching = false,
      _noMatch = false,
      _wasPreCountdown = false,
      _loadNetworkError = false;
  String? _error, _owner, _searchError, _hintBoard;
  final Map<String, ({String target, String? label})> _hintTargets = {};

  /// A real-time move the server's clock overtook ("next player"): shown briefly,
  /// never blocks play or the refresh the way an error does.
  String? _notice;
  bool _noticeRefresh = false;
  int _lastSync = 0;
  Timer? _poll, _search, _noticeTimer;
  StreamSubscription<dynamic>? _auth;
  int _searchEpoch = 0, _offset = 0;
  final ValueNotifier<int> _clockTick = ValueNotifier<int>(0);
  final Map<String, List<Map<String, dynamic>>> _searchCache = {};

  /// Background refresh: never shows the loading bar or locks input. A refresh
  /// that started before the player's own action never overwrites its result.
  bool _polling = false;
  int _actions = 0;
  String get _kind => widget.mode.substring(4);
  bool get _realtime => _kind == 'loto' || _kind == 'team_race';
  bool get _active => _run.isNotEmpty && _run['finished'] != true;
  bool get _paused => _run['paused'] == true;
  bool get _canPauseNow =>
      _realtime && _active && !(_kind == 'team_race' && _run['over'] == true);
  bool get _canPlay =>
      _active &&
      !_busy &&
      !_accountChanged &&
      _error == null &&
      !_paused &&
      (_realtime || _run['turn'] == 'user');
  String get _title => const {
    'loto': 'Football Loto',
    'team_race': 'Takım Yarışı',
    'cinko': 'Futbol Çinko',
    'random_five': 'Rastgele Beşler',
  }[_kind]!;
  int get _now =>
      (widget.nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch) + _offset;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service =
        widget.service ??
        StorySupportService(
          useCallable: 'actBotSupport',
          loadCallable: 'getBotSupport',
          watchPlacement: 'bot_support_hint',
        );
    if (widget.service == null) {
      _auth = AuthService.authStateChanges.listen((user) {
        if (_owner != null && user?.uid != _owner && mounted) {
          setState(() {
            _accountChanged = true;
            _run = {};
            _suggestions = [];
            _answer.clear();
            _cells.clear();
            _error = 'Hesap değişti. Oyunu kapatıp yeniden aç.';
          });
        }
      });
    }
    _load();
    if (widget.service == null) {
      WarmUp.functions(
        _kind == 'loto'
            ? const ['actBotSupport']
            : const ['actBotSupport', 'searchBotSupport'],
      );
    }
    _poll = Timer.periodic(Duration(milliseconds: _realtime ? 1000 : 750), (_) {
      // A server that sends `rules` also sends botAt: no fixed-rate poll needed.
      if (_kind == 'loto' || _kind == 'team_race' && _run['rules'] != null) {
        return _lotoTick();
      }
      if (_busy || _error != null || _accountChanged || !_active || _paused) {
        return;
      }
      if (_realtime) {
        _refresh();
        return;
      }
      if (_run['turn'] != 'bot') return;
      final botAt = _run['botAt'] as num?;
      if (botAt == null || _now >= botAt || _now - _lastSync >= 10000) {
        _refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_legacy || _accountChanged || _watching) return;
    // Real-time clocks pause in the background exactly like the legacy controllers.
    if (state == AppLifecycleState.paused &&
        _canPauseNow &&
        !_paused &&
        (_run['pausesLeft'] == null || _pausesLeft > 0)) {
      _act('pause');
    }
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _search?.cancel();
    _noticeTimer?.cancel();
    _auth?.cancel();
    _clockTick.dispose();
    _answer.dispose();
    super.dispose();
  }

  String _message(Object e) => gameErrorMessage(e);
  Future<void> _work(
    Future<void> Function() task, {
    bool initialLoad = false,
  }) async {
    if (_busy || _accountChanged) return;
    _actions++;
    setState(() {
      _busy = true;
      _error = null;
      _loadNetworkError = false;
      _notice = null;
      _searchError = null;
      _searching = false;
      _noMatch = false;
    });
    var stale = false;
    try {
      await task();
    } catch (e) {
      if (mounted && !_accountChanged) {
        final isAuthError =
            e is FirebaseFunctionsException &&
            (e.code == 'unauthenticated' || e.code == 'permission-denied');
        final networkFallback = initialLoad && _run.isEmpty && !isAuthError;
        // The server clock moved on (next Loto player, closed round, no pause left).
        // A sticky error would stop the refresh and lock the board while the clock runs.
        stale =
            _run.isNotEmpty &&
            e is FirebaseFunctionsException &&
            (e.code == 'failed-precondition' || e.code == 'invalid-argument');
        _noticeRefresh = stale && e.code == 'failed-precondition';
        setState(() {
          if (stale) {
            _notice = _message(e);
          } else {
            _error = _message(e);
            _loadNetworkError = networkFallback;
          }
        });
        // Long enough to read after the next player arrives; the next move clears it too.
        if (stale) {
          _noticeTimer?.cancel();
          _noticeTimer = Timer(const Duration(seconds: 6), () {
            if (mounted) setState(() => _notice = null);
          });
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Only a state the server moved on needs a catch-up; a refused move changed nothing.
    if (stale && mounted && _noticeRefresh) unawaited(_refresh());
  }

  // Loto, every second: redraw the clock, count down, and ask the server only when the
  // shown player's time is up, the bot is due to place, or 10 s passed without news.
  void _lotoTick() {
    if (!mounted || _accountChanged || !_active || _paused) return;
    // Loto: the shown player's clock. Team Race: the round's end while it runs.
    final deadline =
        (_kind == 'loto'
                ? _run['deadline']
                : _run['over'] == true
                ? null
                : _run['endsAt'])
            as num?;
    final botAt = _run['botAt'] as num?;
    final left = _seconds(_kind == 'loto' ? 'deadline' : 'endsAt');
    final preCountdown = _kind == 'team_race' ? _seconds('startsAt') : 0;
    if (_kind == 'loto' && deadline != null && [5, 3, 1].contains(left)) {
      AppFeedback.sfx(
        Sfx.countdown,
        eventId: 'bot:${_run['id']}:cd:${_run['index']}:$left',
      );
    }
    final exitedPreCountdown = _wasPreCountdown && preCountdown == 0;
    _wasPreCountdown = preCountdown > 0;
    if (left > 0 && preCountdown == 0 && !exitedPreCountdown) {
      _clockTick.value++;
    } else {
      setState(() {});
    }
    if (_busy || _error != null) return;
    if (deadline != null && _now >= deadline ||
        botAt != null && _now >= botAt ||
        _now - _lastSync >= 10000) {
      _refresh();
    }
  }

  // Cues follow the server-confirmed session; event IDs stop polls repeating them.
  void _sounds(
    Map<String, dynamic> before,
    Map<String, dynamic> after,
    String? action,
  ) {
    final id = after['id'];
    if (id == null) return;
    final same = before['id'] == id;
    if (!same && after['finished'] != true) {
      AppFeedback.sfx(Sfx.matchStart, eventId: 'bot:$id:start');
    }
    if (same && action != null) {
      final last = rewardMap(after['last']);
      switch ((_kind, action)) {
        case ('loto', 'place'):
          AppFeedback.sfx(Sfx.slotLock);
        case ('team_race', 'guess'):
          AppFeedback.sfx(
            (after['userFound'] as num? ?? 0) >
                    (before['userFound'] as num? ?? 0)
                ? Sfx.answerCorrect
                : Sfx.answerWrong,
          );
        case ('cinko', 'confirm'):
          AppFeedback.sfx(
            _list2(last['wrong']).isNotEmpty
                ? Sfx.answerWrong
                : _list2(last['correct']).length >= 3
                ? Sfx.perfectCombo
                : Sfx.slotLock,
          );
        case ('random_five', 'guess'):
          AppFeedback.sfx(
            after['turn'] == 'user' ? Sfx.answerWrong : Sfx.answerCorrect,
          );
        case (_, 'next'):
          AppFeedback.sfx(Sfx.roundTransition);
      }
    }
    if (same &&
        after['finished'] == true &&
        after['completed'] == true &&
        before['finished'] != true) {
      AppFeedback.sfx(
        after['winner'] == 1 ? Sfx.champion : Sfx.whistle,
        eventId: 'bot:$id:end',
      );
    }
  }

  void _accept(Map<String, dynamic> data, [String? action]) {
    if (!mounted || _accountChanged) return;
    setState(() {
      final previous = _run;
      _data = data;
      _legacy = data['legacy'] == true;
      _loadNetworkError = false;
      _run = rewardMap(data['session']);
      if (_run['serverNow'] is num) {
        _offset =
            (_run['serverNow'] as num).toInt() -
            (widget.nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch);
      }
      _wasPreCountdown = _kind == 'team_race' && _seconds('startsAt') > 0;
      _lastSync = _now;
      final board = rewardMap(_run['hintMenu'])['board']?.toString();
      if (previous['id'] != _run['id'] || board != _hintBoard) {
        _hintTargets.clear();
        _hintBoard = board;
      }
      if (_run['revision'] != previous['revision'] ||
          _run['round'] != previous['round']) {
        _suggestions = [];
        _searching = false;
        _noMatch = false;
        _searchError = null;
        _searchEpoch++;
        if (_kind != 'cinko') _cells.clear();
      }
      // Çinko keeps the player's selection across a hint (it bumps the revision): only
      // cells that got taken or closed drop out, and all of it once the turn passes.
      if (_kind == 'cinko') {
        if (_run['turn'] != 'user' || _run['finished'] == true) {
          _cells.clear();
        } else {
          _cells.removeWhere((i) {
            final c = rewardMap(_cellsOf(i));
            return (c['owner'] as num? ?? 0) != 0 || c['playable'] != true;
          });
        }
      }
      if (!_legacy) _sounds(previous, _run, action);
    });
    TelemetryService.setGameContext(
      mode: widget.mode,
      sessionId: _run['id']?.toString(),
      revision: _run['revision'],
    );
  }

  Future<void> _refresh() async {
    if (_polling || _busy || _accountChanged) return;
    _polling = true;
    final epoch = _actions;
    try {
      final data = await _service.load(widget.mode, widget.mode);
      if (epoch == _actions && !_busy) _accept(data);
    } catch (_) {
      // The next poll retries; the player's own actions report errors.
    } finally {
      _polling = false;
    }
  }

  Future<void> _load() => _work(() async {
    final sw = Stopwatch()..start();
    if (widget.service == null && _owner == null) {
      final user = await AuthService.ensureGuestSignedIn();
      _owner = user.uid;
    }
    _accept(await _service.load(widget.mode, widget.mode));
    TelemetryService.recordLatency(
      'mode_open_ms',
      sw.elapsedMilliseconds,
      mode: widget.mode,
    );
  }, initialLoad: true);
  Future<void> _act(
    String action, [
    Map<String, dynamic> extra = const {},
    String? hintTargetLabel,
  ]) => _work(() async {
    final sw = Stopwatch()..start();
    final clubId = widget.clubId ?? rewardMap(_run['club'])['id']?.toString();
    final data = await _service.use({
      'mode': widget.mode,
      'targetId': widget.mode,
      'action': action,
      'sessionId': _run['id'],
      'revision': _run['revision'],
      'version': action == 'start' ? _data['version'] : _run['version'],
      if (action == 'start') 'difficulty': _difficulty,
      if (action == 'start' && clubId != null && clubId.isNotEmpty)
        'clubId': clubId,
      ...extra,
    });
    TelemetryService.recordLatency(
      'move_rtt_ms',
      sw.elapsedMilliseconds,
      mode: '${widget.mode}:$action',
    );
    _accept(data, action);
    if (mounted &&
        action == 'hint' &&
        extra['itemId'] != null &&
        extra['target'] != null) {
      setState(() {
        _hintTargets['${extra['itemId']}'] = (
          target: '${extra['target']}',
          label: hintTargetLabel,
        );
      });
    }
    _searchEpoch++;
    _suggestions = [];
    _searching = false;
    _noMatch = false;
    _searchError = null;
    _answer.clear();
  });
  Future<void> _watch(Object target, {String? itemId}) => _work(() async {
    _watching = true;
    try {
      await _service.watch({
        'mode': widget.mode,
        'sessionId': _run['id'],
        'target': target,
        'boostId': 'boost_basic',
        'itemId': ?itemId,
      });
    } finally {
      _watching = false;
    }
    _accept(await _service.load(widget.mode, widget.mode));
  });
  void _find(String query) {
    final epoch = ++_searchEpoch;
    _search?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2 || !_canPlay) {
      setState(() {
        _suggestions = [];
        _searching = false;
        _noMatch = false;
        _searchError = null;
      });
      return;
    }
    final revision = _run['revision'];
    final cacheKey = '${_run['id']}:$revision:${trimmed.toLowerCase()}';
    final cached = _searchCache[cacheKey];
    if (cached != null) {
      setState(() {
        _suggestions = cached;
        _searching = false;
        _noMatch = cached.isEmpty;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _suggestions = [];
      _searching = true;
      _noMatch = false;
      _searchError = null;
    });
    _search = Timer(const Duration(milliseconds: 160), () async {
      final sw = Stopwatch()..start();
      try {
        final result = await _service.finish('searchBotSupport', {
          'mode': widget.mode,
          'sessionId': _run['id'],
          'query': trimmed,
        });
        TelemetryService.recordLatency(
          'search_ms',
          sw.elapsedMilliseconds,
          mode: widget.mode,
        );
        if (!mounted ||
            epoch != _searchEpoch ||
            revision != _run['revision'] ||
            _accountChanged) {
          return;
        }
        final items = (result['players'] as List? ?? const [])
            .map(rewardMap)
            .toList();
        if (_searchCache.length >= 40) _searchCache.clear();
        _searchCache[cacheKey] = items;
        setState(() {
          _suggestions = items;
          _searching = false;
          _noMatch = items.isEmpty;
          _searchError = null;
        });
      } catch (e) {
        if (mounted && epoch == _searchEpoch) {
          setState(() {
            _searching = false;
            _noMatch = false;
            _searchError = _message(e);
          });
        }
      }
    });
  }

  String _label(dynamic raw) => rewardMap(raw)['label']?.toString() ?? '—';
  List<dynamic> _list(String key) => _run[key] as List? ?? const [];
  dynamic _cellsOf(int i) =>
      _list('cells').length > i ? _list('cells')[i] : null;
  int _seconds(String key) => _run[key] is num
      ? (((_run[key] as num).toInt() - _now) / 1000).ceil().clamp(0, 999)
      : 0;
  String get _subtitle => switch (_kind) {
    'loto' => 'Birebir kapışma · 16 kutu',
    'team_race' =>
      'Ortak oyuncu yarışı · ${((_run['round'] as num? ?? 0).toInt()) + 1}. tur',
    'cinko' => 'Taktik tahta · 5×5 düello',
    _ => 'Taktik düello · 5 kulüp',
  };
  PitchColors get _p => PitchColors.of(context);
  TextTheme get _text => Theme.of(context).textTheme;

  DataIssueReportContext _reportContext() {
    String summary;
    if (_kind == 'loto') {
      final currentName = rewardMap(_run['current'])['name']?.toString();
      summary = _active && currentName != null && currentName.isNotEmpty
          ? 'Futbolcu: $currentName'
          : 'Football Loto · 16 kutu';
    } else if (_kind == 'team_race') {
      final left = rewardMap(_run['club'])['label']?.toString() ?? 'Kulüp';
      final right = rewardMap(_run['opponent'])['label']?.toString() ?? 'Rakip';
      summary = '$left × $right';
    } else if (_kind == 'cinko') {
      summary = _cells.isNotEmpty
          ? [for (final idx in _cells) _label(_cellsOf(idx))].join(' · ')
          : 'Futbol Çinko · 5×5 tahta';
    } else {
      final clubs = [
        for (final c in _list('clubs')) _label(rewardMap(c)),
      ].where((s) => s.isNotEmpty && s != '—').toList();
      summary = clubs.isNotEmpty ? clubs.join(' · ') : 'Rastgele Beşler';
    }

    final details = [
      'Skor: Sen ${_run['userScore'] ?? 0} - Bot ${_run['botScore'] ?? 0}',
      if (_run['feedback'] != null) 'Son mesaj: ${_run['feedback']}',
    ].join('\n');

    return DataIssueReportContext(
      modeId: widget.mode,
      modeTitle: _title,
      summary: summary,
      details: details,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_legacy) return widget.legacy;
    final showPause = _canPauseNow || (_realtime && _active && _paused);
    final threeActions = _run.isNotEmpty && showPause;
    final iconSize = threeActions ? 40.0 : 44.0;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;
    return PopScope(
      canPop: !_busy,
      child: StadiumBackdrop(
        imageOpacity: 0.26,
        showPitchLines: false,
        variant: StadiumBackdropVariant.match,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: GameContent(
              child: Column(
                children: [
                  ArenaHeader(
                    title: _title,
                    subtitle: _subtitle,
                    canPop: !_busy,
                    actions: [
                      if (showPause)
                        ArenaIconButton(
                          size: iconSize,
                          tooltip: _paused
                              ? 'Devam et'
                              : _run['pausesLeft'] != null
                              ? 'Duraklat · $_pausesLeft hak'
                              : 'Duraklat',
                          icon: _paused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          onPressed:
                              _busy ||
                                  !_paused &&
                                      _run['pausesLeft'] != null &&
                                      _pausesLeft <= 0
                              ? null
                              : () => _act(_paused ? 'resume' : 'pause'),
                        ),
                      if (_run.isNotEmpty)
                        DataIssueReportButton.icon(
                          size: iconSize,
                          reportContext: _reportContext(),
                          enabled: !_accountChanged,
                        ),
                      ArenaIconButton(
                        size: iconSize,
                        tooltip: 'Yenile',
                        icon: Icons.refresh_rounded,
                        onPressed: _busy || _accountChanged ? null : _load,
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      key: const ValueKey('bot-list'),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        keyboardOpen ? 8 : 14,
                        16,
                        28,
                      ),
                      children: [
                        if (_busy) const LinearProgressIndicator(),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ArenaNote(
                                  text: _error!,
                                  icon: Icons.error_outline_rounded,
                                  color: _p.error,
                                ),
                                if (_run.isEmpty &&
                                    _loadNetworkError &&
                                    !_busy &&
                                    !_accountChanged &&
                                    widget.legacy is! SizedBox) ...[
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      OutlinedButton.icon(
                                        key: const ValueKey(
                                          'offline-retry-btn',
                                        ),
                                        onPressed: _load,
                                        icon: const Icon(
                                          Icons.refresh_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('Yeniden dene'),
                                      ),
                                      FilledButton.icon(
                                        key: const ValueKey(
                                          'offline-local-btn',
                                        ),
                                        onPressed: () => setState(() {
                                          _error = null;
                                          _loadNetworkError = false;
                                          _legacy = true;
                                        }),
                                        icon: const Icon(
                                          Icons.wifi_off_rounded,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'Çevrimdışı (yerel) oyna',
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        if (_run.isEmpty &&
                            !_busy &&
                            !_accountChanged &&
                            !_loadNetworkError)
                          ..._setup(),
                        if (_notice != null &&
                            !(['loto', 'cinko'].contains(_kind) && _active))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Semantics(
                              liveRegion: true,
                              child: ArenaNote(
                                key: const ValueKey('bot-notice'),
                                text: _notice!,
                                icon: Icons.info_outline_rounded,
                              ),
                            ),
                          ),
                        if (_run.isNotEmpty && _kind == 'loto')
                          ValueListenableBuilder<int>(
                            valueListenable: _clockTick,
                            builder: (_, _, _) => _lotoScore(),
                          ),
                        if (_run.isNotEmpty && _kind == 'cinko') _cinkoScore(),
                        if (_run.isNotEmpty && _kind == 'random_five')
                          _fiveScore(),
                        if (_run.isNotEmpty && _kind == 'team_race')
                          ValueListenableBuilder<int>(
                            valueListenable: _clockTick,
                            builder: (_, _, _) => _raceScore(),
                          ),
                        if (_run.isNotEmpty) ...[
                          if (![
                            'loto',
                            'cinko',
                            'random_five',
                            'team_race',
                          ].contains(_kind))
                            ArenaScoreRow(
                              assisted: _run['assisted'] == true,
                              user: _run['userScore'] ?? 0,
                              bot: _run['botScore'] ?? 0,
                              scoreLabel: _kind == 'team_race' ? 'TUR' : 'SKOR',
                            ),
                          if (_run['feedback'] != null && !_fiveBarShown) ...[
                            const SizedBox(height: 12),
                            ArenaNote(text: '${_run['feedback']}'),
                          ],
                          if (_paused) ...[
                            const SizedBox(height: 12),
                            const ArenaNote(
                              icon: Icons.pause_circle_outline_rounded,
                              text:
                                  'Oyun duraklatıldı. Devam ettiğinde saat kaldığı yerden işler.',
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (_kind == 'loto') ..._loto(),
                          if (_kind == 'team_race') ..._race(),
                          if (_kind == 'cinko') ..._cinko(),
                          if (_kind == 'random_five') ..._five(),
                          if (_active) ...[
                            const SizedBox(height: 12),
                            ArenaFinishLink(
                              onPressed: _busy ? null : () => _act('finish'),
                            ),
                          ],
                          if (!_active) ...[
                            const SizedBox(height: 16),
                            serverMatchResult(_run, bot: true),
                            ?_rewardCard(),
                            const SizedBox(height: 8),
                            Center(
                              child: DataIssueReportButton.pill(
                                reportContext: _reportContext(),
                                enabled: !_accountChanged,
                              ),
                            ),
                            if (widget.difficulty == null ||
                                _kind == 'team_race') ...[
                              const SizedBox(height: 12),
                              _postMatchDifficultyCard(),
                            ],
                            const SizedBox(height: 12),
                            ArenaPrimaryButton(
                              label: 'Yeni maç',
                              icon: Icons.replay_rounded,
                              onPressed: _busy || _data['availability'] != true
                                  ? null
                                  : () => _act('start'),
                            ),
                            if (_kind == 'team_race') ...[
                              const SizedBox(height: 8),
                              ArenaSecondaryButton(
                                key: const ValueKey('race-change-club'),
                                label: 'Takımı değiştir',
                                icon: Icons.shield_outlined,
                                onPressed: _busy
                                    ? null
                                    : () {
                                        if (widget.onChangeClub != null) {
                                          widget.onChangeClub!();
                                        } else if (Navigator.of(
                                          context,
                                        ).canPop()) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                              ),
                            ],
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (_kind == 'loto' && _active) _lotoBar(),
                  if (_fiveBarShown) _fiveBar(),
                  if (_raceBarShown) _raceBar(),
                  if (_kind == 'cinko' &&
                      _canPlay &&
                      _cells.isNotEmpty &&
                      _cinkoConnected)
                    _cinkoBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _rewardCard() {
    final placement = const {
      'loto': 'loto_result',
      'team_race': 'team_race_result',
      'cinko': 'cinko_result',
      'random_five': 'random_five_result',
    }[_kind]!;
    return widget.rewardCard?.call(placement) ??
        (widget.service == null
            ? RewardedCoinCard(placement: placement)
            : null);
  }

  /// Turn line of the turn-based modes: "Sıra sende" / "Bot oynuyor…".
  Widget _turn() {
    final turn = _run['turn'];
    final mine = turn == 'user';
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: mine ? Arena.lime : Arena.bot,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            turn == 'bot'
                ? 'Bot oynuyor…'
                : turn == 'result'
                ? 'Tur sonucu'
                : 'Sıra sende',
            style: _text.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }

  String get _modeAssetPath => switch (_kind) {
    'loto' => kArenaJeModeLotoAsset,
    'team_race' => kArenaJeModeDuelAsset,
    'cinko' => kArenaJeModeCinkoAsset,
    _ => kArenaJeHudCrestAsset,
  };

  IconData get _modeFallbackIcon => switch (_kind) {
    'loto' => Icons.grid_4x4_rounded,
    'team_race' => Icons.groups_rounded,
    'cinko' => Icons.grid_on_rounded,
    _ => Icons.casino_outlined,
  };

  String? get _difficultyAbout => switch (_kind) {
    'cinko' => const {
      'easy':
          'Bot en bilinen 1.500 futbolcuyu bilir, bir hamlede en fazla 2 bağlı kutu alır, sık sık yanlış kutu işaretler.',
      'medium':
          'Bot ilk 4.000 futbolcuyu bilir, bir hamlede en fazla 3 bağlı kutu alır, ara sıra yanlış kutu işaretler.',
      'hard':
          'Bot neredeyse herkesi bilir, en uzun bağlı grubu alır, nadiren yanlış kutu işaretler.',
    }[_difficulty],
    'loto' => const {
      'easy': '20 sn/oyuncu · daha bilinen futbolcular, daha yavaş bot.',
      'medium': '15 sn/oyuncu · dengeli havuz ve orta hızda bot.',
      'hard': '12 sn/oyuncu · daha derin havuz, hızlı ve isabetli bot.',
    }[_difficulty],
    'random_five' => const {
      'easy': 'Bot 1–2 kulübe uyan cevaplar verir, bazen pas geçer.',
      'medium': 'Bot çoğunlukla 3, ara sıra 4 kulübe uyan ismi bulur.',
      'hard': 'Bot bildiği en yüksek puanlı cevabı seçer.',
    }[_difficulty],
    'team_race' => const {
      'easy':
          'En tanınmış ortak futbolcular gelir; bot yalnız çok bilinenleri, yavaş bulur.',
      'medium':
          'Tanınmış ortak futbolcular gelir; bot bilinenleri orta hızda bulur.',
      'hard':
          'Daha az bilinen ortak futbolcular da gelir; bot herkesi bilir ve hızlı bulur.',
    }[_difficulty],
    _ => null,
  };

  Widget _difficultyChip(String id, String label) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selected = _difficulty == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: dark
          ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
          : _p.surface,
      selectedColor: _p.accent.withValues(alpha: dark ? 0.24 : 0.16),
      side: BorderSide(
        color: selected
            ? _p.accent.withValues(alpha: dark ? 0.85 : 0.72)
            : (dark ? Colors.white.withValues(alpha: 0.14) : _p.border),
        width: selected ? 1.4 : 1.0,
      ),
      labelStyle: _text.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: selected ? (dark ? Colors.white : _p.accent) : _p.text,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: _busy ? null : (_) => setState(() => _difficulty = id),
    );
  }

  Widget _postMatchDifficultyCard() {
    final about = _difficultyAbout;
    return ArenaCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sonraki maç için bot seviyesi',
            style: _text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, label) in const [
                ('easy', 'Kolay'),
                ('medium', 'Orta'),
                ('hard', 'Zor'),
              ])
                _difficultyChip(id, label),
            ],
          ),
          if (about != null) ...[
            const SizedBox(height: 8),
            Text(about, style: _text.bodySmall?.copyWith(color: _p.muted)),
          ],
        ],
      ),
    );
  }

  List<Widget> _setup() {
    final about = _difficultyAbout;
    return [
      ArenaCard(
        glow: _p.accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ArenaJeEmblemBadge(
                  assetPath: _modeAssetPath,
                  accent: _p.accent,
                  size: 56,
                  fallback: Icon(
                    _modeFallbackIcon,
                    color: _p.accent,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title,
                        style: _text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.clubName == null
                            ? 'Her hamle hesabına kaydedilir. Maç Coin vermez, sonunda isteğe bağlı bonus olabilir; yardımlı sonuç ayrı tutulur.'
                            : '${widget.clubName} ile yarış. Her hamle hesabına kaydedilir; yardımlı sonuç ayrı tutulur.',
                        style: _text.bodyMedium?.copyWith(color: _p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.difficulty == null) ...[
              const SizedBox(height: 16),
              Text(
                'ZORLUK',
                style: _text.labelSmall?.copyWith(
                  color: _p.muted,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (id, label) in const [
                    ('easy', 'Kolay'),
                    ('medium', 'Orta'),
                    ('hard', 'Zor'),
                  ])
                    _difficultyChip(id, label),
                ],
              ),
              if (about != null) ...[
                const SizedBox(height: 10),
                Text(
                  about,
                  key: _kind == 'cinko'
                      ? const ValueKey('cinko-level-about')
                      : null,
                  style: _text.bodySmall?.copyWith(color: _p.muted),
                ),
              ],
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      ArenaPrimaryButton(
        label: 'Maça başla',
        icon: Icons.sports_soccer_rounded,
        onPressed: _data['availability'] == true && _error == null
            ? () => _act('start')
            : null,
      ),
    ];
  }

  Widget _support(
    Object target,
    String key,
    String about, {
    bool enabled = true,
    String? targetLabel,
  }) {
    final text = rewardMap(_run['hints'])[key];
    final v2Entry = hintEntry(
      _run,
      target: target,
      targetLabel: targetLabel,
      openedTargets: _hintTargets,
      disabled: !_canPlay || !enabled,
      send: (p) => _act('hint', {'target': target, ...p}, targetLabel),
      watch: (id) => _watch(target, itemId: id),
    );
    return ArenaHintCard(
      children: [
        if (text != null)
          Text('$text', style: _text.bodyMedium)
        else if (v2Entry != null)
          v2Entry
        else ...[
          Text(about),
          const Text('Kullanılırsa sonuç Yardımlı olarak kaydolur.'),
          const SizedBox(height: 10),
          PaidHintButton(
            session: _run,
            sku: 'boost_basic',
            label: 'Temel bilgi',
            disabled: !_canPlay || !enabled,
            onUse: (payment) =>
                _act('hint', {'target': target, ...payment}),
            onWatch: () => _watch(target),
          ),
        ],
      ],
    );
  }

  Widget _picker(void Function(Map<String, dynamic>) onPick, String label) =>
      ArenaSearch(
        controller: _answer,
        enabled: _canPlay,
        onChanged: _find,
        hint: label,
        suggestions: _suggestions,
        onPick: _canPlay ? onPick : null,
      );

  // Loto: shown player, 4×4 board, then the bot's board. Same pieces as the online Loto.
  List<Widget> _loto() {
    final placements = rewardMap(_run['placements']),
        bot = rewardMap(_run['botPlacements']);
    final current = rewardMap(_run['current']);
    final index = _run['index'] as num? ?? 16;
    final placed = placements.length;
    final open = _lotoOpen;
    return [
      if (_active)
        ArenaCard(
          glow: Arena.lime,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ArenaPill(
                    child: Text(
                      '${(index.toInt() + 1).clamp(1, 16)} / 16 OYUNCU',
                    ),
                  ),
                  ArenaPill(child: Text('Kartın $placed/16 kutu')),
                  ArenaPill(
                    key: const ValueKey('loto-pauses'),
                    dot: _pausesLeft > 0 ? Arena.lime : _p.error,
                    child: Text(
                      'Duraklatma $_pausesLeft/${_run['pauses'] ?? 2}',
                    ),
                  ),
                ],
              ),
              if (current.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    ArenaPlayerAvatar(
                      id: current['id'],
                      name: '${current['name']}',
                      size: 52,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${current['name']}',
                            key: const ValueKey('loto-current'),
                            style: _text.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            open
                                ? 'Kartında uyduğu boş kutuya dokun ya da pas geç.'
                                : 'Süre doldu · sıradaki futbolcu geliyor',
                            style: _text.bodyMedium?.copyWith(color: _p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: 12),
      ArenaSection(
        _active ? 'Senin kartın · $placed/16' : 'Senin kartın',
        icon: Icons.grid_4x4_rounded,
      ),
      _lotoBoard((i) {
        final cell = rewardMap(placements['$i']);
        final c = _lotoCriterion(i);
        return ArenaTile(
          key: ValueKey('loto-cell-$i'),
          compact: true,
          minHeight: 84,
          criterion: c,
          state: cell.isEmpty
              ? ArenaTileState.idle
              : cell['correct'] == true
              ? ArenaTileState.correct
              : cell['correct'] == false
              ? ArenaTileState.wrong
              : ArenaTileState.mine,
          player: cell.isEmpty ? null : cell,
          tag: cell.isEmpty
              ? null
              : cell['correct'] == true
              ? 'DOĞRU'
              : cell['correct'] == false
              ? 'YANLIŞ'
              : 'SEN',
          semantics: c.label,
          onTap: open && cell.isEmpty
              ? () => _act('place', {'index': index, 'target': i})
              : null,
        );
      }),
      if (_active && current.isNotEmpty) ...[
        const SizedBox(height: 12),
        _support(
          index.toInt(),
          'player_$index',
          'Temel destek oyuncunun milliyetini ve mevki grubunu verir. '
              'Saat durmaz; süreli oyunda reklamla alınamaz.',
          targetLabel: '${current['name']}',
        ),
      ],
      if (_active) ...[
        const SizedBox(height: 12),
        _CollapsibleRuleStrip(
          text:
              'Gelen futbolcuyu kulüp, milliyet ya da lig kriterine uyan boş bir kutuya koy. '
              'Bot aynı 16 futbolcuyu kendi kartında oynar. Doğrular maç sonunda açılır: '
              'her doğru kutu +10. Maç başına ${_run['pauses'] ?? 2} duraklatma hakkın var; '
              'uygulamadan çıkmak da bir hak kullanır.',
        ),
      ],
      if (!_active && bot.isNotEmpty) ...[
        const SizedBox(height: 12),
        const ArenaSection('Bot kartı', icon: Icons.smart_toy_outlined),
        _lotoBoard((i) {
          final cell = rewardMap(bot['$i']);
          return ArenaTile(
            compact: true,
            minHeight: 64,
            criterion: _lotoCriterion(i),
            state: cell.isEmpty
                ? ArenaTileState.locked
                : cell['correct'] == true
                ? ArenaTileState.correct
                : ArenaTileState.wrong,
            tag: cell.isEmpty
                ? null
                : cell['correct'] == true
                ? 'DOĞRU'
                : 'YANLIŞ',
            player: cell.isEmpty ? null : cell,
          );
        }),
        const SizedBox(height: 8),
        Text(
          'Pas: ${_run['passed'] ?? 0} · Süre aşımı: ${_run['timedOut'] ?? 0}',
          style: _text.bodySmall?.copyWith(color: _p.muted),
        ),
      ],
    ];
  }

  ArenaCriterion _lotoCriterion(int i) => ArenaCriterion(
    rewardMap(_list('criteria').length > i ? _list('criteria')[i] : null),
  );

  // Rows of four, each as tall as its tallest tile (large text never clips a criterion).
  Widget _lotoBoard(Widget Function(int) cell) =>
      SharedMatrixBoard(size: 4, cell: cell);

  /// The shown player can still be placed: on the server clock, not paused, not busy.
  bool get _lotoOpen =>
      _canPlay && _run['current'] != null && _seconds('deadline') > 0;

  int get _pausesLeft => (_run['pausesLeft'] as num? ?? 2).toInt();

  // Me | clock ring | bot, as in the online Loto. Scores stay hidden until both cards are full.
  Widget _lotoScore() {
    final done = !_active;
    final placed = rewardMap(_run['placements']).length;
    final botIndex = (_run['botIndex'] as num? ?? 0).toInt();
    final level =
        const {
          'easy': 'Kolay',
          'medium': 'Orta',
          'hard': 'Zor',
        }['${_run['difficulty']}'] ??
        'Orta';
    final ticking = _active && !_paused && _run['current'] != null;
    return ClubRaceScoreCard(
      key: const ValueKey('loto-score'),
      me: ClubRaceSide(
        name: 'Sen',
        score: (_run['userScore'] as num? ?? 0).toInt(),
        wrong: 0,
        display: done ? null : '$placed',
        caption:
            '${done ? '${((_run['userScore'] as num? ?? 0) / 10).round()} doğru' : 'Pas ${_run['passed'] ?? 0} · Süre ${_run['timedOut'] ?? 0}'}'
            '${_run['assisted'] == true ? ' · Yardımlı' : ''}',
      ),
      rival: ClubRaceSide(
        name: '$level bot',
        score: (_run['botScore'] as num? ?? 0).toInt(),
        wrong: 0,
        display: done ? null : '$botIndex',
        caption: done
            ? '${((_run['botScore'] as num? ?? 0) / 10).round()} doğru'
            : '$botIndex/16 yerleştirdi',
      ),
      rivalTag: 'BOT',
      maxWrong: null,
      secondsLeft: ticking ? _seconds('deadline') : null,
      totalSeconds: ticking ? (_run['seconds'] as num? ?? 15).toInt() : null,
      status: done
          ? 'BİTTİ'
          : _paused
          ? 'DURAKLADI'
          : 'OYUNCU ${((_run['index'] as num? ?? 0).toInt() + 1).clamp(1, 16)}/16',
      myTurn: done ? null : !_paused,
    );
  }

  // Pinned like the online Loto bar: what to do now, and the pass.
  Widget _lotoBar() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final current = rewardMap(_run['current']);
    final open = _lotoOpen;
    final noticeText = _notice == null
        ? null
        : (_notice!.contains('Sıradaki oyuncu') ||
              _notice!.contains('sırası geçti'))
        ? '$_notice Yeni futbolcuya bak.'
        : _notice!;
    final (String label, Color tone) = _paused
        ? (
            'Oyun duraklatıldı · devam edince saat kaldığı yerden işler',
            _p.muted,
          )
        : noticeText != null
        ? (noticeText, hubAmber(context))
        : !open
        ? ('Sıradaki futbolcu geliyor…', _p.muted)
        : ('${current['name']} · kartında uyduğu kutuya dokun', Arena.lime);
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xF00E1A22) : _p.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.36 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  PitchColors.goldBright.withValues(alpha: dark ? 0.55 : 0.35),
                  _p.accent.withValues(alpha: dark ? 0.65 : 0.40),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (current.isNotEmpty && !_paused && open) ...[
                      ArenaPlayerAvatar(
                        id: current['id'],
                        name: '${current['name']}',
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          label,
                          key: ValueKey(
                            _notice != null ? 'bot-notice' : 'loto-bar-label',
                          ),
                          style: _text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: tone,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ArenaSecondaryButton(
                  key: const ValueKey('loto-pass'),
                  label: 'Pas geç · 0 puan, kutu boş kalır',
                  icon: Icons.redo_rounded,
                  onPressed: open
                      ? () => _act('pass', {'index': _run['index']})
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Team Race as the online Club-Club race: the two clubs, the players found, the bar.
  List<Widget> _race() {
    final round = (_run['round'] as num? ?? 0).toInt();
    final countdown = _seconds('startsAt');
    final total = (_run['total'] as num? ?? 0).toInt();
    final over = _run['over'] == true;
    final found = [for (final f in _list('found')) rewardMap(f)];
    final maxRounds = (_run['maxRounds'] as num?)?.toInt();
    return [
      if (_run['pausesLeft'] != null && _active)
        _line(
          'Duraklatma hakkı: $_pausesLeft/${_run['pauses'] ?? 2} · uygulamadan çıkmak da bir hak kullanır.',
          icon: Icons.pause_circle_outline_rounded,
        ),
      const SizedBox(height: 12),
      ClubRaceVersus(
        key: const ValueKey('race-versus'),
        left: rewardMap(_run['club']),
        right: rewardMap(_run['opponent']),
        answerCount: total,
        task: _active && !over && countdown > 0
            ? 'Hazır ol: tur $countdown sn sonra başlıyor.'
            : 'İki kulüpte de oynamış futbolcuları yaz.',
        footnote:
            'Her ismi ilk yazan alır · çok bulan turu kazanır · 3 tur alan maçı alır'
            '${maxRounds == null ? '' : ' (en fazla $maxRounds tur)'}',
      ),
      ArenaSection(
        'Bulunan ${found.length} / $total',
        icon: Icons.people_alt_outlined,
        trailing: Text(
          over
              ? 'Tur ${round + 1} bitti'
              : '${(total - found.length).clamp(0, total)} kalan',
          textAlign: TextAlign.end,
          style: _text.labelMedium?.copyWith(
            color: Arena.lime,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      if (found.isEmpty && !over)
        const ArenaNote(
          icon: Icons.bolt_rounded,
          text: 'Henüz kimse bulmadı. İlk ismi yazan puanı alır.',
        ),
      for (final f in found.reversed)
        ClubRaceFoundTile(player: f, mine: f['owner'] == 1, rivalLabel: 'Bot'),
      if (over && _list('missed').isNotEmpty) ...[
        const ArenaSection(
          'Kimsenin bulamadığı',
          icon: Icons.visibility_outlined,
        ),
        Text(
          _list('missed').map((p) => '${rewardMap(p)['name']}').join(' · '),
          style: _text.bodySmall?.copyWith(color: _p.muted),
        ),
      ],
      if (_active && over) ...[
        const SizedBox(height: 14),
        ArenaPrimaryButton(
          key: const ValueKey('race-next'),
          label: 'Sonraki tur',
          icon: Icons.arrow_forward_rounded,
          onPressed: _busy ? null : () => _act('next'),
        ),
      ],
      if (_active && !over && countdown == 0) ...[
        const SizedBox(height: 14),
        ArenaSecondaryButton(
          key: const ValueKey('race-end'),
          icon: Icons.flag_outlined,
          label: (_run['rules'] as num? ?? 1) >= 2
              ? 'Turu şimdi bitir · o anki skorla'
              : 'Turu bitir · bot kalan sürede oynar',
          onPressed: _canPlay
              ? () => _act('end_round', {'round': round})
              : null,
        ),
        const SizedBox(height: 12),
        _support(
          round,
          'round_$round',
          'Temel destek kalan ortak oyunculardan birinin milliyetini ve mevkisini verir.',
          targetLabel: 'Tur ${round + 1}',
        ),
      ],
    ];
  }

  // Me | clock ring | bot: this round's finds, rounds won underneath.
  Widget _raceScore() {
    final over = _run['over'] == true;
    final countdown = _seconds('startsAt');
    final round = (_run['round'] as num? ?? 0).toInt();
    final level =
        const {
          'easy': 'Kolay',
          'medium': 'Orta',
          'hard': 'Zor',
        }['${_run['difficulty']}'] ??
        'Orta';
    final ticking = _active && !over && !_paused && _run['endsAt'] != null;
    final maxRounds = _run['maxRounds'];
    final userFound = (_run['userFound'] as num? ?? 0).toInt();
    final botFound = (_run['botFound'] as num? ?? 0).toInt();
    final seconds = ticking && countdown == 0 ? _seconds('endsAt') : null;
    if (_active && MediaQuery.viewInsetsOf(context).bottom > 100) {
      return _CompactBotScoreStrip(
        key: const ValueKey('race-score'),
        myScore: userFound,
        rivalLabel: '$level bot',
        rivalScore: botFound,
        centerLabel: seconds != null
            ? '⏱ ${seconds}s'
            : _paused
            ? 'DURAKLADI'
            : over
            ? 'TUR BİTTİ'
            : 'TUR ${round + 1}${maxRounds == null ? '' : '/$maxRounds'}',
        centerAccent: seconds != null && seconds <= 10 ? _p.error : Arena.lime,
      );
    }
    return ClubRaceScoreCard(
      key: const ValueKey('race-score'),
      me: ClubRaceSide(
        name: 'Sen',
        score: userFound,
        wrong: 0,
        caption:
            'Tur galibiyeti ${_run['userScore'] ?? 0}/3'
            '${_run['assisted'] == true ? ' · Yardımlı' : ''}',
      ),
      rival: ClubRaceSide(
        name: '$level bot',
        score: botFound,
        wrong: 0,
        caption: 'Tur galibiyeti ${_run['botScore'] ?? 0}/3',
      ),
      rivalTag: 'BOT',
      maxWrong: null,
      secondsLeft: seconds,
      totalSeconds: ticking ? 70 : null,
      countdown: ticking && countdown > 0 ? countdown : null,
      status: !_active
          ? 'BİTTİ'
          : _paused
          ? 'DURAKLADI'
          : over
          ? 'TUR BİTTİ'
          : 'TUR ${round + 1}${maxRounds == null ? '' : '/$maxRounds'}',
      myTurn: null,
    );
  }

  // Pinned like the online race bar while the round runs.
  Widget _raceBar() => ClubRaceInputBar(
    key: const ValueKey('race-input'),
    controller: _answer,
    onChanged: _find,
    onSubmitted: (_) {
      if (_suggestions.length == 1) {
        _act('guess', {
          'round': _run['round'],
          'playerId': _suggestions.first['id'],
        });
      }
    },
    results: _suggestions,
    onPick: (p) => _act('guess', {'round': _run['round'], 'playerId': p['id']}),
    onSend: () {},
    selected: null,
    searching: _searching,
    noMatch: _noMatch,
    searchError: _searchError,
    lockSeconds: 0,
    outOfWrong: false,
    sending: _busy,
    showSend: false,
    label: 'Futbolcu ara',
    hint: 'İki kulüpte oynamış futbolcu; öneriye dokun, gitsin',
  );

  bool get _raceBarShown =>
      _kind == 'team_race' &&
      _active &&
      !_paused &&
      _run['over'] != true &&
      _seconds('startsAt') == 0 &&
      !_accountChanged;

  Widget _line(String text, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: _p.muted),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(text, style: _text.bodyMedium?.copyWith(color: _p.muted)),
        ),
      ],
    ),
  );

  // Çinko as the online board: pick connected open cells, then name the player in the bar.
  List<Widget> _cinko() {
    final myTurn = _active && _run['turn'] == 'user';
    final rules2 = (_run['rules'] as num? ?? 1) >= 2;
    final bonus = (_run['secondBonus'] as num? ?? 0).toInt();
    final passes = (_run['passes'] as num? ?? 0).toInt();
    final connected = _cinkoConnected;
    final one = _cells.length == 1 ? _cells.first : null;
    return [
      if (_active && rules2 && bonus > 0)
        _line(
          _run['botFirst'] == true
              ? 'Bu maçta bot önce başladı; sen +$bonus puanla başladın.'
              : 'Bu maçta sen önce başladın; bot +$bonus puanla başladı.',
          icon: Icons.flag_outlined,
        ),
      if (_notice != null && _active)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: ArenaNote(
              key: const ValueKey('bot-notice'),
              text: _notice!,
              icon: Icons.info_outline_rounded,
              color: hubAmber(context),
            ),
          ),
        ),
      const SizedBox(height: 12),
      ArenaSection(
        'Taktik alan · 5×5',
        icon: Icons.grid_on_rounded,
        trailing: passes > 0 && _active
            ? Text(
                'Pas serisi $passes/${_run['maxPasses'] ?? 4}',
                style: _text.labelSmall?.copyWith(color: hubAmber(context)),
              )
            : null,
      ),
      _cinkoBoard(),
      if (myTurn) ...[
        const SizedBox(height: 10),
        Text(
          _cells.isEmpty
              ? 'Bağlı kutulara dokun, sonra futbolcuyu yaz.'
              : !connected
              ? 'Seçili kutular yan yana ya da üst üste bağlı olmalı; çapraz sayılmaz.'
              : '${_cells.length} kutu seçili · doğrular +1, yanlışlar −1',
          key: const ValueKey('cinko-status'),
          textAlign: TextAlign.center,
          style: _text.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: _cells.isEmpty
                ? _p.muted
                : connected
                ? Arena.lime
                : _p.error,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ArenaSecondaryButton(
                key: const ValueKey('cinko-pass'),
                label: 'Pas geç',
                icon: Icons.redo_rounded,
                onPressed: _canPlay ? () => _act('pass') : null,
              ),
            ),
            if (_cells.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: ArenaSecondaryButton(
                  label: 'Seçimi temizle',
                  icon: Icons.close_rounded,
                  color: _p.muted,
                  onPressed: () => setState(_cells.clear),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (one != null)
          _support(
            one,
            'cell_$one',
            '${_label(_cellsOf(one))} kutusu için kullanılmamış bir adayın bilgisi.',
            targetLabel: _label(_cellsOf(one)),
          )
        else
          const ArenaNote(
            icon: Icons.lightbulb_outline_rounded,
            text: 'Destek için tek bir açık kutu seç.',
          ),
      ],
      if (_active) ...[
        const SizedBox(height: 12),
        _CollapsibleRuleStrip(
          text:
              'Sırayla oynanır: yan yana ya da üst üste bağlı açık kutuları seç (çapraz sayılmaz), '
              'sonra bir futbolcu yaz. Doğru kutu +1, yanlış kutu −1; uyan kutular senin olur, '
              'uymayanlar açık kalır. Her futbolcu maçta bir kez kullanılır. '
              '${rules2 && bonus > 0 ? 'İlk başlayan rastgele seçilir; ikinci başlayan maça $bonus puanla başlar. Dört pas üst üste gelirse ya da açık kutu kalmazsa maç biter.' : 'Açık kutu kalmazsa maç biter.'}',
        ),
      ],
      ..._cinkoMoves(),
    ];
  }

  // Selected cells form one group, joined side by side or one above the other.
  bool get _cinkoConnected {
    if (_cells.isEmpty) return false;
    final left = {..._cells};
    final queue = [left.first];
    left.remove(queue.first);
    for (var k = 0; k < queue.length; k++) {
      final c = queue[k];
      for (final n in [
        c - 5,
        c + 5,
        if (c % 5 > 0) c - 1,
        if (c % 5 < 4) c + 1,
      ]) {
        if (left.remove(n)) queue.add(n);
      }
    }
    return left.isEmpty;
  }

  // Me | VS | bot, with each side's cells and the second-start bonus.
  Widget _cinkoScore() {
    final userTurn = _run['turn'] == 'user';
    final cells = [for (final c in _list('cells')) rewardMap(c)];
    final mine = cells.where((c) => c['owner'] == 1).length;
    final theirs = cells.where((c) => c['owner'] == 2).length;
    final bonus = (_run['secondBonus'] as num? ?? 0).toInt();
    final botFirst = _run['botFirst'] == true;
    final level =
        const {
          'easy': 'Kolay',
          'medium': 'Orta',
          'hard': 'Zor',
        }['${_run['difficulty']}'] ??
        'Orta';
    final myScore = (_run['userScore'] as num? ?? 0).toInt();
    final rivalScore = (_run['botScore'] as num? ?? 0).toInt();
    if (_active && MediaQuery.viewInsetsOf(context).bottom > 100) {
      return _CompactBotScoreStrip(
        key: const ValueKey('cinko-score'),
        myScore: myScore,
        rivalLabel: '$level bot',
        rivalScore: rivalScore,
        centerLabel: userTurn ? 'SIRA SENDE' : 'BOT OYNUYOR',
        centerAccent: userTurn ? Arena.lime : Arena.bot,
      );
    }
    return ClubRaceScoreCard(
      key: const ValueKey('cinko-score'),
      me: ClubRaceSide(
        name: 'Sen',
        score: myScore,
        wrong: 0,
        caption:
            'Kutu $mine${bonus > 0 && botFirst ? ' · +$bonus ikinci başlama' : ''}'
            '${_run['assisted'] == true ? ' · Yardımlı' : ''}',
      ),
      rival: ClubRaceSide(
        name: '$level bot',
        score: rivalScore,
        wrong: 0,
        caption:
            'Kutu $theirs${bonus > 0 && !botFirst ? ' · +$bonus ikinci başlama' : ''}',
      ),
      rivalTag: 'BOT',
      maxWrong: null,
      secondsLeft: null,
      totalSeconds: null,
      status: !_active
          ? 'BİTTİ'
          : userTurn
          ? 'SIRA SENDE'
          : 'BOT OYNUYOR',
      myTurn: _active ? userTurn : null,
    );
  }

  Widget _cinkoBoard() => SharedMatrixBoard(
    size: 5,
    minCellWidth: 62,
    scrollCellWidth: 66,
    cell: _cinkoCell,
  );

  Widget _cinkoCell(int i) {
    final cell = rewardMap(_cellsOf(i));
    final owner = cell['owner'] as num? ?? 0;
    final picked = _cells.contains(i);
    final closed = owner == 0 && cell['playable'] != true && _active;
    final player = rewardMap(cell['player']);
    final canTap = _canPlay && owner == 0 && cell['playable'] == true;
    return ArenaTile(
      key: ValueKey('cinko-cell-$i'),
      compact: true,
      minHeight: 76,
      criterion: ArenaCriterion(cell),
      player: player.isEmpty ? null : player,
      state: picked
          ? ArenaTileState.selected
          : owner == 1
          ? ArenaTileState.mine
          : owner == 2
          ? ArenaTileState.bot
          : closed || _active && _run['turn'] != 'user'
          ? ArenaTileState.locked
          : ArenaTileState.idle,
      tag: picked
          ? 'SEÇİLİ'
          : owner == 1
          ? 'SEN'
          : owner == 2
          ? 'BOT'
          : closed
          ? 'KAPALI'
          : null,
      semantics:
          '${_label(cell)}${owner == 1
              ? ', senin'
              : owner == 2
              ? ', botun'
              : ''}',
      onTap: canTap
          ? () => setState(() => picked ? _cells.remove(i) : _cells.add(i))
          : null,
    );
  }

  // The last moves of both sides, newest first (older sessions only keep the last one).
  List<Widget> _cinkoMoves() {
    final moves = [
      for (final m in _list('moves')) rewardMap(m),
      if (_list('moves').isEmpty && rewardMap(_run['last']).isNotEmpty)
        rewardMap(_run['last']),
    ];
    if (moves.isEmpty) return const [];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    return [
      const SizedBox(height: 12),
      const ArenaSection('Son hamleler', icon: Icons.history_rounded),
      ArenaCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          children: [
            for (var i = 0; i < moves.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : _p.border,
                ),
              Builder(
                builder: (_) {
                  final m = moves[i];
                  final mine = m['owner'] == 1;
                  final isPass = m['pass'] == true;
                  final pts = (m['points'] as num? ?? 0).toInt();
                  final sideColor = mine ? _p.accent : amber;
                  final scoreColor = isPass
                      ? _p.muted
                      : pts > 0
                      ? Arena.lime
                      : pts < 0
                      ? _p.error
                      : _p.muted;
                  final scoreText = isPass
                      ? 'Pas'
                      : pts > 0
                      ? '+$pts'
                      : pts < 0
                      ? '−${pts.abs()}'
                      : '0';
                  return Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: sideColor.withValues(alpha: dark ? 0.20 : 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: sideColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          mine ? 'Sen' : 'Bot',
                          style: _text.labelSmall?.copyWith(
                            color: sideColor,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: isPass
                            ? Text(
                                'Pas geçti',
                                style: _text.bodyMedium?.copyWith(
                                  color: _p.muted,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${rewardMap(m['player'])['name'] ?? '—'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${(m['correct'] as List? ?? []).length} doğru · ${(m['wrong'] as List? ?? []).length} yanlış',
                                    style: _text.labelSmall?.copyWith(
                                      color: _p.muted,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scoreColor.withValues(
                            alpha: dark ? 0.16 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: scoreColor.withValues(alpha: 0.42),
                          ),
                        ),
                        child: Text(
                          scoreText,
                          style: _text.labelMedium?.copyWith(
                            color: scoreColor,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ];
  }

  // Sends the selected cells with the named player (older sessions: choose, then confirm).
  Future<void> _cinkoSend(Map<String, dynamic> p) async {
    final cells = _cells.toList()..sort();
    if ((_run['rules'] as num? ?? 1) >= 2) {
      return _act('confirm', {'cells': cells, 'playerId': p['id']});
    }
    await _act('choose', {'playerId': p['id']});
    if (_run['current'] != null) await _act('confirm', {'cells': cells});
  }

  // Pinned like the online input bar once a connected group is selected.
  Widget _cinkoBar() => ClubRaceInputBar(
    key: const ValueKey('cinko-input'),
    controller: _answer,
    onChanged: _find,
    onSubmitted: (_) {
      if (_suggestions.length == 1) _cinkoSend(_suggestions.first);
    },
    results: _suggestions,
    onPick: _cinkoSend,
    onSend: () {},
    selected: null,
    searching: _searching,
    noMatch: _noMatch,
    searchError: _searchError,
    lockSeconds: 0,
    outOfWrong: false,
    sending: _busy,
    showSend: false,
    label: 'Futbolcu ara · ${_cells.length} kutu',
    hint: 'En az 2 harf; öneriye dokun, gitsin',
  );

  // Random Five as online: the fives so far, the current five on the reels, both answers.
  List<Widget> _five() {
    if ((_run['rules'] as num? ?? 1) < 2) return _fiveLegacy();
    final round = (_run['round'] as num? ?? 0).toInt();
    final total = (_run['totalRounds'] as num? ?? 5).toInt();
    final history = [for (final h in _list('history')) rewardMap(h)];
    final now = history.length > round ? history[round] : <String, dynamic>{};
    final closed = now['user'] != null && now['bot'] != null;
    final clubs = [for (final k in _list('clubs')) rewardMap(k)];
    final marks = <String, List<Color>>{};
    if (closed) {
      for (final (raw, tone) in [
        (now['user'], Arena.lime),
        (now['bot'], hubAmber(context)),
      ]) {
        for (final k in _list2(rewardMap(raw)['clubs'])) {
          (marks['${rewardMap(k)['id']}'] ??= []).add(tone);
        }
      }
    }
    int points(int n, String side) =>
        (rewardMap(history.length > n ? history[n][side] : null)['points']
                    as num? ??
                0)
            .toInt();
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget step(int n) {
      final done =
          history.length > n &&
          history[n]['user'] != null &&
          history[n]['bot'] != null;
      final current = n == round && !closed && _active;
      final uPts = done ? points(n, 'user') : 0;
      final bPts = done ? points(n, 'bot') : 0;
      final winnerBarColor = !done
          ? null
          : uPts > bPts
          ? _p.accent
          : bPts > uPts
          ? Arena.bot
          : PitchColors.goldBright;
      return Expanded(
        child: Container(
          key: ValueKey('five-step-$n'),
          margin: EdgeInsets.only(left: n == 0 ? 0 : 6),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: dark
                ? (current
                      ? const Color(0xFF13262E).withValues(alpha: 0.94)
                      : PitchColors.vipGlass.withValues(alpha: 0.88))
                : (current ? _p.limeTint : _p.surface),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: current
                  ? Arena.lime.withValues(alpha: 0.65)
                  : done && winnerBarColor != null
                  ? winnerBarColor.withValues(alpha: dark ? 0.36 : 0.32)
                  : (dark ? Colors.white.withValues(alpha: 0.12) : _p.border),
              width: current ? 1.3 : 1.0,
            ),
            boxShadow: current
                ? [
                    BoxShadow(
                      color: Arena.lime.withValues(alpha: dark ? 0.16 : 0.08),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              if (winnerBarColor != null)
                Container(height: 2.5, color: winnerBarColor)
              else if (current)
                Container(
                  height: 2.5,
                  color: Arena.lime.withValues(alpha: 0.75),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  4,
                  (winnerBarColor != null || current) ? 4 : 6,
                  4,
                  6,
                ),
                child: Column(
                  children: [
                    Text(
                      '${n + 1}',
                      style: _text.labelSmall?.copyWith(color: _p.muted),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        done ? '+$uPts · +$bPts' : '–',
                        style: _text.labelMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: done ? _p.text : _p.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final table = [
      for (final n in _list2(_run['fivePoints'])) (n as num).toInt(),
    ];
    return [
      Row(children: [for (var n = 0; n < total; n++) step(n)]),
      const SizedBox(height: 4),
      Text(
        'Kutularda: senin puanın · botun puanı',
        textAlign: TextAlign.center,
        style: _text.labelSmall?.copyWith(color: _p.muted),
      ),
      ArenaSection(
        'Beşli ${round + 1} / $total',
        icon: Icons.casino_outlined,
        trailing: Text(
          !_active
              ? 'Maç bitti'
              : closed
              ? 'Beşli açıldı'
              : 'Bot tahminini yaptı',
          textAlign: TextAlign.end,
          style: _text.labelMedium?.copyWith(
            color: Arena.lime,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      FiveSlotReel(
        round: round,
        clubs: clubs,
        decoys: _fiveDecoys(history),
        marks: marks,
      ),
      const SizedBox(height: 4),
      if (table.length == 6)
        Text(
          'Puan: 1 kulüp +${table[1]} · 2 kulüp +${table[2]} · 3 kulüp +${table[3]} · '
          '4 kulüp +${table[4]} · 5 kulüp +${table[5]}',
          key: const ValueKey('five-table'),
          textAlign: TextAlign.center,
          style: _text.labelSmall?.copyWith(color: _p.muted),
        ),
      const SizedBox(height: 8),
      if (closed)
        ..._fiveRecap(now, clubs, title: false)
      else if (_active) ...[
        ArenaCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lock_rounded, size: 16, color: Arena.lime),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bot tahminini yaptı; cevaplayınca ikisi birlikte açılır.',
                      key: const ValueKey('five-bot-locked'),
                      style: _text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: _p.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.bolt_rounded, size: 16, color: _p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tek tahmin · ${_run['wrongLeft'] ?? 3} deneme hakkın var; üçü de uymazsa pas sayılır.',
                      style: _text.bodySmall?.copyWith(color: _p.muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ArenaSecondaryButton(
          key: const ValueKey('five-pass'),
          label: 'Pas geç · 0 puan',
          icon: Icons.redo_rounded,
          color: _p.muted,
          onPressed: _canPlay ? () => _act('pass') : null,
        ),
        const SizedBox(height: 12),
        _support(
          round,
          'round_$round',
          'Temel destek bir adayın beş kulüpten kaçına uyduğunu, milliyetini ve mevkisini verir.',
          targetLabel: 'Beşli ${round + 1}',
        ),
      ],
      if (_active && _run['turn'] == 'result') ...[
        const SizedBox(height: 12),
        ArenaPrimaryButton(
          key: const ValueKey('five-next'),
          label: 'Sonraki beşli',
          icon: Icons.arrow_forward_rounded,
          onPressed: _busy ? null : () => _act('next'),
        ),
      ],
      if (history.any((h) => (h['round'] as num? ?? -1) != round)) ...[
        const SizedBox(height: 10),
        ArenaCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: !_active,
              title: Text(
                'Önceki beşliler',
                style: _text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              children: [
                for (final h in history.reversed)
                  if ((h['round'] as num? ?? -1) != round)
                    ..._fiveRecap(h, [
                      for (final k in _list2(h['clubs'])) rewardMap(k),
                    ]),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  // One closed five: both answers (with the clubs they cover) and its best names.
  List<Widget> _fiveRecap(
    Map<String, dynamic> h,
    List<Map<String, dynamic>> clubs, {
    bool title = true,
  }) {
    Widget answer(dynamic raw, {required bool mine}) {
      final a = rewardMap(raw);
      final player = rewardMap(a['player']);
      if (a['pass'] == true || player.isEmpty) {
        return ArenaNote(
          icon: Icons.redo_rounded,
          text: mine
              ? 'Bu beşlide pas geçtin · 0 puan'
              : 'Bot bu beşlide pas geçti · 0 puan',
        );
      }
      final names = [for (final k in _list2(a['clubs'])) _label(k)];
      return ClubRaceFoundTile(
        player: player,
        mine: mine,
        points: (a['points'] as num? ?? 0).toInt(),
        rivalLabel: 'Bot',
        detail: names.isEmpty
            ? 'Beş kulübün hiçbirine uymadı'
            : '${names.length} kulüp · ${names.join(', ')}',
      );
    }

    final best = [for (final b in _list2(h['best'])) rewardMap(b)];
    return [
      if (title)
        ArenaSection(
          'Beşli ${(h['round'] as num? ?? 0).toInt() + 1}',
          icon: Icons.casino_outlined,
          trailing: Text(
            clubs.map(_label).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: _text.labelSmall?.copyWith(color: _p.muted),
          ),
        ),
      answer(h['user'], mine: true),
      answer(h['bot'], mine: false),
      if (best.isNotEmpty)
        ArenaNote(
          icon: Icons.lightbulb_outline_rounded,
          color: hubAmber(context),
          text:
              'En iyi cevaplar: ${best.map((p) => '${p['name']} (${p['clubs']} kulüp · +${p['points'] ?? p['clubs']})').join(' · ')}',
        ),
    ];
  }

  bool get _fiveBarShown =>
      _kind == 'random_five' &&
      (_run['rules'] as num? ?? 1) >= 2 &&
      _active &&
      _run['turn'] == 'user' &&
      !_accountChanged;

  // Me | VS | bot with the last five's points.
  Widget _fiveScore() {
    final round = (_run['round'] as num? ?? 0).toInt();
    final history = [for (final h in _list('history')) rewardMap(h)];
    int last(String side) {
      for (final h in history.reversed) {
        if (h['user'] != null && h['bot'] != null) {
          return (rewardMap(h[side])['points'] as num? ?? 0).toInt();
        }
      }
      return 0;
    }

    final played = history
        .where((h) => h['user'] != null && h['bot'] != null)
        .isNotEmpty;
    final level =
        const {
          'easy': 'Kolay',
          'medium': 'Orta',
          'hard': 'Zor',
        }['${_run['difficulty']}'] ??
        'Orta';
    final myScore = (_run['userScore'] as num? ?? 0).toInt();
    final rivalScore = (_run['botScore'] as num? ?? 0).toInt();
    final statusText = !_active
        ? 'BİTTİ'
        : _run['turn'] == 'result'
        ? 'BEŞLİ AÇILDI'
        : 'BEŞLİ ${round + 1}/${_run['totalRounds'] ?? 5}';
    if (_active && MediaQuery.viewInsetsOf(context).bottom > 100) {
      return _CompactBotScoreStrip(
        key: const ValueKey('five-score'),
        myScore: myScore,
        rivalLabel: '$level bot',
        rivalScore: rivalScore,
        centerLabel: statusText,
        centerAccent: _run['turn'] == 'user' ? Arena.lime : _p.accent,
      );
    }
    return ClubRaceScoreCard(
      key: const ValueKey('five-score'),
      me: ClubRaceSide(
        name: 'Sen',
        score: myScore,
        wrong: 0,
        caption:
            '${played ? 'Son beşli +${last('user')}' : 'Henüz beşli yok'}'
            '${_run['assisted'] == true ? ' · Yardımlı' : ''}',
      ),
      rival: ClubRaceSide(
        name: '$level bot',
        score: rivalScore,
        wrong: 0,
        caption: played ? 'Son beşli +${last('bot')}' : 'Henüz beşli yok',
      ),
      rivalTag: 'BOT',
      maxWrong: null,
      secondsLeft: null,
      totalSeconds: null,
      status: statusText,
      myTurn: _active ? _run['turn'] == 'user' : null,
    );
  }

  // Pinned like the online bar: the last refusal, then the search.
  Widget _fiveBar() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final feedback = _run['feedback']?.toString();
    final amber = hubAmber(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (feedback != null)
          Container(
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xF21B1712)
                  : amber.withValues(alpha: 0.10),
              border: Border(
                top: BorderSide(
                  color: amber.withValues(alpha: dark ? 0.50 : 0.35),
                  width: 1.2,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: amber),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      feedback,
                      key: const ValueKey('five-feedback'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _text.labelMedium?.copyWith(
                        color: amber,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ClubRaceInputBar(
          key: const ValueKey('five-input'),
          controller: _answer,
          onChanged: _find,
          onSubmitted: (_) {
            if (_suggestions.length == 1) {
              _act('guess', {'playerId': _suggestions.first['id']});
            }
          },
          results: _suggestions,
          onPick: (p) => _act('guess', {'playerId': p['id']}),
          onSend: () {},
          selected: null,
          searching: false,
          noMatch: false,
          lockSeconds: 0,
          outOfWrong: false,
          sending: _busy,
          showSend: false,
          label: 'Futbolcu ara',
          hint: 'En çok kulübe uyanı yaz; öneriye dokun, gitsin',
        ),
      ],
    );
  }

  List<Widget> _fiveLegacy() {
    final round = (_run['round'] as num? ?? 0).toInt();
    String move(dynamic raw) {
      final m = rewardMap(raw);
      return m.isEmpty
          ? '—'
          : m['pass'] == true
          ? 'Pas · 0'
          : '${rewardMap(m['player'])['name']} · +${_list2(m['clubs']).length}';
    }

    final clubs = _list('clubs');
    Widget clubCard(int i) => Expanded(
      child: ArenaTile(
        criterion: ArenaCriterion(
          rewardMap(clubs.length > i ? clubs[i] : null),
        ),
        minHeight: 84,
      ),
    );
    return [
      ArenaCard(
        glow: _p.accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ArenaPill(filled: true, child: Text('${round + 1}/5. TUR')),
                Text(
                  _run['botFirst'] == true
                      ? 'bu turda bot önce oynar'
                      : 'bu turda sen önce oynarsın',
                  style: _text.bodySmall?.copyWith(color: _p.muted),
                ),
              ],
            ),
            if (_active) ...[const SizedBox(height: 12), _turn()],
            if (_active && _run['turn'] == 'user') ...[
              const SizedBox(height: 4),
              Text(
                '${_run['wrongLeft'] ?? 3} deneme hakkı',
                style: _text.bodySmall?.copyWith(color: _p.muted),
              ),
            ],
          ],
        ),
      ),
      ArenaSection(
        'Aktif 5 kulüp',
        icon: Icons.shield_outlined,
        trailing: Text(
          'En az 1 kulüp',
          style: _text.labelSmall?.copyWith(color: Arena.lime),
        ),
      ),
      Row(children: [clubCard(0), clubCard(1)]),
      Row(children: [clubCard(2), clubCard(3), clubCard(4)]),
      for (final h in _list('history').map(rewardMap)) ...[
        if (h['user'] != null || h['bot'] != null) ...[
          const SizedBox(height: 10),
          ArenaNote(
            icon: Icons.history_rounded,
            text:
                '${(h['round'] as num? ?? 0).toInt() + 1}. tur · Sen: ${move(h['user'])} · '
                'Bot: ${move(h['bot'])}',
          ),
        ],
        // After both moves: the round's best answers (most clubs).
        if (_list2(h['best']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'En iyi cevaplar: ${_list2(h['best']).map((b) => '${rewardMap(b)['name']} (${rewardMap(b)['clubs']})').join(' · ')}',
              style: _text.bodySmall?.copyWith(color: _p.muted),
            ),
          ),
      ],
      if (_active && _run['turn'] == 'result') ...[
        const SizedBox(height: 14),
        ArenaPrimaryButton(
          label: 'Sonraki tur',
          icon: Icons.arrow_forward_rounded,
          onPressed: _busy ? null : () => _act('next'),
        ),
      ],
      if (_active && _run['turn'] == 'user') ...[
        const SizedBox(height: 14),
        ArenaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _picker(
                (p) => _act('guess', {'playerId': p['id']}),
                'Beş kulüpten en az birinde oynamış futbolcu',
              ),
              const SizedBox(height: 10),
              ArenaNote(
                text:
                    'Uymayan isim için ${_run['wrongLeft'] ?? 3} deneme hakkın var; üçü de uymazsa tur pas sayılır. '
                    'Her oyuncu maçta bir kez kullanılır.',
              ),
              const SizedBox(height: 10),
              ArenaSecondaryButton(
                label: 'Pas · 0 puan',
                color: _p.muted,
                onPressed: _canPlay ? () => _act('pass') : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _support(
          round,
          'round_$round',
          'Temel destek bir adayın beş kulüpten kaçına uyduğunu, milliyetini ve mevkisini verir.',
          targetLabel: 'Beşli ${round + 1}',
        ),
      ],
    ];
  }

  static const _popularDecoyNames = <String, String>{
    'club:141': 'Galatasaray',
    'club:36': 'Fenerbahçe',
    'club:114': 'Beşiktaş',
    'club:449': 'Trabzonspor',
    'club:418': 'Real Madrid',
    'club:131': 'Barcelona',
    'club:13': 'Atlético Madrid',
    'club:11': 'Arsenal',
    'club:31': 'Liverpool',
    'club:631': 'Chelsea',
    'club:281': 'Manchester City',
    'club:985': 'Manchester United',
    'club:27': 'Bayern Münih',
    'club:16': 'Borussia Dortmund',
    'club:5': 'AC Milan',
    'club:46': 'Inter',
    'club:506': 'Juventus',
    'club:583': 'PSG',
    'club:610': 'Ajax',
    'club:720': 'Porto',
    'club:294': 'Benfica',
  };

  List<Map<String, dynamic>> _fiveDecoys(List<Map<String, dynamic>> history) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    void add(Map<String, dynamic> c) {
      final id = c['id']?.toString() ?? '';
      if (id.isNotEmpty && seen.add(id)) out.add(c);
    }

    for (final h in history) {
      for (final raw in _list2(h['clubs'])) {
        add(rewardMap(raw));
      }
    }
    if (out.length < 10) {
      final serverIds = (_data['clubIds'] as List? ?? const []);
      for (final raw in serverIds) {
        final id = raw.toString();
        final label = _popularDecoyNames[id];
        if (label != null) {
          add({
            'id': id,
            'type': 'club',
            'value': id.replaceFirst('club:', ''),
            'label': label,
          });
        }
      }
    }
    if (out.length < 10) {
      for (final e in _popularDecoyNames.entries) {
        add({
          'id': e.key,
          'type': 'club',
          'value': e.key.replaceFirst('club:', ''),
          'label': e.value,
        });
      }
    }
    return out;
  }

  List<dynamic> _list2(dynamic raw) => raw is List ? raw : const [];
}

class _CompactBotScoreStrip extends StatelessWidget {
  const _CompactBotScoreStrip({
    super.key,
    required this.myScore,
    required this.rivalLabel,
    required this.rivalScore,
    required this.centerLabel,
    required this.centerAccent,
  });

  final int myScore;
  final String rivalLabel;
  final int rivalScore;
  final String centerLabel;
  final Color centerAccent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark
            ? PitchColors.vipGlass.withValues(alpha: 0.90)
            : p.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  PitchColors.goldBright.withValues(alpha: dark ? 0.55 : 0.35),
                  p.accent.withValues(alpha: dark ? 0.65 : 0.40),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Sen $myScore',
                      style: text.titleSmall?.copyWith(
                        color: p.accent,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: centerAccent.withValues(alpha: dark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: centerAccent.withValues(alpha: 0.48),
                    ),
                  ),
                  child: Text(
                    centerLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: centerAccent,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$rivalLabel $rivalScore',
                      style: text.titleSmall?.copyWith(
                        color: Arena.bot,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollapsibleRuleStrip extends StatefulWidget {
  const _CollapsibleRuleStrip({required this.text});

  final String text;

  @override
  State<_CollapsibleRuleStrip> createState() => _CollapsibleRuleStripState();
}

class _CollapsibleRuleStripState extends State<_CollapsibleRuleStrip> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark
            ? PitchColors.vipGlass.withValues(alpha: 0.84)
            : p.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _open
              ? p.accent.withValues(alpha: dark ? 0.40 : 0.32)
              : (dark ? Colors.white.withValues(alpha: 0.12) : p.border),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.rule_rounded,
                        size: 16,
                        color: _open ? p.accent : p.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Kurallar & puanlama',
                          style: textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: _open ? p.text : p.muted,
                          ),
                        ),
                      ),
                      Icon(
                        _open
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: p.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Text(
                    widget.text,
                    style: textTheme.bodySmall?.copyWith(
                      color: p.muted,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
