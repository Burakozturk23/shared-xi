import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/career_transfer_service.dart';
import '../services/game_error.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/fake_club_options.dart';
import '../widgets/game_ui.dart';
import '../widgets/hint_panel.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/player_portrait.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';

List<Map<String, dynamic>> _rows(dynamic value) =>
    (value is List ? value : const []).map(rewardMap).toList();
List<int> _ids(dynamic value) => (value is List ? value : const [])
    .whereType<num>()
    .map((n) => n.toInt())
    .toList();
const _medals = ['Henüz yok', 'Bronz', 'Gümüş', 'Altın', 'Ustalık'];

class OddClubPage extends StatefulWidget {
  const OddClubPage({super.key, required this.timed, this.service});
  final bool timed;
  final CareerTransferService? service;
  @override
  State<OddClubPage> createState() => _OddClubPageState();
}

class _OddClubPageState extends State<OddClubPage> with WidgetsBindingObserver {
  late final _service = widget.service ?? CareerTransferService(fakeClub: true);
  Map<String, dynamic> _status = {}, _session = {};
  final _scroll = ScrollController();
  final _elapsed = Stopwatch();
  Timer? _ticker;
  StreamSubscription<dynamic>? _auth;
  String? _error, _observedUid;
  bool _busy = true, _accountChanged = false, _resumed = true, _records = false;
  String get _mode => widget.timed ? 'fake_speed' : 'fake_endless';
  String get _subtitle => widget.timed ? 'Hız Serisi' : 'Sonsuz Seri';
  bool get _finished => _session['finished'] == true;
  bool get _answered => _session['answered'] == true;
  bool get _active => _session.isNotEmpty && !_finished;
  int get _now =>
      (_session['serverNow'] as num? ?? 0).toInt() +
      _elapsed.elapsedMilliseconds;
  int get _seconds =>
      (((_session['deadline'] as num? ?? _now) - _now) / 1000)
          .ceil()
          .clamp(0, 10);
  Map<String, dynamic> get _availability => rewardMap(_status['availability']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.service == null) {
      WarmUp.functions(const ['startFakeClub', 'actFakeClub']);
    }
    _observedUid = AuthService.uid;
    _auth = AuthService.authStateChanges.listen((u) {
      if (_observedUid != null && u?.uid != _observedUid && mounted) {
        setState(() {
          _accountChanged = true;
          _status = {};
          _session = {};
          _error = 'Hesap değişti. Ekranı yeniden aç.';
        });
      }
      _observedUid ??= u?.uid;
    });
    _load();
    if (widget.timed) {
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || !_resumed || !_active || _answered || _accountChanged) {
          return;
        }
        setState(() {});
        if (_seconds == 0 && !_busy && _error == null) _load();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _ticker?.cancel();
    _elapsed.stop();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && !_busy && !_accountChanged) _load();
  }

  void _accept(Map<String, dynamic> status) {
    _status = status;
    _session = rewardMap(status['session']);
    _elapsed
      ..reset()
      ..start();
  }

  Future<void> _run(Future<void> Function() body) async {
    if (_accountChanged || !mounted) return;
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
    final r = await _service.load(_mode);
    if (mounted && !_accountChanged) setState(() => _accept(r));
  });

  Future<void> _start({bool daily = false}) => _run(() async {
    await _service.mutate('startFakeClub', {
      'mode': _mode,
      'version': _status['version'],
      if (daily) 'daily': true,
    });
    final r = await _service.load(_mode);
    if (mounted && !_accountChanged) {
      setState(() {
        _accept(r);
        _records = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  });

  Future<void> _act(String action, [Map<String, dynamic> extra = const {}]) =>
      _run(() async {
        final r = await _service.mutate('actFakeClub', {
          'mode': _mode,
          'version': _status['version'],
          'sessionId': _session['id'],
          'revision': _session['revision'],
          'questionId': rewardMap(_session['question'])['questionId'],
          'action': action,
          ...extra,
        });
        if (!mounted || _accountChanged) return;
        final before = _session;
        setState(() {
          _session = rewardMap(r['session']);
          _elapsed
            ..reset()
            ..start();
        });
        AppFeedback.answerFrom(before, _session);
        if (_finished) {
          final status = await _service.load(_mode);
          if (mounted && !_accountChanged) setState(() => _accept(status));
        }
        if (action == 'next' && _scroll.hasClients) _scroll.jumpTo(0);
      });

  Future<void> _watch({String? boostId, String? itemId}) => _run(() async {
    await _service.watchHint(
      _mode,
      '${_session['id']}',
      boostId: boostId,
      itemId: itemId,
    );
    final r = await _service.load(_mode);
    if (mounted && !_accountChanged) setState(() => _accept(r));
  });

  Future<void> _finish() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Oturumu bitir?'),
        content: const Text(
          "Oturumu bitirirsen bu oyun kalıcı olarak kapanır ve rekorların kaydedilir. Devam etmek istiyorsan 'Devam et' deyip geri çıkabilirsin; açık oyun 24 saat saklanır.",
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
    if (yes == true && mounted) await _act('finish');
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

  Widget _heroIntro() {
    final p = PitchColors.of(context);
    return HubHeroCard(
      accent: p.gold,
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeFakeClubAsset,
            size: 56,
            accent: p.gold,
            fallback: HubIconBox(
              Icons.policy_outlined,
              size: 50,
              color: p.gold,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dört kulüp. Biri sahte.',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.timed
                      ? '10 soru, her soruya 10 saniye ve 3 can. İlk 3 saniyedeki doğru cevap Hız Bonusu kazandırır. Yardım yok.'
                      : 'Süresiz oyna. Üç canın var; yanlış cevap seriyi sıfırlar. Seri uzadıkça sorular zorlaşır.',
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
    final inMatch = _session.isNotEmpty && !_records;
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
            ? 96
            : 64,
        title: const Text('Sahte Kulüp', maxLines: 2),
        bottom: const ManagerAppBarHairline(),
        actions: [
          _vipActionButton(
            tooltip: 'Kulüp Dedektifi',
            icon: Icons.workspace_premium_outlined,
            onPressed: _busy || _accountChanged
                ? null
                : () => setState(() => _records = !_records),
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
                  _heroIntro(),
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
                        _subtitle,
                        icon: widget.timed
                            ? Icons.timer_outlined
                            : Icons.all_inclusive,
                        color: p.accent,
                        background: p.accent.withValues(alpha: 0.14),
                      ),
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
                        color: p.success,
                        background: p.success.withValues(alpha: 0.14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_records)
                    ..._recordPanel()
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
    return [
      _heroIntro(),
      const SizedBox(height: 14),
      MatchdayVipPanel(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!widget.timed)
              const HubSpecNote(
                'İpucu menüsünden Çanta, Joker, reklam veya Link Coin ile ipucu açabilirsin; ipucu kullanılan oturumlar yardımlı rekor olarak kaydedilir.',
              ),
            if (!widget.timed) const SizedBox(height: 8),
            const HubSpecNote(
              'Oyun puanı Coin değildir. Tek seferlik rozetler ve ortak günlük görev Link Coin / XP kazandırır.',
            ),
            const SizedBox(height: 8),
            HubSpecNote(
              _status['energyCost'] == 1
                  ? 'Yeni oturum: 1 enerji. Devam etmek ücretsiz.'
                  : 'Enerji sistemi şu anda kapalı; yeni oturum ücretsiz.',
            ),
            const SizedBox(height: 8),
            const HubSpecNote(
              'Oyun 24 saat saklanır. Hız Serisi saati arka planda durmaz.',
            ),
            if (_availability['solo'] != true) ...[
              const SizedBox(height: 8),
              const HubSpecNote(
                'Bu mod test aşamasında. Açıldığında buradan başlayabilirsin.',
              ),
            ],
            if (_availability['rewards'] != true) ...[
              const SizedBox(height: 8),
              const HubSpecNote(
                'Bu test aşamasında Coin / XP kazanımı kapalı; rozet ilerlemen yine kaydedilir.',
              ),
            ],
            if (!widget.timed) ...[
              const SizedBox(height: 8),
              const HubSpecNote(
                'Seri uzadıkça aynı futbolcu başka bir kulüp üçlüsüyle dönebilir; aynı soru bir oturumda tekrar gelmez.',
              ),
            ],
            if (_status['linked'] != true) ...[
              const SizedBox(height: 8),
              const HubSpecNote(
                'Rozet hakların saklanır. Cüzdana aktarılması için bu hesabı Google ile bağla.',
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _busy || _availability['solo'] != true ? null : _start,
          child: Text('$_subtitle başlat'),
        ),
      ),
      if (widget.timed) ...[
        const SizedBox(height: 10),
        Builder(
          builder: (context) {
            final dailyPlayed = _status['dailySpeedPlayed'] == true;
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
                    color: (dailyPlayed ? p.success : p.gold).withValues(
                      alpha: 0.55,
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _busy || _availability['solo'] != true
                    ? null
                    : () => _start(daily: true),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: dailyPlayed
                      ? const [
                          Icon(Icons.check_circle_outline_rounded, size: 20),
                          Text(
                            'Günün Hız Serisi · Bugün oynandı (Alıştırma)',
                            textAlign: TextAlign.center,
                          ),
                        ]
                      : [
                          const Icon(Icons.today_outlined, size: 20),
                          const Text('Günün Hız Serisi'),
                          HubPill(
                            'Ücretsiz',
                            color: p.accent,
                            background: p.accent.withValues(alpha: 0.14),
                          ),
                        ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          'Herkes bugün aynı 10 soruyu cevaplar. Sonucu paylaşabilirsin.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
      ],
      const SizedBox(height: 16),
      ..._recordPanel(compact: true),
    ];
  }

  List<Widget> _game() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final q = rewardMap(_session['question']),
        player = rewardMap(q['player']);
    final locked =
        _busy || _finished || _answered || widget.timed && _seconds == 0;
    final lives = (_session['lives'] as num? ?? 0).toInt().clamp(0, 3);
    final diffLabel = const {
      'easy': 'Kolay',
      'normal': 'Normal',
      'hard': 'Zor',
      'legend': 'Efsane',
    }[q['difficulty']];
    final criticalTime = widget.timed && !_answered && !_finished && _seconds <= 3;
    return [
      MatchdayVipPanel(
        accentColor: criticalTime ? p.error : p.accent,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _finished ? 'Oturum tamamlandı' : 'Hangi kulüpte oynamadı?',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (lives <= 1 ? p.error : p.accent).withValues(
                      alpha: dark ? 0.18 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (lives <= 1 ? p.error : p.accent).withValues(
                        alpha: 0.42,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Icon(
                            i < lives
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 14,
                            color: i < lives ? p.error : p.muted,
                          ),
                        ),
                      const SizedBox(width: 4),
                      Text(
                        'Can $lives / 3',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: lives <= 1 ? p.error : p.text,
                            ),
                      ),
                    ],
                  ),
                ),
                HubPill(
                  'Seri ${_session['streak']}',
                  icon: Icons.local_fire_department_outlined,
                  color: hubAmber(context),
                  background: hubAmber(context).withValues(alpha: 0.14),
                ),
                HubPill(
                  '${_session['score']} puan',
                  icon: Icons.stars_outlined,
                  color: PitchColors.goldBright,
                  background: PitchColors.goldBright.withValues(alpha: 0.14),
                ),
                if (widget.timed)
                  HubPill(
                    'Soru ${_session['questionNumber']} / 10 · $_seconds sn',
                    icon: Icons.timer_outlined,
                    color: criticalTime ? p.error : p.accent,
                    background: (criticalTime ? p.error : p.accent).withValues(
                      alpha: 0.14,
                    ),
                  ),
                if (diffLabel != null) ManagerTag(diffLabel, active: true),
                if (_session['daily'] != null)
                  HubPill(
                    'Günün serisi',
                    color: hubAmber(context),
                    background: hubAmber(context).withValues(alpha: .16),
                  ),
              ],
            ),
            if (widget.timed) ...[const SizedBox(height: 12), _progress()],
          ],
        ),
      ),
      const SizedBox(height: 14),
      MatchdayVipPanel(
        accentColor: PitchColors.goldBright,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: PitchColors.goldBright.withValues(alpha: 0.65),
                  width: 1.5,
                ),
              ),
              child: SizedBox(
                width: 64,
                height: 64,
                child: PlayerPortrait(
                  playerId: (player['id'] as num? ?? 0).toInt(),
                  size: 64,
                  fallback: const Icon(Icons.person_outline, size: 48),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FUTBOLCU',
                    style: hubCaps(context, color: PitchColors.goldBright),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${player['name']}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      FakeClubOptions(
        options: _rows(q['options']),
        onSelected: locked ? null : (id) => _act('answer', {'clubId': id}),
        selectedId: (_session['selectedId'] as num?)?.toInt(),
        fakeClubId: (_session['fakeClubId'] as num?)?.toInt(),
        eliminated: _ids(_session['eliminated']),
        confirmed: _ids(_session['confirmed']),
      ),
      if (_answered || _finished) ...[
        const SizedBox(height: 6),
        MatchdayVipPanel(
          accentColor: _session['wasCorrect'] == true ? p.success : p.error,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_answered)
                Row(
                  children: [
                    Icon(
                      _session['wasCorrect'] == true
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: _session['wasCorrect'] == true
                          ? p.success
                          : p.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _session['wasCorrect'] == true
                            ? '${_session['quick'] == true ? 'Hız Bonusu · ' : 'Doğru · '}+${_session['points']} puan'
                            : _session['selectedId'] == null
                            ? 'Süre doldu · bir can kaybı'
                            : 'Bu kulüpte oynadı · bir can kaybı',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: _session['wasCorrect'] == true
                              ? p.success
                              : p.error,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Text('${_session['explanation']}'),
              Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Kaynak ve kapsam'),
                  children: [
                    const Text(
                      'Kiralık dönemler dahil A takım kariyeri. Altyapı ve teknik direktörlük hariç.',
                    ),
                    for (final source
                        in (rewardMap(_session['evidence'])['sources']
                                as List? ??
                            const []))
                      SelectableText('$source'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      if (!_finished) ...[
        if (_answered)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _busy ? null : () => _act('next'),
                child: const Text('Sonraki soru'),
              ),
            ),
          ),
        if (!widget.timed && !_answered) ..._help(locked),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy ? null : _finish,
          child: const Text('Oturumu bitir'),
        ),
      ] else ...[
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: PitchColors.goldBright,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_session['reason']}',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                '${_session['correct']} doğru · ${_session['answers']} cevap · en uzun seri ${_session['bestStreak']}',
              ),
              const SizedBox(height: 4),
              Text(
                '${_session['hintsUsed']} yardım · ${_session['earnedCoins']} Link Coin / ${_session['earnedXp']} XP rozet hakkı',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.accent),
              ),
              const SizedBox(height: 4),
              Text(
                'Günlük görev ve ömür boyu rozetler Kulüp Dedektifi bölümünde.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ShareResultButtons(
          text: fakeClubShare(_session, timed: widget.timed),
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
            onPressed: _busy || _availability['solo'] != true ? null : _start,
            child: const Text('Yeni oturum başlat'),
          ),
        ),
        const SizedBox(height: 12),
        for (final item in _rows(_session['history']))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MatchdayVipPanel(
              accentColor: item['correct'] == true ? p.success : p.error,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text(
                    '${rewardMap(item['player'])['name']}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    item['correct'] == true
                        ? 'Doğru · ${item['points']} puan'
                        : 'Yanlış / süre doldu',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: item['correct'] == true ? p.success : p.error,
                    ),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Text('${item['explanation']}'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ];
  }

  /// Ten answer slots for a speed run: green right, red wrong or timed out.
  Widget _progress() {
    final history = _rows(_session['history']);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      label:
          '${history.where((h) => h['correct'] == true).length} doğru, ${history.length} / 10 cevap',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 10; i++)
            Expanded(
              child: Container(
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: i < history.length
                      ? (history[i]['correct'] == true ? p.success : p.error)
                      : i == history.length && !_finished
                      ? p.accent
                      : (dark
                            ? Colors.white.withValues(alpha: 0.12)
                            : p.raised),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _help(bool locked) {
    final v2 = hintEntry(
      _session,
      disabled: locked,
      send: (p) => _act('hint', p),
      watch: (id) => _watch(itemId: id),
    );
    if (v2 != null) {
      return [
        const SizedBox(height: 12),
        MatchdayVipPanel(padding: const EdgeInsets.all(14), child: v2),
      ];
    }
    return [
      const SizedBox(height: 12),
      MatchdayVipPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _helpV1(locked),
        ),
      ),
    ];
  }

  List<Widget> _helpV1(bool locked) =>
      rewardMap(_session['support'])['version'] == 1
      ? [
          if (_session['free5050'] == true)
            PaidHintButton(
              session: _session,
              sku: 'boost_eliminate',
              label: 'Tek seçenek ele',
              disabled: locked,
              onUse: (payment) => _act('fifty', payment),
              onWatch: () => _watch(boostId: 'boost_eliminate'),
            ),
          if ((_session['traceRemaining'] as num? ?? 0) > 0 &&
              _session['traceAvailable'] == true) ...[
            const SizedBox(height: 8),
            PaidHintButton(
              session: _session,
              sku: 'boost_connection',
              label: 'Kariyer İzi',
              disabled: locked,
              onUse: (payment) => _act('trace', payment),
              onWatch: () => _watch(boostId: 'boost_connection'),
            ),
          ],
        ]
      : [
          OutlinedButton.icon(
            onPressed: locked || _session['free5050'] != true
                ? null
                : () => _act('fifty'),
            icon: const Icon(Icons.filter_2),
            label: Text(
              _session['free5050'] == true
                  ? '50/50 · oturumda 1 ücretsiz'
                  : '50/50 kullanıldı',
            ),
          ),
          if ((_session['traceRemaining'] as num? ?? 0) > 0 &&
              _session['traceAvailable'] == true) ...[
            const SizedBox(height: 8),
            if ((_session['adCredits'] as num? ?? 0) > 0)
              OutlinedButton.icon(
                onPressed: locked ? null : () => _act('trace'),
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Kariyer İzi aç'),
              )
            else
              OutlinedButton.icon(
                onPressed: locked ? null : _watch,
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Reklam izle · Kariyer İzi'),
              ),
            for (final b in _rows(
              _status['inventory'],
            ).where((b) => (b['quantity'] as num? ?? 0) > 0))
              TextButton(
                onPressed: locked
                    ? null
                    : () => _act('trace', {'boost': b['id']}),
                child: Text('Mevcut desteği kullan · ${b['quantity']} adet'),
              ),
          ],
        ];

  List<Widget> _recordPanel({bool compact = false}) {
    final p = PitchColors.of(context);
    Color medalTone(int index) => switch (index) {
      4 => PitchColors.goldBright,
      3 => PitchColors.goldBright,
      2 => p.accent,
      1 => hubAmber(context),
      _ => p.muted,
    };
    return [
      Text(
        'Kulüp Dedektifi',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 10),
      for (final entry in const {
        'fake_endless': 'Sonsuz Seri',
        'fake_speed': 'Hız Serisi',
      }.entries) ...[
        Builder(
          builder: (_) {
            final medalIdx = (rewardMap(_status['medals'])[entry.key] as num? ?? 0)
                .toInt()
                .clamp(0, 4);
            final allRecords = rewardMap(_status['records']);
            final rec = rewardMap(allRecords[entry.key]);
            final assistedMap = rewardMap(
              allRecords['${entry.key}__assisted'],
            );
            final assistedRec = assistedMap.isNotEmpty
                ? assistedMap
                : (entry.key == _mode
                      ? rewardMap(_status['assistedRecord'])
                      : const <String, dynamic>{});
            final assistedScore = (assistedRec['bestScore'] as num? ?? 0)
                .toInt();
            final assistedStreak = (assistedRec['bestStreak'] as num? ?? 0)
                .toInt();
            final assistedAnswers = (assistedRec['answers'] as num? ?? 0)
                .toInt();
            final hasAssisted =
                assistedScore > 0 || assistedStreak > 0 || assistedAnswers > 0;
            final tone = medalTone(medalIdx);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MatchdayVipPanel(
                accentColor: medalIdx > 0 ? tone : null,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    HubIconBox(
                      entry.key == 'fake_speed'
                          ? Icons.timer_outlined
                          : Icons.all_inclusive,
                      color: tone,
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.value} · ${_medals[medalIdx]}',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Rekor ${rec['bestScore'] ?? 0} puan · ${rec['bestStreak'] ?? 0} seri',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(color: p.accent),
                          ),
                          if (hasAssisted)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Yardımlı rekor: $assistedScore puan · $assistedStreak seri',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: hubAmber(context),
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          if (!compact)
                            Text(
                              '${rec['answers'] ?? 0} geçerli cevap · ${rec['hintsUsed'] ?? 0} yardım',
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
            );
          },
        ),
      ],
      MatchdayVipPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Günlük görev: 5 ardışık doğru veya Hız Serisi’nde 7 doğru. Ortak günde 1 kez 2 Link Coin / 4 XP; genel günlük görev sınırına dahildir.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
            const SizedBox(height: 6),
            Text(
              rewardMap(_status['daily'])['status'] == 'paid'
                  ? 'Bugünün görevi ödendi.'
                  : rewardMap(_status['daily'])['status'] == 'pending'
                  ? 'Görev tamamlandı. Hesap bağlantısı ve ortak günlük sınır uygun olduğunda ödenir.'
                  : 'Bugünün görevi henüz tamamlanmadı.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Sonsuz: 5 / 10 / 20 / ipucusuz 30 seri → 2 / +3 / +3 / +4 Coin. Hız: tamamlanan 10 soruda 5 / 8 / 9 / 10 doğru → 1 / +2 / +2 / +3 Coin. XP iki katıdır. Rozet başına tek ödeme.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
            if ((_status['pendingCoins'] as num? ?? 0) > 0) ...[
              const SizedBox(height: 6),
              Text(
                'Bekleyen rozet: ${_status['pendingCoins']} Link Coin',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: PitchColors.goldBright,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
      if (!compact) ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => _records = false),
          child: const Text('Oyuna dön'),
        ),
      ],
    ];
  }
}

/// Share card for a finished run: right and wrong as squares, never the answers.
String fakeClubShare(Map<String, dynamic> session, {required bool timed}) {
  final history = (session['history'] as List? ?? const [])
      .map(rewardMap)
      .toList();
  final day = '${session['daily'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Sahte Kulüp · ${timed ? 'Hız Serisi' : 'Sonsuz Seri'}',
    if (session['daily'] != null) 'Günün serisi · $day',
    history.map((h) => h['correct'] == true ? '🟩' : '🟥').join(),
    timed
        ? '${session['correct'] ?? 0}/10 doğru · ${session['score'] ?? 0} puan'
        : 'En uzun seri ${session['bestStreak'] ?? 0} · ${session['score'] ?? 0} puan',
  ].join('\n');
}
