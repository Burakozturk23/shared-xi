import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/ucl_moments_controller.dart';
import '../models/history_record.dart';
import '../models/story_rewards.dart';
import '../models/ucl_moment.dart';
import '../services/auth_service.dart';
import '../services/ucl_moments_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';
import 'history_archive_page.dart';

class UclMomentsPage extends StatefulWidget {
  const UclMomentsPage({
    super.key,
    this.controller,
    this.openCollection = false,
  });
  final bool openCollection;
  final UclMomentsController? controller;
  @override
  State<UclMomentsPage> createState() => _UclMomentsPageState();
}

class _UclMomentsPageState extends State<UclMomentsPage> {
  UclMomentsController? _c;
  StreamSubscription<dynamic>? _auth;
  String? _uid;
  String? _loadError;
  int _generation = 0;
  late bool _collection = widget.openCollection;
  String _filter = 'all';
  final _scroll = ScrollController();

  Future<void> _startWithEnergy() async {
    final controller = _c;
    final id = controller?.activeId;
    if (controller == null || id == null) return;
    if (widget.controller != null ||
        await StoryEnergyAccess.open(context, 'ucl', id)) {
      if (!mounted || _c != controller || controller.activeId != id) return;
      controller.start();
      _top();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _c = widget.controller;
    } else {
      _uid = AuthService.uid;
      _auth = AuthService.authStateChanges.listen((user) {
        if (user?.uid != _uid) {
          _uid = user?.uid;
          _boot();
        }
      });
      _boot();
    }
  }

