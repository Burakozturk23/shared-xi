import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../data/country_flags.dart';
import '../models/club.dart';
import '../models/rewarded_ad_models.dart';
import '../services/game_error.dart';
import '../services/three_modes_service.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../utils/country_names.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart' show ArenaNote;
import '../widgets/club_badge.dart';
import '../widgets/hint_panel.dart';
import '../widgets/hub_ui.dart';
import '../widgets/letter_slot_reveal.dart';
import '../widgets/manager_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/vault_open_reveal.dart';

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v is List ? v : const []).map(rewardMap).toList();
List<String> _strings(dynamic v) =>
    (v is List ? v : const []).map((x) => '$x').toList();
String _medal(Map<String, dynamic> r) => r['mastery'] == true
    ? 'Ustalık'
    : (r['best'] as num? ?? 0) >= 11
    ? 'Altın'
    : (r['best'] as num? ?? 0) >= 8
    ? 'Gümüş'
    : (r['best'] as num? ?? 0) >= 5
    ? 'Bronz'
    : 'Madalyanı kazan';
String _nextMedal(Map<String, dynamic> r) => r['mastery'] == true
    ? 'Tüm madalyalar tamam'
    : (r['best'] as num? ?? 0) >= 11
    ? 'Sıradaki: ipucusuz ustalık'
    : (r['best'] as num? ?? 0) >= 8
    ? 'Sıradaki: 11 oyuncu'
    : (r['best'] as num? ?? 0) >= 5
    ? 'Sıradaki: 8 oyuncu'
    : 'Sıradaki: 5 oyuncu';
String _formation(String v) => v.split('').join('-');

const _levels = {'easy': 'Kolay', 'medium': 'Orta', 'hard': 'Zor'};

/// Share card for a finished letter XI: score as squares, never the names.
String letterShare(Map<String, dynamic> session) {
  final score = (session['score'] as num? ?? 0).toInt();
  final day = '${session['day'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Harf 11 · ${'${session['title']}'.split(' ').first}',
    if (session['entry'] == 'daily') 'Günün harfi · $day',
    '${'🟩' * score}${'⬜' * (11 - score)} $score/11',
    '${session['wrong'] ?? 0} yanlış · ${(session['hints'] as List?)?.length ?? 0} ipucu',
  ].join('\n');
}

/// Share card for a finished vault; today's vault never names the club.
String vaultShare(Map<String, dynamic> session) {
  final stars = (session['stars'] as num? ?? 0).toInt();
  final guesses = 5 - (session['remaining'] as num? ?? 0).toInt();
  final daily = session['entry'] == 'daily';
  final day = '${session['day'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · Kadro Kasası',
    daily ? 'Günün kasası · $day' : '${session['title']}',
    session['won'] == true
        ? '${'⭐' * stars}${'☆' * (5 - stars)} · $guesses/5 tahmin'
        : '🔒 Kasa açılmadı · $guesses/5 tahmin',
    if ((session['hints'] as List?)?.isNotEmpty == true)
      '💡 ${(session['hints'] as List).length} ipucu',
  ].join('\n');
}

const _positions = {
  'GK': 'Kaleci',
  'DEF': 'Defans',
  'MID': 'Orta saha',
  'FWD': 'Hücum',
};

/// The same server-backed contract powers all entry routes and collections.
class ThreeModesPage extends StatefulWidget {
  const ThreeModesPage({super.key, required this.mode, this.service});
  final String mode;
  final ThreeModesService? service;
  @override
  State<ThreeModesPage> createState() => _ThreeModesPageState();
}

class _ThreeModesPageState extends State<ThreeModesPage> {
  late final ThreeModesService _service = widget.service ?? ThreeModesService();
  final _query = TextEditingController();
  Map<String, dynamic> _status = {}, _session = {};
  List<Map<String, dynamic>> _results = [];
  Timer? _debounce;
  int _generation = 0, _slot = 0;
  bool _busy = true, _searching = false, _archive = false, _showHub = false;
  String? _error;
  String _form = '433', _difficulty = '';
  bool get _vault => widget.mode == 'squad_vault';
  String get _title => _vault ? 'Kadro Kasası' : 'Harf 11';
  String get _version => '${_status['version']}';
  bool get _finished => _session['finished'] == true;
  bool get _playing => _session.isNotEmpty && !_showHub;
  bool get _canStart => !_busy && (_session.isEmpty || _finished);

