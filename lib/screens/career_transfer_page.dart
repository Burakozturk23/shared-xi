import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/club.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/career_transfer_service.dart';
import '../services/game_error.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../utils/country_names.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart' show ArenaNote;
import '../widgets/club_badge.dart';
import '../widgets/game_ui.dart';
import '../widgets/hint_panel.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v is List ? v : const []).map(rewardMap).toList();
const _medals = ['Henüz madalya yok', 'Bronz', 'Gümüş', 'Altın', 'Ustalık'];
const _positionsTr = {
  'GK': 'Kaleci',
  'DEF': 'Defans',
  'MID': 'Orta saha',
  'FWD': 'Forvet',
};

String _playerMetaTr(Map<String, dynamic> player) {
  final country = countryNameTr('${player['country'] ?? ''}').trim();
  final rawPos = '${player['position'] ?? ''}'.trim();
  final pos = _positionsTr[rawPos.toUpperCase()] ?? rawPos;
  if (country.isEmpty) return pos;
  if (pos.isEmpty) return country;
  return '$country · $pos';
}
const _levels = {
  'beginner': 'Kolay · yıldızlar',
  'normal': 'Normal · bilinenler',
  'legend': 'Zor · zorlu kariyer',
};
// Transfer levels follow how well known the player is; "normal" is the mix.
const _transferLevels = {
  'normal': 'Karışık',
  'easy': 'Kolay',
  'medium': 'Orta',
  'hard': 'Zor',
};
const _badgeNames = {
  'streak_5': 'Keskin Dedektif',
  'streak_10': 'Kusursuz Seri',
};

class CareerTransferPage extends StatefulWidget {
  const CareerTransferPage({
    super.key,
    required this.mode,
    this.difficulty = 'normal',
    this.service,
  });
  final String mode, difficulty;
  final CareerTransferService? service;
  @override
  State<CareerTransferPage> createState() => _CareerTransferPageState();
}

