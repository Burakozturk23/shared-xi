import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/club.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/career_transfer_service.dart';
import '../services/game_error.dart';
import '../services/search_service.dart';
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

List<Map<String, dynamic>> _rows(dynamic value) =>
    (value is List ? value : const []).map(rewardMap).toList();
const _medals = ['Kilitli', 'Bronz', 'Gümüş', 'Altın', 'Ustalık'];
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

String _resultMedalLabel(
  Map<String, dynamic> session, {
  bool sprint = false,
}) {
  final medal = (rewardMap(session['result'])['medal'] as num? ?? 0)
      .toInt()
      .clamp(0, 4);
  if (medal > 0) return _medals[medal];
  final completed =
      session['found'] == true ||
      (sprint && (session['chains'] as num? ?? 0) > 0);
  return completed ? 'Tamamlandı (madalya yok)' : 'Çözülemedi';
}
// Mystery levels follow how well known the player is; '' is the mix.
const _levels = {
  '': 'Karışık',
  'easy': 'Kolay',
  'medium': 'Orta',
  'hard': 'Zor',
};
const _streakNames = {'streak_5': '5 seri', 'streak_10': '10 seri'};

class MysteryChainPage extends StatefulWidget {
  const MysteryChainPage({super.key, required this.mode, this.service});
  final String mode;
  final CareerTransferService? service;
  @override
  State<MysteryChainPage> createState() => _MysteryChainPageState();
}