  @override
  void initState() {
    super.initState();
    if (widget.service == null) {
      WarmUp.functions(const ['startThreeMode', 'actThreeMode']);
    }
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() body) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => _error = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final status = await _service.load(widget.mode);
    if (!mounted) return;
    setState(() {
      _status = status;
      _session = rewardMap(status['session']);
    });
  });

  void _clearSearch() {
    _generation++;
    _debounce?.cancel();
    _query.clear();
    _results = [];
    _searching = false;
  }

  Future<void> _start(String entry, {String? target, String? league}) async {
    var drawn = false;
    await _run(() async {
      final r = await _service.mutate('startThreeMode', {
        'mode': widget.mode,
        'version': _version,
        'entry': entry,
        'formation': _form,
        if (_difficulty.isNotEmpty) 'difficulty': _difficulty,
        'target': ?target,
        'league': ?league,
      });
      if (!mounted) return;
      setState(() {
        _session = rewardMap(r['session']);
        _archive = false;
        _showHub = false;
        _slot = 0;
        _clearSearch();
      });
      drawn = _vault || entry == 'random' || entry == 'daily';
    });
    // A drawn letter (roulette or today's) lands on a slot-machine reel, once the
    // server has answered.
    // A new vault opens: the door, then its first three flags.
    if (drawn && _vault && mounted && _session['finished'] != true) {
      await VaultOpenReveal.show(
        context,
        flags: [
          for (final s in _maps(_session['slots']))
            if ('${s['country'] ?? ''}'.isNotEmpty)
              (
                country: '${s['country']}',
                position: _positions['${s['position']}'] ?? '${s['position']}',
              ),
        ],
        guesses: (_session['remaining'] as num? ?? 5).toInt(),
        difficulty: _session['difficulty'] as String?,
        daily: entry == 'daily',
      );
      return;
    }
    if (drawn && mounted) {
      await LetterSlotReveal.show(
        context,
        letter:
            '${_session['letter'] ?? '${_session['title'] ?? ''}'.split(' ').first}',
        difficulty: _session['letterDifficulty'] as String?,
        daily: entry == 'daily',
      );
    }
  }

  Future<void> _act(
    String action, [
    Map<String, dynamic> extra = const {},
  ]) => _run(() async {
    final r = await _service.mutate('actThreeMode', {
      'mode': widget.mode,
      'version': _version,
      'sessionId': _session['id'],
      'revision': _session['revision'],
      'action': action,
      ...extra,
    });
    if (!mounted) return;
    final before = _session;
    setState(() {
      _session = rewardMap(r['session']);
      _clearSearch();
      // A wrong pick is felt and keeps the selected slot; a correct Harf 11
      // placement locks the slot and moves to the next empty slot.
      if (!_vault && action == 'place') {
        final beforeScore = (before['score'] as num? ?? 0).toInt();
        final afterScore = (_session['score'] as num? ?? 0).toInt();
        final beforeWrong = (before['wrong'] as num? ?? 0).toInt();
        final afterWrong = (_session['wrong'] as num? ?? 0).toInt();
        if (afterScore > beforeScore) {
          AppFeedback.sfx(Sfx.slotLock);
          final empty = _maps(_session['slots'])
              .where((s) => s['player'] == null)
              .map((s) => (s['slot'] as num).toInt())
              .toList();
          if (empty.isNotEmpty) {
            final afterCurrent = empty.where((i) => i > _slot).toList();
            _slot = afterCurrent.isNotEmpty ? afterCurrent.first : empty.first;
          }
        } else if (afterWrong > beforeWrong) {
          AppFeedback.answerFrom(before, _session);
        }
      } else {
        AppFeedback.answerFrom(before, _session);
      }
      if (r.containsKey('linked')) _status['linked'] = r['linked'];
    });
  });

  void _search(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    setState(() {
      _results = [];
      _searching = value.trim().length >= 2;
    });
    if (!_searching) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await _service.search({
          'mode': widget.mode,
          'version': _version,
          'query': value,
        });
        if (mounted && generation == _generation) {
          setState(() {
            _results = _maps(r['results']);
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted && generation == _generation) {
          setState(() {
            _searching = false;
            _error =
                'Arama tamamlanmadı. Yanlış hakkın değişmedi; tekrar ara.';
          });
        }
      }
    });
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Onayla'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _changeFormation(String form) async {
    if (form == _session['formation']) return;
    if ((_session['score'] as num? ?? 0) > 0 &&
        !await _confirm(
          'Kadroyu sıfırla?',
          'Formasyon değişince yerleştirdiğin oyuncular silinir. Yanlış ve kullanılan ipuçları korunur.',
        )) {
      return;
    }
    if (mounted) {
      await _act('formation', {'formation': form, 'confirmReset': true});
    }
  }

  Future<void> _finish() async {
    if (!_vault && _session['score'] == 11 ||
        await _confirm(
          'Oyunu bitir?',
          _vault
              ? 'Kasa açılır ve bu oyun için yıldız kazanamazsın.'
              : 'Mevcut kadron kaydedilir. Eksik kadroyu daha sonra yeni oyunda geliştirebilirsin.',
        )) {
      if (mounted) await _act('finish');
    }
  }

  Future<void> _watch({String? boostId, String? itemId}) => _run(() async {
    await _service.watchHint(
      widget.mode,
      '${_session['id']}',
      boostId: boostId,
      itemId: itemId,
    );
    final r = await _service.load(widget.mode);
    if (mounted) {
      setState(() {
        _status = r;
        _session = rewardMap(r['session']);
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

  Widget _vipChoiceChip({
    required String label,
    required bool selected,
    required ValueChanged<bool>? onSelected,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: dark
          ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
          : p.surface,
      selectedColor: p.accent.withValues(alpha: dark ? 0.24 : 0.16),
      side: BorderSide(
        color: selected
            ? p.accent.withValues(alpha: dark ? 0.85 : 0.72)
            : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
        width: selected ? 1.4 : 1.0,
      ),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: selected ? (dark ? Colors.white : p.accent) : p.text,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: onSelected,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ManagerVipScaffold(
      variant: _playing
          ? StadiumBackdropVariant.match
          : StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(_title),
        bottom: const ManagerAppBarHairline(),
        actions: [
          if (_playing && !_finished)
            _vipActionButton(
              tooltip: 'Koleksiyonu incele',
              icon: Icons.collections_bookmark_outlined,
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _showHub = true;
                      _archive = true;
                    }),
            ),
          _vipActionButton(
            tooltip: 'Yenile',
            icon: Icons.refresh_rounded,
            onPressed: _busy ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_busy) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const LinearProgressIndicator(minHeight: 4),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MatchdayVipPanel(
                      accentColor: p.error,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 20,
                                color: p.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: p.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: _busy ? null : _load,
                            child: const Text(
                              'Yenile / bekleyen işlemi tamamla',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_playing) ..._game() else if (_status.isNotEmpty) ..._home(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _home() {
    final entries = _maps(_status['entries']);
    final energy = rewardMap(_status['energy']);
    if (_vault) {
      entries.sort((a, b) => '${a['league']}'.compareTo('${b['league']}'));
    }
    final completed = entries
        .where((e) => rewardMap(e['record'])['solved'] == true)
        .length;
    final palette = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _vault ? palette.gold : palette.accent;
    final unit = _vault ? 'kasa' : 'harf';
    final stars = entries.fold<int>(
      0,
      (n, e) => n + ((rewardMap(e['record'])['best'] as num?) ?? 0).toInt(),
    );
    final stats = [
      HubStatTile(
        label: 'Koleksiyon',
        value: '$completed / ${entries.length}',
        note: '$unit tamamlandı',
      ),
      if (_vault)
        HubStatTile(
          label: 'Kasa ustalığı',
          value: '$stars / ${entries.length * 5}',
          note: 'toplam yıldız',
        ),
      if (energy.isNotEmpty)
        energy['enabled'] == true
            ? HubStatTile(
                label: 'Enerji',
                value: '${energy['available']} / ${energy['capacity']}',
                note: 'yeni oyun 1 enerji',
              )
            : const HubStatTile(
                label: 'Enerji',
                value: '—',
                note: 'sistem kapalı · ücretsiz',
              ),
    ];
    return [
      HubHeroCard(
        accent: accent,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ArenaJeEmblemBadge(
                  assetPath: _vault
                      ? kArenaJeModeKadroKasasiAsset
                      : kArenaJeModeHarf11Asset,
                  size: 58,
                  accent: accent,
                  fallback: HubIconBox(
                    _vault ? Icons.lock_open_rounded : Icons.abc_rounded,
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
                        _vault
                            ? 'Üç bayrak. Bir kulüp.'
                            : 'Bir harf, senin ilk 11’in.',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _vault
                            ? 'Farklı dönemlerde aynı kulüpte oynamış 11 futbolcu. Üç bayraktan kulübü bul; beş tahmin hakkın var.'
                            : 'Adı, soyadı veya bilinen lakabı verilen harfle başlayan futbolcularla kadronu kur.',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: palette.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, tile) in stats.indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: tile),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            const HubSpecNote(
              'Yeni oyun: enerji sistemi açıkken 1 enerji. Devam etmek ve arşivi incelemek ücretsiz.',
            ),
            const SizedBox(height: 6),
            const HubSpecNote(
              'İpuçlarını Çanta stoğun, Joker, reklam veya Link Coin ile açabilirsin. İpucu kullanılan oyunlar yardımlı rekor olarak ayrı kaydedilir.',
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (_session.isNotEmpty && !_finished) ...[
        MatchdayVipPanel(
          accentColor: palette.accent,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PitchAction(
                label: 'Kayıtlı oyuna devam et · ücretsiz',
                icon: Icons.play_arrow_rounded,
                onPressed: _busy ? null : () => setState(() => _showHub = false),
              ),
              const SizedBox(height: 8),
              Text(
                'Yeni bir oyun başlatmadan önce mevcut oturumu bitir.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      MatchdayVipPanel(
        accentColor: accent,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_vault) ...[
              // Formations stay chips: "4-2-3-1" would break mid-label in a
              // five-way segmented control at 320 px.
              Text('FORMASYON', style: hubCaps(context)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in const ['433', '442', '352', '4231', '451'])
                    _vipChoiceChip(
                      label: _formation(f),
                      selected: _form == f,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _form = f),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            HubSegmented<String>(
              label: 'Zorluk',
              options: const {
                '': 'Karışık',
                'easy': 'Kolay',
                'medium': 'Orta',
                'hard': 'Zor',
              },
              value: _difficulty,
              onChanged: _busy ? null : (v) => setState(() => _difficulty = v),
            ),
            const SizedBox(height: 10),
            Text(
              _vault
                  ? 'Zorluk, kadrodaki oyuncuların ne kadar tanındığına göre. Rastgele kasa önce henüz çözmediğin kulüpleri getirir. Günün kasasını açarsan: +10 coin ve +20 XP, günde bir kez.'
                  : 'Günün resmi denemesinde en az 8 oyuncu (orta harfte 7): +10 coin ve +20 XP, günde bir kez. '
                        'Ş, İ, Ç gibi zor harfler günün harfi olmaz; rulet önce ustalaşmadığın harfleri getirir.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
            ),
            const SizedBox(height: 14),
            PitchAction(
              label: _vault ? 'Rastgele kasa aç' : 'Harf ruleti',
              icon: Icons.shuffle_rounded,
              onPressed: !_canStart ? null : () => _start('random'),
            ),
            const SizedBox(height: 8),
            PitchAction(
              label:
                  '${_vault ? 'Günün kasası' : 'Günün harfi'} · ${_status['dailyUsed'] == true ? 'Tekrar oyna' : 'Ücretsiz'}',
              secondary: true,
              icon: Icons.today_rounded,
              onPressed: !_canStart || _status['dailyUnavailable'] == true
                  ? null
                  : () => _start('daily'),
            ),
            if (_status['dailyUnavailable'] == true) ...[
              const SizedBox(height: 8),
              Text(
                'Günlük içerik güncelleniyor; yarın yeniden açılacak. Rulet ve koleksiyon kullanılabilir.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: hubAmber(context)),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Günlük hedef ve formasyon herkes için aynı. İstanbul saatine göre gece yarısında yenilenir.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      MatchdayVipPanel(
        accentColor: _archive ? accent : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: () => setState(() => _archive = !_archive),
        child: Row(
          children: [
            HubIconBox(
              Icons.collections_bookmark_outlined,
              color: accent,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _vault ? 'Kasa arşivi ve ligler' : 'Harf Pasaportu',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'En iyi kadrolar ve kalıcı başarılar',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.muted),
                  ),
                ],
              ),
            ),
            Icon(
              _archive ? Icons.expand_less : Icons.expand_more,
              color: palette.muted,
            ),
          ],
        ),
      ),
      if (_archive) ...[
        if (_vault) ...[
          const PitchSectionTitle('Lig kasaları'),
          Text(
            'Ligler veri sürümüne aittir: ${_status['leagueSnapshot']}. Lig bilindiği için en fazla 4 yıldız.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: entries
                .map((e) => '${e['league']}')
                .toSet()
                .map(
                  (league) => ActionChip(
                    backgroundColor: dark
                        ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                        : palette.surface,
                    side: BorderSide(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.14)
                          : palette.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    label: Text(
                      '$league · ${entries.where((e) => e['league'] == league && rewardMap(e['record'])['solved'] == true).length}/${entries.where((e) => e['league'] == league).length}',
                    ),
                    onPressed: !_canStart
                        ? null
                        : () => _start('league', league: league),
                  ),
                )
                .toList(),
          ),
        ],
        PitchSectionTitle(_vault ? 'Kulüpler' : 'Koleksiyon'),
        if (!_vault) ...[_passport(entries), const SizedBox(height: 12)],
        Text(
          _vault
              ? '1 / 3 / 5 yıldız ödülleri bir kez kazanılır: toplam 25 coin + 50 XP. İlk 5 farklı kasa: +30 coin + 50 XP.'
              : '5 / 8 / 11 oyuncu ve ustalık madalyaları: toplam 40 coin + 80 XP. Ustalık: 11 oyuncu, sıfır ipucu, en fazla 3 yanlış.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.muted),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < entries.length; i++) ...[
          if (_vault &&
              (i == 0 || entries[i - 1]['league'] != entries[i]['league']))
            PitchSectionTitle('${entries[i]['league']}'),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _entry(entries[i]),
          ),
        ],
      ],
      if (_status['linked'] != true)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Misafir ilerlemen saklanır. Coin ve XP ödüllerini almak için aynı hesabı Google’a bağla.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ),
    ];
  }

  Widget _entry(Map<String, dynamic> e) {
    final p = PitchColors.of(context);
    final r = rewardMap(e['record']);
    final best = (r['best'] as num? ?? 0).toInt();
    final bestAssisted = (r['bestAssisted'] as num? ?? 0).toInt();
    final solved = r['solved'] == true || best >= 11;
    final accent = _vault ? PitchColors.goldBright : p.accent;
    final subtitle = _vault
        ? best == 0 && bestAssisted > 0
              ? '${e['league']} · Yardımlı: $bestAssisted★ · Temiz rekor yok'
              : best > 0 && bestAssisted > best
              ? '${e['league']} · $best yıldız · Yardımlı: $bestAssisted★'
              : '${e['league']} · $best yıldız'
        : [
            ?_levels['${e['difficulty']}'],
            if (best == 0 && bestAssisted > 0)
              'Yardımlı: $bestAssisted/11 · Temiz rekor yok'
            else ...[
              '$best/11',
              if (bestAssisted > best) 'Yardımlı: $bestAssisted/11',
            ],
            _medal(r),
            _nextMedal(r),
          ].join(' · ');
    return MatchdayVipPanel(
      accentColor: solved ? accent : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: _busy ? null : () => _showEntry(e),
      child: Row(
        children: [
          if (_vault && r['solved'] == true)
            _clubBadge(e)
          else
            HubIconBox(
              _vault ? Icons.shield_outlined : Icons.military_tech_outlined,
              color: solved ? accent : p.muted,
              size: 40,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${e['name']}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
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
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
    );
  }

  /// Harf Pasaportu: letters completed with all eleven and the next reward.
  Widget _passport(List<Map<String, dynamic>> entries) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final done = entries
        .where((e) => ((rewardMap(e['record'])['best'] as num?) ?? 0) >= 11)
        .length;
    final milestones = _maps(_status['passport']);
    final next = milestones
        .where((m) => m['claimed'] != true && (m['at'] as num) > done)
        .firstOrNull;
    return MatchdayVipPanel(
      accentColor: p.accent,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('HARF PASAPORTU', style: hubCaps(context)),
          const SizedBox(height: 6),
          Text(
            '$done / ${entries.length} harf tamamlandı',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: entries.isEmpty ? 0 : done / entries.length,
              minHeight: 7,
              backgroundColor: dark
                  ? Colors.white.withValues(alpha: 0.10)
                  : p.raised,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            next == null
                ? 'Tüm pasaport ödüllerini aldın.'
                : 'Sıradaki ödül ${next['at']} harfte: +${next['coins']} coin, +${next['xp']} XP',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in entries)
                Builder(
                  builder: (_) {
                    final completed =
                        ((rewardMap(e['record'])['best'] as num?) ?? 0) >= 11;
                    return Semantics(
                      label:
                          '${e['letter'] ?? e['name']} ${completed ? 'tamamlandı' : 'açık'}',
                      excludeSemantics: true,
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: completed
                              ? p.accent.withValues(alpha: dark ? 0.24 : 0.16)
                              : (dark
                                    ? PitchColors.vipGlassDeep.withValues(alpha: 0.85)
                                    : p.raised),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: completed
                                ? p.accent.withValues(alpha: dark ? 0.72 : 0.55)
                                : (dark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : p.border),
                          ),
                        ),
                        child: Text(
                          '${e['letter'] ?? e['name']}',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: completed ? p.accent : p.muted,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _clubBadge(Map<String, dynamic> c) => ClubBadge(
    club: Club(
      id: int.tryParse('${c['id']}') ?? 0,
      name: '${c['name']}',
      league: '${c['league'] ?? ''}',
      country: '${c['country'] ?? ''}',
      badgeKey: c['badgeKey'] as String?,
    ),
  );

  Future<void> _showEntry(Map<String, dynamic> e) async {
    final r = rewardMap(e['record']);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        final accent = _vault ? PitchColors.goldBright : p.accent;
        final bestLineup = _maps(
          r['bestLineup'],
        ).where((m) => m.isNotEmpty).toList();
        final lastLineup = _maps(
          r['lastLineup'],
        ).where((m) => m.isNotEmpty).toList();
        return MatchdaySheetFrame(
          accentColor: accent,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (_vault && r['solved'] == true)
                      _clubBadge(e)
                    else
                      HubIconBox(
                        _vault
                            ? Icons.lock_outline_rounded
                            : Icons.abc_rounded,
                        color: accent,
                        size: 46,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${e['name']}',
                            style: Theme.of(ctx).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            () {
                              final best = (r['best'] as num? ?? 0).toInt();
                              final bestAssisted =
                                  (r['bestAssisted'] as num? ?? 0).toInt();
                              if (_vault) {
                                if (best == 0 && bestAssisted > 0) {
                                  return 'Yardımlı: $bestAssisted★ · Temiz rekor yok';
                                }
                                if (best > 0 && bestAssisted > 0) {
                                  return 'En iyi: $best yıldız · Yardımlı: $bestAssisted★';
                                }
                                return 'En iyi: $best yıldız';
                              }
                              if (best == 0 && bestAssisted > 0) {
                                return 'Yardımlı: $bestAssisted/11 · Temiz rekor yok';
                              }
                              final status = r['mastery'] == true
                                  ? 'Ustalık'
                                  : 'Geliştirilebilir';
                              if (best > 0 && bestAssisted > 0) {
                                return 'En iyi: $best/11 · Yardımlı: $bestAssisted/11 · $status';
                              }
                              return 'En iyi: $best/11 · $status';
                            }(),
                            style: Theme.of(
                              ctx,
                            ).textTheme.bodySmall?.copyWith(color: accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (!_vault) ManagerTag('${_medal(r)} · ${_nextMedal(r)}'),
                    if ('${r['bestFormation'] ?? ''}'.isNotEmpty)
                      ManagerTag(
                        _formation('${r['bestFormation']}'),
                        active: true,
                      ),
                  ],
                ),
                if (!_vault) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Oynanabilir düzenler: ${_strings(e['formations']).map(_formation).join(' / ')}',
                    style: Theme.of(
                      ctx,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
                if (bestLineup.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  MatchdayVipPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < bestLineup.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 12,
                              color: dark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : p.border,
                            ),
                          Row(
                            children: [
                              ManagerTag(
                                _positions[bestLineup[i]['position']] ??
                                    '${bestLineup[i]['position']}',
                                active: true,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${bestLineup[i]['name']}',
                                  style: Theme.of(ctx).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              if ('${bestLineup[i]['country'] ?? ''}'
                                  .isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  flagFor('${bestLineup[i]['country']}'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontFamily: 'Noto Color Emoji',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (lastLineup.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  MatchdayVipPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    child: Theme(
                      data: Theme.of(
                        ctx,
                      ).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                        title: const Text('Son kadron'),
                        children: [
                          for (final player in lastLineup)
                            ListTile(
                              dense: true,
                              title: Text('${player['name']}'),
                              subtitle: Text(
                                '${countryNameTr('${player['country'] ?? ''}')} · ${_positions[player['position']]}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (!_vault || r['solved'] == true)
                  PitchAction(
                    label: 'Bu hedefle oyna',
                    onPressed: _canStart
                        ? () => Navigator.pop(ctx, 'play')
                        : null,
                  ),
                if (_vault && r['solved'] != true)
                  Text(
                    'Kulübü rastgele veya lig kasasında çözerek arşivde aç.',
                    style: Theme.of(
                      ctx,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || result == null) return;
    if (result == 'play') await _start('archive', target: '${e['id']}');
  }

  List<Widget> _game() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _vault ? PitchColors.goldBright : p.accent;
    final slots = _maps(_session['slots']);
    final feedback = '${_session['feedback'] ?? ''}';
    return [
      MatchdayVipPanel(
        accentColor: accent,
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_vault && _session['club'] is Map) ...[
                  _clubBadge(rewardMap(_session['club'])),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_session['title']}',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      if ('${_session['context'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${_session['context']}',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (_vault && '${_session['historyNote'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${_session['historyNote']}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
            if (_session['league'] != null ||
                _session['entry'] == 'daily' ||
                _session['energyCharged'] == true) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (_session['league'] != null)
                    ManagerTag('${_session['league']}', active: true),
                  if (_session['entry'] == 'daily')
                    ManagerTag(
                      _session['dailyOfficial'] == true
                          ? 'Bugünün resmi denemesi'
                          : 'Günlük tekrar',
                      active: true,
                      color: PitchColors.goldBright,
                    ),
                  if (_session['energyCharged'] == true)
                    const ManagerTag('1 enerji · devam ücretsiz'),
                ],
              ),
            ],
            if (_vault && !_finished) ...[
              const SizedBox(height: 10),
              _starMeter((_session['stars'] as num? ?? 0).toInt()),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ManagerTag(
                  _vault
                      ? _finished
                            ? '${_session['remaining']} tahmin · ${_session['stars']} yıldız'
                            : '${_session['remaining']} tahmin hakkı kaldı'
                      : '${_session['score']}/11 oyuncu · ${_session['wrong']} yanlış',
                  active: true,
                  color: accent,
                ),
                ManagerTag(
                  '${_maps(_session['hints']).length} ipucu kullanıldı · ${_formation('${_session['formation']}')}',
                ),
              ],
            ),
            if (!_vault) ...[
              const SizedBox(height: 8),
              Text(
                'Ustalık: 11/11 · ipucusuz · en fazla 3 yanlış',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ],
        ),
      ),
      if (!_vault && !_finished && _session['entry'] != 'daily') ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _strings(_session['formations'])
              .map(
                (f) => _vipChoiceChip(
                  label: _formation(f),
                  selected: _session['formation'] == f,
                  onSelected: _busy ? null : (_) => _changeFormation(f),
                ),
              )
              .toList(),
        ),
      ],
      const SizedBox(height: 12),
      _pitch(slots),
      if (feedback.isNotEmpty)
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
      if (!_finished) ...[
        if (!_vault) ...[
          const SizedBox(height: 12),
          MatchdayVipPanel(
            accentColor: p.accent,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            borderRadius: 14,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.adjust_rounded, size: 17, color: p.accent),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Seçili mevki: ${_positions[slots[_slot]['position']]} · ${_slot + 1}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (slots[_slot]['player'] != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _act('clear', {'slot': _slot}),
                    icon: const Icon(Icons.backspace_outlined, size: 16),
                    label: const Text('Seçili oyuncuyu kaldır'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          enabled: !_busy,
          onChanged: _search,
          decoration: InputDecoration(
            labelText: _vault ? 'Kulüp ara ve seç' : 'Futbolcu ara ve seç',
            prefixIcon: Icon(Icons.search_rounded, color: accent),
            suffixIcon: _query.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Temizle',
                    onPressed: _busy ? null : () => setState(_clearSearch),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  )
                : null,
            helperText: 'En az 2 harf. Bulunamayan isim yanlış sayılmaz.',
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
        if (!_searching && _query.text.length >= 2 && _results.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Eşleşen kimlik bulunamadı. Farklı bir yazım dene.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ),
        if (_results.isNotEmpty) const SizedBox(height: 8),
        for (final candidate in _results)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: dark
                  ? PitchColors.vipGlassRaised.withValues(alpha: 0.92)
                  : p.surface.withValues(alpha: 0.96),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: _vault
                    ? HubIconBox(
                        Icons.shield_outlined,
                        color: PitchColors.goldBright,
                        size: 38,
                      )
                    : Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          color: p.accent.withValues(alpha: dark ? 0.18 : 0.12),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.42),
                          ),
                        ),
                        child: Text(
                          '${candidate['country'] ?? ''}'.isNotEmpty
                              ? flagFor('${candidate['country']}')
                              : '${candidate['name'] ?? '?'}'
                                    .characters
                                    .first
                                    .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontFamily: 'Noto Color Emoji',
                          ),
                        ),
                      ),
                title: Text(
                  '${candidate['name']}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  _vault
                      ? '${countryNameTr('${candidate['country'] ?? ''}')} · ${candidate['league'] ?? ''}'
                      : '${countryNameTr('${candidate['country'] ?? ''}')} · ${_positions[candidate['position']] ?? 'Mevki bilinmiyor'}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                trailing: Icon(
                  Icons.north_west_rounded,
                  size: 18,
                  color: accent,
                ),
                onTap: _busy
                    ? null
                    : () => _act(
                        _vault ? 'guess' : 'place',
                        _vault
                            ? {'clubId': candidate['id']}
                            : {'slot': _slot, 'playerId': candidate['id']},
                      ),
              ),
            ),
          ),
        const PitchSectionTitle('İpuçları'),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Builder(
            builder: (context) {
              final slots = _maps(_session['slots']);
              final currentSlot =
                  slots
                      .where((s) => (s['slot'] as num?)?.toInt() == _slot)
                      .firstOrNull ??
                  (_slot >= 0 && _slot < slots.length ? slots[_slot] : null);
              final slotFilled = !_vault && currentSlot?['player'] != null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (slotFilled) ...[
                    Text(
                      'İpucu için boş bir mevki seç',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (hintEntry(
                        _session,
                        target: _slot,
                        disabled: _busy || slotFilled,
                        send: (payload) =>
                            _act('hint', {'slot': _slot, ...payload}),
                        watch: (id) => _watch(itemId: id),
                      )
                      case final w?)
                    w
                  else if (rewardMap(_session['support'])['version'] == 1) ...[
                    for (final h
                        in (_vault
                                ? const {
                                    'flag': 'Bayrak −1★',
                                    'league': 'Lig −1★',
                                    'player': 'Oyuncu −2★',
                                  }
                                : const {
                                    'country': 'Ülke',
                                    'club': 'Kulüp',
                                    'league': 'Lig',
                                    'shape': 'İsim kalıbı',
                                  })
                            .entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: PaidHintButton(
                          session: _session,
                          sku: _vault && h.key == 'player'
                              ? 'boost_strong'
                              : ['club', 'years'].contains(h.key)
                              ? 'boost_connection'
                              : 'boost_basic',
                          label: h.value,
                          disabled:
                              _busy ||
                              slotFilled ||
                              _maps(_session['hints']).length >= 3 ||
                              (_vault &&
                                  h.key == 'league' &&
                                  _session['league'] != null),
                          onUse: (payment) => _act('hint', {
                            'hint': h.key,
                        'slot': _slot,
                        ...payment,
                      }),
                      onWatch: () => _watch(
                        boostId: _vault && h.key == 'player'
                            ? 'boost_strong'
                            : ['club', 'years'].contains(h.key)
                            ? 'boost_connection'
                            : 'boost_basic',
                      ),
                    ),
                  ),
              ] else ...[
                Text(
                  _session['freeHint'] == true
                      ? '1 ücretsiz ipucun hazır.'
                      : '${_session['adCredits']} reklamlı ipucun hazır.',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      (_vault
                              ? const {
                                  'flag': 'Bayrak −1★',
                                  'league': 'Lig −1★',
                                  'player': 'Oyuncu −2★',
                                }
                              : const {
                                  'country': 'Ülke',
                                  'club': 'Kulüp',
                                  'league': 'Lig',
                                  'shape': 'İsim kalıbı',
                                })
                          .entries
                          .map(
                            (h) => ActionChip(
                              backgroundColor: dark
                                  ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                                  : p.surface,
                              side: BorderSide(
                                color: dark
                                    ? Colors.white.withValues(alpha: 0.14)
                                    : p.border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              label: Text(h.value),
                              onPressed:
                                  _busy ||
                                      (_session['freeHint'] != true &&
                                          (_session['adCredits'] as num? ??
                                                  0) ==
                                              0) ||
                                      (_vault &&
                                          h.key == 'league' &&
                                          _session['league'] != null)
                                  ? null
                                  : () => _act('hint', {
                                      'hint': h.key,
                                      'slot': _slot,
                                    }),
                            ),
                          )
                          .toList(),
                ),
                if ((_session['adRemaining'] as num? ?? 0) > 0) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _watch,
                      icon: const Icon(Icons.play_circle_outline),
                      label: Text(
                        'Reklamla ipucu hakkı al · ${_session['adRemaining']} kaldı',
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 6),
              Text(
                'Reklam izlemek yalnızca hak kazandırır. İpucunu kullanmadıkça ustalık etkilenmez.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        PitchAction(
          label: !_vault && _session['score'] == 11
              ? 'Kadroyu tamamla'
              : 'Erken bitir',
          secondary: _vault || _session['score'] != 11,
          onPressed: _busy ? null : _finish,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Geri çıkabilirsin; oyun sunucuda saklanır. Normal oyun 24 saat, günlük oyun gece yarısına kadar devam eder.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ),
      ] else
        ..._result(),
    ];
  }

  Widget _pitch(List<Map<String, dynamic>> slots) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const limeGlow = Color(0xFFC8F73F);
    final rows = _session['formation'] == '4231'
        ? [
            ['FWD', 0, 0],
            ['MID', 1, 3],
            ['MID', 4, 5],
            ['DEF', 6, 9],
            ['GK', 10, 10],
          ]
        : [
            ['FWD', 0, 10],
            ['MID', 0, 10],
            ['DEF', 0, 10],
            ['GK', 0, 10],
          ];
    return TacticalPitchCanvas(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final line = slots
                      .where(
                        (s) =>
                            s['position'] == row[0] &&
                            (s['slot'] as num) >= (row[1] as int) &&
                            (s['slot'] as num) <= (row[2] as int),
                      )
                      .toList();
                  // Preserve the formation at ordinary type sizes; wrap for accessibility.
                  final width = MediaQuery.textScalerOf(context).scale(1) > 1.4
                      ? 130.0.clamp(48.0, constraints.maxWidth).toDouble()
                      : ((constraints.maxWidth - 6 * (line.length - 1)) /
                                line.length)
                            .clamp(48.0, 108.0)
                            .toDouble();
                  return Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 8,
                    children: line.map((s) {
                      final player = rewardMap(s['player']);
                      final country =
                          '${s['country'] ?? player['country'] ?? ''}';
                      final chosen =
                          !_vault && !_finished && s['slot'] == _slot;
                      final filled = player.isNotEmpty;
                      final vaultLocked =
                          _vault && country.isEmpty && player.isEmpty;
                      final vaultRevealed = _vault && !vaultLocked;
                      final bg = chosen
                          ? (dark
                                ? const Color(0xF2152C1E)
                                : const Color(0xFFEAF9C4))
                          : filled || vaultRevealed
                          ? (dark
                                ? const Color(0xEA0E212B)
                                : p.surface.withValues(alpha: 0.96))
                          : vaultLocked
                          ? (dark
                                ? const Color(0xE00C161D)
                                : p.surface.withValues(alpha: 0.88))
                          : (dark
                                ? const Color(0xC80B1820)
                                : p.surface.withValues(alpha: 0.86));
                      final borderColor = chosen
                          ? limeGlow
                          : filled
                          ? p.accent.withValues(alpha: dark ? 0.78 : 0.62)
                          : vaultRevealed
                          ? PitchColors.goldBright.withValues(
                              alpha: dark ? 0.76 : 0.60,
                            )
                          : vaultLocked
                          ? (dark
                                ? Colors.white.withValues(alpha: 0.16)
                                : p.border)
                          : p.accent.withValues(alpha: dark ? 0.34 : 0.30);
                      final textColor = chosen
                          ? (dark ? Colors.white : Colors.black)
                          : (dark ? Colors.white : p.text);
                      final posColor = chosen
                          ? (dark ? limeGlow : const Color(0xFF2D6000))
                          : filled || vaultRevealed
                          ? (vaultRevealed ? PitchColors.goldBright : p.accent)
                          : p.muted;
                      return Container(
                        width: width,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: chosen
                              ? [
                                  BoxShadow(
                                    color: limeGlow.withValues(
                                      alpha: dark ? 0.28 : 0.22,
                                    ),
                                    blurRadius: 10,
                                  ),
                                ]
                              : null,
                        ),
                        child: Material(
                          color: bg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: borderColor,
                              width: chosen ? 2.0 : (filled || vaultRevealed ? 1.3 : 1.0),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _busy || _vault || _finished
                                ? null
                                : () => setState(() {
                                    _slot = (s['slot'] as num).toInt();
                                  }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: posColor.withValues(
                                        alpha: dark ? 0.18 : 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _positions[row[0]]!,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: posColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  if (country.isNotEmpty)
                                    Semantics(
                                      label: countryNameTr(country),
                                      child: ExcludeSemantics(
                                        child: Text(
                                          flagFor(country),
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontFamily: 'Noto Color Emoji',
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (vaultLocked)
                                    Icon(
                                      Icons.lock_outline_rounded,
                                      color: dark
                                          ? Colors.white60
                                          : p.muted,
                                      size: 22,
                                    )
                                  else
                                    Text(
                                      filled
                                          ? '${player['name']}'
                                          : _vault
                                          ? countryNameTr(country)
                                          : '+ Seç',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: filled || chosen
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: filled || _vault || chosen
                                            ? textColor
                                            : p.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Stars still available in this vault; each wrong guess or hint costs.
  Widget _starMeter(int stars) {
    final amber = hubAmber(context);
    final level = _levels['${_session['difficulty']}'];
    return Semantics(
      label: '$stars yıldız kaldı',
      excludeSemantics: true,
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 5; i++)
                Icon(
                  i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: i < stars ? amber : PitchColors.of(context).muted,
                  size: 22,
                ),
            ],
          ),
          if (level != null)
            HubPill(
              level,
              color: amber,
              background: amber.withValues(alpha: .14),
            ),
          Text(
            'Yanlış tahmin ve ipucu yıldız düşürür. Ödül için en az 1 yıldızla aç.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: PitchColors.of(context).muted),
          ),
        ],
      ),
    );
  }

  List<Widget> _result() {
    final r = rewardMap(_session['result']);
    final medals = _vault
        ? const <String>[]
        : _strings(r['newMedals'])
              .map(
                (m) =>
                    {
                      '1': 'Bronz',
                      '2': 'Gümüş',
                      '3': 'Altın',
                      '4': 'Ustalık',
                    }[m] ??
                    m,
              )
              .toList();
    final score = (r['score'] as num? ?? 0).toInt();
    return [
      const SizedBox(height: 8),
      HubResultCard(
        tone: r['mastery'] == true || medals.isNotEmpty
            ? HubResultTone.gold
            : score > 0
            ? HubResultTone.good
            : HubResultTone.neutral,
        icon: r['mastery'] == true || medals.isNotEmpty
            ? Icons.military_tech_rounded
            : _vault
            ? Icons.lock_open_rounded
            : Icons.groups_rounded,
        kicker: 'Oyun tamamlandı',
        title: _vault
            ? _session['won'] == true
                  ? '$score yıldız'
                  : 'Kasa açılmadı'
            : r['mastery'] == true
            ? 'Ustalık kazandın!'
            : '$score/11 kadro',
        subtitle: medals.isEmpty
            ? null
            : '${medals.length == 1 ? 'Yeni madalya' : 'Yeni madalyalar'}: ${medals.join(', ')}',
        coins: (r['coins'] as num?)?.toInt(),
        xp: (r['xp'] as num?)?.toInt(),
        notes: [
          if (r['passport'] != null)
            'Harf Pasaportu: ${r['passport'] == 'all' ? 'tüm harfler' : '${r['passport']} harf'} tamamlandı!',
          if (_vault && _session['won'] == true && score == 0)
            'Kasayı açtın ama yıldızın kalmadı; ödül için en az 1 yıldız gerekir.',
          _vault
              ? 'Aynı kulübün yıldız ödülleri tüm kasa çeşitlerinde ortaktır.'
              : 'Aynı hedefin madalyaları rulet, günlük ve arşivde ortaktır.',
          if (_status['linked'] != true)
            'Ödüllerin bekliyor. Aynı misafir hesabını Google’a bağlayınca aktarılır.',
        ],
      ),
      const SizedBox(height: 12),
      ShareResultButtons(
        text: _vault ? vaultShare(_session) : letterShare(_session),
      ),
      const SizedBox(height: 16),
      PitchAction(
        label: 'Koleksiyona dön',
        onPressed: _busy
            ? null
            : () async {
                await _load();
                if (mounted) setState(() => _archive = true);
              },
      ),
    ];
  }
}
