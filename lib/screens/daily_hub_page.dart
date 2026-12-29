import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/game_catalog.dart';
import '../controllers/home_resources_controller.dart';
import '../models/daily_streak.dart';
import '../models/mission_models.dart';
import '../screens/progression_center_page.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';

/// Server game ids of the shared streak, in display order.
const _dailyStreakGames = <String, GameEntry>{
  'daily_footballer': GameCatalog.dailyFootballer,
  'daily_match': GameCatalog.daily,
  'daily_question': GameCatalog.dailyQuestion,
  'daily_lingo': GameCatalog.dailyLingo,
  'passa_daily': GameCatalog.dailyPassa,
  'daily_anagram': GameCatalog.dailyAnagram,
};

/// Maps a [GameEntry] back to its streak server key when applicable.
String? _streakKeyFor(GameEntry entry) {
  for (final e in _dailyStreakGames.entries) {
    if (e.value.title == entry.title) return e.key;
  }
  return null;
}

/// Reusable bottom sheet showing today's six daily games, streak progress,
/// and repair option; resolves with the chosen [GameEntry] or null.
Future<GameEntry?> showDailyStreakSheet(
  BuildContext context,
  DailyStreak streak,
) {
  return showModalBottomSheet<GameEntry>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    isScrollControlled: true,
    builder: (context) => _DailyStreakSheet(streak: streak),
  );
}

class _DailyStreakSheet extends StatelessWidget {
  const _DailyStreakSheet({required this.streak});

  final DailyStreak streak;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final s = streak;
    final goldInk = dark ? PitchColors.goldBright : p.gold;
    final ratio = s.total > 0 ? (s.played.length / s.total).clamp(0.0, 1.0) : 0.0;