class _MysteryChainPageState extends State<MysteryChainPage>
    with WidgetsBindingObserver {
  late final _service =
      widget.service ?? CareerTransferService(mysteryChain: true);
  Map<String, dynamic> _status = {}, _session = {};
  List<Map<String, dynamic>> _results = [], _clubs = [];
  Map<String, dynamic>? _selected;
  String _level = '';
  final _query = TextEditingController(), _clubQuery = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce, _ticker;
  StreamSubscription<dynamic>? _auth;
  DateTime _received = DateTime.now();
  bool _busy = true,
      _archive = false,
      _searching = false,
      _accountChanged = false,
      _resumed = true;
  int _generation = 0;
  String? _error, _observedUid;
  bool get _mystery => widget.mode == 'mystery';
  bool get _sprint => widget.mode == 'blitz';
  bool get _finished => _session['finished'] == true;
  bool get _active => _session.isNotEmpty && !_finished;
  String get _title => _mystery
      ? 'Gizemli Futbolcu'
      : _sprint
      ? 'Zincir Sprinti'
      : 'Zincir Ustalığı';
  String get _version => '${_status['version']}';
  int get _serverNow =>
      (_session['serverNow'] as num? ?? 0).toInt() +
      DateTime.now().difference(_received).inMilliseconds;
  int get _seconds =>
      (((_session['endAt'] as num? ?? _serverNow) - _serverNow) / 1000)
          .ceil()
          .clamp(0, 75);

  @override
  void initState() {
    super.initState();
    if (widget.service == null) {
      WarmUp.functions(const ['startMysteryChain', 'actMysteryChain']);
    }
    WidgetsBinding.instance.addObserver(this);
    _observedUid = AuthService.uid;
    _auth = AuthService.authStateChanges.listen((u) {
      if (_observedUid != null && u?.uid != _observedUid && mounted) {
        setState(() {
          _accountChanged = true;
          _status = {};
          _session = {};
          _clear();
          _error = 'Hesap değişti. Ekranı yeniden aç.';
        });
      }
      _observedUid ??= u?.uid;
    });
    _load();
    if (_sprint) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_resumed || !_active || _accountChanged) return;
        setState(() {});
        if (_seconds == 0 && !_busy && _error == null) _load();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _debounce?.cancel();
    _ticker?.cancel();
    _query.dispose();
    _clubQuery.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && !_busy && !_accountChanged) _load();
  }

  void _clear() {
    _generation++;
    _debounce?.cancel();
    _query.clear();
    _clubQuery.clear();
    _results = [];
    _clubs = [];
    _selected = null;
    _searching = false;
  }

  void _accept(Map<String, dynamic> session) {
    _session = session;
    _received = DateTime.now();
    _clear();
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
    final r = await _service.load(widget.mode);
    if (mounted && !_accountChanged) {
      setState(() {
        _status = r;
        _accept(rewardMap(r['session']));
      });
    }
  });

  Future<void> _start({String? target, bool daily = false}) => _run(() async {
    await _service.mutate('startMysteryChain', {
      'mode': widget.mode,
      'version': _version,
      'target': ?target,
      if (daily) 'daily': true,
      if (_mystery && !daily && target == null && _level.isNotEmpty)
        'difficulty': _level,
    });
    final r = await _service.load(widget.mode);
    if (mounted && !_accountChanged) {
      setState(() {
        _status = r;
        _accept(rewardMap(r['session']));
        _archive = false;
      });
    }
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  Future<void> _act(String action, [Map<String, dynamic> extra = const {}]) =>
      _run(() async {
        final r = await _service.mutate('actMysteryChain', {
          'mode': widget.mode,
          'version': _version,
          'sessionId': _session['id'],
          'revision': _session['revision'],
          'action': action,
          ...extra,
        });
        if (!mounted || _accountChanged) return;
        final before = _session;
        setState(() {
          _accept(rewardMap(r['session']));
          AppFeedback.answerFrom(before, _session);
          _status['coins'] = r['coins'] ?? _status['coins'];
          _status['inventory'] = r['inventory'] ?? _status['inventory'];
        });
        if (_finished) {
          final status = await _service.load(widget.mode);
          if (mounted && !_accountChanged) {
            setState(() {
              _status = status;
              _accept(rewardMap(status['session']));
            });
          }
        }
      });

  Future<void> _close() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          _sprint
              ? 'Sprinti bitir?'
              : _mystery
              ? 'Dosyayı kapat?'
              : 'Teslim ol?',
        ),
        content: Text(
          _sprint
              ? 'Şu ana kadar tamamladığın zincirlerle sonuç kaydedilir.'
              : _mystery
              ? 'İlk resmî sonuç kalıcıdır. Sonraki denemeler alıştırma olur.'
              : 'Bu çiftin ilk resmî ödül hakkı yanar ve en kısa rota gösterilir.'
                    '${_session['deadEnd'] == true || _rows(_session['path']).isNotEmpty ? ' Teslim olmak yerine son hamleyi geri alıp başka köprü deneyebilirsin.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Devam et'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_mystery || _sprint ? 'Bitir' : 'Çözümü gör'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _act(_sprint ? 'finish' : 'skip');
  }

  void _search(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    setState(() {
      _results = [];
      _searching = value.trim().length >= 2;
    });
    if (!_searching) return;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await _service.search({
          'mode': widget.mode,
          'version': _version,
          'sessionId': _session['id'],
          'query': value,
        });
        if (mounted && generation == _generation && !_accountChanged) {
          setState(() {
            _results = _rows(r['results']);
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted && generation == _generation) {
          setState(() {
            _searching = false;
            _error = 'Arama tamamlanmadı. Tekrar dene.';
          });
        }
      }
    });
  }

  Future<void> _choose(Map<String, dynamic> player) async {
    if (_mystery) {
      await _act('guess', {'playerId': player['id']});
      return;
    }
    await _run(() async {
      final r = await _service.search({
        'mode': widget.mode,
        'version': _version,
        'sessionId': _session['id'],
        'playerId': player['id'],
      });
      if (mounted && !_accountChanged) {
        setState(() {
          _selected = player;
          _clubs = _rows(r['clubs']);
          _results = [];
          _generation++;
        });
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
      setState(() {
        _status = r;
        _accept(rewardMap(r['session']));
      });
    }
  });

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

  Widget _club(
    Map<String, dynamic> club,
    String label, {
    double size = 44,
    Color? labelColor,
  }) {
    final p = PitchColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          ClubBadge(club: Club.fromJson(club), size: size),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label.isNotEmpty)
                  Text(
                    label.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: labelColor ?? p.muted,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                Text(
                  '${club['name']}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroCard({required String title, required String message}) {
    final p = PitchColors.of(context);
    final accent = _mystery ? p.gold : p.accent;
    return HubHeroCard(
      accent: accent,
      padding: const EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaJeEmblemBadge(
            assetPath: _mystery
                ? kArenaJeModeMysteryPlayerAsset
                : kArenaJeModeCareerChainAsset,
            size: 54,
            accent: accent,
            fallback: HubIconBox(
              _mystery
                  ? Icons.person_search_outlined
                  : _sprint
                  ? Icons.timer_outlined
                  : Icons.hub_outlined,
              size: 48,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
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
                const SizedBox(height: 4),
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

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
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
            tooltip: _mystery ? 'Oyuncu Dosyaları' : 'Zincir Arşivi',
            icon: Icons.collections_bookmark_outlined,
            onPressed: _busy || _accountChanged
                ? null
                : () async {
                    await _load();
                    if (mounted && !_accountChanged) {
                      setState(() => _archive = !_archive);
                    }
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
              controller: _scroll,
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
                    message: _mystery
                        ? 'İpuçlarını birleştir, gizli futbolcuyu keşfet.'
                        : 'Futbolcuların kariyerleriyle kulüpler arasında bağ kur.',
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      HubPill(
                        '${_status['coins']} Link Coin',
                        icon: Icons.toll_outlined,
                        color: PitchColors.goldBright,
                        background: PitchColors.goldBright.withValues(
                          alpha: 0.14,
                        ),
                      ),
                      HubPill(
                        '${rewardMap(_status['energy'])['available'] ?? '—'} enerji',
                        icon: Icons.bolt_outlined,
                        color: p.accent,
                        background: p.accent.withValues(alpha: 0.14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_archive)
                    ..._collection()
                  else if (_session.isEmpty)
                    ..._home()
                  else
                    ..._game(),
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
    final accent = _mystery ? p.gold : p.accent;
    return [
      _heroCard(
        title: _mystery
            ? 'İpuçlarını birleştir.'
            : _sprint
            ? 'Zamana karşı bağ kur.'
            : 'İki kulüp. Senin rotan.',
        message: _mystery
            ? 'Milliyet, mevki ve bir kulüple başla. Üç geçerli tahminde futbolcuyu bul. Her yanlışta yeni bir bilgi açılır.'
            : _sprint
            ? '60 saniyede başla. Tamamladığın her zincir +5 saniye verir. Sayaç en fazla 75; oturum en fazla 180 saniye sürer.'
            : 'İki kulüpte de oynamış futbolcularla köprüler kur. Futbolcu ve kulüp tekrarı yok. PAR, en kısa geçerli yolun hamle sayısıdır.',
      ),
      const SizedBox(height: 10),
      MatchdayVipPanel(
        padding: const EdgeInsets.all(13),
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
              _sprint
                  ? 'Bir pas hakkı: −10 saniye. Saat arka planda da işler. Oyun sırasında ipucu ve reklam yok.'
                  : 'İpucu menüsünden Çanta, Joker, reklam veya Link Coin ile ipucu açabilirsin; ipucu kullanımı temiz seri ve ustalık madalyasını kapatır.',
              _mystery
                  ? 'İlk resmî dosyada en fazla 6 Coin / 12 XP. Ustalık: yanlışsız ve en fazla 1 isteğe bağlı ipucu.'
                  : _sprint
                  ? 'Günlük en iyi Sprint ile en fazla 10 Coin / 20 XP; yalnızca yeni eşikler ödenir.'
                  : 'İlk resmî kulüp çiftinde en fazla 12 Coin / 24 XP. Ustalık: PAR, ipucusuz, geri almasız. Altın: PAR+1 ve en fazla 1 ipucu.',
              if (!_mystery && !_sprint)
                'İpucu menüsünde her adım için köprü kulübü, köprü oyuncunun ülkesi veya adı açılabilir. Oyun bitince en kısa rota gösterilir.',
              'Gizemli Futbolcu ve iki Zincir modu ortak günde 24 Coin / 48 XP bütçesini kullanır. Fazlası kaybolmaz; sırada bekler.',
              rewardMap(_status['energy'])['enabled'] == true
                  ? 'Yeni oyun: 1 enerji. Kayıtlı oyuna devam ücretsiz.'
                  : 'Enerji sistemi şu anda kapalı; yeni oyun ücretsiz.',
              if (_mystery)
                'Seri yalnızca ilk denemelerde ilerler; süresi dolan dosya seriyi bozmaz. 5 seri +10, 10 seri +20 Coin (bir kez).',
              if (_mystery)
                'Gösterilen tüm bilgilere uyan başka bir futbolcu varsa o da doğru kabul edilir.',
              if (_status['linked'] != true)
                'Kazanımların saklanır. Cüzdana aktarılması için Google hesabını bağla.',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: HubSpecNote(rule),
              ),
          ],
        ),
      ),
      if (_mystery) ...[
        const SizedBox(height: 10),
        _streakPanel(),
        const SizedBox(height: 10),
        MatchdayVipPanel(
          accentColor: p.gold,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HubSegmented<String>(
                label: 'Zorluk',
                options: _levels,
                value: _level,
                onChanged: _busy ? null : (v) => setState(() => _level = v),
              ),
              const SizedBox(height: 6),
              Text(
                'Zorluk, futbolcunun ve ipucu kulüplerinin ne kadar tanındığına göre. '
                'İpuçları daha az bilinen kulüpten en bilinen kulübüne doğru açılır.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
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
          child: Text(_sprint ? 'Sprinti başlat' : 'Yeni dosya aç'),
        ),
      ),
      if (!_sprint) ...[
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
                  side: BorderSide(color: dailyColor.withValues(alpha: 0.55)),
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
                    Text(
                      _mystery ? 'Günün gizemli futbolcusu' : 'Günün zinciri',
                    ),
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
        const SizedBox(height: 6),
        Text(
          _mystery
              ? 'Herkes bugün aynı futbolcuyu arar. Sonucu paylaşabilirsin.'
              : 'Herkes bugün aynı iki kulübü bağlar. Sonucu paylaşabilirsin.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
      ],
    ];
  }

  /// Current and best streak with the one-time streak rewards.
  Widget _streakPanel() {
    final p = PitchColors.of(context);
    final amber = hubAmber(context);
    return MatchdayVipPanel(
      accentColor: amber,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          HubIconBox(
            Icons.local_fire_department_rounded,
            color: amber,
            size: 40,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Seri ${_status['streak'] ?? 0} · En iyi ${_status['longestStreak'] ?? 0}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in _rows(_status['streakRewards']))
                      HubPill(
                        '${_streakNames[b['id']] ?? b['id']} · +${b['coins']} Coin',
                        icon: b['earned'] == true
                            ? Icons.check_rounded
                            : Icons.lock_outline,
                        color: b['earned'] == true ? amber : p.muted,
                        background: b['earned'] == true
                            ? amber.withValues(alpha: 0.16)
                            : p.muted.withValues(alpha: 0.12),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _game() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _mystery ? PitchColors.goldBright : p.accent;
    final path = _rows(_session['path']);
    final hints = _rows(_session['hints']);
    final disabled = _busy || _finished || _sprint && _seconds == 0;
    final criticalTime = _sprint && !_finished && _seconds <= 15;
    final guessesLeft = (3 - (_session['wrong'] as num? ?? 0).toInt()).clamp(
      0,
      3,
    );
    final feedback = '${_session['feedback'] ?? ''}';
    final hasHintMenu = _session['hintMenu'] != null;
    final bridgeHintText = '${rewardMap(_session['bridgeHint'])['text'] ?? ''}'
        .trim();
    final menuItems = hasHintMenu
        ? _rows(rewardMap(_session['hintMenu'])['items'])
        : const <Map<String, dynamic>>[];
    final bridgeShownInMenu =
        bridgeHintText.isNotEmpty &&
        menuItems.any(
          (i) =>
              i['used'] == true &&
              '${i['result'] ?? ''}'.trim() == bridgeHintText,
        );
    final displayedHintTexts = <String>{
      for (final h in hints) '${h['text'] ?? ''}'.trim(),
      if (bridgeHintText.isNotEmpty) bridgeHintText,
      for (final i in menuItems)
        if (i['used'] == true && i['result'] != null) '${i['result']}'.trim(),
    }..remove('');
    final showFeedback =
        feedback.isNotEmpty && !displayedHintTexts.contains(feedback.trim());
    return [
      MatchdayVipPanel(
        accentColor: criticalTime ? p.error : (_finished ? p.success : accent),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _finished
                        ? 'Sonuç kaydedildi'
                        : _mystery
                        ? 'Bu futbolcu kim?'
                        : _sprint
                        ? 'Zincir Sprinti'
                        : 'Hedefe kendi yolunu kur',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (_sprint && !_finished) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (criticalTime ? p.error : p.accent).withValues(
                        alpha: dark ? 0.22 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (criticalTime ? p.error : p.accent).withValues(
                          alpha: 0.72,
                        ),
                        width: 1.3,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 15,
                          color: criticalTime ? p.error : p.accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$_seconds sn',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: criticalTime ? p.error : p.accent,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (_mystery)
                  HubPill(
                    'Tahmin: $guessesLeft / 3',
                    icon: Icons.favorite_rounded,
                    color: guessesLeft <= 1 ? p.error : p.accent,
                    background: (guessesLeft <= 1 ? p.error : p.accent)
                        .withValues(alpha: 0.14),
                  ),
                if (!_mystery)
                  HubPill(
                    'Hamle ${path.length} / ${_session['maxMoves']} · PAR ${_session['par']}',
                    icon: Icons.route_outlined,
                    color: p.accent,
                    background: p.accent.withValues(alpha: 0.14),
                  ),
                HubPill(
                  'Puan ${_session['score']}',
                  icon: Icons.stars_outlined,
                  color: PitchColors.goldBright,
                  background: PitchColors.goldBright.withValues(alpha: 0.14),
                ),
                if (!_mystery && !_sprint && _session['daily'] != null)
                  HubPill(
                    'Günün zinciri',
                    color: hubAmber(context),
                    background: hubAmber(context).withValues(alpha: .16),
                  ),
                if (_sprint)
                  HubPill(
                    '${_session['chains']} zincir · Seri ${_session['streak']}',
                    icon: Icons.local_fire_department_outlined,
                    color: hubAmber(context),
                    background: hubAmber(context).withValues(alpha: 0.14),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // Restricted file: the club list already leaves the banned clubs out.
      if (!_mystery && _session['rule'] is Map)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: HubSpecNote('${rewardMap(_session['rule'])['text']}'),
        ),
      if (_mystery && !_finished && _hoursLeft < 6)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: HubSpecNote(
            'Bu dosya ${_hoursLeft < 1 ? '1 saatten kısa' : '$_hoursLeft saat'} içinde kapanır. '
            'Bitirmezsen ilk deneme ödülü bu dosya için kullanılmış sayılır.',
          ),
        ),
      if (_mystery)
        MatchdayVipPanel(
          accentColor: PitchColors.goldBright,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'BAŞLANGIÇ BİLGİLERİ',
                      style: hubCaps(context, color: PitchColors.goldBright),
                    ),
                  ),
                  if (_session['daily'] != null)
                    HubPill(
                      'Günün gizemli futbolcusu',
                      color: hubAmber(context),
                      background: hubAmber(context).withValues(alpha: .16),
                    )
                  else if (_levels[_session['difficulty']] != null)
                    HubPill(
                      _levels[_session['difficulty']]!,
                      color: p.accent,
                      background: p.accent.withValues(alpha: .14),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              for (final h in _rows(_session['initial']))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${h['text']}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              if (hints.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final (i, h) in hints.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 14,
                      color: dark
                          ? Colors.white.withValues(alpha: 0.08)
                          : p.border,
                    )
                  else
                    Divider(
                      height: 16,
                      color: dark
                          ? Colors.white.withValues(alpha: 0.12)
                          : p.border,
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              (h['automatic'] == true
                                      ? p.muted
                                      : hubAmber(context))
                                  .withValues(alpha: dark ? 0.18 : 0.12),
                        ),
                        child: Icon(
                          h['automatic'] == true
                              ? Icons.close_rounded
                              : Icons.lightbulb_outline_rounded,
                          size: 15,
                          color: h['automatic'] == true
                              ? p.muted
                              : hubAmber(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            '${h['text']}',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontWeight: h['automatic'] == true
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        )
      else
        MatchdayVipPanel(
          accentColor: p.accent,
          padding: const EdgeInsets.all(15),
          child: Column(
            children: [
              _club(
                rewardMap(_session['current']),
                path.isEmpty ? 'Başlangıç' : 'Şu anki kulüp',
                size: 44,
                labelColor: p.accent,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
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
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.accent.withValues(alpha: dark ? 0.18 : 0.12),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Icon(
                          Icons.south_rounded,
                          size: 16,
                          color: p.accent,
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
              _club(
                rewardMap(_session['target']),
                'Hedef',
                size: 44,
                labelColor: PitchColors.goldBright,
              ),
            ],
          ),
        ),
      if (!_mystery && path.isNotEmpty) ...[
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('KURULAN ROTA', style: hubCaps(context, color: p.accent)),
              const SizedBox(height: 10),
              for (final (i, step) in path.indexed)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 26,
                        child: Column(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.accent.withValues(
                                  alpha: dark ? 0.22 : 0.14,
                                ),
                                border: Border.all(
                                  color: p.accent.withValues(alpha: 0.60),
                                ),
                              ),
                              child: Text(
                                '${i + 1}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: p.accent,
                                      fontWeight: FontWeight.w900,
                                    ),
                              ),
                            ),
                            if (i < path.length - 1)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  color: p.accent.withValues(alpha: 0.30),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: i < path.length - 1 ? 10 : 2,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ManagerTag(
                                '${rewardMap(step['player'])['name']}',
                                active: true,
                                color: p.accent,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '→ ${rewardMap(step['club'])['name']}',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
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
      if (_session['deadEnd'] == true && !_finished)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ArenaNote(
            icon: Icons.warning_amber_rounded,
            text:
                'Çıkmaz rota. Geri alarak başka bir köprü deneyebilirsin.',
            color: p.error,
          ),
        ),
      if (_session['bridgeHint'] != null && !bridgeShownInMenu && !_finished)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ArenaNote(
            icon: Icons.lightbulb_outline_rounded,
            text: '${rewardMap(_session['bridgeHint'])['text']}',
            color: PitchColors.goldBright,
          ),
        ),
      if (!_finished) ...[
        const SizedBox(height: 14),
        if (_selected == null) ...[
          TextField(
            controller: _query,
            enabled: !disabled,
            onChanged: _search,
            decoration: InputDecoration(
              labelText: _mystery
                  ? 'Futbolcu ara'
                  : 'Bu kulüpte oynamış futbolcu ara',
              prefixIcon: Icon(Icons.search_rounded, color: accent),
              suffixIcon: _query.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Temizle',
                      onPressed: disabled ? null : () => setState(_clear),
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
              child: Material(
                color: dark
                    ? PitchColors.vipGlassRaised.withValues(alpha: 0.92)
                    : p.surface.withValues(alpha: 0.96),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.14)
                        : p.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Container(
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
                  title: Text(
                    '${cand['name']}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    _playerMetaTr(cand),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                  trailing: Icon(
                    Icons.north_west_rounded,
                    size: 18,
                    color: accent,
                  ),
                  onTap: disabled ? null : () => _choose(cand),
                ),
              ),
            ),
          if (_mystery)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Tanınmayan, belirsiz veya tekrar edilen tahmin hakkını azaltmaz.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ),
        ] else ...[
          MatchdayVipPanel(
            accentColor: p.accent,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            borderRadius: 14,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  '${_selected!['name']} ile sonraki kulübü seç',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: disabled ? null : () => setState(_clear),
                  child: const Text('Başka futbolcu seç'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _clubQuery,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Kulüplerde ara',
              prefixIcon: Icon(Icons.search_rounded, color: p.accent),
              suffixIcon: _clubQuery.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Temizle',
                      onPressed: () => setState(_clubQuery.clear),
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
                borderSide: BorderSide(color: p.accent, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_clubs.isEmpty)
            Text(
              'Bu futbolcuyla kullanılabilir başka kulüp yok.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          for (final c in _clubs.where((x) {
            final q = SearchService.normalize(_clubQuery.text);
            if (q.isEmpty) return true;
            return SearchService.contains('${x['name'] ?? ''}', _clubQuery.text);
          }))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: dark
                    ? PitchColors.vipGlassRaised.withValues(alpha: 0.92)
                    : p.surface.withValues(alpha: 0.96),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.14)
                        : p.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: Text(
                    '${c['name']}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  leading: ClubBadge(club: Club.fromJson(c), size: 32),
                  trailing: Icon(
                    Icons.north_west_rounded,
                    size: 18,
                    color: p.accent,
                  ),
                  onTap: disabled
                      ? null
                      : () => _act('move', {
                          'playerId': _selected!['id'],
                          'clubId': c['id'],
                        }),
                ),
              ),
            ),
        ],
        if (!_mystery) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: disabled || path.isEmpty ? null : () => _act('undo'),
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Son hamleyi geri al'),
          ),
        ],
        if (!_sprint) ..._help(disabled),
        if (_sprint) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: disabled || _session['skipped'] == 1
                ? null
                : () => _act('skip'),
            child: const Text('Pas geç · −10 sn · 1 hak'),
          ),
        ],
        const SizedBox(height: 6),
        TextButton(
          onPressed: disabled ? null : _close,
          child: Text(
            _sprint
                ? 'Sprinti bitir'
                : _mystery
                ? 'Dosyayı kapat'
                : 'Teslim ol · çözümü gör',
          ),
        ),
      ] else ...[
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: _session['gaveUp'] == true
              ? p.error
              : (rewardMap(_session['result'])['medal'] as num? ?? 0) >= 3
              ? PitchColors.goldBright
              : p.accent,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_session['player'] != null) ...[
                Text(
                  '${rewardMap(_session['player'])['name']}',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                _session['gaveUp'] == true
                    ? 'Teslim oldun'
                    : _resultMedalLabel(_session, sprint: _sprint),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color:
                      _session['gaveUp'] == true ||
                          ((rewardMap(_session['result'])['medal'] as num? ??
                                      0) ==
                                  0 &&
                              _session['found'] != true &&
                              !(_sprint &&
                                  (_session['chains'] as num? ?? 0) > 0))
                      ? p.error
                      : accent,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Bu oyunda ${rewardMap(_session['result'])['coins']} Link Coin · ${rewardMap(_session['result'])['xp']} XP hakkı kazanıldı.',
              ),
              if (rewardMap(_session['result'])['expired'] == true)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: HubSpecNote(
                    '24 saat içinde bitirilmediği için dosya kapandı. Serin bozulmadı.',
                  ),
                ),
              if (_session['answer'] != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Senin cevabın da doğru: ${rewardMap(_session['answer'])['name']} gösterilen tüm bilgilere uyuyor.',
                ),
              ],
              if ((_session['alsoBy'] as List?)?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: HubSpecNote(
                    'Bu bilgilere uyan diğer futbolcular: ${(_session['alsoBy'] as List).join(', ')}',
                  ),
                ),
              if (rewardMap(_session['result'])['badge'] != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Seri ödülü: ${_streakNames[rewardMap(_session['result'])['badge']] ?? ''} tamamlandı!',
                  style: TextStyle(
                    color: hubAmber(context),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              if (rewardMap(_session['result'])['practice'] == true) ...[
                const SizedBox(height: 6),
                Text(
                  'Alıştırma sonucu. İlk resmî ekonomik sonuç değişmedi.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Günlük bütçeyi aşan kazanım ödeme sırasında saklanır.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        if (!_mystery &&
            !_sprint &&
            _rows(_session['solution']).isNotEmpty) ...[
          const SizedBox(height: 12),
          _solutionPanel(),
        ],
        if (!_sprint) ...[
          const SizedBox(height: 12),
          ShareResultButtons(
            text: _mystery ? mysteryShare(_session) : chainShare(_session),
          ),
        ],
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
                : () => setState(() {
                    _session = {};
                    _clear();
                  }),
            child: const Text('Yeni oyuna hazırlan'),
          ),
        ),
      ],
    ];
  }

  /// The shortest route after a chain ends, with how many such routes exist.
  Widget _solutionPanel() {
    final p = PitchColors.of(context);
    final steps = _rows(_session['solution']);
    final count = (_session['routeCount'] as num? ?? 1).toInt();
    return MatchdayVipPanel(
      accentColor: p.accent,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('EN KISA ROTA', style: hubCaps(context, color: p.accent)),
          const SizedBox(height: 4),
          Text(
            count > 1
                ? 'PAR ${_session['par']} · $count farklı en kısa rota var; biri:'
                : 'PAR ${_session['par']} · tek en kısa rota:',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 10),
          _club(
            rewardMap(_session['start']),
            'Başlangıç',
            size: 36,
            labelColor: p.accent,
          ),
          for (final step in steps) ...[
            Padding(
              padding: const EdgeInsets.only(left: 14, top: 2, bottom: 2),
              child: Row(
                children: [
                  Icon(Icons.south_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 10),
                  Flexible(
                    child: ManagerTag(
                      '${rewardMap(step['player'])['name']}',
                      active: true,
                      color: PitchColors.goldBright,
                    ),
                  ),
                ],
              ),
            ),
            _club(rewardMap(step['club']), '', size: 36),
          ],
        ],
      ),
    );
  }

  int get _hoursLeft =>
      (((_session['expiresAt'] as num? ?? 0) - _serverNow) / 3600000).floor();

  List<Widget> _help(bool disabled) {
    final hints = _rows(_session['hints']);
    if (hintEntry(
          _session,
          disabled: disabled,
          showOpened: !_mystery || hints.isEmpty,
          send: (p) => _act('hint', p),
          watch: (id) => _watch(itemId: id),
        )
        case final w?) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(padding: const EdgeInsets.all(14), child: w),
      ];
    }
    final count = (_session['optionalHints'] as num? ?? 0).toInt();
    if (_session['optionalLeft'] == 0 && count < 3) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Bu dosyada açılacak başka bilgi yok.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PitchColors.of(context).muted,
            ),
          ),
        ),
      ];
    }
    if (count >= 3) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Bu oyunun üç isteğe bağlı ipucu kullanıldı.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PitchColors.of(context).muted,
            ),
          ),
        ),
      ];
    }
    if (rewardMap(_session['support'])['version'] == 1) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Destek çantası · $count / 3',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              PaidHintButton(
                session: _session,
                sku: _mystery ? 'boost_basic' : 'boost_connection',
                label: _mystery ? 'Yeni bilgi aç' : 'Geçerli köprü ipucu',
                disabled: disabled,
                onUse: (payment) => _act('hint', payment),
                onWatch: () => _watch(
                  boostId: _mystery ? 'boost_basic' : 'boost_connection',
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
              'İsteğe bağlı ipucu · $count / 3',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: disabled || !credit ? null : () => _act('hint'),
              icon: const Icon(Icons.lightbulb_outline),
              label: Text(_mystery ? 'Yeni bilgi aç' : 'Geçerli köprü ipucu'),
            ),
            if (!credit && (_session['adRemaining'] as num? ?? 0) > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: disabled ? null : _watch,
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Reklam izle · 1 ipucu hakkı'),
              ),
            ],
            for (final b in _rows(
              _status['inventory'],
            ).where((x) => (x['quantity'] as num? ?? 0) > 0))
              TextButton(
                onPressed: disabled
                    ? null
                    : () => _act('hint', {'boost': b['id']}),
                child: Text(
                  'Destek stoğunu ipucuna dönüştür · ${b['quantity']} adet',
                ),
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
        accentColor: _mystery ? PitchColors.goldBright : p.accent,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _mystery ? 'Oyuncu Dosyaları' : 'Zincir Arşivi',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              'Bekleyen ödeme: ${_status['pendingCoins'] ?? 0} Link Coin',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
          ],
        ),
      ),
      if (!_mystery) ...[
        const SizedBox(height: 12),
        MatchdayVipPanel(
          accentColor: hubAmber(context),
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sprint rekorların',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${rewardMap(_status['sprintBest'])['chains'] ?? 0} zincir · ${rewardMap(_status['sprintBest'])['score'] ?? 0} puan · ${rewardMap(_status['sprintBest'])['streak'] ?? 0} seri',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.accent),
              ),
              const SizedBox(height: 4),
              Text(
                'Bugünün ödül eşiği: ${_medals[(rewardMap(_status['sprintToday'])['tier'] as num? ?? 0).toInt().clamp(0, 4)]}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (_rows(_status['collection']).isEmpty)
        MatchdayVipPanel(
          padding: const EdgeInsets.all(18),
          child: Text(
            'Tamamladığın dosyalar burada saklanır.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
        ),
      for (final r in _rows(_status['collection']))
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
                  _mystery
                      ? '${rewardMap(r['player'])['name']}'
                      : '${rewardMap(r['start'])['name']} ↔ ${rewardMap(r['target'])['name']}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  '${_medals[(r['bestMedal'] as num? ?? 0).toInt().clamp(0, 4)]} · ${r['solvedCount'] ?? 0} çözüm',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'İlk resmî derece: ${_medals[(rewardMap(r['firstResult'])['medal'] as num? ?? 0).toInt().clamp(0, 4)]}',
                        ),
                        if (_mystery) Text(_playerMetaTr(rewardMap(r['player']))),
                        if (!_mystery)
                          Text(
                            'En iyi hamle: ${r['bestMoves'] ?? '—'} · PAR ${r['par']}',
                          ),
                        if (r['graphVersion'] != _version)
                          const Text('Önceki veri sürümüyle oynandı.'),
                        for (final step in _rows(r['route']))
                          Text(
                            '${rewardMap(step['player'])['name']} → ${rewardMap(step['club'])['name']}',
                          ),
                        for (final h in _rows(rewardMap(r['last'])['hints']))
                          Text('${h['text']}'),
                        if (!_sprint)
                          TextButton(
                            onPressed: _busy || _active
                                ? null
                                : () => _start(target: '${r['id']}'),
                            child: const Text('Alıştırma olarak yeniden aç'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => setState(() => _archive = false),
        child: const Text('Oyuna dön'),
      ),
    ];
  }
}

