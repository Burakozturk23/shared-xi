import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/football_docu_controller.dart';
import '../models/docu_task.dart';
import '../services/auth_service.dart';
import '../services/football_docu_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/player_portrait.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';

class FootballDocuPage extends StatefulWidget {
  const FootballDocuPage({
    super.key,
    this.controller,
    this.openCollection = false,
  });
  final FootballDocuController? controller;
  final bool openCollection;
  @override
  State<FootballDocuPage> createState() => _FootballDocuPageState();
}

class _FootballDocuPageState extends State<FootballDocuPage> {
  FootballDocuController? _c;
  StreamSubscription<dynamic>? _auth;
  String? _uid;
  String? _loadError;
  int _generation = 0;
  bool _collection = false;
  String _filter = 'all', _theme = 'all', _progress = 'all';
  final _scroll = ScrollController(keepScrollOffset: false);

  Future<void> _startWithEnergy() async {
    final controller = _c;
    final id = controller?.activeId;
    if (controller == null || id == null) return;
    if (widget.controller != null ||
        await StoryEnergyAccess.open(context, 'docu', id)) {
      if (!mounted || _c != controller || controller.activeId != id) return;
      controller.start();
      _top();
    }
  }

  @override
  void initState() {
    super.initState();
    _collection = widget.openCollection;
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
    FootballDocuController? created;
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
      final catalog = await FootballDocuCatalog.load();
      if (!mounted || generation != _generation) return;
      created = FootballDocuController(
        catalog: catalog,
        store: LocalFootballDocuStore(uid),
        gateway: FirebaseFootballDocuGateway(uid),
      );
      // Attach before network sync so the catalog is usable when offline.
      setState(() => _c = created);
      await created.load();
      if (widget.openCollection && mounted && generation == _generation) {
        created.archive();
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadError =
              'Belgesel Arşivi açılamadı. Cihaz kaydını koruyarak yeniden dene.';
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
              'Football Docu-Series',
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
                'Football Docu-Series',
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
                      // Each phase owns its lazy-list layout; a solved task must not reuse
                      // the previous question's retained children or scroll position.
                      key: ValueKey(
                        'docu-scroll-${c.phase}-${c.activeId ?? "archive"}',
                      ),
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
                                accent: p.accent,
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
    'evidence' => Icons.push_pin_outlined,
    'timeline' => Icons.swap_vert,
    'headline' => Icons.fact_check_outlined,
    'turning' => Icons.bolt_outlined,
    _ => Icons.person_search_outlined,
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
    icon: Icons.movie_filter_outlined,
    assetPath: arenaJeAssetForStoryTitle('Football Docu-Series'),
    accent: PitchColors.of(context).accent,
    footer: footer,
  );

  Widget _fileIcon(DocuEpisode d, bool earned) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lime = dark ? PitchColors.lime : p.limeInk;
    return Container(
      width: 50,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: earned
            ? lime.withValues(alpha: dark ? 0.20 : 0.14)
            : (dark
                  ? const Color(0xFF152530).withValues(alpha: 0.85)
                  : p.raised),
        border: Border.all(
          color: earned
              ? lime
              : (dark ? Colors.white.withValues(alpha: 0.16) : p.border),
          width: earned ? 2.0 : 1.2,
        ),
        boxShadow: earned && dark
            ? [
                BoxShadow(
                  color: lime.withValues(alpha: 0.28),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Icon(
        earned ? Icons.verified_rounded : Icons.lock_outline_rounded,
        color: earned ? lime : p.muted,
        size: 24,
      ),
    );
  }

  List<Widget> _archive(FootballDocuController c) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lime = dark ? PitchColors.lime : p.limeInk;
    final activeExtraFilters =
        (_theme != 'all' ? 1 : 0) + (_progress != 'all' ? 1 : 0);
    final visible = c.catalog.episodes.where(
      (d) =>
          (_filter == 'all' || d.chapterId.toString() == _filter) &&
          (_theme == 'all' || d.text('theme') == _theme) &&
          (_progress == 'all' ||
              (_progress == 'done'
                  ? c.files.containsKey(d.id)
                  : !c.files.containsKey(d.id))),
    );

    return [
      _hero(
        'BELGESEL ODASI',
        'Futbolun\nperde arkası.',
        '24 belgesel. 48 araştırma. Kanıtları birleştir, hikâyeyi tamamla.',
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StoryArchiveProgress(
              completed: c.fileCount,
              total: 24,
              label: 'dosya',
              accent: p.accent,
            ),
            const SizedBox(height: 8),
            Text(
              '${c.count} / 48 görev tamamlandı',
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
        'Her görevde ilk başarı: 8 Coin + 20 XP. Her belgeselde iki araştırma, bir hatıra.',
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
            ).textTheme.bodySmall?.copyWith(color: p.accent),
          ),
        ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Belgeseller'),
            selected: !_collection,
            onSelected: (_) => setState(() => _collection = false),
          ),
          ChoiceChip(
            key: const ValueKey('docu-collection'),
            label: const Text('Belgesel Arşivi'),
            selected: _collection,
            onSelected: (_) => setState(() => _collection = true),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final (id, label) in [
            ('all', 'Tüm bölümler'),
            ('1', 'I · Mucize'),
            ('2', 'II · Kırılma'),
            ('3', 'III · Yeniden doğuş'),
          ])
            FilterChip(
              label: Text(label),
              selected: _filter == id,
              onSelected: (_) => setState(() => _filter = id),
            ),
        ],
      ),
      const SizedBox(height: 10),
      StoryGlassPanel(
        padding: EdgeInsets.zero,
        borderRadius: 16,
        showSpecular: false,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 0,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            iconColor: p.accent,
            collapsedIconColor: p.muted,
            leading: Icon(Icons.tune_rounded, size: 20, color: p.accent),
            title: Text(
              activeExtraFilters > 0
                  ? 'Tema ve durum filtreleri ($activeExtraFilters aktif)'
                  : 'Tema ve durum filtreleri',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final theme in [
                      'all',
                      'Mucize',
                      'Kimlik',
                      'Kırılma',
                      'Taraftar',
                      'Yeniden doğuş',
                    ])
                      FilterChip(
                        label: Text(theme == 'all' ? 'Tüm temalar' : theme),
                        selected: _theme == theme,
                        onSelected: (_) => setState(() => _theme = theme),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (id, label) in [
                      ('all', 'Tüm dosyalar'),
                      ('open', 'Devam edenler'),
                      ('done', 'Bitirilenler'),
                    ])
                      FilterChip(
                        label: Text(label),
                        selected: _progress == id,
                        onSelected: (_) => setState(() => _progress = id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      if (visible.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: StoryGlassPanel(
            child: Text(
              'Bu filtrede belgesel bulunmuyor. Başka bir filtre seç.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
          ),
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
                '${c.catalog.episode(c.active!.episodeId).text('club')} · ${c.active!.text('title')}',
            icon: Icons.play_circle_outline,
            accent: lime,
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
        const PitchSectionTitle('Arşiv kilometre taşları'),
        for (final raw in c.catalog.economy['milestones'] as List)
          Builder(
            builder: (context) {
              final m = docuMap(raw);
              final reached = c.fileCount >= (m['count'] as int);
              final settled =
                  docuMap(c.rewards['milestone_${m['count']}'])['settled'] ==
                  true;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StoryGlassPanel(
                  accent: reached ? lime : null,
                  highlighted: reached,
                  padding: const EdgeInsets.all(14),
                  borderRadius: 16,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        reached ? Icons.verified_rounded : Icons.flag_outlined,
                        color: reached ? lime : p.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${m['count']} dosya · +${m['coins']} Coin / +${m['xp']} XP\n${settled ? 'Ödül alındı' : reached ? 'Ödül eşitlemesi bekliyor' : 'Keşfetmeye devam et'}',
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
          key: const ValueKey('docu-archivist'),
          accent: lime,
          highlighted: c.fileCount == 24,
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Row(
            children: [
              Icon(Icons.workspace_premium_rounded, color: lime),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c.fileCount == 24
                      ? 'Belgeselci · 24/24 dosya tamamlandı'
                      : 'Belgeselci · tüm dosyalarla açılır',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      for (final chapter in [1, 2, 3]) ...[
        if (visible.any((d) => d.chapterId == chapter))
          PitchSectionTitle(c.catalog.chapters[chapter - 1]),
        for (final d in visible.where((d) => d.chapterId == chapter))
          Builder(
            builder: (context) {
              final earned = c.files.containsKey(d.id);
              final doneCount = d.taskIds.where(c.results.containsKey).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StoryGlassPanel(
                  key: ValueKey('docu-episode-${d.id}'),
                  accent: earned ? lime : p.accent,
                  highlighted: earned,
                  padding: const EdgeInsets.all(16),
                  onTap: c.busy
                      ? null
                      : () {
                          c.openEpisode(d.id);
                          _top();
                        },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fileIcon(d, earned),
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
                                        color: earned ? lime : p.accent,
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
                        '$doneCount / 2 görev · ${earned ? 'Dosya tamamlandı' : 'Araştırma 1 → Araştırma 2'}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: earned ? lime : p.muted,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      if (_collection && earned) ...[
                        const SizedBox(height: 10),
                        Text(
                          docuMap(c.files[d.id])['story'] as String,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(height: 1.5),
                        ),
                        if (docuMap(c.files[d.id])['earnedAt'] is num)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Tamamlandı: ${_date((docuMap(c.files[d.id])['earnedAt'] as num).toInt())}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: p.muted),
                            ),
                          ),
                        for (final id in d.taskIds)
                          TextButton(
                            onPressed: c.busy ? null : () => _open(id),
                            child: Text(
                              '${c.catalog.byId(id).text('title')} · Kanıt ve kaynaklar',
                            ),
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
                                    ? lime
                                    : p.muted,
                                background: (c.results.containsKey(id)
                                        ? lime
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

  String _date(int milliseconds) {
    final d = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    return '${d.day.toString().padLeft(2, "0")}.${d.month.toString().padLeft(2, "0")}.${d.year}';
  }

  List<Widget> _intro(FootballDocuController c) {
    final t = c.active!, d = c.catalog.episode(t.episodeId);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lime = dark ? PitchColors.lime : p.limeInk;
    return [
      _hero(
        '${d.text('club').toUpperCase()} · ${d.text('period')}',
        d.text('title'),
        d.text('intro'),
      ),
      if (t.stage == 2 && c.results.containsKey(d.taskIds.first)) ...[
        const SizedBox(height: 16),
        StoryGlassPanel(
          accent: p.accent,
          padding: const EdgeInsets.all(16),
          child: Text(
            docuMap(c.results[d.taskIds.first])['interlude']?.toString() ?? '',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(height: 1.55),
          ),
        ),
      ],
      const SizedBox(height: 16),
      Text(
        'İki araştırma, bir belgesel. İlk kanıt ara sahneyi, ikinci kanıt tamamlanmış dosyayı açar.',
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
                    ? lime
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
      const SizedBox(height: 18),
      FilledButton.icon(
        key: const ValueKey('docu-start'),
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

  List<Widget> _task(FootballDocuController c) {
    final t = c.active!, d = c.catalog.episode(t.episodeId);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lime = dark ? PitchColors.lime : p.limeInk;
    final doneCount = d.taskIds.where(c.results.containsKey).length;

    return [
      StoryStageStepper(
        steps: const ['Araştırma 1', 'Araştırma 2'],
        currentIndex: (t.stage - 1).clamp(0, 1),
        completedCount: doneCount,
        accent: p.accent,
      ),
      const SizedBox(height: 12),
      Text(
        '${d.text('club')} · ${d.text('period')}',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: p.accent,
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
            color: lime,
            background: lime.withValues(alpha: 0.14),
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
        accent: p.accent,
        padding: const EdgeInsets.all(18),
        child: Text(
          t.text('prompt'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.4,
          ),
        ),
      ),
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: p.accent,
        padding: const EdgeInsets.all(14),
        borderRadius: 16,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HubIconBox(
              _icon(t.mechanic),
              color: p.accent,
              size: 42,
              background: p.accent.withValues(alpha: 0.14),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                switch (t.mechanic) {
                  'evidence' =>
                    'KANIT PANOSU\nHer belgeyi sorudaki olayla buluştur.',
                  'timeline' =>
                    'KURGU MASASI\nOlayları en eskiden en yeniye diz.',
                  'headline' =>
                    'MANŞET MASASI\nİddianın tamamını doğru ya da yanlış olarak değerlendir.',
                  'turning' =>
                    'KIRILMA ANI\nHikâyeyi değiştiren somut ayrıntıyı bul.',
                  _ => 'PERDE ARKASI\nRol ve dönem ipuçlarından kişiyi bul.',
                },
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.45),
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
        mode: 'football_docu',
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
                key: const ValueKey('docu-hint'),
                onPressed: c.hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Ücretsiz ipucu'),
              ),
              if (c.hintOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StoryGlassPanel(
                    accent: hubAmber(context),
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
                    child: Text(
                      docuMap(c.hints[t.id])['text']?.toString() ?? '',
                    ),
                  ),
                ),
              if (t.interaction != 'boolean' &&
                  !c.hints.containsKey(t.id) &&
                  !c.results.containsKey(t.id))
                TextButton(
                  key: const ValueKey('docu-extra-help'),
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
        key: const ValueKey('docu-submit'),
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

  List<Widget> _choices(FootballDocuController c) {
    final t = c.active!, multiple = t.interaction == 'multi';
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selectedTone = dark ? PitchColors.lime : p.accent;
    return [
      Text(
        multiple
            ? '${t.requiredCount} kart seç · ${c.answers.length}/${t.requiredCount} seçildi'
            : t.interaction == 'boolean'
            ? 'Manşeti doğrula'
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
            final label = o['label'] as String;
            final selected = c.answers.contains(id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                selected: selected,
                button: true,
                child: StoryArchiveEntry(
                  key: ValueKey('option-$id'),
                  title: label,
                  leading: t.mechanic == 'person'
                      ? SizedBox(
                          width: 48,
                          height: 48,
                          child: ClipOval(
                            child: PlayerPortrait(
                              playerId: (o['playerId'] as num?)?.toInt() ?? -1,
                              size: 48,
                              fallback: ColoredBox(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primaryContainer,
                                child: Center(
                                  child: Text(
                                    label
                                        .split(' ')
                                        .map((s) => s.characters.first)
                                        .take(2)
                                        .join(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : null,
                  icon: selected
                      ? (multiple
                            ? Icons.check_box_rounded
                            : Icons.radio_button_checked_rounded)
                      : (multiple
                            ? Icons.check_box_outline_blank_rounded
                            : Icons.radio_button_off_rounded),
                  accent: selected ? selectedTone : p.muted,
                  highlight: selected,
                  trailing: t.mechanic == 'person'
                      ? Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: selected ? selectedTone : p.muted,
                        )
                      : const SizedBox.shrink(),
                  onTap: c.busy ? null : () => c.choose(id),
                ),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _order(FootballDocuController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    return [
      Text(
        'En erken olay üstte. Basılı tutup sürükle veya yukarı/aşağı düğmelerini kullan.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < c.answers.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DragTarget<int>(
            onWillAcceptWithDetails: (details) => !c.busy && details.data != i,
            onAcceptWithDetails: (details) => c.move(details.data, i - details.data),
            builder: (context, candidate, rejected) => LongPressDraggable<int>(
              data: i,
              maxSimultaneousDrags: c.busy ? 0 : 1,
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: 240,
                  child: StoryGlassPanel(
                    accent: PitchColors.lime,
                    highlighted: true,
                    padding: const EdgeInsets.all(14),
                    child: Text(t.optionLabel(c.answers[i])),
                  ),
                ),
              ),
              child: StoryOrderCard(
                key: ValueKey('event-${c.answers[i]}'),
                index: i,
                total: c.answers.length,
                label: t.optionLabel(c.answers[i]),
                upKey: ValueKey('up-$i'),
                downKey: ValueKey('down-$i'),
                showDragHandle: true,
                isDraggingTarget: candidate.isNotEmpty,
                onUp: c.busy ? null : () => c.move(i, -1),
                onDown: c.busy ? null : () => c.move(i, 1),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _matching(FootballDocuController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    return [
      Text(
        'Kartları basılı tutup kanıt alanına sürükle veya Kart seç düğmesini kullan. Aynı kart iki kez kullanılamaz.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in t.options)
            LongPressDraggable<String>(
              data: o['id'] as String,
              maxSimultaneousDrags: c.busy ? 0 : 1,
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: 210,
                  child: StoryGlassPanel(
                    accent: PitchColors.lime,
                    highlighted: true,
                    padding: const EdgeInsets.all(12),
                    child: Text(o['label'] as String),
                  ),
                ),
              ),
              child: Chip(
                avatar: const Icon(Icons.push_pin_outlined, size: 18),
                label: Text(o['label'] as String),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < t.slots.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: DragTarget<String>(
            onWillAcceptWithDetails: (details) =>
                !c.busy && t.optionIds.contains(details.data),
            onAcceptWithDetails: (details) => c.assign(i, details.data),
            builder: (context, candidate, rejected) => StoryGlassPanel(
              accent: candidate.isNotEmpty ? PitchColors.lime : p.accent,
              highlighted: candidate.isNotEmpty || c.answers[i].isNotEmpty,
              padding: const EdgeInsets.all(14),
              borderRadius: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (candidate.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  Text(
                    t.slots[i],
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: p.accent,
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
        ),
    ];
  }

  List<Widget> _result(FootballDocuController c) {
    final t = c.active!, d = c.catalog.episode(t.episodeId);
    final r = docuMap(c.results[t.id]), reward = docuMap(c.rewards[t.id]);
    final filed = c.files.containsKey(d.id);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lime = dark ? PitchColors.lime : p.limeInk;

    return [
      StorySupportPanel(
        mode: 'football_docu',
        targetId: t.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      _hero(
        filed ? 'BELGESEL DOSYASI TAMAMLANDI' : 'ARA SAHNE · İLK KANIT',
        d.text('club'),
        '${d.text('period')} · ${t.text('title')}',
        footer: Text(
          filed
              ? '2 / 2 araştırma · Arşiv kaydı açıldı'
              : '1 / 2 araştırma · Hikâye devam ediyor',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: lime,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(height: 18),
      StoryGlassPanel(
        key: const ValueKey('docu-result'),
        accent: p.accent,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tarihin cevabı',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: p.accent,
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
      const SizedBox(height: 14),
      StoryGlassPanel(
        padding: const EdgeInsets.all(18),
        child: Text(
          r['evidence']?.toString() ?? '',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.55),
        ),
      ),
      if (t.stage == 1 && !filed) ...[
        const SizedBox(height: 14),
        StoryGlassPanel(
          key: const ValueKey('docu-interlude'),
          accent: lime,
          highlighted: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hikâye devam ediyor',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: lime,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                r['interlude']?.toString() ?? '',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.55),
              ),
            ],
          ),
        ),
      ],
      if (filed) ...[
        const SizedBox(height: 14),
        StoryGlassPanel(
          accent: lime,
          highlighted: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fileIcon(d, true),
              const SizedBox(height: 12),
              Text(
                docuMap(c.files[d.id])['story']?.toString() ?? '',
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
        accent: lime,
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
      if (filed) ...[
        const SizedBox(height: 12),
        StoryGlassPanel(
          padding: EdgeInsets.zero,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey('docu-sources-${t.id}'),
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              iconColor: p.accent,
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
                          Uri.parse(docuMap(raw)['url'] as String).host,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          docuMap(raw)['url'] as String,
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                        TextButton(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: docuMap(raw)['url'] as String,
                              ),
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
      ],
      const SizedBox(height: 20),
      if (t.stage == 1 && !filed)
        FilledButton(
          key: const ValueKey('docu-next'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: c.busy ? null : () => _open(d.taskIds.last),
          child: const Text('İkinci araştırmaya geç'),
        ),
      if (filed) ...[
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
          child: const Text('Belgesel Arşivi’ne dön'),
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
