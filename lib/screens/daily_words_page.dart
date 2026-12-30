import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_feedback.dart';
import '../app/route_appearance.dart';
import '../models/daily_words.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/daily_words_service.dart';
import '../services/game_error.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart' show ArenaNote;
import '../widgets/game_ui.dart';
import '../widgets/hint_panel.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';

List<Map<String, dynamic>> _rows(dynamic raw) =>
    (raw is List ? raw : const []).map((r) => rewardMap(r)).toList();

const _anagramHintLabels = {
  'milliyet': 'Milliyet',
  'mevki': 'Mevki',
  'son_harf': 'Son harf',
  'bir_kulup': 'Bir kulübü',
  'ilk_harf': 'İlk harf',
};

class _LingoWordFormatter extends TextInputFormatter {
  const _LingoWordFormatter(this.maxLength);
  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalized = dailyWordKey(newValue.text);
    final clipped = normalized.length > maxLength
        ? normalized.substring(0, maxLength)
        : normalized;
    final rawOffset = newValue.selection.baseOffset.clamp(
      0,
      newValue.text.length,
    );
    final mappedOffset = dailyWordKey(
      newValue.text.substring(0, rawOffset),
    ).length.clamp(0, clipped.length);
    return TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: mappedOffset),
    );
  }
}

class DailyWordsPage extends StatefulWidget {
  const DailyWordsPage({super.key, required this.mode, this.service});
  final String mode;
  final DailyWordsService? service;
  @override
  State<DailyWordsPage> createState() => _DailyWordsPageState();
}