/// Share card for a finished mystery file: never names the player.
String mysteryShare(Map<String, dynamic> session) {
  final wrong = (session['wrong'] as num? ?? 0).toInt();
  final found = session['found'] == true;
  final day = '${session['daily'] ?? ''}'.split('-').reversed.join('.');
  final hints = (session['optionalHints'] as num? ?? 0).toInt();
  return [
    'Linkball · Gizemli Futbolcu',
    if (session['daily'] != null) 'Günün gizemli futbolcusu · $day',
    '${'🟥' * wrong.clamp(0, 3)}${found ? '🟩' : ''}${'⬜' * (3 - wrong - (found ? 1 : 0)).clamp(0, 3)}'
        ' ${found ? 'Bulundu' : 'Bulunamadı'}',
    '$hints ipucu · ${session['score'] ?? 0} puan'
        '${(session['streak'] as num? ?? 0) > 1 ? ' · 🔥 ${session['streak']} seri' : ''}',
  ].join('\n');
}

/// Share card for a finished chain: the pair and PAR, never the route.
String chainShare(Map<String, dynamic> session) {
  final moves = (session['path'] as List? ?? const []).length;
  final found = session['found'] == true;
  final day = '${session['daily'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Zincir Ustalığı',
    if (session['daily'] != null) 'Günün zinciri · $day',
    '${rewardMap(session['start'])['name']} → ${rewardMap(session['target'])['name']}',
    found
        ? '${'🔗' * moves} $moves hamle · PAR ${session['par']}'
        : '⛓️‍💥 Bağlanamadı · PAR ${session['par']}',
    '${_resultMedalLabel(session)} · ${(session['optionalHints'] as num? ?? 0).toInt()} ipucu',
  ].join('\n');
}
