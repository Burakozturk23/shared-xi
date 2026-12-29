import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../models/grid_club_pool.dart';
import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../models/rewarded_ad_models.dart';
import '../services/warm_up.dart';
import '../services/auth_service.dart';
import '../services/game_error.dart';
import '../services/runtime_v4/game_data_v4_query_service.dart';
import '../services/story_support_service.dart';
import '../services/telemetry_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../widgets/club_race_arena.dart';
import '../widgets/data_issue_report.dart';
import '../widgets/game_ui.dart';
import '../widgets/grid_criterion_label.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/rewarded_coin_card.dart';
import '../widgets/hint_panel.dart';
import '../widgets/shared_grid_arena.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/hub_ui.dart' show hubAmber, upperTr;

/// Account-owned Grid session. Legacy route is selected only by the server's
/// explicit rollout response; a network error never creates a second game.
class SupportedGridPage extends StatefulWidget {
  const SupportedGridPage({
    super.key,
    required this.mode,
    required this.legacy,
    this.difficulty = 'medium',
    this.service,
    this.poolInput,
    this.rewardCard,
  });
  final String mode, difficulty;
  final Widget legacy;
  final StorySupportService? service;
  final Future<Map<String, dynamic>> Function()? poolInput;

  /// End-of-match coin bonus (bot only); defaults to the real ad card outside tests.
  final Widget Function(String placement)? rewardCard;
  @override
  State<SupportedGridPage> createState() => _SupportedGridPageState();
}

enum _GridFeedbackKind { success, wrong, hint, info }

