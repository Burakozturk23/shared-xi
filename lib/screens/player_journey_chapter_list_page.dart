import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../data/player_journey_chapters.dart';
import '../services/journey_v2_store.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import 'journey_passport_page.dart';
import 'player_journey_list_page.dart';

class PlayerJourneyChapterListPage extends StatelessWidget {
  const PlayerJourneyChapterListPage({super.key});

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
          title: const Text('Player Journey'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              StoryArchiveHero(
                eyebrow: 'PLAYER JOURNEY',
                title: 'Kariyerin izinde',
                description:
                    'Bir bölüm seç, futbolcuların yolculuklarını adım adım çöz.',
                icon: Icons.route_outlined,
                assetPath: arenaJeAssetForStoryTitle('Player Journey'),
                accent: amber,
              ),
              const SizedBox(height: 10),
              StoryArchiveEntry(
                title: 'Kariyer Pasaportu',
                subtitle: '$journeyCareerCount damga · 5 rozet · Profil vitrinin',
                icon: Icons.auto_awesome,
                accent: gold,
                highlight: true,
                leading: HubIconBox(
                  Icons.auto_awesome_rounded,
                  color: gold,
                  size: 40,
                  background: gold.withValues(alpha: 0.16),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: gold),
                onTap: () => Navigator.of(context).push(
                  LinkballRoute(builder: (_) => const JourneyPassportPage()),
                ),
              ),
              const SizedBox(height: 12),
              for (final chapter in playerJourneyChapters)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StoryArchiveEntry(
                    key: ValueKey('journey-chapter-${chapter.number}'),
                    title: 'Bölüm ${chapter.number} · ${chapter.title}',
                    subtitle: chapter.available
                        ? '${chapter.journeys.length} futbolcu · ${chapter.subtitle}'
                        : 'Yakında',
                    icon: chapter.available
                        ? Icons.auto_stories_outlined
                        : Icons.lock_outline,
                    accent: chapter.available ? amber : p.muted,
                    highlight: chapter.available,
                    leading: Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: chapter.available
                            ? amber.withValues(alpha: dark ? 0.18 : 0.12)
                            : (dark
                                  ? const Color(0xFF0E1A22).withValues(
                                      alpha: 0.72,
                                    )
                                  : p.raised),
                        border: Border.all(
                          color: chapter.available
                              ? amber.withValues(alpha: dark ? 0.50 : 0.36)
                              : p.border,
                        ),
                      ),
                      child: chapter.available
                          ? Text(
                              '0${chapter.number}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: amber,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            )
                          : Icon(Icons.lock_outline, color: p.muted, size: 20),
                    ),
                    onTap: chapter.available
                        ? () => Navigator.of(context).push(
                            LinkballRoute(
                              builder: (_) =>
                                  PlayerJourneyListPage(chapter: chapter),
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
