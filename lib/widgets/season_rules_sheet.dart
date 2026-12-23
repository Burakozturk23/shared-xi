import 'package:flutter/material.dart';

import '../models/ranked_tier.dart';
import '../models/season_pass.dart';
import '../theme/ortak_saha_theme.dart';

/// Opens the Ortak Saha "Sezon Nasıl İşler?" rules sheet.
Future<void> showSeasonRulesSheet(
  BuildContext context, {
  int? currentElo,
  RankedTier? currentTier,
  SeasonPass? seasonPass,
  List<SeasonBadge> badges = const [],
  DateTime? now,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => SeasonRulesSheet(
    currentElo: currentElo,
    currentTier: currentTier,
    seasonPass: seasonPass,
    badges: badges,
    now: now,
  ),
);

/// Scannable Ortak Saha overview of monthly season timing, permanent league
/// badges, 7-tier season-end transitions, and honest inactivity rules.
class SeasonRulesSheet extends StatelessWidget {
  const SeasonRulesSheet({
    super.key,
    this.currentElo,
    this.currentTier,
    this.seasonPass,
    this.badges = const [],
    this.now,
  });

  final int? currentElo;
  final RankedTier? currentTier;
  final SeasonPass? seasonPass;
  final List<SeasonBadge> badges;
  final DateTime? now;

  RankedTier? get _resolvedTier =>
      currentTier ?? (currentElo != null ? RankedTier.fromElo(currentElo!) : null);

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final season = seasonPass != null
        ? RankedSeasonInfo.fromSeasonPass(seasonPass!, now: now)
        : RankedSeasonInfo.at(now ?? DateTime.now());
    final activeTier = _resolvedTier;

    return DraggableScrollableSheet(
      key: const ValueKey('season-rules-sheet'),
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Row(
            children: [
              Icon(Icons.stadium_outlined, color: p.accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sezon Nasıl İşler?',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Kapat',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Active season calendar panel.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.accent.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${season.title} (${season.year})',
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    Container(
                      key: const ValueKey('season-rules-days-left'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        '${season.daysLeft} gün kaldı',
                        style: text.labelSmall?.copyWith(
                          color: p.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "Her sezon 1 takvim ayı sürer ve ayın son günü 00:00'da (Türkiye saati) tamamlanır. Sezon Rotası ve dereceli lig takvimi aynı aylık döngüyü izler.",
                  style: text.bodySmall?.copyWith(color: p.muted, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Season badge rule panel.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.military_tech_outlined,
                      size: 18,
                      color: dark ? PitchColors.goldBright : p.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kalıcı Sezon Rozeti',
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Sezonu bitirdiğin lig, yeni sezona geçerken profiline kalıcı sezon rozeti olarak işlenir.',
                  style: text.bodySmall?.copyWith(color: p.muted, height: 1.35),
                ),
                if (badges.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final badge in badges.take(6))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: p.raised,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RankedTierEmblem(tier: badge.tier, size: 13),
                              const SizedBox(width: 5),
                              Text(
                                '${badge.seasonLabel} · ${badge.tier.label}',
                                style: text.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'YENİ SEZON BAŞLANGIÇ TABLOSU',
            style: text.labelSmall?.copyWith(
              color: p.muted,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('season-rules-tier-table'),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < RankedTier.values.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: p.border),
                  _TierTransitionRow(
                    tier: RankedTier.values[i],
                    isCurrent: activeTier == RankedTier.values[i],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Honest inactivity & rollover rule matching backend implementation.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.raised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: p.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'İnaktiflik ve Lig Geçiş Kuralı',
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Sezon içinde aktif olmama nedeniyle günlük Elo puanı silinmez. Yalnızca ay sonu sezon geçişinde Altın ve üzeri kümeler yeni sezona 1 kademe alt kümeden başlar; Bronz ve Gümüş kümeleri düşmez.',
                        style: text.bodySmall?.copyWith(
                          color: p.muted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TierTransitionRow extends StatelessWidget {
  const _TierTransitionRow({required this.tier, required this.isCurrent});

  final RankedTier tier;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = RankedTierPalette.of(tier, p, dark: dark);
    final text = Theme.of(context).textTheme;

    return Container(
      key: ValueKey('season-rules-tier-row-${tier.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isCurrent ? palette.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          RankedTierEmblem(tier: tier, size: 20, color: palette.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      tier.label,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isCurrent ? palette.foreground : p.text,
                      ),
                    ),
                    if (isCurrent)
                      Container(
                        key: const ValueKey('season-rules-current-tier'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PitchColors.lime,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'MEVCUT',
                          style: text.labelSmall?.copyWith(
                            color: PitchColors.onAction,
                            fontWeight: FontWeight.w900,
                            fontSize: 10,
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  '${tier.eloRangeLabel} Elo',
                  style: text.labelSmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: tier.dropsOnReset
                    ? p.raised
                    : p.success.withValues(alpha: dark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: tier.dropsOnReset
                      ? p.border
                      : p.success.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                tier.shortTransitionLabel,
                textAlign: TextAlign.end,
                style: text.labelSmall?.copyWith(
                  color: tier.dropsOnReset ? p.text : p.success,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