  Future<void> _boot() async {
    final generation = ++_generation;
    final old = _c;
    _c = null;
    old?.dispose();
    if (mounted) setState(() => _loadError = null);
    UclMomentsController? created;
    try {
      if (AuthService.uid == null && Firebase.apps.isNotEmpty) {
        try {
          await AuthService.ensureGuestSignedIn();
        } catch (_) {
          /* Offline drafts remain available. */
        }
      }
      if (!mounted || generation != _generation) return;
      final uid = AuthService.uid;
      final catalog = await UclCatalog.load();
      if (!mounted || generation != _generation) return;
      created = UclMomentsController(
        catalog: catalog,
        store: LocalUclStore(uid),
        gateway: FirebaseUclGateway(uid),
      );
      // Attach before network sync so the catalog is usable when offline.
      setState(() => _c = created);
      await created.load();
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadError =
              'Avrupa geceleri açılamadı. Cihaz kaydını koruyarak yeniden dene.';
        });
      }
    }
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _open(String id, {bool replay = false}) {
    _c!.open(id, replay: replay);
    _top();
  }

  @override
  void dispose() {
    _generation++;
    _auth?.cancel();
    _scroll.dispose();
    if (widget.controller == null) _c?.dispose();
    super.dispose();
  }

  Color _uclBlue(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF4CC3FF)
      : const Color(0xFF0C639E);

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final p = PitchColors.of(context);
    if (_loadError != null) {
      return StadiumBackdrop(
        variant: StadiumBackdropVariant.hub,
        showPitchLines: false,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text('UCL Moments'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: StoryGlassPanel(
                accent: p.error,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _boot,
                      child: const Text('Yeniden dene'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (c == null) {
      return const StadiumBackdrop(
        variant: StadiumBackdropVariant.hub,
        showPitchLines: false,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) => PopScope(
        canPop: c.phase == 'archive',
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !c.busy) {
            c.archive();
            _top();
          }
        },
        child: StadiumBackdrop(
          variant: c.phase == 'archive'
              ? StadiumBackdropVariant.hub
              : StadiumBackdropVariant.match,
          showPitchLines: false,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: const Text('UCL Moments'),
              leading: c.phase == 'archive'
                  ? null
                  : IconButton(
                      tooltip: 'Arşive dön',
                      onPressed: c.busy
                          ? null
                          : () {
                              c.archive();
                              _top();
                            },
                      icon: const Icon(Icons.arrow_back),
                    ),
              actions: [
                const HistoryArchiveButton(scope: HistoryScope.championsLeague),
                IconButton(
                  tooltip: 'Eşitle',
                  onPressed: c.busy ? null : c.sync,
                  icon: const Icon(Icons.sync),
                ),
              ],
            ),
            body: !c.ready
                ? const Center(child: CircularProgressIndicator())
                : SafeArea(
                    child: ListView(
                      key: const PageStorageKey('ucl-scroll'),
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      children: [
                        if (c.busy)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        if (c.message.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Semantics(
                              liveRegion: true,
                              child: StoryGlassPanel(
                                accent: _uclBlue(context),
                                padding: const EdgeInsets.all(14),
                                borderRadius: 14,
                                showSpecular: false,
                                child: Text(c.message),
                              ),
                            ),
                          ),
                        if (c.phase == 'archive')
                          ..._archive(c)
                        else if (c.phase == 'intro')
                          ..._intro(c)
                        else if (c.phase == 'task')
                          ..._task(c)
                        else
                          ..._result(c),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  IconData _icon(String type) => switch (type) {
    'goal' => Icons.sports_soccer,
    'hero' => Icons.workspace_premium_outlined,
    'xi' => Icons.groups_outlined,
    'timeline' => Icons.swap_vert,
    _ => Icons.scoreboard_outlined,
  };

  List<Widget> _archive(UclMomentsController c) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blue = _uclBlue(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final visible = c.catalog.matches.where(
      (m) =>
          (!_collection || c.results.containsKey(m.id)) &&
          (_filter == 'all' || m.type == _filter),
    );
    final solvedCount = c.catalog.matches
        .where((x) => c.results.containsKey(x.id))
        .length;
    final allDone = c.catalog.matches.every((x) => c.results.containsKey(x.id));

    return [
      StoryArchiveHero(
        eyebrow: 'AVRUPA GECELERİ · 1972–2023',
        title: 'O geceyi\nhatırla.',
        description:
            '${c.catalog.matches.length} karşılaşma. Beş farklı görev. Futbol hafızanı sahaya çıkar.',
        icon: Icons.auto_awesome,
        assetPath: arenaJeAssetForStoryTitle('UCL Moments'),
        accent: blue,
        footer: StoryArchiveProgress(
          completed: c.count,
          total: c.catalog.matches.length,
          label: 'hatıra',
          accent: blue,
        ),
      ),
      const SizedBox(height: 16),
      StoryGlassPanel(
        accent: gold,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Her ilk tamamlama: 8 coin + 20 XP',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: gold,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${milestoneCounts(uclMilestones)} farklı maçta koleksiyon bonusu; '
              'tüm ${c.catalog.matches.length} gece için kapanış ödülü. Tekrar oynamak ücretsiz.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
            ),
            if (!c.rewardEligible)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Misafir olarak oynayabilirsin. Ödülleri almak için bu misafir hesabını Google’a bağla.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: blue),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in uclMilestones)
                  HubPill(
                    '${solvedCount >= m.count ? '✓ ' : ''}${m.count} gece · +${m.coins} coin',
                    color: solvedCount >= m.count ? gold : p.muted,
                    background: (solvedCount >= m.count ? gold : p.muted)
                        .withValues(alpha: 0.14),
                  ),
                HubPill(
                  key: const ValueKey('ucl-expansion-final'),
                  '${(c.expansionFinalEarned || allDone) ? '✓ ' : ''}${c.catalog.matches.length} gece tam finali: '
                  '+${c.expansionFinalCoins} Coin · +${c.expansionFinalXp} XP',
                  color: (c.expansionFinalEarned || allDone) ? gold : blue,
                  background: ((c.expansionFinalEarned || allDone) ? gold : blue)
                      .withValues(alpha: 0.14),
                ),
              ],
            ),
          ],
        ),
      ),
      if (c.activeId != null && !c.results.containsKey(c.activeId))
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: StoryArchiveEntry(
            title: 'Kaldığın yerden',
            subtitle: c.catalog.byId(c.activeId!).title,
            icon: Icons.play_circle_outline,
            accent: dark ? PitchColors.lime : p.limeInk,
            highlight: true,
            badgeText: 'DEVAM ET',
            onTap: c.busy
                ? null
                : () {
                    _open(c.activeId!);
                    _startWithEnergy();
                  },
          ),
        ),
      const SizedBox(height: 18),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Tüm geceler'),
            selected: !_collection,
            onSelected: (_) => setState(() => _collection = false),
          ),
          ChoiceChip(
            label: Text('Hatıralarım · ${c.count}'),
            selected: _collection,
            onSelected: (_) => setState(() => _collection = true),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (id, name) in [
            ('all', 'Tümü'),
            ('goal', 'Kritik Gol'),
            ('hero', 'Kahraman'),
            ('xi', 'Eksik 11'),
            ('timeline', 'Sıralama'),
            ('score', 'Skor'),
          ])
            FilterChip(
              label: Text(name),
              selected: _filter == id,
              onSelected: (_) => setState(() => _filter = id),
            ),
        ],
      ),
      const SizedBox(height: 18),
      if (visible.isEmpty)
        StoryGlassPanel(
          child: Text(
            'Henüz burada bir hatıra yok. Bir gece seçip ilk kartını aç.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
        ),
      for (final m in visible)
        Builder(
          builder: (context) {
            final solved = c.results.containsKey(m.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StoryArchiveEntry(
                key: ValueKey('ucl-card-${m.id}'),
                title: m.title,
                subtitle:
                    '${m.year} · ${m.home} – ${m.away}\n${m.label}${solved ? ' · Hatıra açık' : ''}',
                icon: solved ? Icons.verified_rounded : _icon(m.type),
                accent: solved ? gold : blue,
                highlight: true,
                badgeText: solved ? 'HATIRA AÇIK' : m.year,
                onTap: c.busy ? null : () => _open(m.id),
              ),
            );
          },
        ),
    ];
  }

  Widget _matchHeader(UclMomentV2 m) {
    final blue = _uclBlue(context);
    return StoryArchiveHero(
      eyebrow: '${m.year} · ${m.text('round').toUpperCase()}',
      title: m.title,
      description: '${m.home}\n${m.away}',
      icon: _icon(m.type),
      assetPath: arenaJeAssetForStoryTitle('UCL Moments'),
      accent: blue,
      badge: m.text('competition'),
    );
  }

  List<Widget> _intro(UclMomentsController c) {
    final m = c.active!;
    final p = PitchColors.of(context);
    final blue = _uclBlue(context);
    return [
      _matchHeader(m),
      const SizedBox(height: 18),
      StoryGlassPanel(
        accent: blue,
        padding: const EdgeInsets.all(20),
        child: Text(
          m.text('intro'),
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6),
        ),
      ),
      const SizedBox(height: 14),
      StoryArchiveEntry(
        title: m.label,
        subtitle: 'Tek görev · yaklaşık 2–3 dakika',
        icon: _icon(m.type),
        accent: blue,
        trailing: const SizedBox.shrink(),
      ),
      const SizedBox(height: 14),
      Text(
        'İsteğe bağlı destek ve sınırsız tekrar deneme. Seçimin cihazda saklanır; cevap ve ödül bağlantı olduğunda doğrulanır.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
      ),
      if (m.data['expansion'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'İlk tamamlama: 8 Coin + 20 XP. Tekrar oynama ikinci ödül vermez.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: blue,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      const SizedBox(height: 22),
      FilledButton.icon(
        key: const ValueKey('ucl-start'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: c.busy
            ? null
            : () {
                _startWithEnergy();
                _top();
              },
        icon: const Icon(Icons.play_arrow),
        label: const Text('Bu geceye katıl'),
      ),
    ];
  }

  List<Widget> _task(UclMomentsController c) {
    final m = c.active!;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blue = _uclBlue(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final selectedTone = dark ? PitchColors.lime : blue;
    return [
      Text(
        '${m.year} · ${m.home} – ${m.away}',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: blue,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          HubPill(
            m.label,
            icon: _icon(m.type),
            color: blue,
            background: blue.withValues(alpha: 0.14),
          ),
          HubPill(
            m.text('clock'),
            icon: Icons.schedule_rounded,
            color: gold,
            background: gold.withValues(alpha: 0.14),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Text(
        m.text('prompt'),
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.35,
        ),
      ),
      const SizedBox(height: 18),
      if (m.type == 'goal')
        StoryGlassPanel(
          accent: gold,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubPill(
                'MAÇ SAATİ',
                icon: Icons.sports_soccer_rounded,
                color: gold,
                background: gold.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 12),
              Text(
                m.text('clock'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: gold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Bu anın golcüsünü seç.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      if (m.type == 'hero')
        StoryGlassPanel(
          accent: gold,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubIconBox(
                Icons.workspace_premium_rounded,
                color: gold,
                size: 56,
                background: gold.withValues(alpha: 0.16),
              ),
              const SizedBox(height: 12),
              Text(
                'Bir performans. Tek isim.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      if (m.type == 'score')
        StoryGlassPanel(
          accent: blue,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubPill(
                m.text('clock').toUpperCase(),
                color: blue,
                background: blue.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 12),
              Text(
                '?  –  ?',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: gold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${m.home}  /  ${m.away}',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      if (m.type == 'xi') _pitch(m),
      const SizedBox(height: 18),
      if (m.type == 'timeline') ...[
        Text(
          'Kartları yukarı/aşağı taşı. En erken olay en üstte olmalı.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < c.answers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: StoryOrderCard(
              key: ValueKey('event-${c.answers[i]}'),
              index: i,
              total: c.answers.length,
              label: m.optionLabel(c.answers[i]),
              upKey: ValueKey('up-$i'),
              downKey: ValueKey('down-$i'),
              onUp: c.busy ? null : () => c.move(i, -1),
              onDown: c.busy ? null : () => c.move(i, 1),
            ),
          ),
      ] else
        for (final o in m.options)
          Builder(
            builder: (context) {
              final id = o['id'] as String;
              final selected = c.answers.contains(id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: StoryGlassPanel(
                    key: ValueKey('option-$id'),
                    accent: selected ? selectedTone : null,
                    highlighted: selected,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 15,
                    ),
                    borderRadius: 16,
                    onTap: c.busy ? null : () => c.choose(id),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 24),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: selected ? selectedTone : p.muted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              o['label'] as String,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    height: 1.35,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      const SizedBox(height: 6),
      StorySupportPanel(
        mode: 'ucl_moments',
        targetId: m.id,
        disabled: c.busy,
        knownBasic: c.hintOpen ? m.text('hint') : null,
        legacy: StoryGlassPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton.icon(
                key: const ValueKey('ucl-hint'),
                onPressed: c.hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Ücretsiz ipucu'),
              ),
              if (c.hintOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StoryGlassPanel(
                    accent: gold,
                    padding: const EdgeInsets.all(14),
                    borderRadius: 14,
                    showSpecular: false,
                    child: Text(
                      m.text('hint'),
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(height: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const ValueKey('ucl-submit'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: c.busy || !c.canSubmit
            ? null
            : () async {
                await c.submit();
                if (mounted && c.phase == 'result') _top();
              },
        child: Text(c.busy ? 'Doğrulanıyor…' : 'Cevabı kontrol et'),
      ),
    ];
  }

  Widget _pitch(UclMomentV2 m) {
    final lineup = uclMap(m.data['lineup']);
    final rows = [
      for (final raw in (lineup['rows'] as List).reversed) uclStrings(raw),
    ];
    return StoryLineupPitch(clubName: '${lineup['club']}', rows: rows);
  }

  List<Widget> _result(UclMomentsController c) {
    final m = c.active!, result = uclMap(c.results[c.activeId]);
    final reward = uclMap(c.rewards[m.id]);
    final penalties = result['penalties'] as List?;
    final aggregate = result['aggregate'] as List?;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blue = _uclBlue(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);

    return [
      StorySupportPanel(
        mode: 'ucl_moments',
        targetId: m.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      StoryArchiveHero(
        eyebrow: 'HATIRA #${m.data['number']} · ${m.year}',
        title: m.title,
        description: '${m.home}  ${result['score']}  ${m.away}',
        icon: Icons.auto_awesome,
        assetPath: arenaJeAssetForStoryTitle('UCL Moments'),
        accent: gold,
        footer: Row(
          children: [
            Icon(Icons.verified_rounded, color: gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Koleksiyonuna eklendi',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      StoryGlassPanel(
        key: const ValueKey('ucl-result'),
        accent: blue,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result['answer']?.toString() ?? '',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              result['story']?.toString() ?? '',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
            const SizedBox(height: 12),
            Text(
              'An: ${m.text('clock')}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: blue,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Maç tarihi: ${m.text('date')} · ${result['duration']} dakika',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (penalties != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Penaltı serisi: ${m.home} ${penalties[0]}–${penalties[1]} ${m.away}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: p.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            if (aggregate != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'İki maç toplamı: ${m.home} ${aggregate[0]}–${aggregate[1]} ${m.away}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: p.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      ),
      if ((result['events'] as List? ?? []).isNotEmpty) ...[
        const PitchSectionTitle('Gecenin zaman çizelgesi'),
        for (final raw in result['events'] as List)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StoryArchiveEntry(
              title: uclMap(raw)['label'] as String,
              subtitle: uclMap(raw)['minute'] as String,
              icon: Icons.sports_soccer,
              accent: blue,
              trailing: const SizedBox.shrink(),
            ),
          ),
      ],
      const SizedBox(height: 16),
      StoryGlassPanel(
        accent: gold,
        highlighted: reward['settled'] == true,
        padding: const EdgeInsets.all(16),
        child: Text(
          reward['settled'] == true
              ? 'İlk tamamlama ödülü alındı: 8 coin + 20 XP. Tekrar oynarken ikinci ödeme yapılmaz.'
              : '8 coin + 20 XP ödülü bekliyor. Bağlantını kontrol et; misafirsen aynı hesabı Google’a bağlayıp eşitle.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(height: 1.45),
        ),
      ),
      const SizedBox(height: 12),
      StoryGlassPanel(
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: PageStorageKey('ucl-sources-${m.id}'),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            iconColor: blue,
            collapsedIconColor: p.muted,
            title: Text(
              'Maçın kaynakları',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            children: [
              for (final raw in result['sources'] as List? ?? [])
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        uclMap(raw)['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        uclMap(raw)['url'] as String,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: uclMap(raw)['url'] as String),
                          );
                        },
                        child: const Text('Bağlantıyı kopyala'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: c.busy
            ? null
            : () {
                c.archive();
                _top();
                setState(() => _collection = true);
              },
        child: const Text('Hatıralarıma dön'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: c.busy ? null : () => _open(m.id, replay: true),
        child: const Text('Yeniden oyna · ödülsüz'),
      ),
    ];
  }
}
