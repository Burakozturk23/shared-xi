import 'package:flutter/material.dart';

import '../app/game_audio.dart';
import '../app/route_appearance.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import 'journey_passport_page.dart';
import 'what_if_selection_page.dart';
import 'ucl_moments_page.dart';
import 'turkish_nostalgia_page.dart';
import 'international_glory_page.dart';
import 'dynasties_page.dart';
import 'football_docu_page.dart';
import 'derby_day_page.dart';

class StoryCollectionsPage extends StatelessWidget {
  const StoryCollectionsPage({super.key, this.onOpen});
  final ValueChanged<Widget>? onOpen;

  static const collections = [
    (
      storyTitle: 'Player Journey',
      title: 'Kariyer Pasaportu',
      subtitle: 'Player Journey · Damgaların ve favori futbolcuların',
      icon: Icons.route_outlined,
      page: JourneyPassportPage(),
    ),
    (
      storyTitle: 'WHAT IF',
      title: 'Kader Arşivi',
      subtitle: 'What If · Seçtiğin yollar ve alternatif sonlar',
      icon: Icons.alt_route_rounded,
      page: WhatIfPage(archive: true),
    ),
    (
      storyTitle: 'UCL Moments',
      title: 'Avrupa Hatıraları',
      subtitle: 'UCL Moments · Tamamladığın Avrupa geceleri',
      icon: Icons.emoji_events_outlined,
      page: UclMomentsPage(openCollection: true),
    ),
    (
      storyTitle: 'Türk Futbolu: Nostalji',
      title: 'Nostalji Albümü',
      subtitle: 'Türk futbolundan biriktirdiğin hatıralar',
      icon: Icons.collections_bookmark_outlined,
      page: TurkishNostalgiaPage(showAlbum: true),
    ),
    (
      storyTitle: 'International Glory',
      title: 'Milletler Albümü',
      subtitle: 'International Glory · Millî takım yolculuğun',
      icon: Icons.public_rounded,
      page: InternationalGloryPage(openAlbum: true),
    ),
    (
      storyTitle: 'Dynasties',
      title: 'Hanedanlıklar Atlası',
      subtitle: 'Dynasties · Kazandığın takım mühürleri',
      icon: Icons.castle_outlined,
      page: DynastiesPage(openAtlas: true),
    ),
    (
      storyTitle: 'Football Docu-Series',
      title: 'Belgesel Arşivi',
      subtitle: 'Football Docu-Series · Açtığın futbol dosyaları',
      icon: Icons.movie_filter_outlined,
      page: FootballDocuPage(openCollection: true),
    ),
    (
      storyTitle: 'Derby Day',
      title: 'Derbi Pasaportu',
      subtitle: 'Derby Day · Keşfettiğin rekabetler',
      icon: Icons.stadium_outlined,
      page: DerbyDayPage(openCollection: true),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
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
          title: const Text('Hikâye koleksiyonlarım'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              HubHeroCard(
                accent: gold,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HubPill(
                      'MÜZE ODASI',
                      color: gold,
                      background: gold.withValues(alpha: 0.14),
                      icon: Icons.emoji_events_outlined,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Oynadıkça biriken hikâyeler.',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Damgaların, kartların ve maç hatıraların tek yerde. Bir koleksiyon seç; kaldığın yerden devam et.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: p.muted,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              for (final entry in collections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StoryArchiveEntry(
                    title: entry.title,
                    subtitle: entry.subtitle,
                    icon: entry.icon,
                    accent: gold,
                    highlight: true,
                    leading: ArenaJeModeIcon(
                      assetPath: arenaJeAssetForStoryTitle(entry.storyTitle),
                      fallbackIcon: entry.icon,
                      accent: gold,
                      size: 48,
                    ),
                    onTap: () {
                      if (onOpen != null) {
                        onOpen!(entry.page);
                        return;
                      }
                      Navigator.of(context).push(
                        LinkballRoute(
                          builder: (_) => MusicScene(
                            track: MusicTrack.story,
                            child: entry.page,
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
