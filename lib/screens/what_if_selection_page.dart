import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/route_appearance.dart';
import '../controllers/what_if_controller.dart';
import '../models/rewarded_ad_models.dart';
import '../models/what_if.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';

// Preserve the old entry point used by the Story hub.
class LegendsPathPartSelectionPage extends WhatIfPage {
  const LegendsPathPartSelectionPage({super.key});
}

class WhatIfPage extends StatefulWidget {
  const WhatIfPage({super.key, this.controller, this.archive = false});
  final WhatIfController? controller;
  final bool archive;
  @override
  State<WhatIfPage> createState() => _WhatIfPageState();
}

class _WhatIfPageState extends State<WhatIfPage> {
  WhatIfController? c;
  String? loadError;
  int? chapter;
  late bool archive = widget.archive;
  String filter = 'Tümü';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loadError = null);
    try {
      final controller =
          widget.controller ??
          WhatIfController(catalog: await WhatIfCatalog.load());
      if (!mounted) {
        if (widget.controller == null) controller.dispose();
        return;
      }
      c?.removeListener(_changed);
      c = controller;
      c!.addListener(_changed);
      await c!.initialize();
      if (!mounted) return;
      setState(() {});
      unawaited(c!.sync());
    } catch (_) {
      if (mounted) {
        setState(() => loadError = 'Hikâyeler yüklenemedi. Yeniden dene.');
      }
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c?.removeListener(_changed);
    if (widget.controller == null) c?.dispose();
    super.dispose();
  }

  Future<void> _open(WhatIfScenario s) async {
    if (widget.controller == null &&
        !await StoryEnergyAccess.open(context, 'what_if', s.id)) {
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      LinkballRoute(
        builder: (_) => WhatIfPlayPage(controller: c!, scenario: s),
      ),
    );
    if (mounted) unawaited(c!.sync());
  }

  Color _whatIfAccent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF38D9C0)
      : const Color(0xFF0E7C73);

  @override
  Widget build(BuildContext context) {
    final game = c;
    final p = PitchColors.of(context);
    final teal = _whatIfAccent(context);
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
          title: Text(archive ? 'Kader Arşivi' : 'WHAT IF'),
          actions: [
            if (game != null)
              IconButton(
                tooltip: 'Ödülleri eşitle',
                onPressed: game.syncing ? null : game.sync,
                icon: const Icon(Icons.sync),
              ),
          ],
        ),
        body: SafeArea(
          child: loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: StoryGlassPanel(
                      accent: p.error,
                      child: TextButton(
                        onPressed: _load,
                        child: Text(loadError!),
                      ),
                    ),
                  ),
                )
              : game == null || game.loading
              ? const Center(child: CircularProgressIndicator())
              : game.error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: StoryGlassPanel(
                      accent: p.error,
                      child: TextButton(
                        onPressed: game.initialize,
                        child: Text(game.error!),
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    StoryArchiveHero(
                      eyebrow: archive
                          ? 'KADER ARŞİVİ'
                          : 'FUTBOLUN PARALEL EVRENLERİ',
                      title: archive
                          ? 'Her karar bir iz bırakır.'
                          : 'Bir karar.\nBaşka bir futbol tarihi.',
                      description: archive
                          ? '${game.complete}/24 kader kartı · ${game.dual} çift evren'
                          : '24 hikâye · 3 bölüm · Her hikâyede 2 son',
                      icon: Icons.alt_route_rounded,
                      assetPath: arenaJeAssetForStoryTitle('WHAT IF'),
                      accent: teal,
                      footer: StoryArchiveProgress(
                        completed: game.complete,
                        total: 24,
                        label: 'kader kartı',
                        accent: teal,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Hikâyeler'),
                          selected: !archive,
                          onSelected: (_) => setState(() => archive = false),
                        ),
                        ChoiceChip(
                          label: const Text('Kader Arşivi'),
                          selected: archive,
                          onSelected: (_) => setState(() => archive = true),
                        ),
                      ],
                    ),
                    if (!game.accountValid)
                      const _Notice(
                        'Hesap değişti. Bu ekranı kapatıp yeniden aç.',
                      ),
                    if (game.message != null) _Notice(game.message!),
                    if (game.syncing)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (!archive && chapter == null) ...[
                      const PitchSectionTitle('Hangi ihtimali açacaksın?'),
                      for (final ch in game.catalog.chapters)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: StoryArchiveEntry(
                            key: ValueKey('what-if-chapter-${ch['id']}'),
                            title:
                                '${ch['id'].toString().padLeft(2, '0')} · ${ch['title']}',
                            subtitle:
                                '${ch['subtitle']}\n${game.catalog.scenarios.where((s) => s.chapter == ch['id'] && game.ends(s).isNotEmpty).length}/8 hikâye keşfedildi',
                            icon: Icons.alt_route_rounded,
                            accent: teal,
                            highlight: true,
                            onTap: () => setState(
                              () => chapter = ch['id'] as int,
                            ),
                          ),
                        ),
                      const _Notice(
                        'Kararların yanlış sayılmaz. Her yol bir futbol göreviyle açılır; alternatif sonuçlar açıkça kurgu olarak anlatılır.',
                      ),
                    ] else ...[
                      if (!archive)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => chapter = null),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('Bütün bölümler'),
                          ),
                        ),
                      if (!archive) _chapterReward(game, chapter!),
                      if (archive) ...[
                        const PitchSectionTitle('Keşiflerini yeniden oku'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final f in [
                              'Tümü',
                              'Keşfedilen',
                              'Çift evren',
                              'Favoriler',
                            ])
                              FilterChip(
                                label: Text(f),
                                selected: filter == f,
                                onSelected: (_) => setState(() => filter = f),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Kalp: cihaz favorisi · Yıldız: doğrulanmış kartı profil vitrinine ekle (en fazla 3).',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_visible(game).isEmpty)
                        const _Notice(
                          'Bu filtrede henüz kart yok. Bir hikâye seçip ilk sonunu keşfet.',
                        ),
                      for (final s in _visible(game))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _scenario(game, s),
                        ),
                      if (archive)
                        const _Notice(
                          'İlk bitiriş: 10 Coin + 25 XP. Bölüm: 60 Coin + 100 XP. İkinci son kartını çift evrene dönüştürür; tekrar ödeme yapmaz. Rozetlerin profilindeki Rozet Koleksiyonu’na eklenir.',
                        ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  List<WhatIfScenario> _visible(WhatIfController g) => g.catalog.scenarios
      .where(
        (s) =>
            (archive || s.chapter == chapter) &&
            (!archive ||
                switch (filter) {
                  'Keşfedilen' => g.ends(s).isNotEmpty,
                  'Çift evren' => g.ends(s).length == 2,
                  'Favoriler' => g.favorites.contains(s.id),
                  _ => true,
                }),
      )
      .toList();

  Widget _chapterReward(WhatIfController g, int chapter) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final base = rewardMap(g.rewards['chapter__$chapter']);
    final bonus = rewardMap(g.rewards['double__$chapter']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: StoryGlassPanel(
        accent: base['settled'] == true ? gold : _whatIfAccent(context),
        highlighted: base['settled'] == true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              g.catalog.chapters[chapter - 1]['title'] as String,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              base['settled'] == true
                  ? 'Bölüm ödülü hesabına işlendi: 60 Coin + 100 XP'
                  : '8 hikâyenin ilk sonunu keşfet: 60 Coin + 100 XP',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
            if (base['settled'] == true && bonus.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    side: BorderSide(color: gold.withValues(alpha: 0.55)),
                  ),
                  onPressed: g.syncing
                      ? null
                      : () => g.action(
                          'what_if_double',
                          {'chapter': chapter},
                          ad: true,
                        ),
                  icon: Icon(
                    g.pro ? Icons.workspace_premium : Icons.ondemand_video,
                    color: gold,
                  ),
                  label: Text(
                    g.pro ? 'Pro ile +60 Coin' : 'İsteğe bağlı reklam · +60 Coin',
                  ),
                ),
              ),
            if (bonus.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  bonus['settled'] == true
                      ? 'Bölüm bonusu da alındı. XP ikiye katlanmaz.'
                      : 'Bonus hesabına işleniyor; yeniden eşitle.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: gold),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scenario(WhatIfController g, WhatIfScenario s) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _whatIfAccent(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final seen = g.ends(s), started = g.progress(s).isNotEmpty;
    final verified = rewardMap(rewardMap(cloudProgress(g))[s.id]);
    final dual = seen.length == 2;
    return StoryGlassPanel(
      accent: dual ? gold : teal,
      highlighted: dual || started,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${s.year} · ${s.name}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: dual ? gold : teal,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('what-if-favorite-${s.id}'),
                tooltip: g.favorites.contains(s.id)
                    ? 'Favoriden çıkar'
                    : 'Favorilere ekle',
                onPressed: g.busy ? null : () => g.favorite(s),
                icon: Icon(
                  g.favorites.contains(s.id)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: g.favorites.contains(s.id) ? p.error : p.muted,
                ),
              ),
              if (archive && rewardMap(verified['ends']).isNotEmpty)
                IconButton(
                  tooltip: g.showcase.contains(s.id)
                      ? 'Vitrinden çıkar'
                      : 'Profil vitrinine ekle',
                  onPressed: g.syncing ? null : () => _showcase(g, s),
                  icon: Icon(
                    g.showcase.contains(s.id) ? Icons.star : Icons.star_outline,
                    color: g.showcase.contains(s.id) ? gold : p.muted,
                  ),
                ),
            ],
          ),
          Text(
            s.title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                dual ? 'Çift evren' : '${seen.length}/2 son keşfedildi',
                dual ? Icons.auto_awesome : Icons.explore_outlined,
                accent: dual ? gold : teal,
              ),
              _Tag('2–3 dk', Icons.schedule, accent: p.muted),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(
            key: ValueKey('what-if-open-${s.id}'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _open(s),
            child: Text(
              dual
                  ? 'Yeniden oyna / sonları oku'
                  : started
                  ? 'Devam et'
                  : 'Kaderi seç',
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> cloudProgress(WhatIfController g) =>
      rewardMap(g.cloud['progress']);

  void _showcase(WhatIfController g, WhatIfScenario s) {
    final ids = g.showcase;
    if (ids.contains(s.id)) {
      ids.remove(s.id);
    } else if (ids.length < 3) {
      ids.add(s.id);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Önce vitrindeki üç karttan birini çıkar.'),
        ),
      );
      return;
    }
    unawaited(g.action('favorites', {'ids': ids.toList()}));
  }
}

class WhatIfPlayPage extends StatefulWidget {
  const WhatIfPlayPage({
    super.key,
    required this.controller,
    required this.scenario,
  });
  final WhatIfController controller;
  final WhatIfScenario scenario;
  @override
  State<WhatIfPlayPage> createState() => _WhatIfPlayPageState();
}

class _WhatIfPlayPageState extends State<WhatIfPlayPage> {
  WhatIfController get c => widget.controller;
  WhatIfScenario get s => widget.scenario;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    super.dispose();
  }

  Color _teal(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF38D9C0)
      : const Color(0xFF0E7C73);

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _teal(context);
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final phase = c.phase(s), route = c.route(s);
    final locked = c.busy || !c.accountValid;
    final step = switch (phase) {
      'intro' => 0,
      'choice' => 1,
      'task' => 2,
      _ => 3,
    };

    return StadiumBackdrop(
      variant: StadiumBackdropVariant.match,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(s.name),
        ),
        body: SafeArea(
          child: ListView(
            key: PageStorageKey('what-if-${s.id}-$phase'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              StoryStageStepper(
                steps: const ['Tarih', 'Karar', 'Görev', 'Son'],
                currentIndex: step,
                completedCount: step,
                accent: teal,
              ),
              const SizedBox(height: 18),
              if (!c.accountValid)
                const _Notice('Hesap değişti. Ekranı kapatıp yeniden aç.'),
              if (c.message != null) _Notice(c.message!),
              if (phase == 'intro') ...[
                StoryArchiveHero(
                  eyebrow: '${s.year} · KIRILMA ANI',
                  title: s.title,
                  description: 'Gerçek geçmiş. Senin seçeceğin ihtimal.',
                  icon: Icons.alt_route_rounded,
                  assetPath: arenaJeAssetForStoryTitle('WHAT IF'),
                  accent: teal,
                ),
                const SizedBox(height: 18),
                StoryGlassPanel(
                  key: const ValueKey('what-if-intro'),
                  accent: teal,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Tag(
                        'GERÇEK TARİH · BAĞLAM',
                        Icons.history,
                        accent: teal,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.intro,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(height: 1.6),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('what-if-to-choice'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: locked ? null : () => c.setPhase(s, 'choice'),
                  child: const Text('Kaderi seç'),
                ),
                TextButton(
                  onPressed: locked ? null : () => c.setPhase(s, 'choice'),
                  child: const Text('Metni geç'),
                ),
              ],
              if (phase == 'choice') ...[
                Text(
                  'Hangi evreni açalım?',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'İki karar da geçerli. Seçimin, oynayacağın görevi ve okuyacağın sonu belirler.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: p.muted, height: 1.5),
                ),
                const SizedBox(height: 18),
                for (final r in s.routes)
                  Builder(
                    builder: (context) {
                      final routeAccent = r.fiction ? gold : teal;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: StoryGlassPanel(
                          accent: routeAccent,
                          highlighted: true,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: _Tag(
                                  r.fiction
                                      ? 'ALTERNATİF EVREN · KURGU'
                                      : 'GERÇEK ROTA',
                                  r.fiction ? Icons.alt_route : Icons.history,
                                  accent: routeAccent,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                r.label,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.tonal(
                                key: ValueKey('what-if-route-${r.id}'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: locked
                                    ? null
                                    : () => c.selectRoute(s, r.id),
                                child: const Text('Bu yolu oyna'),
                              ),
                              if (c.ends(s).contains(r.id))
                                TextButton(
                                  onPressed: locked
                                      ? null
                                      : () => c.readEnding(s, r.id),
                                  child: const Text(
                                    'Açılmış sonu yeniden oku',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                TextButton(
                  onPressed: locked ? null : () => c.setPhase(s, 'intro'),
                  child: const Text('Arka planı oku'),
                ),
              ],
              if (phase == 'task' && route != null) ..._task(route, locked),
              if (phase == 'result' &&
                  route != null &&
                  c.ends(s).contains(route.id)) ...[
                StorySupportPanel(
                  mode: 'what_if',
                  targetId: route.task.id,
                  resultOnly: true,
                  legacy: const SizedBox.shrink(),
                ),
                StoryArchiveHero(
                  eyebrow: route.fiction
                      ? 'ALTERNATİF SON · KURGU'
                      : 'GERÇEK TARİH · SONUÇ',
                  title: route.label,
                  description:
                      '${c.ends(s).length}/2 son keşfedildi · ${c.ends(s).length == 2 ? 'Çift evren kartı' : 'Kader kartı açıldı'}',
                  icon: route.fiction
                      ? Icons.alt_route_rounded
                      : Icons.history_rounded,
                  assetPath: arenaJeAssetForStoryTitle('WHAT IF'),
                  accent: route.fiction ? gold : teal,
                ),
                const SizedBox(height: 16),
                StoryGlassPanel(
                  key: const ValueKey('what-if-ending'),
                  accent: route.fiction ? gold : teal,
                  highlighted: true,
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    c.ending(route),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(height: 1.6),
                  ),
                ),
                const SizedBox(height: 12),
                StoryGlassPanel(
                  accent: p.limeInk,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Tag(
                        'GÖREVİN GERÇEK CEVABI',
                        Icons.fact_check_outlined,
                        accent: dark ? PitchColors.lime : p.limeInk,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        c.explanation(route),
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(height: 1.55),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _reward(),
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('what-if-other-route'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: locked ? null : () => c.setPhase(s, 'choice'),
                  child: const Text('Diğer evreni keşfet'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Kader Arşivi / hikâyelere dön'),
                ),
                const SizedBox(height: 12),
                // Store expansion separately from the parent ListView's scroll offset.
                StoryGlassPanel(
                  padding: EdgeInsets.zero,
                  child: Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: PageStorageKey(
                        'what-if-sources-${s.id}-${route.id}',
                      ),
                      tilePadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      iconColor: teal,
                      collapsedIconColor: p.muted,
                      title: Text(
                        'Kaynaklar ve kurgu notu',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.note,
                                style: Theme.of(
                                  context,
                                ).textTheme.bodyMedium?.copyWith(height: 1.5),
                              ),
                              const SizedBox(height: 8),
                              for (final source in s.sources)
                                TextButton(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: source['url']!),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Kaynak bağlantısı kopyalandı. Tarayıcıda açabilirsin.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Text(
                                    '${source['label']} · Bağlantıyı kopyala',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _task(WhatIfRoute r, bool locked) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final teal = _teal(context);
    final selectedTone = dark ? PitchColors.lime : teal;
    final t = r.task, selected = c.picked(s);
    final input = {'scenarioId': s.id, 'routeId': r.id};

    return [
      Align(
        alignment: Alignment.centerLeft,
        child: _Tag(t.label, Icons.psychology_outlined, accent: teal),
      ),
      const SizedBox(height: 12),
      StoryGlassPanel(
        accent: teal,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.prompt,
              key: const ValueKey('what-if-prompt'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t.timeline
                  ? 'Olaylara eskiden yeniye dokun. Seçili olaya tekrar dokunarak sıradan çıkar.'
                  : 'Bir cevap seç. Yanlış cevapta tekrar deneyebilirsin.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted, height: 1.45),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      for (final key in c.order(s))
        Builder(
          builder: (context) {
            final isSelected = selected.contains(key);
            final orderIndex = isSelected ? selected.indexOf(key) + 1 : null;
            final fill = isSelected
                ? (dark
                      ? Color.alphaBlend(
                          selectedTone.withValues(alpha: 0.16),
                          PitchColors.vipGlass.withValues(alpha: 0.92),
                        )
                      : p.tint)
                : (dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.86)
                      : p.surface.withValues(alpha: 0.94));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                key: ValueKey('what-if-option-$key'),
                onPressed: locked ? null : () => c.choose(s, key),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: fill,
                  disabledBackgroundColor: fill.withValues(alpha: 0.55),
                  foregroundColor: p.text,
                  side: BorderSide(
                    color: isSelected
                        ? selectedTone
                        : (dark
                              ? Colors.white.withValues(alpha: 0.12)
                              : p.border),
                    width: isSelected ? 1.6 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    if (t.timeline && orderIndex != null)
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selectedTone.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selectedTone.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Text(
                          '$orderIndex',
                          style: TextStyle(
                            color: selectedTone,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      )
                    else
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: isSelected ? selectedTone : p.muted,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${t.timeline && isSelected ? '$orderIndex. ' : ''}${t.options[key]}',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      if (c.feedback != null) _Notice(c.feedback!, accent: hubAmber(context)),
      const SizedBox(height: 6),
      FilledButton(
        key: const ValueKey('what-if-submit'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: locked || selected.length != t.requiredCount
            ? null
            : () async {
                await c.submit(s);
                if (c.phase(s) == 'result') unawaited(c.sync());
              },
        child: const Text('Kontrol et ve sonu aç'),
      ),
      const SizedBox(height: 12),
      StorySupportPanel(
        mode: 'what_if',
        targetId: t.id,
        disabled: locked,
        knownBasic: c.freeHintShown(s) ? t.hint : null,
        legacy: StoryGlassPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!c.freeHintShown(s))
                TextButton.icon(
                  key: const ValueKey('what-if-free-hint'),
                  onPressed: locked ? null : () => c.freeHint(s),
                  icon: const Icon(Icons.lightbulb_outline),
                  label: const Text('İlk ipucu ücretsiz'),
                )
              else
                _Notice(t.hint, accent: hubAmber(context)),
              if (c.hintUnlocked(s) && c.strongHintText(r).isNotEmpty)
                _Notice(c.strongHintText(r), accent: teal)
              else if (c.freeHintShown(s)) ...[
                Text(
                  'Daha güçlü destek isteğe bağlı. Ücretsiz oynayabilir ve tekrar deneyebilirsin.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: c.syncing || locked || !c.linked
                          ? null
                          : () => c.action('what_if_hint', input, ad: true),
                      icon: Icon(
                        c.pro ? Icons.workspace_premium : Icons.ondemand_video,
                      ),
                      label: Text(c.pro ? 'Pro desteği' : 'Reklamla destek'),
                    ),
                    OutlinedButton(
                      onPressed: c.syncing || locked || !c.linked
                          ? null
                          : () => c.action('hint', input),
                      child: const Text('10 Coin ile destek'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      TextButton(
        onPressed: locked ? null : () => c.setPhase(s, 'choice'),
        child: const Text('Karar ekranına dön'),
      ),
    ];
  }

  Widget _reward() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final paid = rewardMap(c.rewards['scenario__${s.id}'])['settled'] == true;
    return StoryGlassPanel(
      accent: gold,
      highlighted: paid,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            paid
                ? '10 Coin + 25 XP hesabına işlendi'
                : c.linked
                ? 'İlk bitiriş ödülü eşitleniyor'
                : 'Bu keşif cihazına kaydedildi',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: paid ? gold : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            c.linked
                ? 'Bu hikâyenin ödülü yalnız bir kez verilir. İkinci son koleksiyonunu tamamlar.'
                : 'Coin, XP ve bulut vitrini için Google hesabına bağlanıp rotayı oyna. Misafir oyunu ücretsizdir.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted, height: 1.5),
          ),
          if (c.linked)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: c.syncing ? null : c.sync,
                child: Text(
                  c.syncing ? 'Eşitleniyor…' : 'Ödülleri yeniden eşitle',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.icon, {this.accent});
  final String text;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = accent ?? p.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: dark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tone.withValues(alpha: dark ? 0.40 : 0.28),
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          Icon(icon, size: 15, color: tone),
          Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: tone,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.accent});
  final String text;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final tone = accent ?? p.accent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: StoryGlassPanel(
        accent: tone,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderRadius: 14,
        showSpecular: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: tone),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
