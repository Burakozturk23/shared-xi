import 'package:flutter/material.dart';
import '../services/story_counts.dart';
import '../app/game_audio.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../services/search_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/empty_state.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import 'story_collections_page.dart';
import 'player_journey_chapter_list_page.dart';
import 'derby_day_country_page.dart';
import 'ucl_moments_page.dart';
import 'turkish_nostalgia_page.dart';
import 'international_glory_page.dart';
import 'dynasties_page.dart';
import 'football_docu_series_part_selection_page.dart';
import 'what_if_selection_page.dart';

class StorySubMode {
  final String title;
  final String subtitle;
  final IconData icon;

  const StorySubMode({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

const List<StorySubMode> storySubModes = [
  StorySubMode(
    title: 'Player Journey',
    subtitle: 'Bir oyuncunun kariyer yolculuğunu yaşa',
    icon: Icons.route,
  ),
  StorySubMode(
    title: 'WHAT IF',
    subtitle: 'Futbol tarihinin en büyük "Ya şöyle olsaydı?" kırılma anları',
    icon: Icons.swap_horizontal_circle_sharp,
  ),
  StorySubMode(
    title: 'UCL Moments',
    subtitle: 'Şampiyonlar Ligi\'nin unutulmaz anları',
    icon: Icons.stars,
  ),
  StorySubMode(
    title: 'Türk Futbolu: Nostalji',
    subtitle: '15 dönem · 30 görev · Nostalji Albümü',
    icon: Icons.history_edu,
  ),
  StorySubMode(
    title: 'International Glory',
    subtitle: '44 maç · 4 bölüm · Milletler Albümü',
    icon: Icons.public,
  ),
  StorySubMode(
    title: 'Dynasties',
    subtitle: '19 hanedanlık · 38 görev · Hanedanlıklar Atlası',
    icon: Icons.castle,
  ),
  StorySubMode(
    title: 'Football Docu-Series',
    subtitle: '24 belgesel · 48 görev · Belgesel Arşivi',
    icon: Icons.movie_creation,
  ),
  StorySubMode(
    title: 'Derby Day',
    subtitle: '48 rekabet · 16 ülke · Derbi Pasaportu',
    icon: Icons.public,
  ),
];

/// UCL Moments leads the story page; the rest follow in catalog order.
const storyFeaturedIndex = 2;

class StoryModeSelectionPage extends StatefulWidget {
  const StoryModeSelectionPage({super.key, this.resources});

  /// Shows coins and energy in the app bar, as the shell does.
  final HomeResourcesController? resources;

  @override
  State<StoryModeSelectionPage> createState() => _StoryModeSelectionPageState();
}

class _StoryModeSelectionPageState extends State<StoryModeSelectionPage> {
  static const _pages = <Widget>[
    PlayerJourneyChapterListPage(),
    LegendsPathPartSelectionPage(),
    UclMomentsPage(),
    TurkishNostalgiaPage(),
    InternationalGloryPage(),
    DynastiesPage(),
    FootballDocuSeriesPartSelectionPage(),
    DerbyDayCountryPage(),
  ];

  static const _searchAliases = <String, String>{
    'Player Journey': 'Oyuncu Yolculuğu',
    'WHAT IF': 'Ya Şöyle Olsaydı Alternatif Tarih',
    'UCL Moments': 'Şampiyonlar Ligi Avrupa Geceleri',
    'Türk Futbolu: Nostalji': 'Türkiye Nostaljisi',
    'International Glory': 'Uluslararası Zafer Millî Takım',
    'Dynasties': 'Hanedanlar Hanedanlıklar',
    'Football Docu-Series': 'Futbol Belgeseli Belgesel',
    'Derby Day': 'Derbi Günü Derbi',
  };

  static const _featured = storyFeaturedIndex;
  final _search = TextEditingController();
  final StoryCounts _counts = StoryCounts.current;

  /// The catalog-derived line, or the mode's own subtitle.
  String _subtitle(int i) =>
      _counts.subtitleFor(storySubModes[i].title) ?? storySubModes[i].subtitle;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(int i) => GameLauncher.open(
    context,
    GameEntry(
      title: storySubModes[i].title,
      subtitle: _subtitle(i),
      icon: storySubModes[i].icon,
      page: _pages[i],
      // Story modes own their bundled catalogs; they need no player DB warm-up.
      requiresRepository: false,
      modern: true,
      music: MusicTrack.story,
    ),
  );

  Widget _row(int i) {
    final amber = hubAmber(context);
    final mode = storySubModes[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StoryArchiveEntry(
        key: ValueKey('story-mode-$i'),
        title: mode.title,
        subtitle: _subtitle(i),
        icon: mode.icon,
        accent: amber,
        highlight: true,
        leading: ArenaJeModeIcon(
          assetPath: arenaJeAssetForStoryTitle(mode.title),
          fallbackIcon: mode.icon,
          accent: amber,
          size: 48,
          fallback: HubIconBox(
            mode.icon,
            color: amber,
            background: amber.withValues(alpha: .12),
          ),
        ),
        onTap: () => _open(i),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final query = _search.text.trim();
    final matches = [
      for (var i = 0; i < storySubModes.length; i++)
        if (SearchService.contains(
          '${storySubModes[i].title} ${_subtitle(i)} ${_searchAliases[storySubModes[i].title] ?? ''}',
          query,
        ))
          i,
    ];
    final featured = storySubModes[_featured];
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
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Hikâye Modu',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          actions: [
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
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Futbolun hikâyelerine katıl.',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    HubPill(
                      '${storySubModes.length} HİKÂYE',
                      color: amber,
                      background: amber.withValues(alpha: .14),
                      dot: true,
                    ),
                    Text(
                      'Bir yolculuk seç. Sahadaki izleri takip et.',
                      style: text.bodyMedium?.copyWith(color: p.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Hikâyelerde ara',
                    prefixIcon: Icon(Icons.search_rounded, color: amber),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Aramayı temizle',
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    filled: true,
                    fillColor: dark
                        ? PitchColors.vipGlass.withValues(alpha: 0.86)
                        : p.surface.withValues(alpha: 0.94),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: dark
                            ? Colors.white.withValues(alpha: 0.12)
                            : p.border,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: amber, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (query.isNotEmpty) ...[
                  if (matches.isEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Hikâye bulunamadı',
                      message: 'Başka bir kelime deneyebilirsin.',
                      actionLabel: 'Aramayı temizle',
                      onAction: () => setState(_search.clear),
                    ),
                  for (final i in matches) _row(i),
                ] else ...[
                  HubHeroCard(
                    onTap: () => _open(_featured),
                    accent: amber,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ArenaJeModeIcon(
                              assetPath: arenaJeAssetForStoryTitle(
                                featured.title,
                              ),
                              fallbackIcon: featured.icon,
                              accent: amber,
                              size: 60,
                              fallback: HubIconBox(
                                featured.icon,
                                size: 54,
                                color: amber,
                                background: amber.withValues(alpha: .12),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  HubPill(
                                    'ÖNE ÇIKAN',
                                    color: amber,
                                    background: amber.withValues(alpha: .14),
                                    dot: true,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    featured.title,
                                    style: text.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _subtitle(_featured),
                          style: text.bodyMedium?.copyWith(
                            color: p.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        MatchdayActionButton(
                          key: const ValueKey('story-mode-$_featured'),
                          label: 'Hikâyeye Başla',
                          leadingIcon: Icons.play_arrow_rounded,
                          onPressed: () => _open(_featured),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  StoryGlassPanel(
                    accent: gold,
                    highlighted: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 15,
                    ),
                    borderRadius: 18,
                    onTap: () => Navigator.of(context).push(
                      LinkballRoute(
                        builder: (_) => const StoryCollectionsPage(),
                      ),
                    ),
                    child: Row(
                      children: [
                        HubIconBox(
                          Icons.emoji_events_rounded,
                          color: gold,
                          size: 48,
                          background: gold.withValues(alpha: 0.16),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              HubPill(
                                'MÜZE ODASI',
                                color: gold,
                                background: gold.withValues(alpha: 0.14),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Hikâye Kupaları',
                                style: text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Müze odası · 8 hikâyeden damgalar, kartlar ve hatıralar',
                                style: text.bodySmall?.copyWith(
                                  color: p.muted,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.chevron_right_rounded, color: gold),
                      ],
                    ),
                  ),
                  HubSectionHeader(
                    'Tüm Hikâye Bölümleri',
                    trailing: HubNote('${storySubModes.length - 1} hikâye daha'),
                  ),
                  for (var i = 0; i < storySubModes.length; i++)
                    if (i != _featured) _row(i),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