class _CareerTransferPageState extends State<CareerTransferPage>
    with WidgetsBindingObserver {
  late final _service = widget.service ?? CareerTransferService();
  late String _difficulty = widget.difficulty;
  Map<String, dynamic> _status = {}, _session = {};
  List<Map<String, dynamic>> _results = [];
  final _query = TextEditingController();
  Timer? _debounce;
  StreamSubscription<dynamic>? _auth;
  bool _busy = true,
      _archive = false,
      _searching = false,
      _accountChanged = false;
  String? _error;
  int _generation = 0;
  String? _observedUid;
  List<String>? _draftOrder;
  bool _orderDirty = false;
  bool get _career => widget.mode == 'career';
  bool get _finished => _session['finished'] == true;
  bool get _active => _session.isNotEmpty && !_finished;
  String get _version => '${_status['version']}';
  String get _title => _career ? 'Kariyer Bulmacası' : 'Transfer Dedektifi';

  @override
  void initState() {
    super.initState();
    if (widget.service == null) {
      WarmUp.functions(const ['startCareerTransfer', 'actCareerTransfer']);
    }
    WidgetsBinding.instance.addObserver(this);
    _observedUid = AuthService.uid;
    _auth = AuthService.authStateChanges.listen((u) {
      if (_observedUid != null && u?.uid != _observedUid && mounted) {
        _generation++;
        setState(() {
          _accountChanged = true;
          _status = {};
          _session = {};
          _results = [];
          _error = 'Hesap değişti. Ekranı kapatıp yeniden aç.';
        });
      }
      _observedUid ??= u?.uid;
    });
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy && !_accountChanged) {
      _load();
    }
  }

  Future<void> _run(Future<void> Function() body) async {
    if (_accountChanged) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => _error = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final s = await _service.load(widget.mode);
    if (mounted && !_accountChanged) {
      final nextSession = rewardMap(s['session']);
      setState(() {
        if (nextSession['id'] != _session['id'] ||
            nextSession['phase'] != 'order') {
          _draftOrder = null;
          _orderDirty = false;
        }
        _status = s;
        _session = nextSession;
        _clear();
      });
    }
  });

  void _clear() {
    _generation++;
    _debounce?.cancel();
    _query.clear();
    _results = [];
    _searching = false;
  }

  Future<void> _start({String? target, bool daily = false}) => _run(() async {
    final r = await _service.mutate('startCareerTransfer', {
      'mode': widget.mode,
      'version': _version,
      'difficulty': _difficulty,
      'target': ?target,
      if (daily) 'daily': true,
    });
    if (mounted && !_accountChanged) {
      setState(() {
        _session = rewardMap(r['session']);
        _draftOrder = null;
        _orderDirty = false;
        _archive = false;
        _clear();
      });
    }
  });

  Future<void> _act(String action, [Map<String, dynamic> extra = const {}]) =>
      _run(() async {
        final r = await _service.mutate('actCareerTransfer', {
          'mode': widget.mode,
          'version': _version,
          'sessionId': _session['id'],
          'revision': _session['revision'],
          'action': action,
          ...extra,
        });
        if (mounted && !_accountChanged) {
          final before = _session;
          final nextSession = rewardMap(r['session']);
          setState(() {
            if (action != 'hint' ||
                nextSession['id'] != _session['id'] ||
                nextSession['phase'] != 'order') {
              _draftOrder = null;
              _orderDirty = false;
            }
            _session = nextSession;
            _status['coins'] = r['coins'] ?? _status['coins'];
            _status['inventory'] = r['inventory'] ?? _status['inventory'];
            _clear();
          });
          AppFeedback.answerFrom(before, _session);
        }
      });

  Future<void> _skip() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bu oyunu bitir?'),
        content: Text(
          _career
              ? 'Cevap ve seçili kariyer açılır. Yeni bulmaca enerji sistemi açıkken 1 enerji kullanır.'
              : 'Dosya başarısız kapanır ve seri sıfırlanır. Yeni dosya enerji sistemi açıkken 1 enerji kullanır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bitir'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _act('skip');
  }

  void _search(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    setState(() {
      _results = [];
      _searching = value.trim().length >= 2;
    });
    if (!_searching) return;
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final r = await _service.search({
          'mode': widget.mode,
          'version': _version,
          'query': value,
        });
        if (mounted && generation == _generation && !_accountChanged) {
          setState(() {
            _results = _maps(r['results']);
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted && generation == _generation) {
          setState(() {
            _searching = false;
            _error = 'Arama tamamlanmadı. Hakkın azalmadı.';
          });
        }
      }
    });
  }

  Future<void> _watch({String? boostId, String? itemId}) => _run(() async {
    await _service.watchHint(
      widget.mode,
      '${_session['id']}',
      boostId: boostId,
      itemId: itemId,
    );
    final r = await _service.load(widget.mode);
    if (mounted && !_accountChanged) {
      final nextSession = rewardMap(r['session']);
      setState(() {
        if (nextSession['id'] != _session['id'] ||
            nextSession['phase'] != 'order') {
          _draftOrder = null;
          _orderDirty = false;
        }
        _status = r;
        _session = nextSession;
      });
    }
  });

  Future<void> _hint(String kind, {String? boost}) =>
      _act('hint', {'hint': kind, 'boost': ?boost});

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

  Widget _heroCard({required String title, required String message}) {
    final p = PitchColors.of(context);
    final accent = _career ? p.accent : p.gold;
    return HubHeroCard(
      accent: accent,
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaJeEmblemBadge(
            assetPath: _career
                ? kArenaJeModeCareerPuzzleAsset
                : kArenaJeModeTransferDetectiveAsset,
            size: 58,
            accent: accent,
            fallback: HubIconBox(
              _career ? Icons.route_outlined : Icons.travel_explore,
              size: 52,
              color: accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _walletStrip() {
    final p = PitchColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          HubPill(
            '${_status['coins']} Link Coin',
            icon: Icons.toll_outlined,
            color: PitchColors.goldBright,
            background: PitchColors.goldBright.withValues(alpha: 0.14),
          ),
          HubPill(
            '${rewardMap(_status['energy'])['available'] ?? '—'} enerji',
            icon: Icons.bolt_outlined,
            color: p.accent,
            background: p.accent.withValues(alpha: 0.14),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inMatch = _session.isNotEmpty && !_archive;
    return ManagerVipScaffold(
      variant: inMatch
          ? StadiumBackdropVariant.match
          : StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 24
            ? 112
            : 64,
        title: Text(_title, maxLines: 3),
        bottom: const ManagerAppBarHairline(),
        actions: [
          _vipActionButton(
            tooltip: 'Arşiv',
            icon: Icons.collections_bookmark_outlined,
            onPressed: _busy
                ? null
                : () async {
                    await _load();
                    if (mounted) setState(() => _archive = !_archive);
                  },
          ),
          _vipActionButton(
            tooltip: 'Yenile',
            icon: Icons.refresh_rounded,
            onPressed: _busy || _accountChanged ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                if (_busy) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const LinearProgressIndicator(minHeight: 4),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_status.isEmpty) ...[
                  _heroCard(
                    title: _title,
                    message: _career
                        ? 'Kulüp izlerini takip et, futbolcuyu bul.'
                        : 'İki kulüp ve bir yıl. Transferin gizli ismini bul.',
                  ),
                  const SizedBox(height: 16),
                ],
                if (_error != null)
                  GameErrorPanel(
                    message: _error!,
                    accountChanged: _accountChanged,
                    onRetry: _busy ? null : _load,
                  ),
                if (_status.isNotEmpty) ...[
                  _walletStrip(),
                  if (_archive)
                    ..._collection()
                  else if (_session.isNotEmpty)
                    ..._game()
                  else
                    ..._home(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _home() {
    final p = PitchColors.of(context);
    final accent = _career ? p.accent : p.gold;
    return [
      _heroCard(
        title: _career
            ? 'Bir futbolcu. Bir kariyer.'
            : 'İki kulüp. Bir transfer.',
        message: _career
            ? 'Futbolcuyu bul, kariyerinden seçilen kulüpleri sırala. Üç tahmin; uzun kariyerlerde daha fazla sıralama kontrolü.'
            : 'Kulüp yönü ve yıldan futbolcuyu bul. Her dosyada üç tahmin hakkın var.',
      ),
      const SizedBox(height: 14),
      MatchdayVipPanel(
        accentColor: accent,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_career) ...[
              HubSegmented<String>(
                label: 'Zorluk',
                options: _transferLevels,
                value: _transferLevels.containsKey(_difficulty)
                    ? _difficulty
                    : 'normal',
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _difficulty = v),
              ),
              const SizedBox(height: 10),
              Text(
                'Kolay: yıldız oyuncu, iki büyük kulüp. Orta: bilinen oyuncu ve kulüpler. '
                'Zor: daha az hatırlanan kulüpler ve dönemler. Aynı futbolcu arka arkaya gelmez.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
            if (_career) ...[
              // "Kolay · yıldızlar" shows as name over what it holds in the segment.
              HubSegmented<String>(
                label: 'Zorluk',
                options: _levels.map(
                  (k, v) => MapEntry(k, v.replaceFirst(' · ', '\n')),
                ),
                value: _difficulty,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _difficulty = v),
              ),
              const SizedBox(height: 10),
              Text(
                'Kolay: yıldız oyuncu, çoğu büyük kulüp. Normal: bilinen oyuncular. '
                'Zor: daha az bilinen kulüplerle uzun kariyerler. Kiralıklar kariyerde gösterilmez.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _busy ? null : () => _start(),
                child: Text(_career ? 'Yeni bulmaca' : 'Yeni transfer dosyası'),
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final dailyCompleted = _status['dailyCompleted'] == true;
                final dailyColor = dailyCompleted ? p.success : accent;
                return SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      side: BorderSide(
                        color: dailyColor.withValues(alpha: 0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _busy ? null : () => _start(daily: true),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          dailyCompleted
                              ? Icons.check_circle_outline_rounded
                              : Icons.today_outlined,
                          size: 20,
                        ),
                        Text(_career ? 'Günün kariyeri' : 'Günün transferi'),
                        HubPill(
                          dailyCompleted ? 'Bugün tamamlandı' : 'Ücretsiz',
                          color: dailyCompleted ? p.success : p.accent,
                          background: (dailyCompleted ? p.success : p.accent)
                              .withValues(alpha: 0.14),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              _career
                  ? 'Herkes bugün aynı futbolcunun kariyerini sıralar. Sonucu paylaşabilirsin.'
                  : 'Herkes bugün aynı transfer dosyasını çözer. Sonucu paylaşabilirsin.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      MatchdayVipPanel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kurallar ve kazanımlar',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            for (final rule in [
              _career
                  ? 'Futbolcu başına en fazla 12 Link Coin / 24 XP. Kolay seviyede ustalık yok.'
                  : 'Transfer başına ilk resmî denemede en fazla 6 Link Coin / 12 XP.',
              if (!_career)
                'Seri yalnızca ilk denemelerde ilerler. 5 seri: +10 Link Coin, 10 seri: +20 Link Coin (bir kez).',
              if (!_career)
                'Aynı yıl aynı transferi birden fazla futbolcu yaptıysa hepsi doğru cevaptır.',
              'İki modun ortak ödül sınırı: günde 36 Link Coin / 72 XP. Fazlası bekleyen ödül olarak saklanır.',
              'İpucu menüsünden Çanta, Joker, reklam veya Link Coin ile ipucu açabilirsin; ipucu kullanılan oturumlarda ustalık madalyası verilmez.',
              rewardMap(_status['energy'])['enabled'] == true
                  ? 'Yeni oyun: 1 enerji. 24 saat içinde devam ücretsiz.'
                  : 'Enerji sistemi şu anda kapalı. Yeni oyun ücretsiz.',
              if (_status['linked'] != true)
                'Ödüllerin saklanır; cüzdana aktarılması için Google hesabını bağla.',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: HubSpecNote(rule),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _game() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _career ? p.accent : PitchColors.goldBright;
    final ordering = _session['phase'] == 'order';
    final stops = _orderedStops(_maps(_session['stops']), ordering);
    final transfer = rewardMap(_session['transfer']);
    final result = rewardMap(_session['result']);
    final guessesLeft = (3 - (_session['wrong'] as num? ?? 0).toInt()).clamp(
      0,
      3,
    );
    final sessionHints = _maps(_session['hints']);
    final menuItems = _session['hintMenu'] != null
        ? _maps(rewardMap(_session['hintMenu'])['items'])
        : const <Map<String, dynamic>>[];
    final hintTexts = <String>{
      for (final h in sessionHints) '${h['text'] ?? ''}'.trim(),
      if (sessionHints.isEmpty)
        for (final i in menuItems)
          if (i['used'] == true && i['result'] != null)
            '${i['result']}'.trim(),
    }..remove('');
    final feedback = '${_session['feedback'] ?? ''}';
    final showFeedback =
        feedback.isNotEmpty && !hintTexts.contains(feedback.trim());
    final showAlsoNote =
        !_career &&
        !_finished &&
        (_session['daily'] == null ||
            transfer['hasAlso'] == true ||
            ((transfer['alsoCount'] as num?) ?? 0) > 0 ||
            (transfer['alsoPlayerIds'] as List?)?.isNotEmpty == true);
    return [
      MatchdayVipPanel(
        accentColor: _finished ? p.success : accent,
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                HubIconBox(
                  _finished
                      ? Icons.task_alt_rounded
                      : _career
                      ? Icons.route_outlined
                      : Icons.travel_explore,
                  color: _finished ? p.success : accent,
                  size: 42,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _finished
                            ? 'Dosya tamamlandı'
                            : ordering
                            ? '2 / 2 · Kariyeri sırala'
                            : 'Futbolcuyu bul',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _career
                            ? _finished
                                  ? 'Senin sıran ve işaretler aşağıda; doğru sıra sonuç kartında.'
                                  : ordering
                                  ? 'Kulüpleri en eski dönemden en yeniye yerleştir.'
                                  : 'Bu kulüplerde forma giyen futbolcuyu keşfet.'
                            : 'Kulüpleri ve transfer yılını incele. Bu yolculuk kime ait?',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                HubPill(
                  'Tahmin: $guessesLeft / 3',
                  icon: Icons.favorite_rounded,
                  color: guessesLeft <= 1 ? p.error : p.accent,
                  background: (guessesLeft <= 1 ? p.error : p.accent)
                      .withValues(alpha: 0.14),
                ),
                if (_career)
                  HubPill(
                    'Kontrol: ${_session['checks']} / ${_session['maxChecks'] ?? 2}',
                    icon: Icons.checklist_rounded,
                    color: p.accent,
                    background: p.accent.withValues(alpha: 0.14),
                  ),
                HubPill(
                  'Puan: ${_session['score']}',
                  icon: Icons.stars_outlined,
                  color: PitchColors.goldBright,
                  background: PitchColors.goldBright.withValues(alpha: 0.14),
                ),
                if (!_career)
                  HubPill(
                    'Seri: ${_session['streak']}',
                    icon: Icons.local_fire_department_outlined,
                    color: hubAmber(context),
                    background: hubAmber(context).withValues(alpha: 0.14),
                  ),
                if (_session['daily'] != null)
                  HubPill(
                    _career ? 'Günün kariyeri' : 'Günün transferi',
                    color: hubAmber(context),
                    background: hubAmber(context).withValues(alpha: .16),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_career) ...[
        Text(
          ordering
              ? 'En eskiden en yeniye sürükle. Ok düğmelerini de kullanabilirsin.'
              : 'Kariyerinden seçilen kulüpleri sırala.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        if (_session['gaps'] == true) ...[
          const SizedBox(height: 6),
          const HubSpecNote(
            'Doğrulanmamış dönemler (kiralık, kulüpsüz veya kaydı eksik yıllar) listede yok; '
            'kartlar arasında boşluk olabilir.',
          ),
        ],
        if (stops.any((s) => s['visit'] != null)) ...[
          const SizedBox(height: 6),
          const HubSpecNote(
            'Bir kulübe dönüş varsa o kulüp birden fazla kartta görünür; bu kartlar birbirinin yerine geçer.',
          ),
        ],
        const SizedBox(height: 10),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: stops.length,
          onReorderItem: (old, next) {
            if (!_busy && ordering) {
              _reorder(stops, old, next);
            }
          },
          itemBuilder: (context, i) {
            final stop = stops[i];
            final correctness = !_orderDirty && _session['correctness'] is List
                ? _session['correctness'] as List
                : const [];
            final hasCheck = correctness.length == stops.length;
            final isRight = hasCheck && correctness[i] == true;
            final stopAccent = !hasCheck
                ? null
                : isRight
                ? p.success
                : hubAmber(context);
            return Padding(
              key: ValueKey<String>('${stop['id']}'),
              padding: const EdgeInsets.only(bottom: 8),
              child: MatchdayVipPanel(
                accentColor: stopAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                borderRadius: 16,
                child: Row(
                  children: [
                    if (ordering && !_busy)
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: p.muted,
                            size: 20,
                          ),
                        ),
                      ),
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (stopAccent ?? p.accent).withValues(
                          alpha: dark ? 0.22 : 0.14,
                        ),
                        border: Border.all(
                          color: (stopAccent ?? p.accent).withValues(
                            alpha: 0.50,
                          ),
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: stopAccent ?? p.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ClubBadge(
                      club: Club.fromJson(rewardMap(stop['club'])),
                      size: 36,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${rewardMap(stop['club'])['name']}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (stop['visit'] != null)
                            Text(
                              '${stop['visit']} ayrı dönem · dönüş var',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(color: p.muted),
                            ),
                          if (hasCheck) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isRight
                                      ? Icons.check_circle_rounded
                                      : Icons.swap_vert_rounded,
                                  size: 15,
                                  color: stopAccent,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    isRight
                                        ? 'Doğru pozisyon'
                                        : 'Yerini değiştir',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: stopAccent,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (ordering)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Yukarı taşı',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 30,
                            ),
                            onPressed: _busy || i == 0
                                ? null
                                : () => _reorder(stops, i, i - 1),
                            icon: const Icon(
                              Icons.keyboard_arrow_up_rounded,
                              size: 22,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Aşağı taşı',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 30,
                            ),
                            onPressed: _busy || i == stops.length - 1
                                ? null
                                : () => _reorder(stops, i, i + 1),
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ] else
        MatchdayVipPanel(
          accentColor: PitchColors.goldBright,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'TRANSFER DOSYASI · ${transfer['year']}',
                style: hubCaps(context, color: PitchColors.goldBright),
              ),
              const SizedBox(height: 16),
              _transferClub(rewardMap(transfer['from']), 'AYRILDIĞI KULÜP'),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Divider(
                        color: dark
                            ? Colors.white.withValues(alpha: 0.10)
                            : p.border,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: PitchColors.goldBright.withValues(
                            alpha: dark ? 0.18 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: PitchColors.goldBright.withValues(
                              alpha: dark ? 0.55 : 0.40,
                            ),
                          ),
                        ),
                        child: Text(
                          '↓ ${transfer['year']} ↓',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: PitchColors.goldBright,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(
                        color: dark
                            ? Colors.white.withValues(alpha: 0.10)
                            : p.border,
                      ),
                    ),
                  ],
                ),
              ),
              _transferClub(rewardMap(transfer['to']), 'KATILDIĞI KULÜP'),
            ],
          ),
        ),
      if (!_career && !_finished)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: MatchdayVipPanel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            borderRadius: 14,
            child: Text(
              '${_session['maskedName'] ?? 'Gizemli futbolcu'}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 2.0,
              ),
            ),
          ),
        ),
      if (showAlsoNote)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: HubSpecNote(
            'Aynı yıl aynı transferi birden fazla futbolcu yaptıysa hepsi doğru kabul edilir.',
          ),
        ),
      if (_session['player'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: MatchdayVipPanel(
            accentColor: accent,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            borderRadius: 14,
            child: Row(
              children: [
                HubIconBox(Icons.person_rounded, color: accent, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${rewardMap(_session['player'])['name']}',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      if (showFeedback)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            liveRegion: true,
            child: ArenaNote(
              icon: Icons.info_outline_rounded,
              text: feedback,
              color: accent,
            ),
          ),
        ),
      if (!_finished && !ordering) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          enabled: !_busy,
          onChanged: _search,
          decoration: InputDecoration(
            labelText: 'Futbolcu ara',
            hintText: 'Ad, soyad veya takma ad',
            prefixIcon: Icon(Icons.search_rounded, color: accent),
            suffixIcon: _query.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Temizle',
                    onPressed: _busy ? null : () => setState(_clear),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  )
                : null,
            filled: true,
            fillColor: dark
                ? PitchColors.vipGlassDeep.withValues(alpha: 0.92)
                : p.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: dark ? Colors.white.withValues(alpha: 0.16) : p.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: accent, width: 1.5),
            ),
          ),
          onSubmitted: _busy ? null : (v) => _act('guess', {'answer': v}),
        ),
        if (_searching) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: const LinearProgressIndicator(minHeight: 4),
          ),
        ],
        if (_results.isNotEmpty) const SizedBox(height: 8),
        for (final cand in _results)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MatchdayVipPanel(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              borderRadius: 14,
              onTap: _busy ? null : () => _act('guess', {'playerId': cand['id']}),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: accent.withValues(alpha: dark ? 0.18 : 0.12),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Text(
                      '${cand['name'] ?? '?'}'.characters.first.toUpperCase(),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${cand['name']}',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          _playerMetaTr(cand),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.north_west_rounded, size: 18, color: accent),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        Text(
          'Tanınmayan veya belirsiz isimler tahmin hakkını azaltmaz.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
      ],
      if (ordering) ...[
        const SizedBox(height: 8),
        if (_session['found'] != true) ...[
          Text(
            'Ödülsüz alıştırma: futbolcu bulunamadı.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: hubAmber(context)),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _busy
                ? null
                : () => _act('order', {
                    'order': stops.map((x) => x['id']).toList(),
                  }),
            child: Text(
              (_session['checks'] as num? ?? 0) + 1 >=
                      (_session['maxChecks'] as num? ?? 2)
                  ? 'Son kontrol'
                  : 'Kontrol et · ${(_session['checks'] as num? ?? 0) + 1}. hak',
            ),
          ),
        ),
      ],
      if (_maps(_session['hints']).isNotEmpty) ...[
        const SizedBox(height: 12),
        for (final h in _maps(_session['hints']))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MatchdayVipPanel(
              accentColor: PitchColors.goldBright,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              borderRadius: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: PitchColors.goldBright,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${h['text']}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (!_finished) ..._help(ordering),
      if (_finished) ...[
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: (result['medal'] as num? ?? 0) >= 3
              ? PitchColors.goldBright
              : p.accent,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HubIconBox(
                    Icons.military_tech_rounded,
                    color: (result['medal'] as num? ?? 0) >= 3
                        ? PitchColors.goldBright
                        : p.accent,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _medals[(result['medal'] as num? ?? 0)
                              .toInt()
                              .clamp(0, 4)],
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        Text(
                          'Bu denemede kazanılan: ${result['coins']} Link Coin / ${result['xp']} XP',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.accent),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Günlük sınırı aşan hakların bekleyen ödüllere aktarılır.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              if (result['badge'] != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Rozet ödülü: ${_badgeNames[result['badge']] ?? result['badge']} açıldı!',
                  style: TextStyle(
                    color: hubAmber(context),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              if (!_career) ...[
                const SizedBox(height: 6),
                Text(
                  '${transfer['date']} · ${transfer['source']}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
              if (!_career && _session['answer'] != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Senin cevabın da doğru: ${rewardMap(_session['answer'])['name']} bu transferi aynı yıl yaptı.',
                ),
              ],
              if (!_career && (transfer['alsoBy'] as List?)?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: HubSpecNote(
                    'Bu transferi aynı yıl yapan diğer futbolcular: ${(transfer['alsoBy'] as List).join(', ')}',
                  ),
                ),
              if (_career) ...[
                const SizedBox(height: 14),
                Text('DOĞRU SIRA', style: hubCaps(context)),
                const SizedBox(height: 8),
                ..._solutionTimeline(_maps(_session['solution'])),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        ShareResultButtons(
          text: _career ? careerShare(_session) : transferShare(_session),
        ),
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
            onPressed: _busy
                ? null
                : () async {
                    await _load();
                    if (mounted) {
                      setState(() {
                        _session = {};
                        _draftOrder = null;
                        _orderDirty = false;
                      });
                    }
                  },
            child: const Text('Yeni oyun seç'),
          ),
        ),
      ] else ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _skip,
          child: Text(_career ? 'Oyunu bitir' : 'Pas geç / dosyayı kapat'),
        ),
      ],
    ];
  }

  List<Widget> _solutionTimeline(List<Map<String, dynamic>> solution) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return [
      for (final (i, s) in solution.indexed)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 28,
                child: Column(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.accent.withValues(alpha: dark ? 0.22 : 0.14),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: p.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (i < solution.length - 1)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          color: p.accent.withValues(alpha: 0.30),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: i < solution.length - 1 ? 10 : 2,
                  ),
                  child: Row(
                    children: [
                      ClubBadge(
                        club: Club.fromJson(rewardMap(s['club'])),
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${rewardMap(s['club'])['name']} · ${_years(s)}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _transferClub(Map<String, dynamic> club, String label) {
    final p = PitchColors.of(context);
    return Row(
      children: [
        ClubBadge(club: Club.fromJson(club), size: 48),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: p.muted,
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${club['name']}',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Map<String, dynamic>> _orderedStops(
    List<Map<String, dynamic>> serverStops,
    bool ordering,
  ) {
    if (!_career || !ordering || _draftOrder == null) return serverStops;
    if (_draftOrder!.length != serverStops.length) return serverStops;
    final byId = {for (final s in serverStops) '${s['id']}': s};
    if (_draftOrder!.any((id) => !byId.containsKey(id))) return serverStops;
    return [for (final id in _draftOrder!) byId[id]!];
  }

  void _reorder(List<Map<String, dynamic>> stops, int old, int next) {
    if (old == next ||
        old < 0 ||
        next < 0 ||
        old >= stops.length ||
        next >= stops.length) {
      return;
    }
    final order = stops.map((x) => '${x['id']}').toList();
    order.insert(next, order.removeAt(old));
    setState(() {
      _draftOrder = order;
      _orderDirty = true;
    });
  }

  List<Widget> _help(bool ordering) {
    final hints = _maps(_session['hints']);
    if (hintEntry(
          _session,
          disabled: _busy,
          showOpened: hints.isEmpty,
          send: (p) => _act('hint', p),
          watch: (id) => _watch(itemId: id),
        )
        case final w?) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(padding: const EdgeInsets.all(14), child: w),
      ];
    }
    if (hints.length >= 3) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Bu bulmacanın üç ipucu kullanıldı.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PitchColors.of(context).muted,
            ),
          ),
        ),
      ];
    }
    final options = !_career
        ? {
            'next':
                'Sıradaki ipucu: ${['Milliyet', 'Mevki ve yaş', 'İlk harf'][hints.length]}',
          }
        : ordering
        ? {
            'connection': 'Ardışık bağlantı',
            'years': 'Yıl aralığı',
            'short': 'Durak sırası',
          }
        : {'country': 'Milliyet', 'position': 'Mevki', 'letter': 'İlk harf'};
    final available = options.entries
        .where((e) => !hints.any((h) => h['kind'] == e.key))
        .toList();
    if (rewardMap(_session['support'])['version'] == 1) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Destek çantası · ${hints.length} / 3',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final e in available)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PaidHintButton(
                    session: _session,
                    sku: !_career && hints.length == 2 || e.key == 'letter'
                        ? 'boost_first_letter'
                        : ordering
                        ? 'boost_connection'
                        : 'boost_basic',
                    label: !_career
                        ? ['Ülke bilgisi', 'Mevki ve yaş', 'İlk harf'][hints
                              .length]
                        : e.value,
                    disabled: _busy,
                    onUse: (payment) =>
                        _act('hint', {'hint': e.key, ...payment}),
                    onWatch: () => _watch(
                      boostId: !_career && hints.length == 2
                          ? 'boost_first_letter'
                          : ordering
                          ? 'boost_connection'
                          : 'boost_basic',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ];
    }
    final credit =
        _session['freeHint'] == true ||
        (_session['adCredits'] as num? ?? 0) > 0;
    return [
      const SizedBox(height: 12),
      MatchdayVipPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'İpucu · ${hints.length} / 3',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in available)
                  OutlinedButton(
                    onPressed: _busy || !credit ? null : () => _hint(e.key),
                    child: Text(e.value),
                  ),
              ],
            ),
            if (!credit && (_session['adRemaining'] as num? ?? 0) > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _watch,
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Reklam izle · 1 ipucu hakkı'),
              ),
            ],
            for (final b in _maps(
              _status['inventory'],
            ).where((x) => (x['quantity'] as num? ?? 0) > 0))
              TextButton(
                onPressed: _busy || available.isEmpty
                    ? null
                    : () => _hint(available.first.key, boost: '${b['id']}'),
                child: Text('Destek stoğunu kullan · ${b['quantity']} adet'),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _collection() {
    final p = PitchColors.of(context);
    return [
      MatchdayVipPanel(
        accentColor: _career ? p.accent : PitchColors.goldBright,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _career ? 'Kariyer Arşivi' : 'Transfer Dosyaları',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              'Bekleyen ödül: ${_status['pendingCoins']} Link Coin',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
            if (!_career)
              Text(
                'En uzun seri: ${_status['longestStreak']}',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.accent),
              ),
            if (_maps(_status['badges']).isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in _maps(_status['badges']))
                    HubPill(
                      '${b['title']} · ${b['progress']} / ${b['target']}'
                      '${b['coins'] != null ? ' · +${b['coins']} coin' : ''}',
                      icon: b['earned'] == true
                          ? Icons.emoji_events_rounded
                          : Icons.lock_outline,
                      color: b['earned'] == true
                          ? PitchColors.goldBright
                          : p.muted,
                      background:
                          (b['earned'] == true
                                  ? PitchColors.goldBright
                                  : p.muted)
                              .withValues(alpha: 0.14),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => setState(() => _archive = false),
              child: Text(_active ? 'Oyuna dön · ücretsiz' : 'Oyuna dön'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_maps(_status['collection']).isEmpty)
        MatchdayVipPanel(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Tamamladığın dosyalar burada saklanır.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
        ),
      for (final r in _maps(_status['collection']))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MatchdayVipPanel(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                title: Text(
                  '${rewardMap(r['player'])['name']}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  '${_medals[(r['medal'] as num? ?? 0).toInt().clamp(0, 4)]} · En iyi puan: ${r['bestScore']}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_career)
                    for (final s in _maps(r['route']))
                      Text(
                        '${rewardMap(s['club'])['name']} · ${s['start']} – ${s['end'] ?? 'açık dönem'}',
                      ),
                  if (!_career)
                    Text(
                      '${rewardMap(rewardMap(r['transfer'])['from'])['name']} → ${rewardMap(rewardMap(r['transfer'])['to'])['name']} · ${rewardMap(r['transfer'])['date']}',
                    ),
                  Text('Kaynak: ${r['source']}'),
                  Text(
                    'İlk deneme: ${rewardMap(r['firstResult'])['wrong'] ?? '—'} yanlış · ${rewardMap(r['firstResult'])['hints'] ?? '—'} ipucu',
                  ),
                  TextButton(
                    onPressed: _busy || _active
                        ? null
                        : () {
                            _difficulty = '${r['difficulty']}';
                            _start(target: '${r['id']}');
                          },
                    child: const Text('Yeniden oyna · yeni oturum'),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }
}

String _years(Map<String, dynamic> s) {
  final start = '${s['start']}';
  final end = s['end'] == null ? 'açık dönem' : '${s['end']}';
  return '${start.length >= 4 ? start.substring(0, 4) : start} – '
      '${end.length >= 4 && s['end'] != null ? end.substring(0, 4) : end}';
}

/// Share card for a finished career: positions as squares, never the player.
String careerShare(Map<String, dynamic> session) {
  final marks = (session['correctness'] as List? ?? const [])
      .map((ok) => ok == true ? '🟩' : '🟥')
      .join();
  final day = '${session['daily'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Kariyer Bulmacası',
    if (session['daily'] != null) 'Günün kariyeri · $day',
    '${session['found'] == true ? '✅ Futbolcu bulundu' : '❌ Futbolcu bulunamadı'} · ${session['wrong'] ?? 0} yanlış',
    if (marks.isNotEmpty)
      '$marks · ${session['checks'] ?? 0}/${session['maxChecks'] ?? 2} kontrol',
    '${session['score'] ?? 0} puan',
  ].join('\n');
}

/// Share card for a finished transfer file: never names the player.
String transferShare(Map<String, dynamic> session) {
  final t = rewardMap(session['transfer']);
  final wrong = (session['wrong'] as num? ?? 0).toInt();
  final found = session['found'] == true;
  final day = '${session['daily'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Transfer Dedektifi',
    session['daily'] != null
        ? 'Günün transferi · $day'
        : '${rewardMap(t['from'])['name']} → ${rewardMap(t['to'])['name']} · ${t['year']}',
    '${'🟥' * wrong}${found ? '🟩' : ''}${'⬜' * (3 - wrong - (found ? 1 : 0)).clamp(0, 3)}'
        ' ${found ? 'Çözüldü' : 'Çözülemedi'}',
    '${(session['hints'] as List?)?.length ?? 0} ipucu · ${session['score'] ?? 0} puan'
        '${(session['streak'] as num? ?? 0) > 1 ? ' · 🔥 ${session['streak']} seri' : ''}',
  ].join('\n');
}
