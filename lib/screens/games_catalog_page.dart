import 'package:flutter/material.dart';

import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../models/mission_models.dart';
import '../online/online_mode_selection_page.dart';
import '../services/search_service.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/empty_state.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_tile.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'progression_center_page.dart';
import 'story_mode_selection_page.dart';

class GamesCatalogPage extends StatefulWidget {
  const GamesCatalogPage({super.key, this.group, this.resources});
  final GameGroup? group;

  /// Daily mission source; the overview hides the mission card without it.
  final HomeResourcesController? resources;

  @override
  State<GamesCatalogPage> createState() => _GamesCatalogPageState();
}

class _GamesCatalogPageState extends State<GamesCatalogPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Wake the game screens' first calls while the player is still choosing.
    WarmUp.functions(WarmUp.menu);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static GameGroup get _storyGroup =>
      GameCatalog.groups.firstWhere((group) => group.title == 'Hikâye');
  static List<GameGroup> get _regularGroups =>
      GameCatalog.groups.where((group) => group.title != 'Hikâye').toList();

  static int _groupCount(GameGroup group) => group.title == 'Hikâye'
      ? storySubModes.length
      : GameCatalog.groupGames(group.title).length;

  static int _modeCount() =>
      GameCatalog.groups.fold(0, (sum, group) => sum + _groupCount(group));

  /// "Featured mode · +rest" so a category tile shows what is inside.
  static String _preview(GameGroup group) {
    final count = _groupCount(group);
    final lead = group.title == 'Hikâye'
        ? storySubModes[storyFeaturedIndex].title
        : _featuredTitles[group.title] ??
              GameCatalog.groupGames(group.title).first.title;
    return count > 1 ? '$lead · +${count - 1}' : lead;
  }

  (Color, Widget) _groupVisual(GameGroup group) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : p.gold;

    switch (group.title) {
      case 'Kadro & Yönetim':
        return (
          gold,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeManagerAsset,
            size: 50,
            accent: gold,
            fallback: _TacticalSquadEmblem(color: gold),
          ),
        );
      case 'Kariyer & Oyuncu':
        return (
          p.accent,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeCareerPuzzleAsset,
            size: 50,
            accent: p.accent,
            fallback: _CareerRadarEmblem(color: p.accent),
          ),
        );
      case 'Harf & Kelime':
        return (
          p.limeInk,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeLetterDuelAsset,
            size: 50,
            accent: p.limeInk,
            fallback: _WordTilesEmblem(color: p.limeInk),
          ),
        );
      case 'Hız & Eşleştirme':
        final amber = hubAmber(context);
        return (
          amber,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeBurstAsset,
            size: 50,
            accent: amber,
            fallback: _PosterBadgeEmblem(
              icon: Icons.bolt_rounded,
              color: amber,
            ),
          ),
        );
      case 'Seçim & Sıralama':
        return (
          p.success,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeModeLotoAsset,
            size: 50,
            accent: p.success,
            fallback: _PosterBadgeEmblem(
              icon: Icons.compare_arrows_rounded,
              color: p.success,
            ),
          ),
        );
      case 'Hikâye':
      default:
        return (
          gold,
          ArenaJeEmblemBadge(
            assetPath: kArenaJeHudCrestAsset,
            size: 54,
            accent: gold,
            fallback: _PosterBadgeEmblem(
              icon: Icons.emoji_events_rounded,
              color: gold,
              size: 52,
            ),
          ),
        );
    }
  }

  Widget _groupTile(GameGroup group) {
    final story = group.title == 'Hikâye';
    final (accent, emblem) = _groupVisual(group);
    return PitchTile(
      title: story ? 'Hikâye Modu' : group.title,
      description: group.subtitle,
      caption: story ? 'Keşfet' : group.caption,
      countLabel: story
          ? '${_groupCount(group)} EFSANE BÖLÜM'
          : '${_groupCount(group)} Mod',
      preview: _preview(group),
      icon: story ? Icons.emoji_events_rounded : group.icon,
      featured: story,
      accentColor: accent,
      emblem: emblem,
      footerColor: story ? null : accent,
      onTap: () => _openGroup(group),
    );
  }

  void _openGroup(GameGroup group) {
    if (group.title != 'Hikâye') {
      Navigator.of(context).push(
        LinkballRoute(
          builder: (_) =>
              GamesCatalogPage(group: group, resources: widget.resources),
        ),
      );
      return;
    }
    final story = GameCatalog.games.firstWhere(
      (game) => game.category == 'Hikâye',
    );
    // Same entry (music, preparation), with the economy in its app bar.
    GameLauncher.open(
      context,
      widget.resources == null
          ? story
          : GameEntry(
              title: story.title,
              subtitle: story.subtitle,
              icon: story.icon,
              page: StoryModeSelectionPage(resources: widget.resources),
              category: story.category,
              requiresRepository: story.requiresRepository,
              modern: story.modern,
              music: story.music,
            ),
    );
  }

  /// Coins and energy in a pushed page's app bar, as in the shell.
  List<Widget> _economyActions() => [
    if (widget.resources case final resources?)
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: HubEconomyPills.live(context, resources),
            ),
          ),
        ),
      ),
  ];

  /// "All" plus one shortcut chip per category, under the search field.
  Widget _categoryChips() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            key: const ValueKey('games-chip-all'),
            label: Text(
              'Tümü (${_modeCount()})',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: PitchColors.onAction,
                fontWeight: FontWeight.w800,
              ),
            ),
            selected: true,
            showCheckmark: false,
            selectedColor: PitchColors.lime,
            shape: const StadiumBorder(),
            side: BorderSide(
              color: PitchColors.lime.withValues(alpha: dark ? 0.85 : 0.9),
              width: 1.2,
            ),
            onSelected: (_) {},
          ),
          for (final group in GameCatalog.groups) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('games-chip-${group.title}'),
              label: Text(
                group.title,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: p.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              selected: false,
              showCheckmark: false,
              shape: const StadiumBorder(),
              backgroundColor: dark
                  ? const Color(0xFF0F1D26).withValues(alpha: 0.86)
                  : p.surface.withValues(alpha: 0.94),
              side: BorderSide(
                color: dark
                    ? p.accent.withValues(alpha: 0.24)
                    : p.border,
              ),
              onSelected: (_) => _openGroup(group),
            ),
          ],
        ],
      ),
    );
  }

  InputDecoration _searchDecoration(String hint, PitchColors p) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(16);
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: dark
          ? const Color(0xFF0F1D26).withValues(alpha: 0.86)
          : p.surface.withValues(alpha: 0.95),
      prefixIcon: Icon(Icons.search_rounded, color: p.accent),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
          width: 1.05,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: p.accent.withValues(alpha: dark ? 0.85 : 0.72),
          width: 1.5,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
        ),
      ),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Aramayı temizle',
              onPressed: () => setState(_search.clear),
              icon: const Icon(Icons.close_rounded),
            ),
    );
  }

  /// Category page: intro, search, one featured game and the remaining list.
  Widget _groupPage(GameGroup group) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final games = GameCatalog.groupGames(group.title);
    final query = _search.text.trim();
    final featured = games.firstWhere(
      (game) => game.title == _featuredTitles[group.title],
      orElse: () => games.first,
    );
    final others = games.where((game) => game != featured).toList();
    final filtered = games
        .where(
          (game) =>
              SearchService.contains('${game.title} ${game.subtitle}', query),
        )
        .toList();
    final scaler = MediaQuery.textScalerOf(context);
    return StadiumBackdrop(
      imageOpacity: 0.35,
      showPitchLines: false,
      variant: StadiumBackdropVariant.hub,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: scaler.scale(16) > 24 ? 96 : 64,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              group.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          actions: _economyActions(),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(
              height: 1,
              thickness: 1,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.08)
                  : p.border.withValues(alpha: 0.6),
            ),
          ),
        ),
        body: GameContent(
          child: SizedBox.expand(
            child: SingleChildScrollView(
              key: PageStorageKey('games-${group.title}'),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(group.subtitle, style: text.headlineSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      HubPill(
                        '${games.length} MOD',
                        color: p.accent,
                        background: p.tint,
                        dot: true,
                      ),
                      Text(
                        '${games.length} oyun seni bekliyor.',
                        style: text.bodyMedium?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: _searchDecoration(
                      '${group.title} modlarında ara',
                      p,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (query.isNotEmpty) ...[
                    if (filtered.isEmpty)
                      EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Oyun bulunamadı',
                        message: 'Başka bir oyun adı deneyebilirsin.',
                        actionLabel: 'Aramayı temizle',
                        onAction: () => setState(_search.clear),
                      ),
                    for (final game in filtered) ...[
                      _ModeRow(game: game, tag: _modeTags[game.title]),
                      const SizedBox(height: 12),
                    ],
                  ] else ...[
                    _FeaturedGame(
                      game: featured,
                      tag: _modeTags[featured.title],
                      daily: _dailyFeatured.contains(featured.title),
                    ),
                    if (others.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 24, bottom: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'TÜM ${upperTr(group.title)} MODLARI',
                                style: hubCaps(context),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${others.length} DİĞER MOD',
                              style: hubCaps(context),
                            ),
                          ],
                        ),
                      ),
                      for (final game in others) ...[
                        _ModeRow(game: game, tag: _modeTags[game.title]),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gameRow(GameEntry game) {
    final p = PitchColors.of(context);
    return PitchRow(
      title: game.title,
      subtitle: game.subtitle,
      icon: game.icon,
      leading: ArenaJeModeIcon(
        assetPath: arenaJeAssetForGameTitle(game.title),
        fallbackIcon: game.icon,
        accent: p.accent,
        size: 48,
      ),
      highlight: true,
      onTap: () => GameLauncher.open(context, game),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    if (group?.title == 'Hikâye') {
      return StoryModeSelectionPage(resources: widget.resources);
    }
    if (group != null) return _groupPage(group);
    final p = PitchColors.of(context);
    final query = _search.text.trim();
    final filtered = GameCatalog.games
        .where(
          (game) => SearchService.contains(
            '${game.title} ${game.subtitle} ${game.category} '
            '${game == GameCatalog.vsBot ? GameCatalog.vsBotLabel : ''}',
            query,
          ),
        )
        .toList();
    final overview = query.isEmpty;
    return CustomScrollView(
      key: const PageStorageKey('games-all'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: _searchDecoration(
                    'Oyun veya mod ara (örn. Kadro, Transfer)',
                    p,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        if (overview)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _categoryChips(),
                  const SizedBox(height: 16),
                  _OnlineArenaQuickCard(
                    onTap: () => Navigator.of(context).push(
                      LinkballRoute(
                        modern: true,
                        builder: (_) =>
                            const OnlineModeSelectionPage(ranked: true),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _BotQuickMatch(
                    onTap: () => GameLauncher.open(context, GameCatalog.vsBot),
                  ),
                  HubSectionHeader(
                    'Katalog & Modlar',
                    icon: Icons.sports_soccer_rounded,
                    iconColor: p.limeInk,
                    trailing: HubPill(
                      '${GameCatalog.groups.length} KATEGORİ',
                      color: p.accent,
                      background: p.tint,
                    ),
                  ),
                  Text(
                    '${_modeCount()} mod · ${storySubModes.length} hikâye dahil',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Pairs in the grid; an odd last category takes the full
                  // width, and the story hero closes the catalog.
                  PitchTileGrid(
                    children: [
                      for (final group in _regularGroups.take(
                        _regularGroups.length ~/ 2 * 2,
                      ))
                        _groupTile(group),
                    ],
                  ),
                  if (_regularGroups.length.isOdd) ...[
                    const SizedBox(height: 16),
                    // PitchTile spaces its footer with a Spacer.
                    IntrinsicHeight(
                      child: _groupTile(_regularGroups.last),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _groupTile(_storyGroup),
                  if (widget.resources case final resources?)
                    ListenableBuilder(
                      listenable: resources,
                      builder: (context, _) => switch (resources.missions) {
                        final m? => Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: _MissionCard(
                            missions: m,
                            onTap: () => Navigator.of(context).push(
                              LinkballRoute(
                                builder: (_) => const ProgressionCenterPage(),
                              ),
                            ),
                          ),
                        ),
                        null => const SizedBox.shrink(),
                      },
                    ),
                ],
              ),
            ),
          )
        else if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Oyun bulunamadı',
              message: 'Başka bir oyun adı deneyebilirsin.',
              actionLabel: 'Aramayı temizle',
              onAction: () => setState(_search.clear),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (_, index) => _gameRow(filtered[index]),
            ),
          ),
      ],
    );
  }
}

/// Today's server missions: claimed rewards against the daily limit.
class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.missions, required this.onTap});
  final MissionProfile missions;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final gold = hubAmber(context);
    final ready = missions.readyDailyCoins;
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 20,
            borderColor: p.gold.withValues(alpha: dark ? 0.42 : 0.30),
            child: Row(
              children: [
                HubIconBox(
                  Icons.military_tech_outlined,
                  color: gold,
                  background: gold.withValues(alpha: .14),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Günlük görevler', style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        ready > 0
                            ? '${groupedNumber(ready)} coin toplanmayı bekliyor'
                            : 'Modları oyna, Link Coin kazan',
                        style: text.bodySmall?.copyWith(
                          color: ready > 0 ? gold : p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                HubPill(
                  '${missions.dailyCompletedCount}/${missions.dailyClaimLimit}',
                  color: p.limeInk,
                  background: p.limeTint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OnlineArenaQuickCard extends StatelessWidget {
  const _OnlineArenaQuickCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final gold = dark ? PitchColors.goldBright : p.gold;

    return Container(
      key: const ValueKey('games-online-arena-card'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: gold.withValues(alpha: dark ? 0.56 : 0.42),
          width: 1.4,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  const Color(0xFF1A262C).withValues(alpha: 0.90),
                  const Color(0xFF101C24).withValues(alpha: 0.88),
                ]
              : [p.goldSoft.withValues(alpha: 0.55), p.surface.withValues(alpha: 0.95)],
        ),
        boxShadow: [
          BoxShadow(
            color: p.gold.withValues(alpha: dark ? 0.18 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.85, -0.9),
                          radius: 1.15,
                          colors: [
                            gold.withValues(alpha: dark ? 0.22 : 0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 1.6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            gold.withValues(alpha: dark ? 0.78 : 0.52),
                            p.accent.withValues(alpha: dark ? 0.72 : 0.44),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ArenaJeEmblemBadge(
                            assetPath: kArenaJeModeDuelAsset,
                            size: 52,
                            accent: gold,
                            fallback: _PosterBadgeEmblem(
                              icon: Icons.public_rounded,
                              color: gold,
                              size: 48,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Online 1v1 Arena',
                                      style: text.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    HubPill(
                                      '15 MOD',
                                      color: gold,
                                      background: p.goldSoft,
                                      dot: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Dereceli 1v1 veya arkadaşlarınla özel oda — 15 modun tamamı tek yerde.',
                                  style: text.bodySmall?.copyWith(
                                    color: p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      MatchdayActionButton(
                        label: "Online Arena'ya Gir",
                        leadingIcon: Icons.public_rounded,
                        onPressed: onTap,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BotQuickMatch extends StatelessWidget {
  const _BotQuickMatch({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final modes = GameCatalog.vsBot.subtitle.split(' · ');

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: p.accent.withValues(alpha: dark ? 0.58 : 0.40),
          width: 1.4,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  const Color(0xFF142830).withValues(alpha: 0.90),
                  const Color(0xFF111D24).withValues(alpha: 0.88),
                ]
              : [p.tint, p.surface.withValues(alpha: 0.95)],
        ),
        boxShadow: [
          BoxShadow(
            color: p.accent.withValues(alpha: dark ? 0.18 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.7, -0.9),
                          radius: 1.15,
                          colors: [
                            p.accent.withValues(alpha: dark ? 0.22 : 0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 1.6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            p.accent.withValues(alpha: dark ? 0.72 : 0.44),
                            PitchColors.goldBright.withValues(
                              alpha: dark ? 0.50 : 0.32,
                            ),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ArenaJeEmblemBadge(
                            assetPath: kArenaJeModeDuelAsset,
                            size: 56,
                            accent: p.accent,
                            fallback: _PosterBadgeEmblem(
                              icon: GameCatalog.vsBot.icon,
                              color: p.accent,
                              size: 52,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment:
                                      WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      GameCatalog.vsBotLabel,
                                      style: text.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    HubPill(
                                      'SOLO',
                                      color: p.accent,
                                      background: p.tint,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Kendi hızında antrenman yap. Yapay zekâ '
                                  'rakibine karşı ${modes.length} farklı mod.',
                                  style: text.bodySmall?.copyWith(
                                    color: p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ExcludeSemantics(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final mode in modes)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: dark
                                      ? const Color(
                                          0xFF0F1D26,
                                        ).withValues(alpha: 0.84)
                                      : p.surface.withValues(alpha: 0.90),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: dark
                                        ? p.accent.withValues(alpha: 0.30)
                                        : p.border,
                                  ),
                                ),
                                child: Text(
                                  mode,
                                  style: text.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      MatchdayActionButton(
                        label: 'Bota karşı oyna',
                        leadingIcon: Icons.play_arrow_rounded,
                        onPressed: onTap,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Genre labels shown next to each mode; they describe, never score.
const _modeTags = <String, String>{
  'Club Manager': 'STRATEJİ',
  'Squad Challenge': 'GÜNLÜK GÖREV',
  'Kadro Kasası': 'BULMACA',
  'Harf 11': 'HARF',
  'Career Puzzle': 'ZAMAN ÇİZGİSİ',
  'Transfer Detective': 'DEDEKTİF',
  'Gizemli Futbolcu': 'BULMACA',
  'Kariyer Zinciri': 'ZİNCİR',
  'Sahte Kulüp': 'HAFIZA',
  'Futbol Lingo': 'GÜNÜN KELİMESİ',
  'Passaparola': 'ALFABE',
  'Anagram': 'HARF KARIŞTIRMA',
  'Harf Düellosu': '1V1 DÜELLO',
  'Açık Artırma': '1V1 TRANSFER',
  'Burst': 'HIZ',
  'Pyramid': 'ZİNCİR',
  'Matching': 'EŞLEŞTİRME',
  'O mu Bu mu?': 'TERCİH',
  'Higher or Lower': 'İSTATİSTİK',
  'Blind Ranking': 'SIRALAMA',
};

/// Featured game per category; falls back to the first entry.
const _featuredTitles = <String, String>{
  'Kadro & Yönetim': 'Club Manager',
  'Kariyer & Oyuncu': 'Transfer Detective',
  'Harf & Kelime': 'Futbol Lingo',
  'Hız & Eşleştirme': 'Burst',
  'Seçim & Sıralama': 'O mu Bu mu?',
};

/// Featured modes with one shared word a day, renewed at 00:00 Türkiye time.
const _dailyFeatured = {'Futbol Lingo'};

class _FeaturedGame extends StatelessWidget {
  const _FeaturedGame({required this.game, this.tag, this.daily = false});
  final GameEntry game;
  final String? tag;

  /// Shows the countdown to the next daily round.
  final bool daily;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final parts = game.subtitle.split(' · ');
    void open() => GameLauncher.open(context, game);
    return MatchdayGlassCard(
      padding: const EdgeInsets.all(20),
      borderRadius: 24,
      borderColor: p.accent.withValues(alpha: dark ? 0.56 : 0.40),
      glowColor: p.accent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                HubPill(
                  tag == null ? 'ÖNE ÇIKAN' : 'ÖNE ÇIKAN • $tag',
                  color: p.accent,
                  background: p.tint,
                  dot: true,
                ),
                if (daily)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('YENİ TUR', style: hubCaps(context, color: p.accent)),
                      const SizedBox(width: 6),
                      const DailyResetCountdown(),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                ArenaJeModeIcon(
                  assetPath: arenaJeAssetForGameTitle(game.title),
                  fallbackIcon: game.icon,
                  accent: p.accent,
                  size: 56,
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(game.title, style: text.headlineSmall)),
              ],
            ),
            const SizedBox(height: 12),
            if (parts.length > 1)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final part in parts)
                    HubPill(
                      part,
                      color: p.text,
                      background: p.surface.withValues(
                        alpha: dark ? 0.72 : 0.90,
                      ),
                    ),
                ],
              )
            else
              Text(
                game.subtitle,
                style: text.bodyMedium?.copyWith(color: p.muted),
              ),
            const SizedBox(height: 16),
            MatchdayActionButton(
              label: 'Hemen Oyna',
              leadingIcon: Icons.play_arrow_rounded,
              onPressed: open,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeRow extends StatelessWidget {
  const _ModeRow({required this.game, this.tag});
  final GameEntry game;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    void open() => GameLauncher.open(context, game);
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: open,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 20,
            child: Row(
              children: [
                ArenaJeModeIcon(
                  assetPath: arenaJeAssetForGameTitle(game.title),
                  fallbackIcon: game.icon,
                  accent: p.accent,
                  size: 48,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The genre sits above the title so long and short titles
                      // line up the same way.
                      if (tag != null) ...[
                        Text(tag!, style: hubCaps(context, color: p.accent)),
                        const SizedBox(height: 2),
                      ],
                      Text(game.title, style: text.titleSmall),
                      const SizedBox(height: 4),
                      Text(
                        game.subtitle,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: HubCompactAction(
                    label: 'Oyna',
                    icon: Icons.chevron_right_rounded,
                    outlined: true,
                    onPressed: open,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PosterBadgeEmblem extends StatelessWidget {
  const _PosterBadgeEmblem({
    required this.icon,
    required this.color,
    this.size = 46,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.30),
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.32),
              color.withValues(alpha: 0.08),
            ],
          ),
          border: Border.all(
            color: color.withValues(alpha: 0.52),
            width: 1.2,
          ),
        ),
        child: Icon(icon, size: size * 0.52, color: color),
      ),
    );
  }
}

class _TacticalSquadEmblem extends StatelessWidget {
  const _TacticalSquadEmblem({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 46,
        height: 46,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _PosterBadgeEmblem(icon: Icons.groups_rounded, color: color),
            Positioned(
              right: 5,
              top: 5,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniDot(color: color),
                  const SizedBox(width: 2),
                  _MiniDot(color: color),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CareerRadarEmblem extends StatelessWidget {
  const _CareerRadarEmblem({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.28),
              color.withValues(alpha: 0.07),
            ],
          ),
          border: Border.all(color: color.withValues(alpha: 0.50), width: 1.2),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
            ),
            Icon(Icons.route_rounded, size: 22, color: color),
          ],
        ),
      ),
    );
  }
}

class _WordTilesEmblem extends StatelessWidget {
  const _WordTilesEmblem({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 46,
        height: 46,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _EmblemTile(
                  letter: 'A',
                  bg: PitchColors.lime,
                  fg: PitchColors.onAction,
                ),
                const SizedBox(width: 3),
                _EmblemTile(
                  letter: 'B',
                  bg: color.withValues(alpha: 0.22),
                  fg: color,
                ),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _EmblemTile(
                  letter: 'C',
                  bg: p.raised,
                  fg: p.muted,
                  border: p.border,
                ),
                const SizedBox(width: 3),
                _EmblemTile(
                  letter: 'D',
                  bg: p.gold.withValues(alpha: 0.25),
                  fg: p.gold,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmblemTile extends StatelessWidget {
  const _EmblemTile({
    required this.letter,
    required this.bg,
    required this.fg,
    this.border,
  });

  final String letter;
  final Color bg;
  final Color fg;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: border == null ? null : Border.all(color: border!),
      ),
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          height: 1,
        ),
      ),
    );
  }
}

class _MiniDot extends StatelessWidget {
  const _MiniDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 4,
    height: 4,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