class _SupportedGridPageState extends State<SupportedGridPage>
    with WidgetsBindingObserver {
  late final StorySupportService _service;
  final _answer = TextEditingController();
  Map<String, dynamic> _data = {}, _run = {};
  List<Map<String, dynamic>> _suggestions = [];
  Object? _target;
  bool _busy = false, _legacy = false, _swap = false, _accountChanged = false;
  bool _polling = false,
      _searching = false,
      _noMatch = false,
      _loadNetworkError = false;
  String? _error, _owner, _searchError, _hintBoard;
  final Map<String, ({String target, String? label})> _hintTargets = {};
  late String _difficulty = widget.difficulty;

  /// One quiet load at the server's bot deadline (botAt) instead of a fixed-rate poll.
  Timer? _botTimer, _search;
  StreamSubscription<dynamic>? _auth;
  int _searchEpoch = 0;
  final Map<String, List<Map<String, dynamic>>> _searchCache = {};
  bool get _reverse => widget.mode.endsWith('reverse');
  bool get _random => widget.mode.endsWith('random');
  bool get _bot => widget.mode.startsWith('bot_');
  bool get _active => _run.isNotEmpty && _run['finished'] != true;
  bool get _canPlay =>
      _active &&
      !_busy &&
      !_accountChanged &&
      _error == null &&
      _run['turn'] == 'user';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service =
        widget.service ??
        StorySupportService(
          useCallable: 'actGridSupport',
          loadCallable: 'getGridSupport',
          watchPlacement: 'grid_support_hint',
        );
    if (widget.service == null) {
      WarmUp.functions(const ['actGridSupport', 'searchGridSupport']);
    }
    if (widget.service == null) {
      _auth = AuthService.authStateChanges.listen((user) {
        if (_owner != null && user?.uid != _owner && mounted) {
          setState(() {
            _accountChanged = true;
            _run = {};
            _suggestions = [];
            _answer.clear();
            _error = 'Hesap değişti. Oyunu kapatıp yeniden aç.';
          });
        }
      });
    }
    _load();
  }

  // The server plays the bot at botAt; ask once then (in server time), quietly, without the
  // progress bar. If the move is still pending the next answer schedules another check.
  void _scheduleBotLoad() {
    _botTimer?.cancel();
    if (_legacy ||
        _accountChanged ||
        _run['turn'] != 'bot' ||
        _run['finished'] == true) {
      return;
    }
    final botAt = (_run['botAt'] as num?)?.toInt();
    final serverNow = (_data['serverNow'] as num?)?.toInt();
    final wait = botAt != null && serverNow != null
        ? botAt - serverNow + 150
        : 750;
    _botTimer = Timer(
      Duration(milliseconds: wait.clamp(400, 5000)),
      _quietLoad,
    );
  }

  Future<void> _quietLoad() async {
    if (!mounted || _busy || _polling || _accountChanged || _error != null) {
      return;
    }
    _polling = true;
    try {
      final data = await _service.load(widget.mode, widget.mode);
      // A user action started meanwhile owns the newer state.
      if (!_busy) _accept(data);
    } catch (e) {
      if (mounted && !_accountChanged) setState(() => _error = _message(e));
    } finally {
      _polling = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_legacy && !_accountChanged) {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _botTimer?.cancel();
    _search?.cancel();
    _auth?.cancel();
    _answer.dispose();
    super.dispose();
  }

  String _message(Object e) => gameErrorMessage(e);
  Future<void> _work(
    Future<void> Function() task, {
    bool initialLoad = false,
  }) async {
    if (_busy || _accountChanged) return;
    setState(() {
      _busy = true;
      _error = null;
      _loadNetworkError = false;
      _searchError = null;
      _searching = false;
      _noMatch = false;
    });
    try {
      await task();
    } catch (e) {
      if (mounted && !_accountChanged) {
        final isAuthError =
            e is FirebaseFunctionsException &&
            (e.code == 'unauthenticated' || e.code == 'permission-denied');
        setState(() {
          _error = _message(e);
          _loadNetworkError = initialLoad && _run.isEmpty && !isAuthError;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  _GridFeedbackKind _classifyFeedback(String feedback) {
    if (feedback.startsWith('Doğru')) return _GridFeedbackKind.success;
    final lower = feedback.toLowerCase();
    if (lower.contains('uymuyor') || lower.contains('yanlış')) {
      return _GridFeedbackKind.wrong;
    }
    if (feedback.startsWith('Seçtiğin kutu') ||
        feedback.startsWith('Üçünü bağlayan') ||
        feedback.startsWith('Ortak kriterlerden') ||
        feedback.startsWith('Bu eksenin ortak kriteri değil') ||
        lower.contains('ipucu') ||
        lower.contains('milliyeti:') ||
        lower.contains('mevkisi:') ||
        lower.contains('ilk harfi:')) {
      return _GridFeedbackKind.hint;
    }
    return _GridFeedbackKind.info;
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
      AppFeedback.sfx(Sfx.matchStart, eventId: 'grid:$id:start');
    }
    if (same && action == 'guess') {
      final kind = _classifyFeedback('${after['feedback'] ?? ''}');
      if (kind == _GridFeedbackKind.success) {
        AppFeedback.sfx(Sfx.answerCorrect);
      } else if (kind == _GridFeedbackKind.wrong) {
        AppFeedback.sfx(Sfx.answerWrong);
      }
    } else if (same && action == 'place') {
      AppFeedback.sfx(Sfx.slotLock);
    }
    if (same &&
        after['finished'] == true &&
        after['completed'] == true &&
        before['finished'] != true) {
      AppFeedback.sfx(
        !_bot
            ? Sfx.achievement
            : after['winner'] == 1
            ? Sfx.champion
            : Sfx.whistle,
        eventId: 'grid:$id:end',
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
      // Follow the match being played (or a new one); after a match the pick stays the player's.
      if (_run['difficulty'] != null &&
          (previous['id'] != _run['id'] || _run['finished'] != true)) {
        _difficulty = '${_run['difficulty']}';
      }
      if (!_legacy) _sounds(previous, _run, action);
      final board = rewardMap(_run['hintMenu'])['board']?.toString();
      if (previous['id'] != _run['id'] || board != _hintBoard) {
        _hintTargets.clear();
        _hintBoard = board;
      }
      final pendingEmpty = rewardMap(_run['pending']).isEmpty;
      if (_run['turn'] != 'user' ||
          _run['finished'] == true ||
          _target is int &&
              (_reverse ? rewardMap(_run['axes']) : rewardMap(_run['cells']))
                  .containsKey('$_target') ||
          _target == 'pending' && pendingEmpty ||
          _random && _target is int && !_known(_target as int) && pendingEmpty) {
        _target = null;
        _answer.clear();
        _suggestions = [];
        _searching = false;
        _noMatch = false;
        _searchError = null;
        _searchEpoch++;
      }
    });
    TelemetryService.setGameContext(
      mode: widget.mode,
      sessionId: _run['id']?.toString(),
      revision: _run['revision'],
    );
    _scheduleBotLoad();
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
  Future<Map<String, dynamic>> _pool() async {
    if (widget.poolInput != null) return widget.poolInput!();
    final pool = await GridClubPoolStore.load();
    if (pool.kind == GridPoolKind.broad) {
      return {'clubIds': <String>[], 'minimumAnswers': 1};
    }
    final clubs = pool.filter(
      await GameDataV4QueryService.instance.sharedXiClubCatalog(),
    );
    final supported = (_data['selectionClubIds'] as List? ?? const []).toSet();
    final ids = clubs
        .map((c) => 'club:${c.id}')
        .where(supported.contains)
        .toList();
    if (ids.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message:
            'Bu seçimde desteklenen kulüp yok. Grid menüsünden havuzu genişlet.',
      );
    }
    return {'clubIds': ids, 'minimumAnswers': pool.minimumAnswers};
  }

  Future<void> _act(
    String action, [
    Map<String, dynamic> extra = const {},
    String? hintTargetLabel,
  ]) => _work(() async {
    final sw = Stopwatch()..start();
    final pool = action == 'start' ? await _pool() : const <String, dynamic>{};
    final data = await _service.use({
      'mode': widget.mode,
      'targetId': widget.mode,
      'action': action,
      'sessionId': _run['id'],
      'revision': _run['revision'],
      'version': action == 'start' ? _data['version'] : _run['version'],
      'difficulty': _difficulty,
      ...pool,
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
  Future<void> _watch({String? itemId}) => _work(() async {
    final target = _hintTarget;
    await _service.watch({
      'mode': widget.mode,
      'sessionId': _run['id'],
      'target': target,
      'boostId': 'boost_basic',
      'itemId': ?itemId,
    });
    _accept(await _service.load(widget.mode, widget.mode));
  });
  void _select(Object target) {
    if (!_canPlay) return;
    setState(() {
      _target = target;
      _answer.clear();
      _suggestions = [];
      _searching = false;
      _noMatch = false;
      _searchError = null;
      _searchEpoch++;
    });
  }

  void _find(String query) {
    final epoch = ++_searchEpoch;
    _search?.cancel();
    final trimmed = query.trim();
    final searchable = trimmed.length >= 2 && _canPlay;
    if (!searchable) {
      setState(() {
        _suggestions = [];
        _noMatch = false;
        _searching = false;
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
      _noMatch = false;
      _searching = true;
      _searchError = null;
    });
    _search = Timer(const Duration(milliseconds: 160), () async {
      final sw = Stopwatch()..start();
      try {
        final result = await _service.finish('searchGridSupport', {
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
        final items =
            (result[_reverse ? 'criteria' : 'players'] as List? ?? const [])
                .map(rewardMap)
                .toList();
        if (_searchCache.length >= 40) _searchCache.clear();
        _searchCache[cacheKey] = items;
        setState(() {
          _suggestions = items;
          _searching = false;
          _noMatch = _suggestions.isEmpty;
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

  String _criterion(dynamic raw) => GridCriterionLabel.text(rewardMap(raw));
  List<dynamic> _list(String key) => _run[key] as List? ?? const [];
  String _cellCriteria(int i) {
    final rows = _list('rows'), cols = _list('cols');
    return '${i ~/ 3 + 1}. satır · ${i % 3 + 1}. sütun\n${_criterion(rows.length > i ~/ 3 ? rows[i ~/ 3] : null)} × '
        '${_criterion(cols.length > i % 3 ? cols[i % 3] : null)}';
  }

  bool _isPendingAnchor(Object? t) {
    if (!_random || t is! int) return false;
    final pending = rewardMap(_run['pending']);
    if (pending.isEmpty || rewardMap(pending['player']).isNotEmpty) {
      return false;
    }
    final cell = rewardMap(rewardMap(_run['cells'])['$t']);
    return const [2, 4, 6].contains(t) && cell.isEmpty && !_known(t);
  }

  Object? get _hintTarget => _isPendingAnchor(_target) ? 'pending' : _target;

  String get _hintKey => _reverse
      ? 'axis_$_target'
      : (_target == 'pending' || _isPendingAnchor(_target))
      ? 'pair_${_run['pairNumber']}'
      : 'cell_$_target';
  PitchColors get _p => PitchColors.of(context);
  TextTheme get _text => Theme.of(context).textTheme;
  String get _kindTitle => _reverse
      ? 'Grid · Tersten'
      : _random
      ? 'Grid · Rastgele'
      : 'Grid · Klasik';
  String get _subtitle => _bot
      ? 'Bot düellosu · ${_levels[_difficulty] ?? 'Orta'}'
      : 'Solo antrenman · ${_reverse ? '6 eksen' : '9 kutu'}';

  String? get _blockedReason {
    if (!_active || _accountChanged || _error != null) return 'Oyun hazır değil';
    if (_run['turn'] == 'bot') return 'Botun sırası';
    if (_random) {
      final pending = rewardMap(_run['pending']);
      if (pending.isNotEmpty) {
        if (rewardMap(pending['player']).isNotEmpty) {
          return 'Tahtada boş bir çapaya dokun';
        }
        return _isPendingAnchor(_target) || _target == 'pending'
            ? null
            : 'İkiliyi koyacağın çapayı seç';
      }
      return _target is int && _known(_target as int)
          ? null
          : 'İkili çek ya da açık bir hücre seç';
    }
    if (_reverse) {
      return _target is int ? null : 'Önce bir satır ya da sütun seç';
    }
    return _target is int ? null : 'Önce boş bir hücre seç';
  }

  // Matches the online arena: target card shows when a target waits for an answer,
  // while the input bar stays pinned at the bottom during the match so layout never jumps.
  bool get _answering =>
      _active &&
      !_accountChanged &&
      _error == null &&
      _run['turn'] == 'user' &&
      _target != null &&
      !(_target == 'pending' && rewardMap(_run['pending'])['player'] != null);

  bool get _showInputBar =>
      _active &&
      !_accountChanged &&
      _error == null &&
      !(_random && rewardMap(rewardMap(_run['pending'])['player']).isNotEmpty);

  DataIssueReportContext _reportContext() {
    final rows = _list('rows').map(rewardMap).toList();
    final cols = _list('cols').map(rewardMap).toList();
    final axesSummary = [
      if (rows.isNotEmpty)
        'Satırlar: ${rows.map(_criterion).where((s) => s != '—').join(', ')}',
      if (cols.isNotEmpty)
        'Sütunlar: ${cols.map(_criterion).where((s) => s != '—').join(', ')}',
    ].where((s) => s.isNotEmpty).join(' · ');

    String summary;
    if (_target is int) {
      final t = _target as int;
      summary = _reverse
          ? '${t < 3 ? 'Satır' : 'Sütun'} ${t % 3 + 1} · ortak kriter'
          : _cellCriteria(t).replaceAll('\n', ' · ');
    } else if (_target == 'pending') {
      final criteria = [
        for (final c
            in rewardMap(_run['pending'])['criteria'] as List? ?? const [])
          _criterion(rewardMap(c)),
      ];
      summary = criteria.isNotEmpty
          ? criteria.join(' × ')
          : '$_kindTitle tahtası';
    } else if (axesSummary.isNotEmpty) {
      summary = axesSummary;
    } else {
      summary = '$_kindTitle tahtası';
    }

    final witnesses = [
      for (final w in _list('witnesses'))
        if ((rewardMap(w)['name']?.toString() ?? '').isNotEmpty)
          rewardMap(w)['name'].toString(),
    ];
    final details = [
      if (axesSummary.isNotEmpty && _target != null) axesSummary,
      if (_reverse && witnesses.isNotEmpty)
        'Oyuncular: ${witnesses.take(9).join(', ')}',
      if (_run['feedback'] != null) 'Son mesaj: ${_run['feedback']}',
    ].join('\n');

    return DataIssueReportContext(
      modeId: widget.mode,
      modeTitle: _kindTitle,
      summary: summary,
      details: details.isEmpty ? null : details,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_legacy) return widget.legacy;
    final answering = _answering;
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
                    title: _kindTitle,
                    subtitle: _subtitle,
                    tag: _bot ? 'VS BOT' : 'SOLO',
                    canPop: !_busy,
                    actions: [
                      if (_run.isNotEmpty)
                        DataIssueReportButton.icon(
                          size: 40,
                          reportContext: _reportContext(),
                          enabled: !_accountChanged,
                        ),
                      ArenaIconButton(
                        size: _run.isNotEmpty ? 40 : 44,
                        tooltip: 'Yenile',
                        icon: Icons.refresh_rounded,
                        onPressed: _busy || _accountChanged ? null : _load,
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        keyboardOpen ? 8 : 12,
                        16,
                        24,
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
                          ..._intro(),
                        if (_run.isNotEmpty) ...[
                          ..._feedback(),
                          _bot ? _scoreCard() : _header(),
                          ..._notes(),
                          const SizedBox(height: 14),
                          if (_active && _random) ..._pairArea(),
                          if (_reverse) _reverseBoard() else _board(),
                          if (answering) _targetCard(),
                          if (_active) ...[
                            const SizedBox(height: 14),
                            _GridRuleStrip(text: _rules),
                            const SizedBox(height: 8),
                            ArenaFinishLink(
                              onPressed: _busy ? null : () => _act('finish'),
                            ),
                          ],
                          if (!_active) ...[
                            const SizedBox(height: 16),
                            serverMatchResult(_run, bot: _bot),
                            if (_bot) ?_rewardCard(),
                            _summary(),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: DataIssueReportButton.pill(
                                  reportContext: _reportContext(),
                                  enabled: !_accountChanged,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_bot) ...[
                              _levelPicker(),
                              const SizedBox(height: 12),
                            ],
                            ArenaPrimaryButton(
                              label: 'Yeni tahta',
                              icon: Icons.replay_rounded,
                              onPressed: _busy || _data['availability'] != true
                                  ? null
                                  : () => _act('start'),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (_showInputBar) _inputBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Before the first board: what is recorded, the rules, the bot level and the start.
  List<Widget> _intro() => [
    ArenaCard(
      glow: _p.accent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeGridAsset,
            accent: _p.accent,
            size: 58,
            fallback: Icon(
              _reverse
                  ? Icons.swap_horiz_rounded
                  : _random
                  ? Icons.shuffle_rounded
                  : Icons.grid_view_rounded,
              color: Arena.lime,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _kindTitle,
                  style: _text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _bot
                      ? 'Her hamle hesabına kaydedilir. Maç Coin vermez, sonunda isteğe bağlı bonus olabilir; yardımlı rekor ayrı tutulur.'
                      : 'Her hamle hesabına kaydedilir. Oyun ödülsüzdür; yardımlı rekor ayrı tutulur.',
                  style: _text.bodyMedium?.copyWith(color: _p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    ArenaNote(icon: Icons.rule_rounded, text: _rules),
    const SizedBox(height: 16),
    if (_bot) ...[_levelPicker(), const SizedBox(height: 16)],
    ArenaPrimaryButton(
      label: 'Tahtayı hazırla',
      icon: Icons.grid_view_rounded,
      onPressed: _data['availability'] == true && _error == null
          ? () => _act('start')
          : null,
    ),
  ];

  String get _rules => _reverse
      ? 'Bir satır ya da sütun başlığına dokun; üç futbolcunun ortak kulübünü, milliyetini, '
            'mevkisini ya da teknik direktörünü yaz.'
            '${_bot ? ' Her hamleden sonra sıra bota geçer; altı eksen bitince çok eksen alan kazanır.' : ''}'
      : _random
      ? 'Kulüp çifti üret, ortak futbolcuyu bul ve boş bir ÇAPA kutusuna yerleştir; çift o satırın '
            've sütunun başlığı olur. Başlıkları açılmış boş kutuları da doldurabilirsin.'
            '${_bot ? ' Her hamleden sonra sıra bota geçer. Aynı çizgide 3 kutu alan kazanır; üç çapa da bir çizgidir.' : ''}'
      : 'Boş bir kutuya dokun, satır ve sütuna uyan futbolcuyu yaz.'
            '${_bot ? ' Her hamleden sonra sıra bota geçer. Aynı çizgide (yatay, dikey ya da çapraz) 3 kutu alan kazanır; tahta dolarsa ya da hamle kalmazsa çok kutu alan.' : ''}';

  // The server's last answer, on top as in the online arena.
  List<Widget> _feedback() {
    final feedback = _run['feedback']?.toString();
    if (feedback == null) return const [];
    final kind = _classifyFeedback(feedback);
    final (IconData icon, Color? color) = switch (kind) {
      _GridFeedbackKind.success => (Icons.check_circle_rounded, _p.success),
      _GridFeedbackKind.wrong =>
        _active
            ? (Icons.cancel_rounded, _p.error)
            : (Icons.info_outline_rounded, null),
      _GridFeedbackKind.hint => (Icons.lightbulb_outline_rounded, _p.accent),
      _GridFeedbackKind.info => (Icons.info_outline_rounded, null),
    };
    return [
      Semantics(
        liveRegion: true,
        child: ArenaNote(
          text: feedback,
          icon: icon,
          color: color,
        ),
      ),
      const SizedBox(height: 10),
    ];
  }

  // Me | VS | bot: the online scoreboard without a clock.
  Widget _scoreCard() {
    final userTurn = _run['turn'] != 'bot';
    final level = _levels['${_run['difficulty'] ?? _difficulty}'] ?? 'Orta';
    final unit = _reverse ? 'eksen' : 'kutu';
    final user = (_run['userScore'] as num? ?? 0).toInt();
    final bot = (_run['botScore'] as num? ?? 0).toInt();
    if (_active && MediaQuery.viewInsetsOf(context).bottom > 100) {
      return _CompactGridScoreStrip(
        key: const ValueKey('grid-score'),
        userScore: user,
        botLabel: '$level bot',
        botScore: bot,
        userTurn: userTurn,
      );
    }
    return ClubRaceScoreCard(
      key: const ValueKey('grid-score'),
      me: ClubRaceSide(
        name: 'Sen',
        score: user,
        wrong: 0,
        caption: _run['assisted'] == true
            ? '$user $unit · Yardımlı'
            : '$user $unit',
      ),
      rival: ClubRaceSide(
        name: '$level bot',
        score: bot,
        wrong: 0,
        caption: '$bot $unit',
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

  // Who opened, the bot's last move and the record, under the scoreboard.
  List<Widget> _notes() {
    final records = rewardMap(
      _data[_run['assisted'] == true ? 'assistedRecords' : 'records'],
    );
    final record = rewardMap(records['${widget.mode}:${_run['difficulty']}']);
    return [
      if (_bot && _run['botFirst'] == true && _active)
        _line(
          'Bu maçta bot önce başladı.',
          _p.muted,
          icon: Icons.flag_outlined,
        ),
      if (_run['botNote'] != null)
        _line(
          '${_run['botNote']}',
          hubAmber(context),
          icon: Icons.smart_toy_outlined,
        ),
      if (record.isNotEmpty)
        _line(
          'Rekor ${record['best'] ?? 0} · ${record['completed'] ?? 0} tamamlanan'
          '${_bot ? ' · ${record['wins'] ?? 0} galibiyet' : ''}',
          _p.muted,
          icon: Icons.emoji_events_outlined,
        ),
    ];
  }

  static const _levels = {'easy': 'Kolay', 'medium': 'Orta', 'hard': 'Zor'};

  // Bot level for the next board; the server keeps it for the whole match.
  Widget _levelPicker() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reverse = _reverse;
    final about = {
      'easy': reverse
          ? 'Bot sık sık yanlış kriter söyler.'
          : 'Bot sık sık pas geçer, üçlünü engellemez.',
      'medium': reverse
          ? 'Bot çoğu turda doğru kriteri bulur.'
          : 'Bot çoğu turda doğru oynar, üçlünü bazen engeller.',
      'hard': reverse
          ? 'Bot nadiren hata yapar.'
          : 'Bot nadiren hata yapar, üçlünü her zaman engeller.',
    };
    return ArenaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bot seviyesi',
            style: _text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final level in _levels.keys)
                ChoiceChip(
                  key: ValueKey('grid-level-$level'),
                  label: Text(_levels[level]!),
                  selected: _difficulty == level,
                  showCheckmark: false,
                  backgroundColor: dark
                      ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                      : _p.surface,
                  selectedColor: _p.accent.withValues(
                    alpha: dark ? 0.24 : 0.16,
                  ),
                  side: BorderSide(
                    color: _difficulty == level
                        ? _p.accent.withValues(alpha: dark ? 0.85 : 0.72)
                        : (dark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _p.border),
                    width: _difficulty == level ? 1.4 : 1.0,
                  ),
                  labelStyle: _text.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _difficulty == level
                        ? (dark ? Colors.white : _p.accent)
                        : _p.text,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _difficulty = level),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            about[_difficulty] ?? '',
            style: _text.bodySmall?.copyWith(color: _p.muted),
          ),
        ],
      ),
    );
  }

  Widget? _rewardCard() =>
      widget.rewardCard?.call('grid_result') ??
      (widget.service == null
          ? const RewardedCoinCard(placement: 'grid_result')
          : null);

  // Solo: assisted state, score and wrong answers.
  Widget _header() {
    final cost = (_run['wrongCost'] as num? ?? 0).toInt();
    Widget score(
      String label,
      String value,
      String note,
      Color color,
      bool lit,
    ) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: lit
              ? color.withValues(alpha: .08)
              : _p.background.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: lit ? color.withValues(alpha: .7) : _p.border,
            width: lit ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              upperTr(label),
              style: _text.labelMedium?.copyWith(
                color: _p.muted,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: _text.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: lit ? color : _p.text,
              ),
            ),
            Text(note, style: _text.bodySmall?.copyWith(color: _p.muted)),
          ],
        ),
      ),
    );
    return ArenaCard(
      glow: _p.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ArenaPill(
                dot: _run['assisted'] == true ? Arena.bot : Arena.lime,
                child: Text(
                  _run['assisted'] == true
                      ? 'Yardımlı · Ayrı sonuç kaydı'
                      : 'Yardımsız',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              score(
                'Sen',
                '${_run['userScore'] ?? 0}',
                'puan',
                _p.accent,
                _active,
              ),
              const SizedBox(width: 10),
              score(
                'Yanlış',
                '${_run['wrong'] ?? 0}',
                cost > 0 ? 'her biri −$cost puan' : 'cezasız',
                _p.error,
                false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(String text, Color color, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(text, style: _text.bodyMedium?.copyWith(color: color)),
        ),
      ],
    ),
  );

  Widget _board() {
    final rawRows = _list('rows'), rawCols = _list('cols');
    final rowsK = [
      for (final r in rawRows) r == null ? null : rewardMap(r),
    ];
    final colsK = [
      for (final c in rawCols) c == null ? null : rewardMap(c),
    ];
    return SharedGridClassicBoard(
      rows: rowsK,
      cols: colsK,
      cell: _cellData,
    );
  }

  bool _known(int i) {
    final rows = _list('rows'), cols = _list('cols');
    return rows.length > i ~/ 3 &&
        cols.length > i % 3 &&
        rows[i ~/ 3] != null &&
        cols[i % 3] != null;
  }

  SharedGridCellData _cellData(int i) {
    final cell = rewardMap(rewardMap(_run['cells'])['$i']);
    final mine = cell['owner'] == 1, selected = _target == i;
    final pending = rewardMap(_run['pending']);
    final hasPending = pending.isNotEmpty;
    final verified = rewardMap(pending['player']).isNotEmpty;
    // Random: an empty anchor whose row and column are still unnamed.
    final anchor =
        _random && const [2, 4, 6].contains(i) && cell.isEmpty && !_known(i);
    // Legacy/resumed session with an already-verified pending player still places in 1 tap.
    final placing = anchor && verified && _canPlay;
    // Online-standard 1-step Random Grid: when a pair is drawn, tap an empty anchor to select it.
    final openAnchor = anchor && hasPending && !verified && _canPlay;
    final available =
        _canPlay &&
        cell.isEmpty &&
        (!_random || (!hasPending && _known(i)));
    final canSelect = available || openAnchor;
    final player = rewardMap(cell['player']);
    return SharedGridCellData(
      key: ValueKey('grid-cell-$i'),
      emptyPlus: canSelect || selected || placing,
      semantics: anchor ? 'Çapa · ${_cellCriteria(i)}' : _cellCriteria(i),
      player: cell.isEmpty ? null : player,
      state: selected || placing
          ? ArenaTileState.selected
          : cell.isEmpty
          ? (canSelect || (anchor && !_active) || !_active
                ? ArenaTileState.idle
                : ArenaTileState.locked)
          : mine
          ? ArenaTileState.mine
          : ArenaTileState.bot,
      tag: selected
          ? 'SEÇİLİ'
          : placing
          ? 'YERLEŞTİR'
          : anchor
          ? 'ÇAPA'
          : cell.isEmpty
          ? null
          : _bot
          ? (mine ? 'SEN' : 'BOT')
          : (cell['bonus'] as num? ?? 0) > 0
          ? '+${20 + (cell['bonus'] as num).toInt()}'
          : '+20',
      onTap: placing
          ? () => _act('place', {'target': i, 'swap': _swap})
          : canSelect
          ? () => _select(i)
          : null,
    );
  }

  // Reverse: the nine players; tap an axis around them to name what they share.
  Widget _reverseBoard() {
    final axes = rewardMap(_run['axes']);
    final players = [for (final p in _list('witnesses')) rewardMap(p)];
    return SharedGridReverseBoard(
      players: players,
      axis: (i) {
        final a = rewardMap(axes['$i']);
        final name = '${i < 3 ? 'Satır' : 'Sütun'} ${i % 3 + 1}';
        if (a.isEmpty) {
          final chosen = _target == i;
          return SharedGridAxisData(
            key: ValueKey('grid-axis-$i'),
            state: chosen ? ArenaTileState.selected : ArenaTileState.idle,
            tag: chosen ? 'SEÇİLİ' : null,
            criterion: {'label': '$name ?', 'type': 'unknown'},
            onTap: _canPlay ? () => _select(i) : null,
          );
        }
        return SharedGridAxisData(
          state: a['owner'] == 1 ? ArenaTileState.mine : ArenaTileState.bot,
          tag: a['owner'] == 1 ? 'SEN' : (_bot ? 'BOT' : null),
          criterion: {
            'id': a['criterionId'],
            'label': a['label'],
            // "club:7" -> club, so the solved axis shows its crest, flag or TD mark.
            'type': '${a['criterionId'] ?? ''}'.split(':').first,
            'value': '${a['criterionId'] ?? ''}'.split(':').last,
          },
        );
      },
    );
  }

  // After the game: an answer for every empty cell, or each axis' accepted criteria.
  Widget _summary() {
    final solutions = rewardMap(_run['solutions']);
    final accepted = _list('accepted');
    if (solutions.isEmpty && accepted.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : _p.border;
    final entries = solutions.entries.toList();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ArenaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  accepted.isNotEmpty
                      ? Icons.fact_check_outlined
                      : Icons.lightbulb_outline_rounded,
                  size: 18,
                  color: _p.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    accepted.isNotEmpty
                        ? 'Kabul edilen kriterler'
                        : 'Boş kalan kutulara örnek cevaplar',
                    style: _text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (accepted.isNotEmpty)
              for (var i = 0; i < accepted.length; i++) ...[
                if (i > 0) Divider(height: 12, color: dividerColor),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _p.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${i < 3 ? 'Satır' : 'Sütun'} ${i % 3 + 1}: '
                        '${(accepted[i] as List? ?? const []).join(' · ')}',
                        style: _text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ]
            else
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) Divider(height: 12, color: dividerColor),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Arena.lime,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_cellCriteria(int.parse(entries[i].key)).replaceAll('\n', ' · ')}: '
                        '${rewardMap(entries[i].value)['name']}',
                        style: _text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
          ],
        ),
      ),
    );
  }

  // Random: identical single-step pair card as the Online 1v1 arena.
  List<Widget> _pairArea() {
    final pending = rewardMap(_run['pending']);
    final rounds = (_run['roundsUsed'] as num? ?? 0).toInt();
    final criteria = [
      for (final c in pending['criteria'] as List? ?? const []) rewardMap(c),
    ];
    final player = rewardMap(pending['player']);
    return [
      SharedGridRandomPairPanel(
        criteria: criteria,
        myTurn: _canPlay,
        swapAxes: _swap,
        swapKey: const ValueKey('grid-swap'),
        cancelKey: const ValueKey('grid-cancel-pair'),
        onCancel: _canPlay ? () => _act('cancel') : null,
        onSwapChanged: _canPlay ? (v) => setState(() => _swap = v) : null,
        canDraw: _canPlay && rounds < 3,
        onDraw: _canPlay ? () => _act('generate') : null,
        myTask: player.isEmpty
            ? 'Ortak futbolcuyu yaz ve boş bir çapaya yerleştir.'
            : '${player['name']} doğrulandı. Tahtada boş bir ÇAPA kutusuna dokun.',
        rivalTask: 'Bot bu ikiliyi oynuyor.',
        emptyNote: rounds >= 3
            ? 'Üç çift yerleşti; başlıkları açılmış boş kutuları doldur.'
            : null,
      ),
    ];
  }

  // The selected target and its paid hint; the answer goes in the bar below.
  Widget _targetCard() {
    final text = rewardMap(_run['hints'])[_hintKey];
    final hintTarget = _hintTarget;
    final pendingCriteria = [
      for (final c in rewardMap(_run['pending'])['criteria'] as List? ?? const [])
        rewardMap(c),
    ];
    final title = (_target == 'pending' || _isPendingAnchor(_target))
        ? (pendingCriteria.length == 2
              ? '${_criterion(pendingCriteria[0])} × ${_criterion(pendingCriteria[1])}'
              : 'Bekleyen kulüp çifti')
        : _reverse
        ? '${(_target as int) < 3 ? 'Satır' : 'Sütun'} ${(_target as int) % 3 + 1} · ortak kriter'
        : _cellCriteria(_target as int);
    final v2Entry = hintEntry(
      _run,
      target: hintTarget,
      targetLabel: title,
      openedTargets: _hintTargets,
      disabled: !_canPlay,
      send: (p) => _act('hint', {'target': hintTarget, ...p}, title),
      watch: (id) => _watch(itemId: id),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaCard(
            glow: Arena.lime,
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _p.limeTint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Arena.lime.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Icon(
                    Icons.adjust_rounded,
                    color: Arena.lime,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SEÇİLİ HEDEF',
                        style: _text.labelSmall?.copyWith(
                          color: Arena.lime,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        title,
                        style: _text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Seçimi kaldır',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() {
                    _target = null;
                    _answer.clear();
                    _suggestions = [];
                    _searchEpoch++;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ArenaHintCard(
            children: [
              if (text != null)
                Text('$text', style: _text.bodyMedium)
              else if (v2Entry != null)
                v2Entry
              else ...[
                Text(
                  _reverse
                      ? 'Temel destek ortak kriterin türünü daraltır.'
                      : 'Temel destek geçerli bir adayın milliyet ve mevki grubunu verir.',
                ),
                const Text('Kullanılırsa sonuç Yardımlı olarak kaydolur.'),
                const SizedBox(height: 8),
                PaidHintButton(
                  session: _run,
                  sku: 'boost_basic',
                  label: 'Temel bilgi',
                  disabled: !_canPlay,
                  onUse: (payment) =>
                      _act('hint', {'target': hintTarget, ...payment}),
                  onWatch: _watch,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _pick(Map<String, dynamic> p) {
    if (_blockedReason != null) return;
    _act(
      'guess',
      _reverse
          ? {'target': _target, 'answer': p['id']}
          : {
              'target': _target,
              'playerId': p['id'],
              if (_isPendingAnchor(_target)) 'swap': _swap,
            },
    );
  }

  // Pinned over the keyboard, as in the online arena. Reverse also sends typed text.
  Widget _inputBar() {
    final typed = _answer.text.trim();
    void sendTyped() {
      if (_blockedReason != null) return;
      _act('guess', {'target': _target, 'answer': typed});
    }

    return ClubRaceInputBar(
      key: const ValueKey('grid-input'),
      controller: _answer,
      onChanged: _find,
      onSubmitted: (_) {
        if (_blockedReason != null) return;
        if (_reverse && typed.length >= 2) {
          sendTyped();
        } else if (_suggestions.length == 1) {
          _pick(_suggestions.first);
        }
      },
      results: [
        for (final r in _suggestions) _reverse ? {...r, 'name': r['label']} : r,
      ],
      onPick: _pick,
      onSend: sendTyped,
      selected: _reverse && typed.length >= 2 ? {'name': typed} : null,
      searching: _searching,
      noMatch: !_reverse && _noMatch,
      searchError: _searchError,
      lockSeconds: 0,
      outOfWrong: false,
      blocked: _blockedReason,
      sending: _busy,
      showSend: _reverse,
      label: _reverse ? 'Ortak kriter ara' : 'Futbolcu ara',
      hint: _reverse
          ? 'Kulüp, milliyet, mevki ya da TD; dokun, gitsin'
          : 'En az 2 harf; öneriye dokun, gitsin',
    );
  }
}

class _CompactGridScoreStrip extends StatelessWidget {
  const _CompactGridScoreStrip({
    super.key,
    required this.userScore,
    required this.botLabel,
    required this.botScore,
    required this.userTurn,
  });

  final int userScore;
  final String botLabel;
  final int botScore;
  final bool userTurn;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final turnColor = userTurn ? Arena.lime : Arena.bot;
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
                      'Sen $userScore',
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
                    color: turnColor.withValues(alpha: dark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: turnColor.withValues(alpha: 0.48),
                    ),
                  ),
                  child: Text(
                    userTurn ? 'SIRA SENDE' : 'BOT OYNUYOR',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: turnColor,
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
                      '$botLabel $botScore',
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

class _GridRuleStrip extends StatefulWidget {
  const _GridRuleStrip({required this.text});

  final String text;

  @override
  State<_GridRuleStrip> createState() => _GridRuleStripState();
}

class _GridRuleStripState extends State<_GridRuleStrip> {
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
                          'Kurallar',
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
