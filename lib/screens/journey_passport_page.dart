import 'package:flutter/material.dart';

import '../controllers/journey_rewards_controller.dart';
import '../models/achievement_catalog.dart';
import '../models/journey_task.dart';
import '../models/player.dart';
import '../models/rewarded_ad_models.dart';
import '../services/journey_v2_store.dart';
import '../services/player_journey_progress_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/achievement_badge_emblem.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/player_avatar.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';

/// One catalog drives the game, passport portraits and the profile showcase.
Future<List<JourneyV2Definition>> loadPassportJourneys() async => [
  for (final chapter in journeyV2Chapters.keys)
    ...await loadJourneyChapter(chapter),
];

Player passportPlayer(JourneyV2Definition journey) => Player.fromJson({
  'id': journey.playerId,
  'name': journey.name,
  'position': '',
  'countries': <String>[],
});

class JourneyPassportPage extends StatefulWidget {
  const JourneyPassportPage({super.key, this.controller, this.journeys});
  final JourneyRewardsController? controller;
  final List<JourneyV2Definition>? journeys;
  @override
  State<JourneyPassportPage> createState() => _JourneyPassportPageState();
}

class _JourneyPassportPageState extends State<JourneyPassportPage> {
  late final JourneyRewardsController _rewards;
  List<JourneyV2Definition> _journeys = [];
  Set<String> _local = {};
  bool _loading = true, _failed = false;
  int _chapter = 1;

  @override
  void initState() {
    super.initState();
    _rewards = widget.controller ?? JourneyRewardsController();
    _rewards.addListener(_changed);
    _load();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final journeys = widget.journeys ?? await loadPassportJourneys();
      final local = await PlayerJourneyProgressService.getCompletedIds();
      if (!mounted) return;
      setState(() {
        _journeys = journeys;
        _local = local;
        _loading = false;
      });
      await _rewards.refresh();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _rewards.removeListener(_changed);
    if (widget.controller == null) _rewards.dispose();
    super.dispose();
  }