class _DailyWordsPageState extends State<DailyWordsPage>
    with WidgetsBindingObserver {
  late final _service = widget.service ?? DailyWordsService();
  final _answer = TextEditingController();
  final _answerFocus = FocusNode();
  final _gameAnchor = GlobalKey();
  final _scroll = ScrollController();
  final _clock = Stopwatch();
  StreamSubscription<dynamic>? _auth;
  Timer? _ticker;
  Map<String, dynamic> _status = {}, _session = {};
  bool _busy = false,
      _changedAccount = false,
      _records = false,
      _archive = false,
      _resumed = true;
  String? _fatalError, _actionError, _owner, _lettersKey;
  List<String> _letters = [];
  final _rng = Random();
  int _mutationSeq = 0;
  bool get _weekly => widget.mode == 'passa_weekly';
  bool get _lingo => widget.mode == 'daily_lingo';
  bool get _practice => widget.mode == 'anagram_practice';
  bool get _anagram => widget.mode == 'daily_anagram' || _practice;
  bool get _finished => _session['finished'] == true;
  bool get _offline => _status['offline'] == true;
  int get _now =>
      (_session['serverNow'] as num? ?? _status['serverNow'] as num? ?? 0)
          .toInt() +
      _clock.elapsedMilliseconds;
  int get _seconds => (((_session['deadline'] as num? ?? _now) - _now) / 1000)
      .ceil()
      .clamp(0, 240);
  bool get _locked =>
      _busy ||
      _fatalError != null ||
      _changedAccount ||
      _offline ||
      _archive ||
      _finished ||
      _status['availability'] != true ||
      _weekly && _session.isNotEmpty && _seconds == 0;
  List<Map<String, dynamic>> get _rounds => _rows(_session['rounds']);
  Map<String, dynamic> get _round =>
      _rounds.isEmpty ? {} : _rounds[(_session['index'] as num? ?? 0).toInt()];

  String get _modeAsset => _lingo
      ? kArenaJeModeFutbolLingoAsset
      : _anagram
      ? kArenaJeModeAnagramAsset
      : kArenaJeModePassaparolaAsset;

  @override
  void initState() {
    super.initState();
    if (widget.service == null) WarmUp.functions(const ['actDailyWords']);
    WidgetsBinding.instance.addObserver(this);
    _owner = AuthService.uid;
    _auth = AuthService.authStateChanges.listen((u) {
      if (_owner != null && u?.uid != _owner && mounted) {
        setState(() {
          _changedAccount = true;
          _status = {};
          _session = {};
          _answer.clear();
          _letters = [];
          _fatalError = 'Hesap değişti. Ekranı yeniden aç.';
          _actionError = null;
        });
      }
      _owner ??= u?.uid;
    });
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          !_resumed ||
          _changedAccount ||
          _records ||
          _archive ||
          _session.isEmpty ||
          _finished) {
        return;
      }
      if (_weekly) setState(() {});
      if (!_busy &&
          !_offline &&
          _fatalError == null &&
          (_weekly && _seconds == 0 ||
              !_weekly &&
                  _now >= (_session['closesAt'] as num? ?? double.infinity))) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _ticker?.cancel();
    _answer.dispose();
    _answerFocus.dispose();
    _scroll.dispose();
    _clock.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && !_busy && !_changedAccount && !_archive) _load();
  }

  void _accept(Map<String, dynamic> status) {
    _status = status;
    _setSession(rewardMap(status['session']));
    _clock
      ..reset()
      ..start();
  }

  /// Right and wrong answers so far: anagram / passaparola rounds, or the
  /// Lingo guesses (solved when the finished result says so).
  static Map<String, int> _answerCounts(Map<String, dynamic> s) {
    final rounds = _rows(s['rounds']);
    if (rounds.isNotEmpty) {
      return {
        'correct': rounds.where((r) => r['status'] == 'correct').length,
        'wrong': rounds
            .where((r) => ['wrong', 'timeout', 'revealed'].contains(r['status']))
            .length,
      };
    }
    final guesses = _rows(s['guesses']).length;
    final solved =
        s['finished'] == true && (rewardMap(s['result'])['solved'] ?? 0) == 1
        ? 1
        : 0;
    return {'correct': solved, 'wrong': guesses - solved};
  }

  void _setSession(Map<String, dynamic> value) {
    final old = _session['questionId'];
    _session = value;
    if (old != value['questionId']) _answer.clear();
    if (_anagram && _rounds.isNotEmpty) {
      final key =
          '${value['packId']}|${_round['questionId']}|${_round['scrambledLetters']}';
      if (_lettersKey != key) {
        _lettersKey = key;
        _letters = '${_round['scrambledLetters'] ?? ''}'.split('');
      }
    }
  }

  Future<void> _run(
    Future<void> Function() body, {
    bool fatal = false,
  }) async {
    if (!mounted || _changedAccount || _busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
      if (fatal) _fatalError = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted && !_changedAccount) {
        setState(() {
          if (fatal || _status.isEmpty) {
            _fatalError = _errorMessage(e);
          } else {
            _actionError = _errorMessage(e);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() {
    _mutationSeq++;
    return _run(() async {
      final firstLoad = _status.isEmpty;
      final status = await _service
          .load(widget.mode)
          .timeout(const Duration(seconds: 30));
      if (status['availability'] is! bool) {
        throw StateError('Günlük içerik alınamadı. Yeniden bağlanmayı dene.');
      }
      if (mounted && !_changedAccount) {
        setState(() {
          _accept(status);
          _archive = false;
        });
        if (firstLoad && _scroll.hasClients) _scroll.jumpTo(0);
      }
    }, fatal: true);
  }

  Future<void> _act(String action, [Map<String, dynamic> payment = const {}]) {
    final seq = ++_mutationSeq;
    return _run(() async {
      final response = await _service
          .mutate({
            'mode': widget.mode,
            'period': _session['period'] ?? _status['period'],
            'packId': _session['packId'] ?? _status['packId'],
            'contentVersion':
                _session['contentVersion'] ?? _status['contentVersion'],
            'revision': _session['revision'],
            'questionId': _session['questionId'],
            'action': action,
            if (_practice && action == 'start')
              'expectedEnergyCost': _status['energyCost'],
            if (action == 'guess') 'answer': _answer.text,
            ...payment,
          })
          .timeout(const Duration(seconds: 30));
      if (!mounted || _changedAccount) return;
      final before = _session;
      setState(() {
        _setSession(rewardMap(response['session']));
        if (response['playStreak'] != null ||
            response['records'] != null ||
            response['assistedRecords'] != null) {
          _status = {
            ..._status,
            if (response['playStreak'] != null)
              'playStreak': response['playStreak'],
            if (response['records'] != null) 'records': response['records'],
            if (response['assistedRecords'] != null)
              'assistedRecords': response['assistedRecords'],
          };
        }
        _clock
          ..reset()
          ..start();
        _answer.clear();
      });
      if (action == 'guess' || action == 'pass') {
        AppFeedback.answerFrom(_answerCounts(before), _answerCounts(_session));
      }
      if (_scroll.hasClients && ['next', 'start'].contains(action)) {
        _scroll.jumpTo(0);
      }
      unawaited(_refreshStatus(seq));
    });
  }

  Future<void> _refreshStatus(int seq) async {
    try {
      final status = await _service
          .load(widget.mode)
          .timeout(const Duration(seconds: 30));
      if (!mounted || _changedAccount || _busy || seq != _mutationSeq) return;
      final incoming = rewardMap(status['session']);
      final currentRev = _session['revision'] as num?;
      final incomingRev = incoming['revision'] as num?;
      if (_session.isNotEmpty &&
          incoming.isNotEmpty &&
          incoming['packId'] == _session['packId'] &&
          incoming['period'] == _session['period'] &&
          currentRev != null &&
          incomingRev != null &&
          incomingRev < currentRev) {
        return;
      }
      setState(() => _accept(status));
    } catch (_) {
      // A failed background refresh changes nothing; the next move or Yenile retries.
    }
  }

  Widget _paidHint(
    String action,
    String sku,
    String label, {
    bool disabled = false,
  }) => PaidHintButton(
    session: _session,
    sku: sku,
    label: label,
    disabled: _locked || disabled,
    onUse: (payment) => _act(action, payment),
    onWatch: () {
      _mutationSeq++;
      return _run(() async {
        await _service.watchHint(_session, sku);
        final status = await _service.load(widget.mode);
        if (mounted && !_changedAccount) setState(() => _accept(status));
      });
    },
  );

  Future<void> _history(String period) {
    _mutationSeq++;
    return _run(() async {
      final value = await _service
          .history(widget.mode, period)
          .timeout(const Duration(seconds: 30));
      if (!mounted || _changedAccount) return;
      setState(() {
        _archive = true;
        _records = false;
        _setSession(rewardMap(value['session']));
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }, fatal: true);
  }

  void _shuffleLettersLocally() {
    if (_locked || _letters.isEmpty) return;
    final current = _letters.join();
    final answer = '${_round['answer'] ?? ''}';
    final next = [..._letters];
    if (next.toSet().length > 1) {
      for (var attempt = 0; attempt < 8; attempt++) {
        next.shuffle(_rng);
        final candidate = next.join();
        if (candidate != current && candidate != answer) break;
      }
      if (next.join() == current || next.join() == answer) {
        next.add(next.removeAt(0));
      }
    }
    setState(() {
      _letters = next;
      _actionError = null;
    });
  }

  Future<void> _confirmReveal() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bu cevabı açalım mı?'),
        content: const Text(
          'Bu futbolcu 0 puanla kapanır ve sonraki tura geçersin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cevabı aç'),
          ),
        ],
      ),
    );
    if (yes == true && mounted && !_locked) await _act('reveal');
  }

  Future<void> _confirmPassaSkip() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Soruyu boş bırak?'),
        content: const Text(
          'Bu harf yanlış sayılır ve bir sonraki soruya geçilir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Boş bırak'),
          ),
        ],
      ),
    );
    if (yes == true && mounted && !_locked) await _act('skip');
  }

  Future<void> _giveup() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cevabı gösterip bitir?'),
        content: Text(
          _practice
              ? 'Bu sekizli seri kapanır. Yeni seri ekranında görünen enerji bedeliyle başlar. Sayfadan çıkmak ilerlemeni korur.'
              : 'Bu resmî sonuç kilitlenir. Coin, XP veya üçleme hakkı kazanılmaz. Sayfadan çıkmak ise ilerlemeni korur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Devam et'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bitir'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _act('giveup');
  }

  Widget _vipActionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark
              ? PitchColors.vipGlassRaised.withValues(alpha: 0.84)
              : p.surface.withValues(alpha: 0.92),
          border: Border.all(
            color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
          ),
        ),
        child: IconButton(
          padding: EdgeInsets.zero,
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 20),
        ),
      ),
    );
  }

  List<Widget> _appBarActions() => [
    if (!_practice)
      _vipActionButton(
        tooltip: '30 günlük arşiv',
        icon: Icons.calendar_month_outlined,
        onPressed: _busy || _changedAccount || _status.isEmpty
            ? null
            : () => setState(() {
                _records = !_records;
              }),
      ),
    _vipActionButton(
      tooltip: 'Yenile',
      icon: Icons.refresh_rounded,
      onPressed: _busy || _changedAccount ? null : _load,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 24;
    final inMatch = _session.isNotEmpty && !_records && !_archive;
    return ManagerVipScaffold(
      variant: inMatch
          ? StadiumBackdropVariant.match
          : StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(dailyWordsTitle(widget.mode), maxLines: 2),
        toolbarHeight: largeText ? 96 : 64,
        actions: largeText ? null : _appBarActions(),
        bottom: largeText
            ? PreferredSize(
                preferredSize: const Size.fromHeight(49.2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 48,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: _appBarActions(),
                      ),
                    ),
                    const ManagerAppBarHairline(),
                  ],
                ),
              )
            : const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: GameContent(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (_status.isEmpty) ...[
                _welcome(),
                const SizedBox(height: 14),
                if (_busy) _loadingPanel(),
              ] else if (_busy) ...[
                Semantics(
                  label: 'Oyun eşitleniyor',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const LinearProgressIndicator(minHeight: 4),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_fatalError != null) _errorPanel(),
              if (_actionError != null &&
                  (_session.isEmpty ||
                      _finished ||
                      _records ||
                      _archive ||
                      (_anagram && _round['status'] != 'pending')))
                _actionErrorBanner(),
              if (_status['notice'] != null) _notice('${_status['notice']}'),
              if (_status.isNotEmpty) ...[
                _facts(),
                const SizedBox(height: 12),
                if (_archive) ...[
                  MatchdayVipPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        const Text('Arşiv · Salt okunur · Ödülsüz görüntüleme'),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () {
                                  _archive = false;
                                  _load();
                                },
                          child: const Text('Bugüne dön'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_records)
                  ..._archivePanel()
                else ...[
                  if (_status['availability'] != true && !_archive)
                    _notice(
                      '${_status['reason'] ?? 'Bugünün içeriği henüz hazır değil.'}',
                    ),
                  if (_fresh) ...[_introCard(), const SizedBox(height: 14)],
                  SizedBox(key: _gameAnchor),
                  if (_session.isEmpty)
                    ..._intro()
                  else if (_lingo)
                    ..._lingoPanel()
                  else if (_anagram)
                    ..._anagramPanel()
                  else
                    ..._passaPanel(),
                  if (_finished) ..._resultPanel(),
                  if (_practice && _finished) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed:
                            _busy ||
                                _offline ||
                                _changedAccount ||
                                _fatalError != null
                            ? null
                            : () => _act('start'),
                        child: Text(
                          'Yeni seri · ${_status['energyCost'] ?? 0} enerji',
                        ),
                      ),
                    ),
                  ],
                  if (_session.isNotEmpty && !_finished && !_archive)
                    TextButton(
                      onPressed: _locked ? null : _giveup,
                      child: const Text('Cevabı göster / bırak'),
                    ),
                  const SizedBox(height: 16),
                  if (!_practice) ..._trioPanel(),
                  if (widget.mode == 'passa_daily')
                    _linkRow(
                      icon: Icons.timelapse,
                      title: 'Haftalık Klasik',
                      subtitle: '29 harf / 240 sn · Haftada tek resmî sonuç',
                      mode: 'passa_weekly',
                    ),
                  if (widget.mode == 'daily_anagram')
                    _linkRow(
                      icon: Icons.track_changes_rounded,
                      title: 'Sekizli Pratik',
                      subtitle: '8 futbolcu · Coin / XP ödülü yok',
                      mode: 'anagram_practice',
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _errorMessage(Object error) => gameErrorMessage(error);

  /// A daily game no move has touched yet opens with its rules card.
  bool get _fresh =>
      _session.isNotEmpty &&
      !_finished &&
      !_archive &&
      !_records &&
      !_practice &&
      !_weekly &&
      (_session['attempts'] as num? ?? 0) == 0;

  /// Date, cost and allowance as smoky VIP glass tiles.
  Widget _facts() {
    final (label, value) = _weekly
        ? ('HARF', '29 harf')
        : _lingo
        ? ('HAK', '6 tahmin')
        : _practice
        ? ('SERİ', '8 futbolcu')
        : _anagram
        ? ('HEDEF', '3 futbolcu')
        : ('HARF', '7 harf');
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget tile(String caption, String text, Color color) => Expanded(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark
              ? PitchColors.vipGlass.withValues(alpha: 0.88)
              : p.surface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: dark ? Colors.white.withValues(alpha: 0.13) : p.border,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 10,
              right: 10,
              height: 1.3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      color.withValues(alpha: dark ? 0.50 : 0.32),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              child: Column(
                children: [
                  Text(caption, style: hubCaps(context)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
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
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile('TARİH', '${_session['period'] ?? _status['period']}', p.text),
          const SizedBox(width: 8),
          tile(
            'MALİYET',
            _practice
                ? 'Yeni seri: ${_status['energyCost'] ?? 0} enerji'
                : '0 enerji',
            p.limeInk,
          ),
          const SizedBox(width: 8),
          tile(label, value, p.accent),
        ],
      ),
    );
  }

  String get _introTitle => _lingo
      ? 'Bir kelime. Altı şans.'
      : _anagram
      ? 'Harfleri çöz, futbolcuyu bul.'
      : _weekly
      ? 'Haftanın büyük çemberi'
      : 'Yedi harf, yedi futbol sorusu.';

  String get _introMessage => _lingo
      ? 'Futbolcu, kulüp veya ülkeyi bul. Her tahminde harflerin konumunu keşfet.'
      : _practice
      ? '8 futbolcu, her turda 3 tahmin. 24 saat içinde aynı seriye dön. İpuçları puanı azaltır; Coin/XP ödülü yoktur.'
      : _anagram
      ? 'Üç futbolcunun karışık harflerini doğru sıraya koy.'
      : _weekly
      ? '29 harf, Ğ dahil. 240 saniye boyunca çöz; her soruda bir pas hakkın var. Süre arka planda da ilerler. Haftada tek resmî sonuç.'
      : 'İpuçlarını oku, harfle başlayan ya da harfi içeren cevabı bul. Süre sınırı yok; her soruda bir pas hakkın var.';

  IconData get _introIcon => _lingo
      ? Icons.text_fields_rounded
      : _anagram
      ? Icons.shuffle_rounded
      : Icons.abc_rounded;

  /// Moves to the game below the intro and opens the keyboard.
  void _startPlaying() {
    final anchor = _gameAnchor.currentContext;
    if (anchor != null) {
      Scrollable.ensureVisible(
        anchor,
        duration: const Duration(milliseconds: 300),
      );
    }
    _answerFocus.requestFocus();
  }

  /// Rules card for a fresh daily game: what to solve, how it is marked and
  /// a button that takes the player to the first move.
  Widget _introCard() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _lingo ? p.accent : p.gold;
    final text = Theme.of(context).textTheme;
    final round = _round;
    final letters = '${round['scrambledLetters'] ?? ''}'.split('')
      ..removeWhere((l) => l.trim().isEmpty);
    Widget swatch(String label, String mark) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: _markColor(mark),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: text.labelMedium)),
      ],
    );
    Widget fact(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: p.accent),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: text.labelLarge)),
      ],
    );
    return HubHeroCard(
      accent: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArenaJeEmblemBadge(
                assetPath: _modeAsset,
                size: 56,
                accent: accent,
                fallback: HubIconBox(_introIcon, size: 50, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HubPill(
                      'GÜNLÜK MOD',
                      color: p.limeInk,
                      background: p.limeTint,
                      dot: true,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _introTitle,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_introMessage, style: text.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: 12),
          Divider(
            height: 1,
            color: dark ? Colors.white.withValues(alpha: 0.10) : p.border,
          ),
          const SizedBox(height: 12),
          if (_lingo)
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                swatch('Doğru yer', 'exact'),
                swatch('Yanlış yer', 'present'),
                swatch('Yok', 'absent'),
              ],
            )
          else if (_anagram) ...[
            Row(
              children: [
                Expanded(
                  child: Text('KARIŞIK HARFLER', style: hubCaps(context)),
                ),
                Text(
                  '${(_session['index'] as num? ?? 0).toInt() + 1} / '
                  '${_rounds.length} futbolcu',
                  style: text.labelLarge?.copyWith(color: p.accent),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final letter in letters)
                    Container(
                      width: 38,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: dark
                            ? PitchColors.vipGlassDeep.withValues(alpha: 0.90)
                            : p.background.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: dark ? 0.42 : 0.30),
                        ),
                      ),
                      child: Text(
                        letter,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ] else
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                fact(Icons.all_inclusive_rounded, 'Süre serbest'),
                fact(Icons.redo_rounded, '1 pas / soru'),
              ],
            ),
          const SizedBox(height: 14),
          PitchAction(
            label: _lingo
                ? 'Kelimeyi bulmaya başla'
                : _anagram
                ? 'Harfleri çözmeye başla'
                : 'Çemberi başlat',
            icon: Icons.play_arrow_rounded,
            onPressed: _locked ? null : _startPlaying,
          ),
        ],
      ),
    );
  }

  /// Another word mode reached from this one.
  Widget _linkRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required String mode,
  }) {
    final p = PitchColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MatchdayVipPanel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => Navigator.of(context).push(
          LinkballRoute(
            builder: (_) => DailyWordsPage(mode: mode, service: widget.service),
          ),
        ),
        child: Row(
          children: [
            HubIconBox(icon, color: p.accent, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      ),
    );
  }

  Widget _welcome() {
    final p = PitchColors.of(context);
    final accent = _lingo ? p.accent : p.gold;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    final badge = ArenaJeEmblemBadge(
      assetPath: _modeAsset,
      size: largeText ? 44 : 56,
      accent: accent,
      fallback: HubIconBox(
        _introIcon,
        size: largeText ? 40 : 50,
        color: accent,
      ),
    );
    final title = Text(
      _introTitle,
      style: Theme.of(
        context,
      ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
    );
    final message = Text(
      _introMessage,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.muted),
    );
    return HubHeroCard(
      accent: accent,
      padding: EdgeInsets.all(largeText ? 14 : 18),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                badge,
                const SizedBox(height: 10),
                title,
                const SizedBox(height: 6),
                message,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                badge,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 6), message],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _loadingPanel() => MatchdayVipPanel(
    accentColor: PitchColors.of(context).accent,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Günlük içerik yükleniyor',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text('Günün bulmacası ve kayıtlı ilerlemen kontrol ediliyor.'),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: const LinearProgressIndicator(
            minHeight: 5,
            semanticsLabel: 'Günlük içerik yükleniyor',
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _practice
              ? 'Seri yalnız Başlat ile açılır; yükleme enerji harcamaz.'
              : 'Yükleme enerji veya destek hakkı harcamaz.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: PitchColors.of(context).muted),
        ),
      ],
    ),
  );

  Widget _errorPanel() => GameErrorPanel(
    message: _fatalError!,
    accountChanged: _changedAccount,
    onRetry: _busy ? null : _load,
  );

  Widget _actionErrorBanner() {
    final p = PitchColors.of(context);
    return Padding(
      key: const ValueKey('daily-words-action-error'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        liveRegion: true,
        child: MatchdayVipPanel(
          accentColor: p.error,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          borderRadius: 14,
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: p.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _actionError!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Uyarıyı kapat',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => setState(() => _actionError = null),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _practiceRecordsCard() {
    if (!_practice) return null;
    final clean = rewardMap(_status['records']);
    final assisted = rewardMap(_status['assistedRecords']);
    final best = (clean['best'] as num? ?? 0).toInt();
    final completed = (clean['completed'] as num? ?? 0).toInt();
    final aBest = (assisted['best'] as num? ?? 0).toInt();
    final aCompleted = (assisted['completed'] as num? ?? 0).toInt();
    if (best <= 0 && completed <= 0 && aBest <= 0 && aCompleted <= 0) {
      return null;
    }
    final p = PitchColors.of(context);
    return Padding(
      key: const ValueKey('practice-records-card'),
      padding: const EdgeInsets.only(top: 12),
      child: MatchdayVipPanel(
        accentColor: PitchColors.goldBright,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kişisel rekorlar',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Temiz rekor: $best / 800 · $completed seri',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.accent),
            ),
            if (aBest > 0 || aCompleted > 0) ...[
              const SizedBox(height: 2),
              Text(
                'Yardımlı rekor: $aBest / 800 · $aCompleted seri',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: hubAmber(context)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _notice(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: ArenaNote(
      icon: Icons.info_outline_rounded,
      text: text,
      color: PitchColors.of(context).accent,
    ),
  );

  List<Widget> _intro() => _archive
      ? [
          MatchdayVipPanel(
            padding: const EdgeInsets.all(16),
            child: const Text('Bu tarihte bu oyun için kayıt yok.'),
          ),
        ]
      : [
          _welcome(),
          if (_practiceRecordsCard() case final recordsCard?) recordsCard,
          if (_practice) ...[
            const SizedBox(height: 16),
            PitchAction(
              onPressed: _locked ? null : () => _act('start'),
              label:
                  'Sekizli seriyi başlat · ${_status['energyCost'] ?? 0} enerji',
            ),
          ],
          if (_weekly) ...[
            const SizedBox(height: 16),
            PitchAction(
              onPressed: _locked ? null : _confirmWeeklyStart,
              label: '240 saniyeyi başlat',
            ),
          ],
        ];

  /// Milliseconds until this week's round closes (Monday 00:00 Türkiye).
  int? get _weekLeftMs {
    final monday = DateTime.tryParse('${_status['period'] ?? ''}');
    if (monday == null) return null;
    final end = DateTime.utc(
      monday.year,
      monday.month,
      monday.day + 7,
    ).subtract(const Duration(hours: 3));
    return end.millisecondsSinceEpoch - _now;
  }

  /// The weekly round is one official try a week: say so before the clock
  /// starts, and warn when the week ends inside the 240 seconds.
  Future<void> _confirmWeeklyStart() async {
    final left = _weekLeftMs;
    final short = left != null && left < 240000;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Haftalık Klasik başlasın mı?'),
        content: Text(
          '240 saniye, 29 harf. Haftada tek resmî hak; başlatınca süre durmaz, '
          'uygulamadan çıksan da işler.'
          '${short ? '\n\nHafta ${(left / 1000).ceil()} saniye sonra bitiyor; süren bununla sınırlı.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Başlat'),
          ),
        ],
      ),
    );
    if (ok == true && mounted && !_locked) await _act('start');
  }

  List<Widget> _lingoPanel() {
    final p = PitchColors.of(context);
    final guesses = _rows(_session['guesses']);
    final length = (_session['length'] as num? ?? 5).toInt();
    final category =
        const {
          'player': 'Futbolcu',
          'club': 'Kulüp',
          'country': 'Ülke',
        }[_session['category']] ??
        '';
    final typed = dailyWordKey(_answer.text);
    final keyboard = <String, String>{};
    const order = {'absent': 0, 'present': 1, 'exact': 2};
    for (final guess in guesses) {
      final word = '${guess['word']}';
      final marks = List<String>.from(guess['marks'] as List);
      for (var i = 0; i < word.length; i++) {
        if ((order[marks[i]] ?? -1) > (order[keyboard[word[i]]] ?? -1)) {
          keyboard[word[i]] = marks[i];
        }
      }
    }
    return [
      MatchdayVipPanel(
        accentColor: p.accent,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Günün kelimesi',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (category.isNotEmpty) ManagerTag(category, active: true),
                ManagerTag('$length harf'),
                ManagerTag(
                  '${6 - guesses.length} hak kaldı',
                  color: (6 - guesses.length) <= 1 ? p.error : p.accent,
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final width = ((constraints.maxWidth - (length - 1) * 4) / length)
              .clamp(36 * scale, 58 * scale)
              .toDouble();
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              children: List.generate(
                6,
                (row) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: List.generate(length, (col) {
                      final activeRow = row == guesses.length && !_finished;
                      final word = row < guesses.length
                          ? '${guesses[row]['word']}'
                          : activeRow
                          ? typed
                          : '';
                      final letter = col < word.length ? word[col] : '';
                      final mark = row < guesses.length
                          ? '${(guesses[row]['marks'] as List)[col]}'
                          : null;
                      return Padding(
                        padding: EdgeInsets.only(
                          right: col == length - 1 ? 0 : 4,
                        ),
                        child: _tile(
                          letter,
                          width: width,
                          mark: mark,
                          active: activeRow && letter.isNotEmpty,
                          semantics: 'Satır ${row + 1}, sütun ${col + 1}',
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      if (!_finished) ...[
        const SizedBox(height: 12),
        _input(
          'Tahminini yaz',
          action: 'guess',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _lingoKeyboard(keyboard, length),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _locked
                ? null
                : () {
                    final current = dailyWordKey(_answer.text);
                    if (current.isNotEmpty) {
                      final next = current.substring(0, current.length - 1);
                      setState(() {
                        _answer.value = TextEditingValue(
                          text: next,
                          selection: TextSelection.collapsed(
                            offset: next.length,
                          ),
                        );
                        _actionError = null;
                      });
                    }
                  },
            icon: const Icon(Icons.backspace_outlined),
            label: const Text('Sil'),
          ),
        ),
        if (hintEntry(
              _session,
              disabled: _locked,
              send: (p) => _act('hint', p),
              watch: (id) {
                _mutationSeq++;
                return _run(() async {
                  await _service.watchHint(_session, 'boost_basic', itemId: id);
                  final status = await _service.load(widget.mode);
                  if (mounted && !_changedAccount) {
                    setState(() => _accept(status));
                  }
                });
              },
            )
            case final w?)
          w
        else if (_session['hintUsed'] == true)
          _notice('İpucu: ${_session['hint']}')
        else if (rewardMap(_session['support'])['version'] == 1)
          _paidHint(
            'hint',
            'boost_basic',
            'Bağlam ipucu',
            disabled: _session['hintAvailable'] != true,
          )
        else
          OutlinedButton.icon(
            onPressed: _locked || _session['hintAvailable'] != true
                ? null
                : () => _act('hint'),
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Bağlam ipucu · 3. tahminden sonra'),
          ),
        const SizedBox(height: 6),
        Text(
          'Türkçe harfler (Ç/Ğ/İ/Ö/Ş/Ü) ve aksanlar otomatik olarak A–Z biçimine çevrilir; boşluk ve harf dışı karakterler sayılmaz.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
      ] else ...[
        const SizedBox(height: 12),
        MatchdayVipPanel(
          accentColor: PitchColors.goldBright,
          padding: const EdgeInsets.all(14),
          child: Text(
            '${_session['display']} · ${_session['answer']}',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    ];
  }

  Widget _lingoKeyboard(Map<String, String> keyboard, int length) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    const rows = ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];

    Widget keyBtn(String letter, double width) {
      final mark = keyboard[letter];
      final bg = mark != null
          ? _markColor(mark)
          : (dark
                ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                : p.surface);
      final borderColor = mark != null
          ? Colors.white.withValues(alpha: 0.22)
          : (dark ? Colors.white.withValues(alpha: 0.14) : p.border);
      return Semantics(
        label:
            '$letter${mark == null ? '' : ', ${dailyWordMark(mark)}'}',
        button: true,
        child: SizedBox(
          width: width,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: const Size(24, 46),
              backgroundColor: bg,
              side: BorderSide(color: borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _locked
                ? null
                : () {
                    final current = dailyWordKey(_answer.text);
                    if (current.length < length) {
                      final next = current + letter;
                      setState(() {
                        _answer.value = TextEditingValue(
                          text: next,
                          selection: TextSelection.collapsed(
                            offset: next.length,
                          ),
                        );
                        _actionError = null;
                      });
                    }
                  },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  letter,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: mark == null ? p.text : Colors.white,
                  ),
                ),
                if (mark != null)
                  Icon(_markIcon(mark), size: 11, color: Colors.white),
              ],
            ),
          ),
        ),
      );
    }

    if (scale > 1.35) {
      return Wrap(
        spacing: 4,
        runSpacing: 5,
        children: [
          for (final letter in 'QWERTYUIOPASDFGHJKLZXCVBNM'.split(''))
            keyBtn(letter, 46),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 4.0;
        final keyWidth = ((constraints.maxWidth - gap * 9) / 10).clamp(
          26.0,
          42.0,
        );
        return Column(
          children: [
            for (final (rowIdx, row) in rows.indexed) ...[
              if (rowIdx > 0) const SizedBox(height: 5),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, ch) in row.split('').indexed) ...[
                    if (i > 0) const SizedBox(width: gap),
                    keyBtn(ch, keyWidth),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Color _markColor(String? mark) => switch (mark) {
    'exact' => const Color(0xFF1D784E),
    'present' => const Color(0xFF9C6B14),
    'absent' => const Color(0xFF2B3A40),
    _ => PitchColors.of(context).raised,
  };

  IconData _markIcon(String? mark) => switch (mark) {
    'exact' => Icons.check,
    'present' => Icons.swap_horiz,
    _ => Icons.close,
  };

  Widget _tile(
    String letter, {
    required double width,
    String? mark,
    bool active = false,
    String semantics = '',
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = mark != null
        ? _markColor(mark)
        : (dark
              ? PitchColors.vipGlassDeep.withValues(alpha: 0.90)
              : p.surface.withValues(alpha: 0.95));
    final borderColor = mark != null
        ? Colors.white.withValues(alpha: 0.24)
        : active
        ? p.accent
        : (dark ? Colors.white.withValues(alpha: 0.16) : p.border);
    return Semantics(
      label:
          '$semantics $letter ${mark == null ? 'boş veya gönderilmedi' : dailyWordMark(mark)}',
      excludeSemantics: true,
      child: Container(
        width: width,
        constraints: const BoxConstraints(minHeight: 54),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(
            color: borderColor,
            width: active ? 1.8 : 1.0,
          ),
          borderRadius: BorderRadius.circular(11),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: p.accent.withValues(alpha: dark ? 0.25 : 0.12),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (mark != null)
              Positioned(
                top: 0,
                left: 6,
                right: 6,
                height: 1.4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.42),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    letter.isEmpty ? ' ' : letter,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: mark == null ? p.text : Colors.white,
                      fontSize: 18,
                    ),
                  ),
                  if (mark != null)
                    Icon(_markIcon(mark), size: 13, color: Colors.white),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(
    String label, {
    required String action,
    ValueChanged<String>? onChanged,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lingoLength = (_session['length'] as num? ?? 5).toInt().clamp(4, 9);
    return Column(
      children: [
        if (_actionError != null) _actionErrorBanner(),
        TextField(
          controller: _answer,
          focusNode: _answerFocus,
          enabled: !_locked,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          maxLength: _lingo ? lingoLength : 100,
          inputFormatters: [
            if (_lingo) _LingoWordFormatter(lingoLength),
          ],
          decoration: InputDecoration(
            labelText: label,
            counterText: '',
            filled: true,
            fillColor: dark
                ? PitchColors.vipGlassDeep.withValues(alpha: 0.92)
                : p.surface,
            suffixIcon: _answer.text.isNotEmpty && !_locked
                ? IconButton(
                    tooltip: 'Temizle',
                    onPressed: () => setState(() {
                      _answer.clear();
                      _actionError = null;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  )
                : null,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: dark ? Colors.white.withValues(alpha: 0.16) : p.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.accent, width: 1.5),
            ),
          ),
          onChanged: (v) {
            if (_actionError != null) setState(() => _actionError = null);
            onChanged?.call(v);
          },
          onSubmitted: (_) {
            if (!_locked) _act(action);
          },
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _locked ? null : () => _act(action),
            child: const Text('Yanıtla'),
          ),
        ),
      ],
    );
  }

  List<Widget> _anagramPanel() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final round = _round;
    final index = (_session['index'] as num? ?? 0).toInt();
    final ended = round['status'] != 'pending';
    final guesses = List<String>.from(round['guesses'] as List? ?? []);
    final typedText = dailyWordKey(_answer.text);
    return [
      MatchdayVipPanel(
        accentColor: PitchColors.goldBright,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Futbolcu ${index + 1}/${_practice ? 8 : 3} · ${_session['score'] ?? 0}/${_practice ? 800 : 300} puan',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ManagerTag(
                  '${3 - guesses.length} tahmin kaldı',
                  active: true,
                  color: (3 - guesses.length) <= 1 ? p.error : p.accent,
                ),
                const ManagerTag('Süresiz'),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (!ended && !_finished) ...[
        MatchdayVipPanel(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: List.generate(_letters.length, (i) {
                  final char = _letters[i];
                  final typedCount = typedText
                      .split('')
                      .where((c) => c == char)
                      .length;
                  final occurrence = _letters
                      .take(i + 1)
                      .where((c) => c == char)
                      .length;
                  final used = occurrence <= typedCount;
                  return SizedBox(
                    width: 48,
                    height: 50,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: used
                            ? (dark
                                  ? const Color(
                                      0xFF0A141B,
                                    ).withValues(alpha: 0.65)
                                  : p.raised)
                            : (dark
                                  ? const Color(
                                      0xFF10222E,
                                    ).withValues(alpha: 0.94)
                                  : p.surface),
                        foregroundColor: used
                            ? p.muted
                            : (dark ? Colors.white : p.text),
                        side: BorderSide(
                          color: used
                              ? (dark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : p.border)
                              : p.accent.withValues(alpha: dark ? 0.68 : 0.52),
                          width: used ? 1.0 : 1.35,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _locked || used
                          ? null
                          : () => setState(() {
                              final next = _answer.text + char;
                              _answer.value = TextEditingValue(
                                text: next,
                                selection: TextSelection.collapsed(
                                  offset: next.length,
                                ),
                              );
                              _actionError = null;
                            }),
                      child: Text(
                        char,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _locked ? null : _shuffleLettersLocally,
                    icon: const Icon(Icons.shuffle_rounded, size: 18),
                    label: const Text('Yeniden karıştır'),
                  ),
                  TextButton(
                    onPressed: _locked
                        ? null
                        : () => setState(() {
                            _answer.clear();
                            _actionError = null;
                          }),
                    child: const Text('Temizle'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _input(
          'Harfleri seç veya adını yaz',
          action: 'guess',
          onChanged: (_) => setState(() {}),
        ),
        if (guesses.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: _notice('Denemelerin: ${guesses.join(' · ')}'),
          ),
        const SizedBox(height: 12),
        if (hintEntry(
              _session,
              disabled: _locked,
              send: (p) => _act('hint', p),
              watch: (id) {
                _mutationSeq++;
                return _run(() async {
                  await _service.watchHint(_session, 'boost_basic', itemId: id);
                  final status = await _service.load(widget.mode);
                  if (mounted && !_changedAccount) {
                    setState(() => _accept(status));
                  }
                });
              },
            )
            case final w?)
          w
        else if (round['bio'] == true)
          _notice('Ülke / mevki: ${round['hint']}')
        else if (rewardMap(_session['support'])['version'] == 1)
          _paidHint('bio', 'boost_basic', 'Ülke + mevki · −15 puan')
        else
          OutlinedButton(
            onPressed: _locked ? null : () => _act('bio'),
            child: const Text('Ülke + mevki · −15 puan'),
          ),
        if (HintMenu.fromSession(_session) != null)
          const SizedBox.shrink()
        else if (round['first'] == true)
          _notice('İlk harf: ${round['firstLetter']}')
        else if (rewardMap(_session['support'])['version'] == 1)
          _paidHint('first', 'boost_first_letter', 'İlk harf · −25 puan')
        else
          OutlinedButton(
            onPressed: _locked ? null : () => _act('first'),
            child: const Text('İlk harf · −25 puan'),
          ),
        TextButton(
          onPressed: _locked ? null : _confirmReveal,
          child: const Text('Bu cevabı aç · 0 puan'),
        ),
      ] else ...[
        MatchdayVipPanel(
          accentColor: round['status'] == 'correct' ? p.success : p.error,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${round['name'] ?? ''}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${round['answer'] ?? ''} · ${round['score'] ?? 0} puan',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.accent),
              ),
              const SizedBox(height: 4),
              Text(
                round['status'] == 'correct'
                    ? 'Doğru!'
                    : 'Bu futbolcu kapandı.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: round['status'] == 'correct' ? p.success : p.error,
                ),
              ),
            ],
          ),
        ),
        if (!_finished) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _locked ? null : () => _act('next'),
              child: const Text('Sonraki futbolcu'),
            ),
          ),
        ],
      ],
    ];
  }

  /// Remaining time as a draining bar: amber for the last 30 seconds, red
  /// for the last 10.
  Widget _clockBar() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = _seconds <= 10
        ? p.error
        : _seconds <= 30
        ? hubAmber(context)
        : p.accent;
    return Semantics(
      container: true,
      label: 'Kalan süre $_seconds saniye',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: MatchdayVipPanel(
          accentColor: color,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          borderRadius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, size: 18, color: color),
                  const SizedBox(width: 6),
                  Text(
                    '$_seconds sn',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _seconds / 240,
                  minHeight: 8,
                  color: color,
                  backgroundColor: dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : p.raised,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _passaPanel() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final q = rewardMap(_session['question']);
    final rounds = _rounds;
    final correct = rounds.where((r) => r['status'] == 'correct').length;
    final wrong = rounds
        .where((r) => ['wrong', 'timeout'].contains(r['status']))
        .length;
    final letters = List.generate(rounds.length, (i) {
      final r = rounds[i];
      final active = !_finished && i == _session['index'];
      final isCorrect = r['status'] == 'correct';
      final isWrong = ['wrong', 'timeout'].contains(r['status']);
      final isPassed = r['passed'] == true;
      final icon = isCorrect
          ? Icons.check_rounded
          : isWrong
          ? Icons.close_rounded
          : isPassed
          ? Icons.redo_rounded
          : Icons.more_horiz_rounded;
      final color = isCorrect
          ? p.success
          : isWrong
          ? p.error
          : isPassed
          ? hubAmber(context)
          : (active ? p.accent : p.muted);
      final bg = isCorrect || isWrong || isPassed
          ? color.withValues(alpha: dark ? 0.22 : 0.14)
          : active
          ? p.accent.withValues(alpha: dark ? 0.24 : 0.14)
          : (dark
                ? PitchColors.vipGlassDeep.withValues(alpha: 0.86)
                : p.surface);
      return Semantics(
        label:
            '${r['letter']}, ${isCorrect
                ? 'doğru'
                : r['status'] == 'wrong'
                ? 'yanlış'
                : isPassed
                ? 'pas kullanıldı'
                : 'bekliyor'}${active ? ', şu anki soru' : ''}',
        excludeSemantics: true,
        child: Container(
          width: 46,
          margin: const EdgeInsets.only(right: 4, bottom: 5),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: bg,
            border: Border.all(
              color: active
                  ? p.accent
                  : (isCorrect || isWrong || isPassed)
                  ? color.withValues(alpha: 0.55)
                  : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
              width: active ? 2.0 : 1.0,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: p.accent.withValues(alpha: dark ? 0.28 : 0.14),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Text(
                '${r['letter']}',
                style: TextStyle(fontWeight: FontWeight.w900, color: color),
              ),
              Icon(icon, size: 14, color: color),
            ],
          ),
        ),
      );
    });
    return [
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          HubPill(
            '$correct doğru',
            icon: Icons.check_circle_outline,
            color: p.success,
            background: p.success.withValues(alpha: 0.14),
          ),
          HubPill(
            '$wrong yanlış',
            icon: Icons.cancel_outlined,
            color: wrong > 0 ? p.error : p.muted,
            background: (wrong > 0 ? p.error : p.muted).withValues(alpha: 0.14),
          ),
          HubPill(
            '${rounds.where((r) => r['status'] != 'pending').length}/${rounds.length} tamamlandı',
            color: p.accent,
            background: p.accent.withValues(alpha: 0.14),
          ),
        ],
      ),
      if (_weekly && !_finished) _clockBar(),
      const SizedBox(height: 10),
      Wrap(spacing: 4, runSpacing: 4, children: letters),
      if (!_finished) ...[
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: p.accent,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ManagerTag(
                '${q['letter']} ${q['rule'] == 'contains' ? 'içinde geçer' : 'ile başlar'}',
                active: true,
                color: p.accent,
              ),
              const SizedBox(height: 12),
              Text(
                '${q['prompt']}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                q['passAvailable'] == true
                    ? '1 pas hakkın var.'
                    : 'Pas kullanıldı. Cevapla veya boş bırak.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _input('Cevabın', action: 'guess'),
        if (hintEntry(
              _session,
              disabled: _locked,
              send: (p) => _act('hint', p),
              watch: (id) {
                _mutationSeq++;
                return _run(() async {
                  await _service.watchHint(_session, 'boost_basic', itemId: id);
                  final status = await _service.load(widget.mode);
                  if (mounted && !_changedAccount) {
                    setState(() => _accept(status));
                  }
                });
              },
            )
            case final w?)
          w
        else if (q['hint'] != null)
          _notice('${q['hint']}')
        else if (rewardMap(_session['support'])['version'] == 1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _paidHint('hint', 'boost_basic', 'Cevabın uzunluğu'),
          ),
        const SizedBox(height: 10),
        // Pass and give-up sit at opposite ends so a hurried tap on Pas
        // never marks the letter wrong.
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: q['passAvailable'] == true
                      ? p.accent.withValues(alpha: 0.55)
                      : p.border,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _locked || q['passAvailable'] != true
                  ? null
                  : () => _act('pass'),
              icon: const Icon(Icons.redo_rounded),
              label: const Text('Pas'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: p.error,
              ),
              onPressed: _locked
                  ? null
                  : (_weekly ? () => _act('skip') : _confirmPassaSkip),
              child: const Text('Boş bırak · yanlış'),
            ),
          ],
        ),
      ],
    ];
  }

  String _anagramRoundDetail(Map<String, dynamic> r) {
    final answer = '${r['answer'] ?? ''}';
    final usedIds = (r['hintsUsed'] is List ? r['hintsUsed'] as List : const [])
        .map((x) => '$x')
        .where((x) => x.isNotEmpty)
        .toList();
    final hasV2Fields =
        r.containsKey('hintCount') ||
        r.containsKey('hintPenalty') ||
        usedIds.isNotEmpty ||
        HintMenu.fromSession(_session) != null;
    if (hasV2Fields) {
      final penalty = (r['hintPenalty'] as num? ?? 0).toInt();
      final count = (r['hintCount'] as num? ?? usedIds.length).toInt();
      if (count == 0 && penalty == 0 && usedIds.isEmpty) {
        return '$answer · İpucu kullanılmadı';
      }
      final labels = usedIds
          .map((id) => _anagramHintLabels[id] ?? id)
          .join(', ');
      final suffix = labels.isNotEmpty ? ' ($labels)' : '';
      return '$answer · $count ipucu · −$penalty puan$suffix';
    }
    return '$answer · Ülke/mevki ipucu: ${r['bio'] == true ? 'açıldı' : 'yok'} · İlk harf: ${r['first'] == true ? 'açıldı' : 'yok'}';
  }

  List<Widget> _resultPanel() {
    final p = PitchColors.of(context);
    final result = rewardMap(_session['result']);
    final reason =
        const {
          'completed': 'Resmî sonuç kaydedildi.',
          'timeout': 'Süre doldu; sonuç kaydedildi.',
          'giveup': 'Cevap açıldı; ödülsüz sonuç.',
          'void':
              'Soru incelemeye alındı. Bu sonuç başarısızlık veya ödüllü tamamlama sayılmaz.',
        }[result['reason']] ??
        (result['reason'] == 'expired'
            ? (_practice
                  ? '24 saatlik devam süresi doldu.'
                  : 'Gün değişti; bu oyun arşivlendi.')
            : '');
    final official = result['reason'] == 'completed';
    final medal = result['medal'] as String?;
    final medalled =
        official &&
        const {'Bronz', 'Gümüş', 'Altın', 'Ustalık'}.contains(medal);
    return [
      const SizedBox(height: 16),
      HubResultCard(
        tone: medalled
            ? HubResultTone.gold
            : official
            ? HubResultTone.good
            : HubResultTone.neutral,
        icon: medalled
            ? Icons.military_tech_rounded
            : official
            ? Icons.task_alt_rounded
            : Icons.flag_rounded,
        kicker:
            const {
              'completed': 'Resmî sonuç',
              'timeout': 'Süre doldu',
              'expired': 'Arşivlendi',
              'giveup': 'Cevap açıldı',
              'void': 'İncelemede',
            }[result['reason']] ??
            'Sonuç',
        title: medal ?? 'Sonuç',
        subtitle: reason.isEmpty ? null : reason,
        coins: (result['coins'] as num?)?.toInt(),
        xp: (result['xp'] as num?)?.toInt(),
        notes: [
          '${result['solved'] ?? 0} doğru · ${_session['attempts'] ?? 0} geçerli yanıt'
              '${_lingo ? ' · ${_rows(_session['guesses']).length}/6 tahmin' : ''}',
          if (result['assisted'] == true)
            'Yardımlı · XP yarıya iner, madalya en fazla Gümüş; seri ve ustalığa eklenmez.',
          if (result['rewardEnabled'] == false)
            _practice
                ? 'Antrenman: Coin ve XP ödülü yoktur.'
                : 'Bu test aşamasında ödüller kapalı.',
          if (_status['linked'] != true && (result['xp'] as num? ?? 0) > 0)
            'Ödül hakkın bu misafir hesapta saklı. Aktarmak için aynı hesabı Google’a bağla.',
          _practice
              ? 'Yeni seri başlatabilir veya sonucunu paylaşabilirsin.'
              : _weekly
              ? 'Yeni hafta: Pazartesi 00.00 · İstanbul'
              : 'Yeni bulmaca: 00.00 · İstanbul',
        ],
      ),
      if (_practiceRecordsCard() case final recordsCard?) recordsCard,
      if (!_lingo) ...[
        const SizedBox(height: 12),
        for (final r in _rounds)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MatchdayVipPanel(
              accentColor: r['status'] == 'correct' ? p.success : p.error,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text(
                    _anagram
                        ? '${r['name'] ?? 'Futbolcu'} · ${r['score'] ?? 0} puan'
                        : '${r['letter']} · ${r['status'] == 'correct' ? 'Doğru' : 'Kapalı'}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    Text(
                      _anagram
                          ? _anagramRoundDetail(r)
                          : '${r['prompt']}\n${r['answer']}\n${r['explanation']}',
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      const SizedBox(height: 12),
      ShareResultButtons(text: dailyWordsShare(_session)),
    ];
  }

  List<Widget> _trioPanel() {
    final completed = rewardMap(_status['dailyCompletion']);
    final bonus = rewardMap(_status['bonus']);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    const modes = ['daily_lingo', 'passa_daily', 'daily_anagram'];
    final done = modes.where((m) => completed[m] == true).length;
    return [
      MatchdayVipPanel(
        accentColor: done == 3 ? PitchColors.goldBright : p.accent,
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.military_tech_outlined, color: p.accent),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Günlük üçleme',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                HubPill('$done / 3 TAMAM', color: p.accent, background: p.tint),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, mode) in modes.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _trioChip(mode, completed[mode] == true)),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: dark
                    ? const Color(0xFF0C1820).withValues(alpha: 0.72)
                    : p.background.withValues(alpha: .4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: dark ? Colors.white.withValues(alpha: 0.10) : p.border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.stars_rounded, size: 20, color: hubAmber(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      bonus.isNotEmpty
                          ? 'Üçleme tamamlandı · ${bonus['coins']} Coin / ${bonus['xp']} XP'
                          : 'Üç geçerli günlük sonuç: +2 Coin / +4 XP. Tam başarıda toplam 12 Coin / 28 XP. Haftalık ve pratik dahil değil.',
                      style: text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            if (_status['rewardsEnabled'] != true) ...[
              const SizedBox(height: 8),
              const Text('Bu test aşamasında Coin / XP kazanımı kapalı.'),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
    ];
  }

  /// One trio game: done, this page, or a shortcut to the other mode.
  Widget _trioChip(String mode, bool done) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final current = mode == widget.mode;
    final label = mode == 'daily_lingo'
        ? 'Lingo'
        : mode == 'passa_daily'
        ? 'Mini'
        : 'Anagram';
    final color = done ? p.success : (current ? p.accent : p.muted);
    return Semantics(
      button: !current,
      selected: current,
      child: Material(
        color: done
            ? p.success.withValues(alpha: dark ? 0.16 : 0.10)
            : current
            ? p.accent.withValues(alpha: dark ? 0.20 : 0.12)
            : (dark
                  ? PitchColors.vipGlassDeep.withValues(alpha: 0.78)
                  : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: current
                ? p.accent
                : done
                ? p.success
                : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
            width: current ? 1.4 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: current
              ? null
              : () => Navigator.of(context).push(
                  LinkballRoute(
                    builder: (_) =>
                        DailyWordsPage(mode: mode, service: widget.service),
                  ),
                ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  done
                      ? Icons.check_circle
                      : current
                      ? Icons.radio_button_checked
                      : Icons.circle_outlined,
                  size: 17,
                  color: color,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: current ? p.text : color,
                      fontWeight: current || done
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _archivePanel() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final data = rewardMap(_status['archive']);
    final days = _rows(data['days']);
    return [
      MatchdayVipPanel(
        accentColor: PitchColors.goldBright,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            HubIconBox(
              Icons.local_fire_department_rounded,
              color: PitchColors.goldBright,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Günlük seri · ${_status['playStreak'] ?? data['streak'] ?? 0} gün',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _weekly
                        ? 'Son 8 hafta · Geçmiş haftalık sonuçlar değiştirilemez, tekrar ödül verilmez.'
                        : 'Son 30 gün · Geçmiş sonuçlar değiştirilemez, tekrar ödül verilmez.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_weekly) ...[
        if (_rows(data['weeks']).isEmpty)
          MatchdayVipPanel(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Henüz haftalık kayıt yok.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
          ),
        for (final w in _rows(data['weeks']))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: dark
                  ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                  : p.surface.withValues(alpha: 0.96),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text(
                  '${w['period']} haftası',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${rewardMap(w['result'])['medal'] ?? 'Oynanıyor'}',
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                onTap: _busy || _offline
                    ? null
                    : () => _history('${w['period']}'),
              ),
            ),
          ),
      ],
      if (!_weekly)
        for (final d in days)
        Builder(
          builder: (_) {
            final result = rewardMap(rewardMap(d['results'])[widget.mode]);
            final done = d['status'] == 'completed';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: dark
                    ? PitchColors.vipGlassRaised.withValues(alpha: 0.88)
                    : p.surface.withValues(alpha: 0.96),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: done
                        ? p.success.withValues(alpha: dark ? 0.42 : 0.32)
                        : (dark
                              ? Colors.white.withValues(alpha: 0.12)
                              : p.border),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: Text(
                    '${d['day']}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  leading: Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.calendar_today_outlined,
                    color: done ? p.success : p.muted,
                  ),
                  subtitle: Text(
                    result.isNotEmpty
                        ? '${result['medal']} · ${result['solved']} doğru'
                        : d['status'] == 'missed'
                        ? 'Oynanmadı'
                        : 'Günlük ilerleme kayıtlı',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                  onTap: _weekly || _busy || _offline
                      ? null
                      : () => _history('${d['day']}'),
                ),
              ),
            );
          },
        ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => setState(() => _records = false),
        child: const Text('Oyuna dön'),
      ),
    ];
  }
}
