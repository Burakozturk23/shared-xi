import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/derby_day_controller.dart';
import '../models/derby_task.dart';
import '../services/auth_service.dart';
import '../services/derby_day_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/player_portrait.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';

class DerbyDayPage extends StatefulWidget {
  const DerbyDayPage({
    super.key,
    this.controller,
    this.openCollection = false,
    this.country,
  });
  final DerbyDayController? controller;
  final bool openCollection;
  final String? country;
  @override
  State<DerbyDayPage> createState() => _DerbyDayPageState();
}

class _DerbyDayPageState extends State<DerbyDayPage> {
  DerbyDayController? _c;
  StreamSubscription<dynamic>? _auth;
  String? _uid;
  String? _loadError;
  int _generation = 0;
  bool _collection = false;
  String _country = 'all',
      _club = 'all',
      _progress = 'all',
      _mechanic = 'all',
      _query = '';
  final _search = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);

  Future<void> _startWithEnergy() async {
    final controller = _c;
    final id = controller?.activeId;
    if (controller == null || id == null) return;
    if (widget.controller != null ||
        await StoryEnergyAccess.open(context, 'derby', id)) {
      if (!mounted || _c != controller || controller.activeId != id) return;
      controller.start();
      _top();
    }
  }

  @override
  void initState() {
    super.initState();
    _collection = widget.openCollection;
    _country = widget.country ?? 'all';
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
    DerbyDayController? created;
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
      final catalog = await DerbyDayCatalog.load();
      if (!mounted || generation != _generation) return;
      created = DerbyDayController(
        catalog: catalog,
        store: LocalDerbyDayStore(uid),
        gateway: FirebaseDerbyDayGateway(uid),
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
              'Derbi Pasaportu açılamadı. Cihaz kaydını koruyarak yeniden dene.';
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
    _search.dispose();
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
              'Derby Day',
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
                'Derby Day',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              leading: c.phase == 'archive'
                  ? null
                  : IconButton(
                      tooltip: 'Atlasa dön',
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
                        'derby-scroll-${c.phase}-${c.activeId ?? "archive"}',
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
                                accent: hubAmber(context),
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
    'memory' => Icons.scoreboard_outlined,
    'identity' => Icons.location_on_outlined,
    'timeline' => Icons.swap_vert,
    'two_shirts' => Icons.checkroom,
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
    icon: Icons.stadium_outlined,
    assetPath: arenaJeAssetForStoryTitle('Derby Day'),
    accent: hubAmber(context),
    footer: footer,
  );

  Widget _filter(
    String label,
    String value,
    List<String> values,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('filter-$label-$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: values
        .map(
          (v) => DropdownMenuItem(
            value: v,
            child: Text(
              v == 'all' ? 'Tümü' : v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(),
    onChanged: (v) {
      if (v != null) setState(() => change(v));
    },
  );

  List<Widget> _archive(DerbyDayController c) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final lime = dark ? PitchColors.lime : p.limeInk;
    final clubs = c.catalog.tasks.expand((t) => t.clubs).toSet().toList()
      ..sort();
    final visible = c.catalog.tasks
        .where(
          (t) =>
              (_country == 'all' || t.text('country') == _country) &&
              (_club == 'all' || t.clubs.contains(_club)) &&
              (_mechanic == 'all' || t.label == _mechanic) &&
              (_progress == 'all' ||
                  (_progress == 'Tamamlanan'
                      ? c.stamps.containsKey(t.id)
                      : !c.stamps.containsKey(t.id))) &&
              derbySearch(
                '${t.text('title')} ${t.text('country')} ${t.text('city')} ${t.text('rivalryName')}',
              ).contains(derbySearch(_query)),
        )
        .toList();

    return [
      _hero(
        _collection ? 'DERBİ PASAPORTU' : 'REKABET ATLASI',
        _collection ? 'Her damga,\nbir hikâye.' : 'Bir dünya.\n48 rekabet.',
        '16 ülkeyi keşfet. Şehirleri, formaları ve unutulmaz maçları aynı pasaportta buluştur.',
        footer: StoryArchiveProgress(
          completed: c.stampCount,
          total: 48,
          label: 'damga',
          accent: amber,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        'İlk başarı: 8 Coin + 20 XP. Her rekabet, tek görev ve kalıcı bir pasaport damgası.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
      ),
      if (!c.rewardEligible)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Misafir olarak oynayabilirsin. Ödüllerini almak için bu misafir hesabını Google’a bağla.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: amber),
          ),
        ),
      if (c.pending.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${c.pending.length} cevap doğrulama bekliyor. Bağlantı gelince Eşitle’ye dokun.',
          ),
        ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            key: const ValueKey('derby-atlas'),
            label: const Text('Rekabet Atlası'),
            selected: !_collection,
            onSelected: (_) => setState(() => _collection = false),
          ),
          ChoiceChip(
            key: const ValueKey('derby-collection'),
            label: const Text('Derbi Pasaportu'),
            selected: _collection,
            onSelected: (_) => setState(() => _collection = true),
          ),
        ],
      ),
      if (_collection) ...[
        const PitchSectionTitle('Pasaport rozetleri'),
        for (final raw in c.catalog.economy['milestones'] as List)
          Builder(
            builder: (context) {
              final m = derbyMap(raw);
              final count = m['count'] as int;
              final reached = c.stampCount >= count;
              final settled =
                  derbyMap(c.rewards['milestone_$count'])['settled'] == true;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StoryGlassPanel(
                  key: ValueKey('badge-$count'),
                  accent: reached ? gold : null,
                  highlighted: reached,
                  padding: const EdgeInsets.all(14),
                  borderRadius: 16,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HubIconBox(
                        reached ? Icons.verified_rounded : Icons.lock_outline,
                        color: reached ? gold : p.muted,
                        size: 42,
                        background: (reached ? gold : p.muted).withValues(
                          alpha: 0.14,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m['title']} · $count damga',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '+${m['coins']} Coin / +${m['xp']} XP',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: reached ? gold : p.muted,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                            Text(
                              !reached
                                  ? 'Keşfetmeye devam et'
                                  : settled
                                  ? 'Rozet açıldı · Ödül alındı'
                                  : 'Rozet açıldı · Ödül eşitlemesi bekliyor',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: p.muted),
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
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: amber,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('derby-search'),
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                labelText: 'Kulüp, ülke veya şehir ara',
                prefixIcon: Icon(Icons.search, color: amber),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Aramayı temizle',
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                iconColor: amber,
                collapsedIconColor: p.muted,
                title: Text(
                  'Ülke, kulüp ve ilerleme filtreleri',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                children: [
                  _filter(
                    'Ülke',
                    _country,
                    ['all', ...c.catalog.countries],
                    (v) => _country = v,
                  ),
                  const SizedBox(height: 12),
                  _filter('Kulüp', _club, ['all', ...clubs], (v) => _club = v),
                  const SizedBox(height: 12),
                  _filter(
                    'Görev türü',
                    _mechanic,
                    ['all', ...c.catalog.tasks.map((t) => t.label).toSet()],
                    (v) => _mechanic = v,
                  ),
                  const SizedBox(height: 12),
                  _filter(
                    'İlerleme',
                    _progress,
                    ['all', 'Tamamlanan', 'Keşfedilecek'],
                    (v) => _progress = v,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {
                          _country = _club = _mechanic = _progress = 'all';
                          _query = '';
                        });
                      },
                      child: const Text('Filtreleri temizle'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
      if (c.activeId != null && !c.results.containsKey(c.activeId))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StoryArchiveEntry(
            title: 'Kaldığın yerden',
            subtitle: c.active!.text('title'),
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
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '${visible.length} rekabet',
          key: const ValueKey('derby-visible-count'),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: amber,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      if (visible.isEmpty)
        StoryGlassPanel(
          child: Text(
            'Bu filtrelerde rekabet bulunamadı. Aramayı veya filtreleri değiştir.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
        ),
      for (final country in c.catalog.countries) ...[
        if (visible.any((t) => t.text('country') == country))
          PitchSectionTitle(
            '$country · ${c.catalog.tasks.where((t) => t.text('country') == country && c.stamps.containsKey(t.id)).length}/${c.catalog.tasks.where((t) => t.text('country') == country).length}',
          ),
        for (final t in visible.where((t) => t.text('country') == country))
          Builder(
            builder: (context) {
              final stamped = c.stamps.containsKey(t.id);
              final isNew = t.text('origin') == 'pdf_final';
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StoryGlassPanel(
                  key: ValueKey('rivalry-${t.id}'),
                  accent: stamped ? gold : amber,
                  highlighted: stamped,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            t.id,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: p.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          if (t.text('rivalryName').isNotEmpty)
                            Text(
                              t.text('rivalryName'),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: amber,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          if (isNew)
                            HubPill(
                              'YENİ',
                              color: lime,
                              background: lime.withValues(alpha: 0.16),
                            ),
                          HubPill(
                            stamped ? '✓ DAMGALANDI' : t.label,
                            color: stamped ? gold : p.accent,
                            background: (stamped ? gold : p.accent).withValues(
                              alpha: 0.14,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        t.text('title'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.text('city'),
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: p.muted),
                      ),
                      if (_collection && stamped) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Hatıra: ${derbyMap(c.stamps[t.id])['period']}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          'Damga: ${_date((derbyMap(c.stamps[t.id])['earnedAt'] as num?)?.toInt() ?? 0)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: gold,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: ValueKey('open-${t.id}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          side: BorderSide(
                            color: (stamped ? gold : amber).withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                        onPressed: c.busy ? null : () => _open(t.id),
                        icon: Icon(
                          stamped ? Icons.verified : _icon(t.mechanic),
                          color: stamped ? gold : amber,
                        ),
                        label: Text(
                          stamped ? 'Hatırayı aç' : 'Rekabeti keşfet',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    ];
  }

  String _date(int ms) {
    if (ms <= 0) return 'Eşitleniyor';
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return '${d.day}.${d.month}.${d.year}';
  }

  List<Widget> _intro(DerbyDayController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    final amber = hubAmber(context);
    return [
      _hero(
        '${t.text('country')} · ${t.text('city')}',
        t.text('title'),
        t.text('intro'),
      ),
      const SizedBox(height: 18),
      StoryGlassPanel(
        accent: amber,
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HubIconBox(
              _icon(t.mechanic),
              color: amber,
              size: 46,
              background: amber.withValues(alpha: 0.14),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bir görev, bir pasaport damgası. İsteğe bağlı destek ve sınırsız deneme. İlerleme ve ödül bağlantı olduğunda doğrulanır.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.muted,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        key: const ValueKey('derby-start'),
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
        label: const Text('Derbiye başla'),
      ),
    ];
  }

  Widget _scene(DerbyDayController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final text = Theme.of(context).textTheme;
    Widget caps(String s, Color color) => Text(
      s,
      textAlign: TextAlign.center,
      style: text.labelMedium?.copyWith(
        color: color,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    );

    return StoryGlassPanel(
      key: ValueKey('scene-${t.mechanic}'),
      accent: t.mechanic == 'legend' ? gold : amber,
      highlighted: true,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (t.mechanic == 'memory') ...[
            Center(
              child: HubIconBox(
                Icons.scoreboard_outlined,
                color: amber,
                size: 46,
                background: amber.withValues(alpha: 0.14),
              ),
            ),
            const SizedBox(height: 10),
            caps('MAÇ HAFIZASI', amber),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                c.answers.isEmpty ? '? – ?' : t.optionLabel(c.answers.single),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  color: gold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Skor sırası soruda belirtilmiştir.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted),
            ),
          ] else if (t.mechanic == 'two_shirts') ...[
            caps('KARİYER KARTI', amber),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final club in t.clubs)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 120),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: amber.withValues(alpha: dark ? 0.12 : 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: amber.withValues(alpha: 0.40),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.checkroom, size: 32, color: amber),
                          const SizedBox(height: 6),
                          Text(
                            club,
                            textAlign: TextAlign.center,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'İki forma · Aynı futbolcu',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted),
            ),
          ] else if (t.mechanic == 'legend') ...[
            Center(
              child: Container(
                width: 88,
                height: 88,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: gold.withValues(alpha: dark ? 0.16 : 0.10),
                  border: Border.all(color: gold, width: 2),
                  boxShadow: dark
                      ? [
                          BoxShadow(
                            color: gold.withValues(alpha: 0.36),
                            blurRadius: 18,
                          ),
                        ]
                      : null,
                ),
                child: Icon(Icons.person_outline, size: 52, color: gold),
              ),
            ),
            const SizedBox(height: 14),
            caps('PORTRE HENÜZ GİZLİ', gold),
            const SizedBox(height: 6),
            Text(
              'Tarih, rol ve performans ipuçlarından ismi bul.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted, height: 1.45),
            ),
          ] else if (t.mechanic == 'identity') ...[
            Center(
              child: HubIconBox(
                Icons.location_on_outlined,
                color: amber,
                size: 50,
                background: amber.withValues(alpha: 0.14),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t.text('city'),
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Şehirden, stadyumdan veya gelenekten gelen izi takip et.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted, height: 1.45),
            ),
          ] else ...[
            Center(
              child: HubIconBox(
                Icons.route_outlined,
                color: amber,
                size: 50,
                background: amber.withValues(alpha: 0.14),
              ),
            ),
            const SizedBox(height: 10),
            caps('ZAMAN ÇİZGİSİ', amber),
            const SizedBox(height: 6),
            Text(
              'En eski olaydan en yeniye doğru ilerle.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _task(DerbyDayController c) {
    final t = c.active!;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final selectedTone = dark ? PitchColors.lime : amber;
    return [
      Text(
        t.text('title'),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: amber,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: HubPill(
          t.label,
          icon: _icon(t.mechanic),
          color: p.accent,
          background: p.accent.withValues(alpha: 0.14),
        ),
      ),
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: amber,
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
      _scene(c),
      const SizedBox(height: 16),
      if (t.ordered)
        ..._order(c)
      else ...[
        Text(
          'Bir seçenek seç',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: p.muted),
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
      ],
      const SizedBox(height: 8),
      StorySupportPanel(
        mode: 'derby_day',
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
                key: const ValueKey('derby-hint'),
                onPressed: c.hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Ücretsiz ipucu'),
              ),
              if (c.hintOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StoryGlassPanel(
                    accent: amber,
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
                      derbyMap(c.hints[t.id])['text']?.toString() ?? '',
                    ),
                  ),
                ),
              if (t.interaction != 'boolean' &&
                  !c.hints.containsKey(t.id) &&
                  !c.results.containsKey(t.id))
                TextButton(
                  key: const ValueKey('derby-extra-help'),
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
        key: const ValueKey('derby-submit'),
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

  List<Widget> _order(DerbyDayController c) {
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
            onAcceptWithDetails: (details) =>
                c.move(details.data, i - details.data),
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

  List<Widget> _result(DerbyDayController c) {
    final t = c.active!;
    final r = derbyMap(c.results[t.id]);
    final reward = derbyMap(c.rewards[t.id]);
    final stamp = derbyMap(c.stamps[t.id]);
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;

    return [
      StorySupportPanel(
        mode: 'derby_day',
        targetId: t.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      _hero(
        'PASAPORT DAMGASI AÇILDI',
        t.text('title'),
        '${t.text('country')} · ${t.text('city')}',
        footer: Text(
          '${_date((stamp['earnedAt'] as num?)?.toInt() ?? 0)} · ${c.stampCount}/48',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: gold,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      if (t.mechanic == 'legend') ...[
        const SizedBox(height: 16),
        Center(
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: gold, width: 2),
            ),
            child: PlayerPortrait(
              playerId: (r['playerId'] as num?)?.toInt() ?? -1,
              size: 88,
              fallback: CircleAvatar(
                radius: 44,
                child: Text(
                  (r['answer']?.toString() ?? '?')
                      .split(' ')
                      .where((s) => s.isNotEmpty)
                      .map((s) => s.characters.first)
                      .take(2)
                      .join(),
                ),
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 18),
      StoryGlassPanel(
        key: const ValueKey('derby-result'),
        accent: gold,
        highlighted: true,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified_rounded, size: 30, color: gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    r['period']?.toString() ?? '',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              r['answer']?.toString() ?? '',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              r['evidence']?.toString() ?? '',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: amber,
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
            key: PageStorageKey('derby-sources-${t.id}'),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            iconColor: amber,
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
                        derbyMap(raw)['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        derbyMap(raw)['url'] as String,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: derbyMap(raw)['url'] as String,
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
      const SizedBox(height: 20),
      FilledButton(
        key: const ValueKey('derby-passport'),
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
        child: const Text('Derbi Pasaportu’nu aç'),
      ),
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
      const SizedBox(height: 8),
      TextButton(
        onPressed: c.busy
            ? null
            : () {
                c.archive();
                _top();
                setState(() => _collection = false);
              },
        child: const Text('Atlasa dön'),
      ),
    ];
  }
}