  Future<void> _favorite(String id) async {
    final next = [..._rewards.favorites];
    if (next.contains(id)) {
      next.remove(id);
    } else if (next.length < 3) {
      next.add(id);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vitrininde üç yer var. Önce bir damgayı kaldır.'),
        ),
      );
      return;
    }
    await _rewards.action('favorites', {'ids': next});
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final complete = _rewards.completed;
    final count = complete.length;
    final chapterIds = journeyV2Chapters.values
        .firstWhere((c) => c.number == _chapter)
        .ids;
    final collected = chapterIds.where(complete.contains).length;
    final paid =
        rewardMap(_rewards.rewards['chapter__$_chapter'])['settled'] == true;
    final doubled =
        rewardMap(_rewards.rewards['double__$_chapter'])['settled'] == true;
    final badge = AchievementCatalog.byId['journey_chapter_$_chapter'];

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
          title: const Text('Kariyer Pasaportu'),
          actions: [
            IconButton(
              tooltip: 'Yenile',
              onPressed: _rewards.busy ? null : _load,
              icon: const Icon(Icons.sync),
            ),
          ],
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
                          const Text('Pasaport yüklenemedi.'),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('Pasaportu tekrar yükle'),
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
                      eyebrow: 'LINKBALL • KARİYER ARŞİVİ',
                      title: _rewards.legend
                          ? 'Linkball Kariyer Efsanesi'
                          : 'Her kariyer bir iz bırakır.',
                      description:
                          'Dört görevi çöz, oyuncunun damgasını kazan. Üç favorini profil vitrinine taşı.',
                      icon: Icons.route_outlined,
                      assetPath: arenaJeAssetForStoryTitle('Player Journey'),
                      accent: _rewards.legend ? gold : p.accent,
                      footer: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          StoryArchiveProgress(
                            completed: count,
                            total: journeyCareerCount,
                            label: 'kariyer damgası',
                            accent: _rewards.legend ? gold : p.accent,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Her kariyer: 20 Coin + 40 XP\n'
                            'Her bölüm: 80 Coin + 120 XP\n'
                            '${_rewards.expansionFinalEarned ? '✓ ' : ''}$journeyCareerCount kariyer tam finali: '
                            '+${_rewards.expansionFinalCoins} Coin · +${_rewards.expansionFinalXp} XP\n'
                            'Ödüller ilk tamamlamada bir kez verilir.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: p.muted,
                                  fontWeight: FontWeight.w600,
                                  height: 1.5,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (_rewards.busy)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (_rewards.message != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: StoryGlassPanel(
                          accent: p.accent,
                          padding: const EdgeInsets.all(14),
                          borderRadius: 14,
                          showSpecular: false,
                          child: Text(_rewards.message!),
                        ),
                      ),
                    const PitchSectionTitle('Koleksiyon sayfaları'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var n = 1; n <= 5; n++)
                          ChoiceChip(
                            label: Text('Bölüm $n'),
                            selected: _chapter == n,
                            onSelected: (_) => setState(() => _chapter = n),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    StoryGlassPanel(
                      accent: collected == 8 ? gold : p.accent,
                      highlighted: collected == 8,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              if (badge != null)
                                AchievementBadgeEmblem(
                                  definition: badge,
                                  unlocked: collected == 8,
                                  size: 64,
                                )
                              else
                                Icon(
                                  Icons.auto_stories,
                                  size: 56,
                                  color: gold,
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      badge?.title ?? 'Sınırları Aşanlar',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$collected / 8 damga',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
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
                          const SizedBox(height: 12),
                          Text(
                            paid
                                ? 'Bölüm ödülü alındı · 80 Coin + 120 XP'
                                : 'Sekiz damgada bölüm ödülü açılır.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: paid ? gold : p.muted,
                                  fontWeight: paid
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                          ),
                          if (paid) ...[
                            const SizedBox(height: 10),
                            if (doubled)
                              Text(
                                'Bonus alındı · +80 Coin',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: gold,
                                ),
                              )
                            else
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  side: BorderSide(
                                    color: gold.withValues(alpha: 0.55),
                                  ),
                                ),
                                onPressed: _rewards.busy
                                    ? null
                                    : () => _rewards.action('story_double', {
                                        'chapter': _chapter,
                                      }, ad: true),
                                icon: Icon(
                                  _rewards.pro
                                      ? Icons.workspace_premium
                                      : Icons.play_circle_outline,
                                  color: gold,
                                ),
                                label: Text(
                                  _rewards.pro
                                      ? 'Pro bonusu · +80 Coin'
                                      : 'Reklamla 2× bölüm coini',
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              'İsteğe bağlıdır. XP aynı kalır; bonus bölüm başına bir kez alınır.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: p.muted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final journey in _journeys.where(
                      (j) => chapterIds.contains(j.id),
                    ))
                      Builder(
                        builder: (context) {
                          final earned = complete.contains(journey.id);
                          final isFav = _rewards.favorites.contains(journey.id);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: StoryGlassPanel(
                              accent: isFav
                                  ? gold
                                  : earned
                                  ? p.limeInk
                                  : null,
                              highlighted: isFav,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              borderRadius: 16,
                              child: Row(
                                children: [
                                  Opacity(
                                    opacity: earned ? 1 : .42,
                                    child: PlayerAvatar(
                                      player: passportPlayer(journey),
                                      size: 58,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          journey.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          earned
                                              ? 'Kariyer damgası kazanıldı'
                                              : _local.contains(journey.id)
                                              ? 'Cihazda tamamlandı · Ödül için yeniden oyna'
                                              : 'Dört görevi tamamlayarak aç',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(color: p.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isFav
                                        ? 'Vitrinden kaldır'
                                        : 'Vitrine ekle',
                                    onPressed: earned && !_rewards.busy
                                        ? () => _favorite(journey.id)
                                        : null,
                                    icon: Icon(
                                      isFav
                                          ? Icons.star_rounded
                                          : earned
                                          ? Icons.star_outline_rounded
                                          : Icons.lock_outline,
                                      color: isFav ? gold : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    const PitchSectionTitle('Kariyerinin imzası'),
                    StoryGlassPanel(
                      accent: gold,
                      highlighted: _rewards.legend,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: AchievementBadgeEmblem(
                              definition:
                                  AchievementCatalog.byId['journey_legend']!,
                              unlocked: _rewards.legend,
                              size: 88,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Linkball Kariyer Efsanesi',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: _rewards.legend ? gold : null,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _rewards.legend
                                ? 'Unvanın ve altın vitrin çerçeven açıldı.'
                                : 'İlk 32 kariyer damgasında kalıcı unvan ve altın vitrin çerçevesi.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: p.muted, height: 1.45),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Final ödülü · 150 Coin + 300 XP',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: gold,
                                  fontWeight: FontWeight.w800,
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
      ),
    );
  }
}
