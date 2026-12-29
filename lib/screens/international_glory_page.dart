import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/international_glory_controller.dart';
import '../models/international_match.dart';
import '../models/story_rewards.dart';
import '../services/auth_service.dart';
import '../services/international_glory_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';

class InternationalGloryPage extends StatefulWidget {
  const InternationalGloryPage({
    super.key,
    this.controller,
    this.openAlbum = false,
  });
  final InternationalGloryController? controller;
  final bool openAlbum;
  @override
  State<InternationalGloryPage> createState() => _InternationalGloryPageState();
}

class _InternationalGloryPageState extends State<InternationalGloryPage> {
  InternationalGloryController? _c;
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
        await StoryEnergyAccess.open(context, 'international', id)) {
      if (!mounted || _c != controller || controller.activeId != id) return;
      controller.start();
      _top();
    }
  }

  @override
  void initState() {
    super.initState();
    _collection = widget.openAlbum;
    if (widget.controller != null) {
      _c = widget.controller;
      if (widget.openAlbum) _c!.archive();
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
    InternationalGloryController? created;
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
      final catalog = await InternationalCatalog.load();
      if (!mounted || generation != _generation) return;
      created = InternationalGloryController(
        catalog: catalog,
        store: LocalInternationalStore(uid),
        gateway: FirebaseInternationalGateway(uid),
      );
      // Attach before network sync so the catalog is usable when offline.
      setState(() => _c = created);
      await created.load();
      if (!mounted || generation != _generation) return;
      if (widget.openAlbum) created.archive();
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadError =
              'Ulusların zaferi açılamadı. Cihaz kaydını koruyarak yeniden dene.';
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

  Color _igAccent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF42D9B8)
      : const Color(0xFF0A7A66);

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
              'International Glory',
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
                'International Glory',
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
                      key: const PageStorageKey('ig-scroll'),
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
                                accent: _igAccent(context),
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
    'critical' => Icons.sports_soccer,
    'penalty' => Icons.sports_soccer_outlined,
    'xi' => Icons.groups_outlined,
    'timeline' => Icons.swap_vert,
    _ => Icons.route,
  };

  Widget _hero(
    String eyebrow,
    String title,
    String subtitle, {
    Widget? footer,
    String? badge,
  }) => StoryArchiveHero(
    eyebrow: eyebrow,
    title: title,
    description: subtitle,
    icon: Icons.public,
    assetPath: arenaJeAssetForStoryTitle('International Glory'),
    accent: _igAccent(context),
    badge: badge,
    footer: footer,
  );

  List<Widget> _archive(InternationalGloryController c) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _igAccent(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final visible = c.catalog.matches.where(
      (m) => (_filter == 'all' || m.chapterId.toString() == _filter),
    );
    return [
      _hero(
        'ULUSLARIN ZAFERİ · 1970–2024',
        _collection ? 'Milletler Albümü' : 'Bir ülke. Bir hatıra.',
        _collection
            ? 'Kazandığın hatıralar ve sıradaki koleksiyon hedeflerin.'
            : '${c.catalog.matches.length} karşılaşma. Beş farklı görev. Futbol hafızanı sahaya çıkar.',
        footer: StoryArchiveProgress(
          completed: c.count,
          total: c.catalog.matches.length,
          label: 'hatıra',
          accent: teal,
        ),
      ),
      const SizedBox(height: 16),
      StoryArchiveStats(
        accent: teal,
        items: [
          (Icons.flag_outlined, '${c.catalog.chapters.length} bölüm'),
          (Icons.toll_outlined, '${c.coins} Coin kazanıldı'),
        ],
      ),
      const SizedBox(height: 16),
      StoryArchiveRewards(
        storageId: 'international-rewards',
        summary: 'Her maç · 8 Coin + 20 XP',
        children: [
          const Text(
            'Ödül ilk tamamlamada bir kez verilir. Tekrar oynamak ücretsiz.',
          ),
          const SizedBox(height: 12),
          StoryArchiveStats(
            accent: teal,
            items: [
              for (final m in internationalMilestones)
                (
                  c.count >= m.count
                      ? Icons.check_circle_outline
                      : Icons.flag_outlined,
                  '${m.count} maç · +${m.coins} Coin',
                ),
              (
                (c.expansionFinalEarned || c.count >= c.catalog.matches.length)
                    ? Icons.check_circle_outline
                    : Icons.emoji_events_outlined,
                '${c.catalog.matches.length} maç tam finali: +${c.expansionFinalCoins} Coin · +${c.expansionFinalXp} XP',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${(c.expansionFinalEarned || c.count >= c.catalog.matches.length) ? '✓ ' : ''}'
            '${c.catalog.matches.length} maç tam finali: +${c.expansionFinalCoins} Coin · +${c.expansionFinalXp} XP'
            '${c.expansionFinalEarned ? ' (Kazanıldı)' : ''}',
            key: const ValueKey('international-expansion-final'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
      if (!c.rewardEligible)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Maçlar ücretsiz. Coin ve XP almak için misafir hesabını Google’a bağla.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ),
      if (c.activeId != null && !c.results.containsKey(c.activeId))
        Padding(
          padding: const EdgeInsets.only(top: 12),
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
            label: const Text('Maç arşivi'),
            selected: !_collection,
            onSelected: (_) {
              setState(() => _collection = false);
              _top();
            },
          ),
          ChoiceChip(
            key: const ValueKey('ig-album'),
            label: Text('Milletler Albümü · ${c.count}'),
            selected: _collection,
            onSelected: (_) {
              setState(() => _collection = true);
              _top();
            },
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
            ('1', 'Dünya Kupası'),
            ('2', 'EURO'),
            ('3', 'Kıtalar'),
            ('4', 'Modern Millî Futbol'),
          ])
            FilterChip(
              label: Text(name),
              selected: _filter == id,
              onSelected: (_) => setState(() => _filter = id),
            ),
        ],
      ),
      if (c.pending.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('${c.pending.length} cevap sunucu doğrulaması bekliyor.'),
        ),
      if (_collection) ...[
        for (var ch = 1; ch <= c.catalog.chapters.length; ch++)
          if (_filter == 'all' || _filter == '$ch')
            Builder(
              builder: (context) {
                final chMatches = c.catalog.matches
                    .where((m) => m.chapterId == ch)
                    .toList();
                final chDone = chMatches
                    .where((m) => c.results.containsKey(m.id))
                    .length;
                final complete = chMatches.isNotEmpty && chDone == chMatches.length;
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: StoryGlassPanel(
                    accent: complete ? gold : teal,
                    highlighted: complete,
                    padding: const EdgeInsets.all(14),
                    borderRadius: 16,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        HubIconBox(
                          complete ? Icons.verified_rounded : Icons.lock_outline,
                          color: complete ? gold : teal,
                          size: 40,
                          background: (complete ? gold : teal).withValues(
                            alpha: 0.14,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.catalog.chapters[ch - 1],
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$chDone / ${chMatches.length} hatıra',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: p.muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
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
        if (c.count == c.catalog.matches.length)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: StoryGlassPanel(
              accent: gold,
              highlighted: true,
              child: const Text(
                'Milletler Albümü tamamlandı 🏆',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
      ],
      const SizedBox(height: 18),
      if (visible.isEmpty)
        StoryGlassPanel(
          child: Text(
            'Henüz burada bir hatıra yok. Bir maç seçip ilk kartını aç.',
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
                key: ValueKey('ig-card-${m.id}'),
                title: m.title,
                subtitle:
                    '${m.text('competition')}\n${m.label}${solved ? ' · ${igMap(c.results[m.id])['score']} · Hatıra açık' : ' · Oyna, hatırayı aç'}${_collection && solved ? '\n${igMap(c.results[m.id])['answer']}' : ''}',
                icon: solved ? Icons.verified_rounded : _icon(m.type),
                accent: solved ? gold : teal,
                highlight: true,
                badgeText: solved ? 'HATIRA AÇIK' : m.year,
                onTap: c.busy ? null : () => _open(m.id),
              ),
            );
          },
        ),
    ];
  }

  Widget _matchHeader(InternationalMatch m) => _hero(
    '${m.year} · ${m.text('round').toUpperCase()}',
    m.title,
    '${m.home}\n${m.away}',
    badge: m.text('competition'),
  );

  List<Widget> _intro(InternationalGloryController c) {
    final m = c.active!;
    final p = PitchColors.of(context);
    final teal = _igAccent(context);
    return [
      _matchHeader(m),
      const SizedBox(height: 18),
      StoryGlassPanel(
        accent: teal,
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
        accent: teal,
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
              color: teal,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      const SizedBox(height: 22),
      FilledButton.icon(
        key: const ValueKey('ig-start'),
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
        label: const Text('Karşılaşmaya katıl'),
      ),
    ];
  }

  List<Widget> _task(InternationalGloryController c) {
    final m = c.active!;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _igAccent(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final selectedTone = dark ? PitchColors.lime : teal;

    return [
      Text(
        '${m.year} · ${m.home} – ${m.away}',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: teal,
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
            color: teal,
            background: teal.withValues(alpha: 0.14),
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
      if (m.type == 'critical')
        StoryGlassPanel(
          accent: gold,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubPill(
                'KRİTİK AN',
                icon: Icons.sports_soccer_rounded,
                color: gold,
                background: gold.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 10),
              Text(
                'Bir olay. Bir isim.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Soruda anlatılan futbolcuyu seç.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      if (m.type == 'penalty')
        StoryGlassPanel(
          accent: gold,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubIconBox(
                Icons.sports_soccer_rounded,
                color: gold,
                size: 54,
                background: gold.withValues(alpha: 0.16),
              ),
              const SizedBox(height: 10),
              Text(
                m.text('clock'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      if (m.type == 'score')
        StoryGlassPanel(
          accent: teal,
          highlighted: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              HubPill(
                m.text('clock').toUpperCase(),
                color: teal,
                background: teal.withValues(alpha: 0.14),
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
      ] else if (m.type == 'route')
        ..._route(c)
      else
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
                  child: StoryArchiveEntry(
                    key: ValueKey('option-$id'),
                    title: o['label'] as String,
                    icon: selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    accent: selected ? selectedTone : p.muted,
                    highlight: selected,
                    trailing: const SizedBox.shrink(),
                    onTap: c.busy ? null : () => c.choose(id),
                  ),
                ),
              );
            },
          ),
      const SizedBox(height: 6),
      StorySupportPanel(
        mode: 'international_glory',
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
                key: const ValueKey('ig-hint'),
                onPressed: c.busy ? null : c.hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Ücretsiz ipucu'),
              ),
              if (c.hintOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: StoryGlassPanel(
                    accent: gold,
                    padding: const EdgeInsets.all(12),
                    borderRadius: 12,
                    showSpecular: false,
                    child: Text(m.text('hint')),
                  ),
                ),
              if (c.hints.containsKey(m.id))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: StoryGlassPanel(
                    accent: teal,
                    padding: const EdgeInsets.all(12),
                    borderRadius: 12,
                    showSpecular: false,
                    child: Text(
                      igMap(c.hints[m.id])['text']?.toString() ??
                          'Yardım açıldı.',
                    ),
                  ),
                ),
              if (!c.hints.containsKey(m.id))
                TextButton(
                  onPressed: c.busy
                      ? null
                      : () async {
                          final maxPrice = c.pro ? 0 : 6;
                          final yes = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Ek yardım'),
                              content: Text(
                                maxPrice == 0
                                    ? 'Pro hesabında ücretsiz ek yardımı aç?'
                                    : 'Bu maç için ek yardımı 6 coin karşılığında aç?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Vazgeç'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Aç'),
                                ),
                              ],
                            ),
                          );
                          if (yes == true && mounted && identical(c, _c)) {
                            await c.buyHint(maxPrice: maxPrice);
                          }
                        },
                  child: Text(
                    c.pro ? 'Pro · Ek yardım' : 'Ek yardım · 6 coin',
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const ValueKey('ig-submit'),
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

  List<Widget> _route(InternationalGloryController c) {
    final m = c.active!;
    final p = PitchColors.of(context);
    final teal = _igAccent(context);
    return [
      Text(
        'Rakipleri turlara sürükle veya her turdaki listeden seç.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in m.options)
            LongPressDraggable<String>(
              data: o['id'] as String,
              maxSimultaneousDrags: c.busy ? 0 : 1,
              feedback: Material(
                color: Colors.transparent,
                child: Chip(label: Text(o['label'] as String)),
              ),
              child: Chip(label: Text(o['label'] as String)),
            ),
        ],
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < m.slots.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: DragTarget<String>(
            onWillAcceptWithDetails: (d) =>
                !c.busy && m.optionIds.contains(d.data),
            onAcceptWithDetails: (d) => c.assign(i, d.data),
            builder: (context, candidates, rejected) => StoryGlassPanel(
              accent: candidates.isNotEmpty ? PitchColors.lime : teal,
              highlighted: candidates.isNotEmpty || c.answers[i].isNotEmpty,
              padding: const EdgeInsets.all(14),
              borderRadius: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.slots[i],
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: teal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  DropdownButton<String>(
                    key: ValueKey('route-slot-$i'),
                    isExpanded: true,
                    value: c.answers[i].isEmpty ? null : c.answers[i],
                    hint: const Text('Rakip seç'),
                    items: [
                      for (final o in m.options)
                        DropdownMenuItem(
                          value: o['id'] as String,
                          child: Text(o['label'] as String),
                        ),
                    ],
                    onChanged: c.busy
                        ? null
                        : (id) {
                            if (id != null) c.assign(i, id);
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _pitch(InternationalMatch m) {
    final lineup = igMap(m.data['lineup']);
    final rows = [
      for (final raw in (lineup['rows'] as List).reversed) igStrings(raw),
    ];
    return StoryLineupPitch(clubName: '${lineup['club']}', rows: rows);
  }

  List<Widget> _result(InternationalGloryController c) {
    final m = c.active!, result = igMap(c.results[c.activeId]);
    final reward = igMap(c.rewards[m.id]);
    final penalties = result['penalties'] as List?;
    final aggregate = result['aggregate'] as List?;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _igAccent(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);

    return [
      StorySupportPanel(
        mode: 'international_glory',
        targetId: m.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      _hero(
        'HATIRA #${m.data['number']} · ${m.year}',
        m.title,
        '${m.home}  ${result['score']}  ${m.away}',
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
        key: const ValueKey('ig-result'),
        accent: teal,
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
                color: teal,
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
            Text(
              'Normal süre: ${result['scoreFT']}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (result['scoreET'] != null)
              Text(
                'Uzatma sonu: ${result['scoreET']}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            if (penalties != null)
              Text(
                'Penaltı serisi: ${m.home} ${penalties[0]}–${penalties[1]} ${m.away}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            if (aggregate != null)
              Text(
                'İki maç toplamı: ${m.home} ${aggregate[0]}–${aggregate[1]} ${m.away}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ),
      if ((result['events'] as List? ?? []).isNotEmpty) ...[
        const PitchSectionTitle('Maçın zaman çizelgesi'),
        for (final raw in result['events'] as List)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StoryArchiveEntry(
              title: igMap(raw)['label'] as String,
              subtitle: igMap(raw)['minute'] as String,
              icon: Icons.sports_soccer,
              accent: teal,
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
            key: PageStorageKey('ig-sources-${m.id}'),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            iconColor: teal,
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
                        igMap(raw)['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        igMap(raw)['url'] as String,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: igMap(raw)['url'] as String),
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
        child: const Text('Milletler Albümü’ne dön'),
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
