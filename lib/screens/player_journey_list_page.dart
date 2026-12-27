import 'package:flutter/material.dart';

import '../app/game_audio.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../models/player.dart';
import '../models/player_journey_chapter.dart';
import '../services/auth_service.dart';
import '../services/journey_v2_store.dart';
import '../services/player_journey_progress_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/player_avatar.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import 'journey_v2_page.dart';
import 'player_journey_page.dart';

class PlayerJourneyListPage extends StatefulWidget {
  const PlayerJourneyListPage({super.key, required this.chapter});
  final PlayerJourneyChapter chapter;
  @override
  State<PlayerJourneyListPage> createState() => _PlayerJourneyListPageState();
}

class _PlayerJourneyListPageState extends State<PlayerJourneyListPage> {
  Set<String> _completed = {};
  Map<String, (int, bool)> _progress = {};
  bool _loading = true, _failed = false;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final ids = await PlayerJourneyProgressService.getCompletedIds();
      final progress = await LocalJourneyV2Store.summaries(
        scope: widget.chapter.number == 5
            ? 'expansion.${AuthService.uid ?? "guest"}'
            : null,
      );
      ids.addAll(progress.entries.where((e) => e.value.$2).map((e) => e.key));
      if (mounted) {
        setState(() {
          _completed = ids;
          _progress = progress;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  bool _isUnlocked(int index) =>
      widget.chapter.number == 5 ||
      journeyUnlocked(
        ids: widget.chapter.journeys.map((j) => j.id).toList(),
        index: index,
        completed: _completed,
        progress: _progress,
      );

  @override
  Widget build(BuildContext context) {
    final chapter = widget.chapter;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final doneCount = chapter.journeys
        .where((j) => _completed.contains(j.id))
        .length;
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
          title: Text('Bölüm ${chapter.number}'),
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: StoryGlassPanel(
                      accent: p.error,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'İlerleme yüklenemedi.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _loadProgress,
                            child: const Text('İlerlemeyi yeniden yükle'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  children: [
                    StoryArchiveHero(
                      eyebrow: 'BÖLÜM ${chapter.number}',
                      title: chapter.title,
                      description: chapter.number == 5
                          ? 'İstediğin futbolcuyu seç. Her kariyerde dört aşama sırayla açılır.'
                          : 'İlk iki futbolcudan istediğini seç. Her tamamlanan kariyer yeni bir futbolcu açar.',
                      icon: Icons.route_outlined,
                      assetPath: arenaJeAssetForStoryTitle('Player Journey'),
                      accent: gold,
                      footer: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          StoryArchiveProgress(
                            completed: doneCount,
                            total: chapter.journeys.length,
                            label: 'yolculuk',
                            accent: gold,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Her kariyer: 20 Coin + 40 XP\n8 kariyerin tamamı: ayrıca 80 Coin + 120 XP',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: p.muted,
                                  fontWeight: FontWeight.w600,
                                  height: 1.45,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (doneCount > 0) ...[
                      StoryGlassPanel(
                        accent: p.accent,
                        padding: const EdgeInsets.all(14),
                        borderRadius: 16,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: p.accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Önceki ilerlemen korunuyor. Eski sürümde bitirdiğin bir kariyerin damgası pasaportunda görünmüyorsa, dört görevini yeniden çözerek sunucu ödülünü açabilirsin. Kazanılmış Coin ve XP tekrar verilmez.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: p.muted, height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    for (var i = 0; i < chapter.journeys.length; i++) _row(i),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(int index) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final lime = dark ? PitchColors.lime : p.limeInk;
    final journey = widget.chapter.journeys[index];
    final unlocked = journey.available && _isUnlocked(index);
    final done = _completed.contains(journey.id);
    final v2 = journeyV2Chapters.containsKey(widget.chapter.id);
    final solved = _progress[journey.id]?.$1 ?? 0;

    final String statusBadge = done
        ? 'Tamamlandı'
        : !unlocked
        ? 'Kilitli'
        : v2 && solved > 0
        ? '$solved/4 görev'
        : 'Açık';
    final Color statusColor = done
        ? lime
        : !unlocked
        ? p.muted
        : v2 && solved > 0
        ? amber
        : p.accent;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StoryArchiveEntry(
        key: ValueKey('journey-player-${journey.id}'),
        title: '${index + 1}. ${journey.subjectName}',
        subtitle: done
            ? 'Tamamlandı · Tekrar oyna'
            : !unlocked
            ? 'Yeni oyuncu için açık kariyerlerden birini tamamla'
            : v2 && solved > 0
            ? '$solved / 4 görev · Devam et'
            : '${v2 ? 4 : journey.stages.length} aşama · Yolculuğa başla',
        icon: Icons.person_outline,
        accent: statusColor,
        highlight: unlocked,
        badgeText: statusBadge,
        leading: Opacity(
          opacity: unlocked ? 1.0 : 0.48,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: statusColor.withValues(alpha: unlocked ? 0.65 : 0.25),
                width: 1.6,
              ),
            ),
            child: PlayerAvatar(
              player: Player.fromJson({
                'id': journey.subjectPlayerId,
                'name': journey.subjectName,
                'countries': <String>[],
                'position': '',
              }),
              size: 50,
            ),
          ),
        ),
        trailing: Icon(
          done
              ? Icons.check_circle_rounded
              : unlocked
              ? Icons.chevron_right_rounded
              : Icons.lock_outline_rounded,
          color: statusColor,
        ),
        onTap: !unlocked
            ? null
            : () async {
                await GameLauncher.open(
                  context,
                  GameEntry(
                    title: journey.subjectName,
                    subtitle: '',
                    icon: Icons.route,
                    page: v2
                        ? JourneyV2Page(
                            journeyId: journey.id,
                            chapterId: widget.chapter.id,
                          )
                        : PlayerJourneyPage(journey: journey),
                    requiresRepository: !v2,
                    modern: v2,
                    music: MusicTrack.story,
                  ),
                );
                if (mounted) await _loadProgress();
              },
      ),
    );
  }
}
