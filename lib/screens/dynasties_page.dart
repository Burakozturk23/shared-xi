import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/dynasties_controller.dart';
import '../models/dynasty_task.dart';
import '../services/auth_service.dart';
import '../services/dynasties_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';

class DynastiesPage extends StatefulWidget {
  const DynastiesPage({super.key, this.controller, this.openAtlas = false});
  final DynastiesController? controller;
  final bool openAtlas;
  @override
  State<DynastiesPage> createState() => _DynastiesPageState();
}

class _DynastiesPageState extends State<DynastiesPage> {
  DynastiesController? _c;
  StreamSubscription<dynamic>? _auth;
  String? _uid;
  String? _loadError;
  int _generation = 0;
  bool _collection = false;
  String _filter = 'all';
  final _scroll = ScrollController();

  Future<void> _startWithEnergy() async {
    final controller = _c;
    final id = controller?.activeId;
    if (controller == null || id == null) return;
    if (widget.controller != null ||
        await StoryEnergyAccess.open(context, 'dynasties', id)) {
      if (!mounted || _c != controller || controller.activeId != id) return;
      controller.start();
      _top();
    }
  }

  @override
  void initState() {
    super.initState();
    _collection = widget.openAtlas;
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
    DynastiesController? created;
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
      final catalog = await DynastiesCatalog.load();
      if (!mounted || generation != _generation) return;
      created = DynastiesController(
        catalog: catalog,
        store: LocalDynastiesStore(uid),
        gateway: FirebaseDynastiesGateway(uid),
      );
      // Attach before network sync so the catalog is usable when offline.
      setState(() => _c = created);
      await created.load();
      if (widget.openAtlas && mounted && generation == _generation) {
        created.archive();
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadError =
              'Hanedanlıklar Atlası açılamadı. Cihaz kaydını koruyarak yeniden dene.';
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

  Color _royalGold(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFF3CF87)
      : hubAmber(context);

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
            title: const Text(
              'Dynasties',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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
              title: const Text(
                'Dynasties',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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
                      key: const PageStorageKey('dy-scroll'),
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
                                accent: _royalGold(context),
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
    'route' => Icons.route,
    'squad' => Icons.groups_outlined,
    'timeline' => Icons.swap_vert,
    'trophies' => Icons.emoji_events_outlined,
    'tactics' => Icons.account_tree_outlined,
    _ => Icons.bar_chart_rounded,
  };

  Widget _hero(
    String eyebrow,
    String title,
    String subtitle, {
    Widget? footer,
  }) => StoryArchiveHero(
    eyebrow: eyebrow,
    title: title,
    description: subtitle,
    icon: Icons.castle_outlined,
    assetPath: arenaJeAssetForStoryTitle('Dynasties'),
    accent: _royalGold(context),
    footer: footer,
  );

  Widget _seal(Dynasty d, bool earned) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = _royalGold(context);
    return Container(
      width: 52,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: earned
            ? gold.withValues(alpha: dark ? 0.22 : 0.14)
            : (dark
                  ? const Color(0xFF152530).withValues(alpha: 0.85)
                  : p.raised),
        border: Border.all(
          color: earned
              ? gold
              : (dark ? Colors.white.withValues(alpha: 0.18) : p.border),
          width: earned ? 2.0 : 1.2,
        ),
        boxShadow: earned && dark
            ? [
                BoxShadow(
                  color: gold.withValues(alpha: 0.34),
                  blurRadius: 14,
                ),
              ]
            : null,
      ),
      child: Icon(
        earned ? Icons.verified_rounded : Icons.lock_outline_rounded,
        color: earned ? gold : p.muted,
        size: 24,
      ),
    );
  }

  List<Widget> _archive(DynastiesController c) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = _royalGold(context);
    final visible = c.catalog.dynasties.where(
      (d) => _filter == 'all' || d.chapterId.toString() == _filter,
    );
    final sealedCount = c.catalog.dynasties
        .where((d) => c.seals.containsKey(d.id))
        .length;
    final historianDone =
        c.catalog.dynasties
            .where((d) => d.data['expansion'] == null && c.seals.containsKey(d.id))
            .length ==
        16;

    return [
      _hero(
        'HANEDANLIKLAR ÇAĞI',
        'Bir dönem.\nKalıcı bir iz.',
        '${c.catalog.dynasties.length} hanedanlık. ${c.catalog.tasks.length} görev. Kadroyu, kupaları ve oyun fikrini keşfet.',
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StoryArchiveProgress(
              completed: c.sealCount,
              total: c.catalog.dynasties.length,
              label: 'mühür',
              accent: gold,
            ),
            const SizedBox(height: 8),
            Text(
              '${c.count} / ${c.catalog.tasks.length} görev tamamlandı',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Text(
        'Her görevde ilk başarı: 8 Coin + 20 XP. Her dönemde iki görev, bir mühür.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
      ),
      if (!c.rewardEligible)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Misafir olarak oynayabilirsin. Ödüllerin için bu misafir hesabını Google’a bağla.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: gold),
          ),
        ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Dönemler'),
            selected: !_collection,
            onSelected: (_) => setState(() => _collection = false),
          ),
          ChoiceChip(
            key: const ValueKey('dy-atlas'),
            label: const Text('Hanedanlıklar Atlası'),
            selected: _collection,
            onSelected: (_) => setState(() => _collection = true),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (id, label) in [
            ('all', 'Tümü'),
            ('1', 'Doğuş'),
            ('2', 'Miras'),
          ])
            FilterChip(
              label: Text(label),
              selected: _filter == id,
              onSelected: (_) => setState(() => _filter = id),
            ),
        ],
      ),
      if (c.pending.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${c.pending.length} cevap doğrulama bekliyor. Bağlantı geldiğinde Eşitle’ye dokun.',
          ),
        ),
      if (c.activeId != null && !c.results.containsKey(c.activeId))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StoryArchiveEntry(
            title: 'Kaldığın yerden',
            subtitle:
                '${c.catalog.dynasty(c.active!.dynastyId).text('club')} · ${c.active!.text('title')}',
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
      if (_collection) ...[
        const PitchSectionTitle('Atlas kilometre taşları'),
        for (final raw in c.catalog.economy['milestones'] as List)
          Builder(
            builder: (context) {
              final m = dyMap(raw);
              final reached = sealedCount >= (m['count'] as int);
              final settled =
                  dyMap(c.rewards['milestone_${m['count']}'])['settled'] ==
                  true;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StoryGlassPanel(
                  accent: reached ? gold : null,
                  highlighted: reached,
                  padding: const EdgeInsets.all(14),
                  borderRadius: 16,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        reached ? Icons.verified_rounded : Icons.flag_outlined,
                        color: reached ? gold : p.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${m['count']} mühür · +${m['coins']} Coin / +${m['xp']} XP\n${settled ? 'Ödül alındı' : reached ? 'Ödül eşitlemesi bekliyor' : 'Keşfetmeye devam et'}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                height: 1.4,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        StoryGlassPanel(
          key: const ValueKey('dy-expansion-final'),
          accent: (c.expansionFinalEarned || c.sealCount >= c.catalog.dynasties.length) ? gold : null,
          highlighted: c.expansionFinalEarned || c.sealCount >= c.catalog.dynasties.length,
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Row(
            children: [
              Icon(
                (c.expansionFinalEarned || c.sealCount >= c.catalog.dynasties.length)
                    ? Icons.verified_rounded
                    : Icons.flag_outlined,
                color: (c.expansionFinalEarned || c.sealCount >= c.catalog.dynasties.length)
                    ? gold
                    : p.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${c.expansionFinalEarned ? '✓ ' : ''}${c.catalog.dynasties.length} hanedanlık tam finali: '
                  '+${c.expansionFinalCoins} Coin · +${c.expansionFinalXp} XP\n'
                  '${c.expansionFinalEarned ? 'Ödül alındı' : 'Atlasın tamamı için bir kez'}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        StoryGlassPanel(
          key: const ValueKey('dy-historian'),
          accent: gold,
          highlighted: historianDone,
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Row(
            children: [
              Icon(Icons.workspace_premium_rounded, color: gold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  historianDone
                      ? 'Futbol Tarihçisi · 16/16 mühür tamamlandı'
                      : 'Futbol Tarihçisi · ilk 16 dönemin mühürleriyle açılır',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      for (final chapter in [1, 2]) ...[
        if (visible.any((d) => d.chapterId == chapter))
          PitchSectionTitle(c.catalog.chapters[chapter - 1]),
        for (final d in visible.where((d) => d.chapterId == chapter))
          Builder(
            builder: (context) {
              final earned = c.seals.containsKey(d.id);
              final doneTasks = d.taskIds.where(c.results.containsKey).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StoryGlassPanel(
                  key: ValueKey('dynasty-${d.id}'),
                  accent: earned ? gold : p.accent,
                  highlighted: earned,
                  padding: const EdgeInsets.all(16),
                  onTap: c.busy
                      ? null
                      : () {
                          c.openDynasty(d.id);
                          _top();
                        },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _seal(d, earned),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.text('club'),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  d.text('period'),
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: earned ? gold : p.accent,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  d.text('title'),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: p.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '$doneTasks / 2 görev · ${earned ? 'Mühür kazanıldı' : 'Yükseliş → Zirve'}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: earned ? gold : p.muted,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      if (_collection && earned) ...[
                        const SizedBox(height: 10),
                        Text(
                          dyMap(c.seals[d.id])['story'] as String,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(height: 1.5),
                        ),
                      ],
                      if (!_collection) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final id in d.taskIds)
                              HubPill(
                                c.catalog.byId(id).label,
                                color: c.results.containsKey(id)
                                    ? gold
                                    : p.muted,
                                background: (c.results.containsKey(id)
                                        ? gold
                                        : p.muted)
                                    .withValues(alpha: 0.14),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    ];
  }

  List<Widget> _intro(DynastiesController c) {
    final t = c.active!, d = c.catalog.dynasty(t.dynastyId);
    final p = PitchColors.of(context);
    final gold = _royalGold(context);
    return [
      _hero(
        '${d.text('club').toUpperCase()} · ${d.text('period')}',
        d.text('title'),
        d.text('intro'),
      ),
      const SizedBox(height: 16),
      Text(
        'Yükseliş’i çöz, Zirve’ye ulaş. İki görev tamamlandığında Hanedanlık Mührü ve dönemin hikâyesi açılır.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: p.muted, height: 1.5),
      ),
      const SizedBox(height: 14),
      for (final id in d.taskIds)
        Builder(
          builder: (context) {
            final item = c.catalog.byId(id);
            final done = c.results.containsKey(id);
            final open = c.available(item);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: StoryArchiveEntry(
                title: item.text('title'),
                subtitle: item.label,
                icon: done
                    ? Icons.check_circle_rounded
                    : open
                    ? _icon(item.mechanic)
                    : Icons.lock_outline,
                accent: done
                    ? gold
                    : open
                    ? p.accent
                    : p.muted,
                highlight: open,
                onTap: c.busy || !open ? null : () => _open(id),
              ),
            );
          },
        ),
      const SizedBox(height: 10),
      Text(
        '${t.text('title')} · ${t.label}',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      Text(
        'İsteğe bağlı destek ve sınırsız deneme. Seçimlerin cihazda saklanır; ilerleme ve ödül bağlantı olduğunda doğrulanır.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
      ),
      if (t.data['expansion'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'İlk başarı: 8 Coin + 20 XP. Tekrar oynama ikinci ödül vermez.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: gold,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      const SizedBox(height: 18),
      FilledButton.icon(
        key: const ValueKey('dy-start'),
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
        label: Text('${t.text('title')} görevine başla'),
      ),
    ];
  }

  List<Widget> _task(DynastiesController c) {
    final t = c.active!, d = c.catalog.dynasty(t.dynastyId);
    final p = PitchColors.of(context);
    final gold = _royalGold(context);
    final doneCount = d.taskIds.where(c.results.containsKey).length;

    return [
      StoryStageStepper(
        steps: const ['Yükseliş', 'Zirve'],
        currentIndex: (t.stage - 1).clamp(0, 1),
        completedCount: doneCount,
        accent: gold,
      ),
      const SizedBox(height: 12),
      Text(
        '${d.text('club')} · ${d.text('period')}',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: gold,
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
            '${t.stage}/2 · ${t.text('title')}',
            color: gold,
            background: gold.withValues(alpha: 0.14),
          ),
          HubPill(
            t.label,
            icon: _icon(t.mechanic),
            color: p.accent,
            background: p.accent.withValues(alpha: 0.14),
          ),
        ],
      ),
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: gold,
        padding: const EdgeInsets.all(18),
        child: Text(
          t.text('prompt'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.4,
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (t.mechanic == 'tactics')
        StoryGlassPanel(
          accent: p.accent,
          highlighted: true,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              HubIconBox(
                Icons.account_tree_outlined,
                color: p.accent,
                size: 46,
                background: p.accent.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TAKTİK TAHTASI · Oyunun fikrini bul.',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sorudaki rolü veya prensibi seç.',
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
      if (t.mechanic == 'records')
        StoryGlassPanel(
          accent: gold,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              HubIconBox(
                Icons.query_stats,
                color: gold,
                size: 46,
                background: gold.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Rekor kartı\nSorudaki sezon sınırlarına dikkat et.'),
              ),
            ],
          ),
        ),
      if (t.mechanic == 'squad')
        StoryGlassPanel(
          accent: p.accent,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              HubIconBox(
                Icons.checkroom,
                color: p.accent,
                size: 46,
                background: p.accent.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Hanedanlığın omurgası\nSoruda belirtilen kadroyu veya rolü kullan.',
                ),
              ),
            ],
          ),
        ),
      if (t.mechanic == 'trophies')
        StoryGlassPanel(
          accent: gold,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              HubIconBox(
                Icons.emoji_events_outlined,
                color: gold,
                size: 46,
                background: gold.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Kupa dolabını tamamla\nSezon ve takvim yılı ayrımına dikkat et.',
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      if (t.interaction == 'order')
        ..._order(c)
      else if (t.interaction == 'match')
        ..._matching(c)
      else
        ..._choices(c),
      const SizedBox(height: 8),
      StorySupportPanel(
        mode: 'dynasties',
        targetId: t.id,
        disabled: c.busy,
        knownBasic: c.hintOpen ? t.text('hint') : null,
        legacy: StoryGlassPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton.icon(
                key: const ValueKey('dy-hint'),
                onPressed: c.hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Ücretsiz ipucu'),
              ),
              if (c.hintOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StoryGlassPanel(
                    accent: gold,
                    padding: const EdgeInsets.all(12),
                    borderRadius: 12,
                    showSpecular: false,
                    child: Text(t.text('hint')),
                  ),
                ),
              if (c.hints.containsKey(t.id))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: StoryGlassPanel(
                    accent: p.accent,
                    padding: const EdgeInsets.all(12),
                    borderRadius: 12,
                    showSpecular: false,
                    child: Text(dyMap(c.hints[t.id])['text']?.toString() ?? ''),
                  ),
                ),
              if (!c.hints.containsKey(t.id) && !c.results.containsKey(t.id))
                TextButton(
                  key: const ValueKey('dy-extra-help'),
                  onPressed: c.busy
                      ? null
                      : () async {
                          final taskId = t.id, price = c.pro ? 0 : 6;
                          final yes = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: const Text('Ek yardım'),
                              content: Text(
                                price == 0
                                    ? 'Pro hesabında ücretsiz ek yardımı aç?'
                                    : 'Bu görev için ek yardımı 6 Coin karşılığında aç?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialog, false),
                                  child: const Text('Vazgeç'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialog, true),
                                  child: const Text('Aç'),
                                ),
                              ],
                            ),
                          );
                          if (yes == true &&
                              mounted &&
                              identical(c, _c) &&
                              c.activeId == taskId) {
                            await c.buyHint(maxPrice: price);
                          }
                        },
                  child: Text(
                    c.pro ? 'Pro · Ek yardım' : 'Ek yardım · 6 Coin',
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const ValueKey('dy-submit'),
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

  List<Widget> _choices(DynastiesController c) {
    final t = c.active!, multiple = t.interaction == 'multi';
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selectedTone = dark ? PitchColors.lime : _royalGold(context);
    return [
      Text(
        multiple
            ? '${t.requiredCount} kart seç · ${c.answers.length}/${t.requiredCount} seçildi'
            : 'Bir kart seç',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: p.muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 10),
      for (final o in t.options)
        Builder(
          builder: (context) {
            final id = o['id'] as String;
            final selected = c.answers.contains(id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                selected: selected,
                button: true,
                child: StoryArchiveEntry(
                  key: ValueKey('option-$id'),
                  title: o['label'] as String,
                  icon: selected
                      ? (multiple
                            ? Icons.check_box_rounded
                            : Icons.radio_button_checked_rounded)
                      : (multiple
                            ? Icons.check_box_outline_blank_rounded
                            : Icons.radio_button_off_rounded),
                  accent: selected ? selectedTone : p.muted,
                  highlight: selected,
                  trailing: const SizedBox.shrink(),
                  onTap: c.busy ? null : () => c.choose(id),
                ),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _order(DynastiesController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    return [
      Text(
        'En erken olay üstte. Kartları yukarı/aşağı taşı.',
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
            label: t.optionLabel(c.answers[i]),
            upKey: ValueKey('up-$i'),
            downKey: ValueKey('down-$i'),
            onUp: c.busy ? null : () => c.move(i, -1),
            onDown: c.busy ? null : () => c.move(i, 1),
          ),
        ),
    ];
  }

  List<Widget> _matching(DynastiesController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    final gold = _royalGold(context);
    return [
      Text(
        'Her yuvaya bir kart ata. Aynı kart iki kez kullanılamaz.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < t.slots.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: StoryGlassPanel(
            accent: c.answers[i].isNotEmpty ? gold : p.accent,
            highlighted: c.answers[i].isNotEmpty,
            padding: const EdgeInsets.all(14),
            borderRadius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t.slots[i],
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: ValueKey('match-slot-$i'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.unfold_more),
                  label: Text(
                    c.answers[i].isEmpty
                        ? 'Kart seç'
                        : t.optionLabel(c.answers[i]),
                  ),
                  onPressed: c.busy
                      ? null
                      : () async {
                          final taskId = t.id;
                          final selected = await showDialog<String>(
                            context: context,
                            builder: (dialog) => SimpleDialog(
                              title: Text('${t.slots[i]} · Kart seç'),
                              children: [
                                for (final o in t.options)
                                  SimpleDialogOption(
                                    onPressed: () =>
                                        Navigator.pop(dialog, o['id']),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(o['label'] as String),
                                    ),
                                  ),
                              ],
                            ),
                          );
                          if (selected != null &&
                              mounted &&
                              identical(c, _c) &&
                              c.activeId == taskId) {
                            c.assign(i, selected);
                          }
                        },
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _result(DynastiesController c) {
    final t = c.active!, d = c.catalog.dynasty(t.dynastyId);
    final r = dyMap(c.results[t.id]), reward = dyMap(c.rewards[t.id]);
    final sealed = c.seals.containsKey(d.id);
    final p = PitchColors.of(context);
    final gold = _royalGold(context);

    return [
      StorySupportPanel(
        mode: 'dynasties',
        targetId: t.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      _hero(
        sealed ? 'HANEDANLIK MÜHRÜ KAZANILDI' : 'YÜKSELİŞ TAMAMLANDI',
        d.text('club'),
        '${d.text('period')} · ${t.text('title')}',
        footer: Text(
          sealed
              ? '2 / 2 görev · Atlas kaydı açıldı'
              : '1 / 2 görev · Zirve seni bekliyor',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: gold,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(height: 18),
      StoryGlassPanel(
        key: const ValueKey('dy-result'),
        accent: gold,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tarihin cevabı',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: gold,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              r['answer']?.toString() ?? '',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      if (sealed) ...[
        const SizedBox(height: 14),
        StoryGlassPanel(
          accent: gold,
          highlighted: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _seal(d, true),
              const SizedBox(height: 12),
              Text(
                dyMap(c.seals[d.id])['story']?.toString() ?? '',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.55),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: gold,
        highlighted: reward['settled'] == true,
        padding: const EdgeInsets.all(16),
        child: Text(
          reward['settled'] == true
              ? 'İlk başarı ödülü alındı: 8 Coin + 20 XP. Yeniden oynamak ikinci ödül vermez.'
              : '8 Coin + 20 XP ödülün bekliyor. Bağlantını kontrol et; misafirsen bu hesabı Google’a bağlayıp eşitle.',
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
            key: PageStorageKey('dy-sources-${t.id}'),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            iconColor: gold,
            collapsedIconColor: p.muted,
            title: Text(
              'Tarihsel kaynaklar',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            children: [
              for (final raw in r['sources'] as List? ?? [])
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Uri.parse(dyMap(raw)['url'] as String).host,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        dyMap(raw)['url'] as String,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: dyMap(raw)['url'] as String),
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
      if (t.stage == 1 && !sealed)
        FilledButton(
          key: const ValueKey('dy-next'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: c.busy ? null : () => _open(d.taskIds.last),
          child: const Text('Zirve’ye geç'),
        ),
      if (sealed) ...[
        for (final id in d.taskIds)
          TextButton(
            onPressed: c.busy ? null : () => _open(id),
            child: Text('${c.catalog.byId(id).text('title')} sonucunu gör'),
          ),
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
          child: const Text('Hanedanlıklar Atlası’na dön'),
        ),
      ],
      const SizedBox(height: 8),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: c.busy ? null : () => _open(t.id, replay: true),
        child: const Text('Yeniden oyna · ödülsüz'),
      ),
    ];
  }
}