    return MatchdaySheetFrame(
      accentColor: p.gold,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: p.gold.withValues(alpha: dark ? 0.18 : 0.12),
                      border: Border.all(
                        color: p.gold.withValues(alpha: dark ? 0.48 : 0.34),
                      ),
                    ),
                    child: Icon(
                      Icons.local_fire_department_rounded,
                      size: 24,
                      color: goldInk,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.streak > 0 ? '${s.streak} günlük seri' : 'Günlük seri',
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (s.best > s.streak)
                          Text(
                            'En uzun serin: ${s.best} gün',
                            style: text.labelMedium?.copyWith(
                              color: goldInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Günlük oyunlardan birini bitirmen o günü sayar; yardımlı '
                'oyunlar da dahil. Gün 00:00’da (TSİ) yenilenir.',
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              MatchdayVipPanel(
                accentColor: ratio >= 1.0 ? PitchColors.lime : p.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bugün ${s.played.length}/${s.total}',
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (ratio >= 1.0 ? PitchColors.lime : p.accent)
                                .withValues(alpha: dark ? 0.18 : 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            ratio >= 1.0 ? 'TAMAMLANDI' : '0 ENERJİ',
                            style: text.labelSmall?.copyWith(
                              color: ratio >= 1.0 ? p.limeInk : p.accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: dark
                            ? Colors.white.withValues(alpha: 0.10)
                            : p.raised,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          ratio >= 1.0 ? PitchColors.lime : p.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (s.repairStreak > 0) ...[
                const SizedBox(height: 12),
                MatchdayVipPanel(
                  accentColor: p.gold,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.shield_rounded, size: 18, color: goldInk),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${s.repairStreak} günlük serin kurtarılabilir',
                              style: text.titleSmall?.copyWith(
                                color: goldInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Bir günü kaçırdın. Haftada bir kez, Günün Maçları '
                        'ekranında reklam izleyerek serini koruyabilirsin.',
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                      const SizedBox(height: 12),
                      MatchdayActionButton(
                        label: 'Serimi koru',
                        leadingIcon: Icons.shield_outlined,
                        onPressed: () =>
                            Navigator.pop(context, GameCatalog.daily),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              for (final MapEntry(key: id, value: game)
                  in _dailyStreakGames.entries) ...[
                _DailyStreakGameRow(
                  game: game,
                  completed: s.played.contains(id),
                  onTap: () => Navigator.pop(context, game),
                ),
                const SizedBox(height: 8),
              ],
              if (s.rewardsEnabled) ...[
                const SizedBox(height: 4),
                MatchdayVipPanel(
                  accentColor: p.gold,
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 20,
                        color: goldInk,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Her 7. günde +20 coin · +30 XP ve Seri Sandığı; ilk haftada 1 Temel '
                              'destek. Altısını bitirdiğin gün +5 coin · +10 XP.',
                              style: text.bodySmall?.copyWith(color: p.muted),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Sıradaki ödül: ${s.nextMilestone}. gün',
                              style: text.labelMedium?.copyWith(
                                color: goldInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyStreakGameRow extends StatelessWidget {
  const _DailyStreakGameRow({
    required this.game,
    required this.completed,
    required this.onTap,
  });

  final GameEntry game;
  final bool completed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final bg = dark
        ? const Color(0xFF0F1B22).withValues(alpha: 0.86)
        : p.surface.withValues(alpha: 0.96);
    final borderColor = completed
        ? PitchColors.lime.withValues(alpha: dark ? 0.50 : 0.42)
        : (dark ? Colors.white.withValues(alpha: 0.12) : p.border);

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: borderColor, width: completed ? 1.3 : 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: completed
                      ? PitchColors.lime.withValues(alpha: dark ? 0.22 : 0.24)
                      : p.accent.withValues(alpha: dark ? 0.14 : 0.10),
                  border: Border.all(
                    color: completed
                        ? PitchColors.lime.withValues(alpha: 0.70)
                        : p.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  completed ? Icons.check_rounded : game.icon,
                  size: 18,
                  color: completed ? p.limeInk : p.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.title,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    Text(
                      completed ? 'Bugün tamamlandı' : 'Oynamak için dokun',
                      style: text.labelSmall?.copyWith(
                        color: completed ? p.limeInk : p.muted,
                        fontWeight: completed ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: completed
                      ? PitchColors.lime.withValues(alpha: 0.16)
                      : (dark
                            ? Colors.white.withValues(alpha: 0.06)
                            : p.raised),
                ),
                child: Icon(
                  completed
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: completed ? p.limeInk : p.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dedicated Daily Matchday ("Günlük") hub listing all 6 zero-energy daily
/// modes, live 6-step streak timeline, fixture hero, puzzle grid, and rewards.
class DailyHubPage extends StatelessWidget {
  const DailyHubPage({
    super.key,
    required this.resources,
    required this.onOpen,
    required this.onOpenPage,
    this.now = DateTime.now,
    this.onRefresh,
  });

  final HomeResourcesController resources;
  final ValueChanged<GameEntry> onOpen;
  final ValueChanged<Widget> onOpenPage;
  final DateTime Function() now;
  final Future<void> Function()? onRefresh;

  static const _gridGames = <GameEntry>[
    GameCatalog.dailyFootballer,
    GameCatalog.dailyQuestion,
    GameCatalog.dailyLingo,
    GameCatalog.dailyPassa,
  ];

  @override
  Widget build(BuildContext context) {
    Future<void> openStreakSheet(DailyStreak streak) async {
      final game = await showDailyStreakSheet(context, streak);
      if (game != null && context.mounted) onOpen(game);
    }

    return RefreshIndicator(
      onRefresh: () async {
        if (onRefresh != null) await onRefresh!();
      },
      child: ListView(
        key: const PageStorageKey('daily'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          _DailyHeaderBar(now: now),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: resources,
            builder: (context, _) {
              final streak = resources.streak;
              final played = streak?.played ?? const <String>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DailyStreakTrackCard(
                    streak: streak,
                    onTap: streak == null
                        ? null
                        : () => openStreakSheet(streak),
                  ),
                  const SizedBox(height: 14),
                  _DailyMatchesHeroCard(
                    key: const ValueKey('daily-featured-matches'),
                    completed: played.contains(_streakKeyFor(GameCatalog.daily)),
                    onTap: () => onOpen(GameCatalog.daily),
                  ),
                  const SizedBox(height: 14),
                  _DailyResponsiveGrid(
                    children: [
                      for (final game in _gridGames)
                        _DailyPuzzleCard(
                          key: game == GameCatalog.dailyFootballer
                              ? const ValueKey('daily-featured-footballer')
                              : null,
                          game: game,
                          completed: played.contains(_streakKeyFor(game)),
                          onTap: () => onOpen(game),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _DailyAnagramBanner(
                    completed: played.contains(
                      _streakKeyFor(GameCatalog.dailyAnagram),
                    ),
                    onTap: () => onOpen(GameCatalog.dailyAnagram),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: resources,
            builder: (context, _) => _DailyRewardsRow(
              missions: resources.missions,
              onTap: () => onOpenPage(const ProgressionCenterPage()),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyHeaderBar extends StatelessWidget {
  const _DailyHeaderBar({required this.now});

  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 160),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'GÜNLÜK MAÇ GÜNÜ',
                style: text.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Her gün 6 yeni meydan okuma',
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [PitchColors.lime, PitchColors.limeDeep],
                ),
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: PitchColors.lime.withValues(alpha: dark ? 0.24 : 0.14),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: PitchColors.onAction,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '0 ENERJİ',
                    style: text.labelSmall?.copyWith(
                      color: PitchColors.onAction,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            DailyResetCountdown(now: now),
          ],
        ),
      ],
    );
  }
}

class _DailyStreakTrackCard extends StatelessWidget {
  const _DailyStreakTrackCard({required this.streak, this.onTap});

  final DailyStreak? streak;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final s = streak;
    final goldInk = dark ? PitchColors.goldBright : p.gold;
    final playedCount = s?.played.length ?? 0;
    final total = (s?.total ?? 6).clamp(1, 6);

    final label = s == null
        ? 'Günlük seri · 0 enerji'
        : s.repairStreak > 0
        ? 'Seriyi kurtar · ${s.repairStreak} gün'
        : s.streak > 0
        ? '${s.streak} günlük seri · ${s.played.length}/${s.total}'
        : 'Seri başlat · ${s.played.length}/${s.total}';

    return Semantics(
      button: onTap != null,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 22,
            borderColor: p.gold.withValues(alpha: dark ? 0.60 : 0.42),
            glowColor: p.gold,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: p.goldSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: p.gold.withValues(alpha: dark ? 0.45 : 0.35),
                        ),
                      ),
                      child: Icon(
                        Icons.local_fire_department_rounded,
                        size: 18,
                        color: goldInk,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: text.titleSmall?.copyWith(
                          color: goldInk,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: goldInk,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _StreakSixStepTrack(
                  playedCount: playedCount,
                  total: total,
                  allComplete: playedCount >= total,
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '$playedCount / $total Tamamlandı',
                      style: text.labelMedium?.copyWith(
                        color: p.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      s?.rewardsEnabled == true
                          ? '6/6 Bonus · +5 Coin · +10 XP'
                          : '$total oyun · 0 enerji',
                      style: text.labelSmall?.copyWith(
                        color: s?.rewardsEnabled == true ? goldInk : p.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StreakSixStepTrack extends StatelessWidget {
  const _StreakSixStepTrack({
    required this.playedCount,
    required this.total,
    required this.allComplete,
  });

  final int playedCount;
  final int total;
  final bool allComplete;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final goldInk = dark ? PitchColors.goldBright : p.gold;

    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            _StreakStepNode(
              index: i + 1,
              done: i < playedCount,
            ),
            if (i < total - 1)
              Expanded(
                child: Container(
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: i + 1 < playedCount
                        ? PitchColors.lime
                        : i < playedCount
                        ? PitchColors.lime.withValues(alpha: 0.45)
                        : p.border,
                  ),
                ),
              ),
          ],
          Container(
            width: 10,
            height: 3,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: allComplete ? goldInk : p.border,
            ),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: allComplete
                    ? [PitchColors.goldBright, p.gold]
                    : [p.goldSoft, p.raised],
              ),
              border: Border.all(
                color: goldInk.withValues(alpha: allComplete ? 0.9 : 0.45),
                width: 1.2,
              ),
              boxShadow: allComplete
                  ? [
                      BoxShadow(
                        color: p.gold.withValues(alpha: 0.32),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              Icons.card_giftcard_rounded,
              size: 18,
              color: allComplete ? PitchColors.onAction : goldInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakStepNode extends StatelessWidget {
  const _StreakStepNode({required this.index, required this.done});

  final int index;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? PitchColors.lime : p.surface,
        border: Border.all(
          color: done
              ? PitchColors.lime
              : p.gold.withValues(alpha: dark ? 0.38 : 0.42),
          width: 1.4,
        ),
        boxShadow: done
            ? [
                BoxShadow(
                  color: PitchColors.lime.withValues(alpha: dark ? 0.35 : 0.18),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
      child: done
          ? const Icon(
              Icons.check_rounded,
              size: 15,
              color: PitchColors.onAction,
            )
          : Text(
              '$index',
              textScaler: TextScaler.noScaling,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
    );
  }
}

class _DailyMatchesHeroCard extends StatelessWidget {
  const _DailyMatchesHeroCard({
    super.key,
    required this.onTap,
    this.completed = false,
  });

  final VoidCallback onTap;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return Semantics(
      button: true,
      label: GameCatalog.daily.title,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: p.accent.withValues(alpha: dark ? 0.62 : 0.44),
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
                : [
                    p.tint,
                    p.surface.withValues(alpha: 0.95),
                  ],
          ),
          boxShadow: [
            BoxShadow(
              color: p.accent.withValues(alpha: dark ? 0.18 : 0.10),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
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
                            center: const Alignment(0.85, -0.75),
                            radius: 1.15,
                            colors: [
                              p.accent.withValues(alpha: dark ? 0.22 : 0.12),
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
                              p.accent.withValues(alpha: dark ? 0.72 : 0.45),
                              PitchColors.goldBright.withValues(
                                alpha: dark ? 0.55 : 0.35,
                              ),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact =
                            constraints.maxWidth < 255 || scale >= 1.5;
                        final details = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                HubPill(
                                  'CANLI FİKSTÜR',
                                  dot: true,
                                  color: p.accent,
                                  background: p.accent.withValues(
                                    alpha: dark ? 0.18 : 0.12,
                                  ),
                                ),
                                if (completed)
                                  HubPill(
                                    'ÇÖZÜLDÜ',
                                    icon: Icons.check_circle_rounded,
                                    color: p.success,
                                    background: p.success.withValues(alpha: .16),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              GameCatalog.daily.title,
                              style: text.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              GameCatalog.daily.subtitle,
                              style: text.bodySmall?.copyWith(color: p.muted),
                            ),
                            const SizedBox(height: 12),
                            ExcludeSemantics(
                              child: _CompactPlayPill(
                                label: completed ? 'TEKRAR GÖR' : 'OYNA',
                                completed: completed,
                              ),
                            ),
                          ],
                        );
                        if (compact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              details,
                              const SizedBox(height: 12),
                              const _TwinCrestEmblem(),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: details),
                            const SizedBox(width: 12),
                            const _TwinCrestEmblem(),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyResponsiveGrid extends StatelessWidget {
  const _DailyResponsiveGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final columns = constraints.maxWidth >= 310 * scale ? 2 : 1;
        return Column(
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var j = i;
                        j < i + columns && j < children.length;
                        j++
                      ) ...[
                        if (j > i) const SizedBox(width: 12),
                        Expanded(child: children[j]),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DailyPuzzleCard extends StatelessWidget {
  const _DailyPuzzleCard({
    super.key,
    required this.game,
    required this.onTap,
    this.completed = false,
  });

  final GameEntry game;
  final VoidCallback onTap;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final (accent, artwork) = _visualFor(context, p, dark);

    return Semantics(
      button: true,
      label: game.title,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: dark
              ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
              : p.surface.withValues(alpha: 0.94),
          border: Border.all(
            color: accent.withValues(alpha: dark ? 0.46 : 0.30),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.30 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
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
                            center: const Alignment(-0.4, -0.9),
                            radius: 1.2,
                            colors: [
                              accent.withValues(alpha: dark ? 0.16 : 0.08),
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
                    height: 1.4,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              accent.withValues(alpha: dark ? 0.62 : 0.36),
                              Colors.white.withValues(alpha: dark ? 0.28 : 0.45),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            artwork,
                            const Spacer(),
                            if (completed)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: p.success,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          game.title,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          game.subtitle.replaceAll(' · 0 enerji', ''),
                          style: text.bodySmall?.copyWith(color: p.muted),
                        ),
                        const Spacer(),
                        const SizedBox(height: 12),
                        ExcludeSemantics(
                          child: Row(
                            children: [
                              Flexible(
                                child: _CompactPlayPill(
                                  label: completed ? 'TEKRAR GÖR' : 'OYNA',
                                  completed: completed,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: accent,
                                size: 20,
                              ),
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
        ),
      ),
    );
  }

  (Color, Widget) _visualFor(BuildContext context, PitchColors p, bool dark) {
    if (game == GameCatalog.dailyFootballer) {
      final gold = dark ? PitchColors.goldBright : p.gold;
      return (gold, _FootballerMedallion(color: gold));
    }
    if (game == GameCatalog.dailyQuestion) {
      return (p.accent, _QuestionMedallion(color: p.accent));
    }
    if (game == GameCatalog.dailyLingo) {
      return (p.limeInk, const _LingoTilesArtwork());
    }
    return (p.accent, _PassaparolaWheelArtwork(accent: p.accent));
  }
}

class _DailyAnagramBanner extends StatelessWidget {
  const _DailyAnagramBanner({required this.onTap, this.completed = false});

  final VoidCallback onTap;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final gold = dark ? PitchColors.goldBright : p.gold;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return Semantics(
      button: true,
      label: GameCatalog.dailyAnagram.title,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 20,
            borderColor: p.gold.withValues(alpha: dark ? 0.58 : 0.40),
            glowColor: p.gold,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hideTiles = constraints.maxWidth < 290 || scale >= 1.6;
                final info = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'GÜNÜN ANAGRAMI',
                          style: hubCaps(context, color: gold),
                        ),
                        if (completed)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: p.success,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      GameCatalog.dailyAnagram.title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      GameCatalog.dailyAnagram.subtitle.replaceAll(
                        ' · 0 enerji',
                        '',
                      ),
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                );
                return Row(
                  children: [
                    Expanded(child: info),
                    if (!hideTiles) ...[
                      const SizedBox(width: 12),
                      const _AnagramTilesArtwork(),
                    ],
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: gold),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyRewardsRow extends StatelessWidget {
  const _DailyRewardsRow({required this.onTap, this.missions});

  final VoidCallback onTap;
  final MissionProfile? missions;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final gold = p.gold;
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
            borderColor: gold.withValues(alpha: dark ? 0.40 : 0.30),
            child: Row(
              children: [
                HubIconBox(
                  Icons.card_giftcard_outlined,
                  color: gold,
                  background: gold.withValues(alpha: .14),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Günlük ödül ve görevler', style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        switch (missions) {
                          final m? =>
                            '${m.dailyCompletedCount}/${m.dailyClaimLimit} ödül alındı'
                                '${m.readyDailyCoins > 0 ? ' · ${groupedNumber(m.readyDailyCoins)} coin hazır' : ''}',
                          null => 'Görevlerini tamamla, ödüllerini topla.',
                        },
                        style: text.bodySmall?.copyWith(
                          color: (missions?.readyDailyCoins ?? 0) > 0
                              ? gold
                              : p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: p.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactPlayPill extends StatelessWidget {
  const _CompactPlayPill({required this.label, this.completed = false});

  final String label;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final inner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 5),
      decoration: BoxDecoration(
        color: completed ? p.success.withValues(alpha: 0.16) : null,
        gradient: completed
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [PitchColors.lime, PitchColors.limeDeep],
              ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            completed ? Icons.refresh_rounded : Icons.play_arrow_rounded,
            size: 14,
            color: completed ? p.success : PitchColors.onAction,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: completed ? p.success : PitchColors.onAction,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (completed) return inner;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF4C8E00),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: PitchColors.lime.withValues(alpha: 0.24),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: inner,
      ),
    );
  }
}

class _TwinCrestEmblem extends StatelessWidget {
  const _TwinCrestEmblem();

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox(
        width: 78,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 0,
              child: _ShieldChip(
                color: p.accent,
                icon: Icons.shield_rounded,
              ),
            ),
            Positioned(
              right: 0,
              child: _ShieldChip(
                color: p.gold,
                icon: Icons.shield_rounded,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: dark ? PitchColors.dark.surface : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: p.accent.withValues(alpha: 0.7),
                  width: 1.2,
                ),
              ),
              child: Text(
                'VS',
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: p.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShieldChip extends StatelessWidget {
  const _ShieldChip({required this.color, required this.icon});

  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.34), color.withValues(alpha: 0.08)],
        ),
        border: Border.all(color: color.withValues(alpha: 0.65), width: 1.2),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _FootballerMedallion extends StatelessWidget {
  const _FootballerMedallion({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0.08)],
          ),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 1.2),
        ),
        child: Icon(Icons.person_search_rounded, size: 26, color: color),
      ),
    );
  }
}

class _QuestionMedallion extends StatelessWidget {
  const _QuestionMedallion({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0.08)],
          ),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 1.2),
        ),
        child: Icon(Icons.quiz_rounded, size: 25, color: color),
      ),
    );
  }
}

class _LingoTilesArtwork extends StatelessWidget {
  const _LingoTilesArtwork();

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 48,
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _MiniTile(
                  letter: 'L',
                  bg: PitchColors.lime,
                  fg: PitchColors.onAction,
                ),
                const SizedBox(width: 4),
                _MiniTile(
                  letter: 'I',
                  bg: p.gold,
                  fg: PitchColors.onAction,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _MiniTile(
                  letter: 'G',
                  bg: p.raised,
                  fg: p.text,
                  border: p.border,
                ),
                const SizedBox(width: 4),
                _MiniTile(
                  letter: 'O',
                  bg: p.success,
                  fg: PitchColors.onAction,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({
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
      width: 21,
      height: 21,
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
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: fg,
          height: 1,
        ),
      ),
    );
  }
}

class _PassaparolaWheelArtwork extends StatelessWidget {
  const _PassaparolaWheelArtwork({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 48,
        height: 48,
        child: CustomPaint(
          painter: _PassaparolaWheelPainter(
            accent: accent,
            highlight: PitchColors.lime,
            muted: p.border,
          ),
          child: Center(
            child: Text(
              'A-Z',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PassaparolaWheelPainter extends CustomPainter {
  const _PassaparolaWheelPainter({
    required this.accent,
    required this.highlight,
    required this.muted,
  });

  final Color accent;
  final Color highlight;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.42;
    const count = 12;
    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 - math.pi / 2;
      final pt = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      final dotPaint = Paint()
        ..color = i < 4
            ? highlight
            : i < 8
            ? accent
            : muted;
      canvas.drawCircle(pt, 2.7, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PassaparolaWheelPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.highlight != highlight ||
      oldDelegate.muted != muted;
}

class _AnagramTilesArtwork extends StatelessWidget {
  const _AnagramTilesArtwork();

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const letters = ['F', 'U', 'T', 'B', 'L'];
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, ch) in letters.indexed)
            Transform.rotate(
              angle: (i.isEven ? -0.07 : 0.07),
              child: Container(
                width: 22,
                height: 26,
                margin: const EdgeInsets.only(left: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      dark ? PitchColors.goldBright : p.goldSoft,
                      dark ? p.gold : p.goldSoft,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: p.gold.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  ch,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: 'Satoshi',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: dark ? PitchColors.onAction : p.gold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
