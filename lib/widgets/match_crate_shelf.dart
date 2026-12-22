import 'dart:async';

import 'package:flutter/material.dart';

import '../models/match_crate_models.dart';
import '../models/meta_boost_models.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'matchday_rarity.dart';

/// Compact Ortak Saha 4-slot timed Match Crate shelf for Arena Lobby.
class MatchCrateShelf extends StatefulWidget {
  const MatchCrateShelf({
    super.key,
    required this.snapshot,
    required this.onSlotTap,
    this.loading = false,
    this.clock,
  });

  final MatchCratesSnapshot snapshot;
  final ValueChanged<MatchCrateSlot> onSlotTap;
  final bool loading;
  final DateTime Function()? clock;

  @override
  State<MatchCrateShelf> createState() => _MatchCrateShelfState();
}

class _MatchCrateShelfState extends State<MatchCrateShelf> {
  Timer? _ticker;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant MatchCrateShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    final needsTick = widget.snapshot.slots.any(
      (s) => s.status == MatchCrateStatus.unlocking,
    );
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needsTick && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final nowMs = widget.snapshot.estimatedNowMs(_now);
    final occupied = widget.snapshot.occupiedCount;

    return Column(
      key: const ValueKey('match-crate-shelf'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Centered hairline header with separate MAÇ KASALARI & occupied/4 Texts.
        Row(
          children: [
            Expanded(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      (dark ? Colors.white : p.border).withValues(
                        alpha: dark ? 0.24 : 0.85,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 6,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'MAÇ KASALARI',
                      maxLines: 1,
                      style: text.labelMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        color: dark
                            ? Colors.white.withValues(alpha: 0.88)
                            : p.text,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: occupied >= 4
                            ? p.goldSoft
                            : (dark
                                  ? const Color(
                                      0xFF0E1A22,
                                    ).withValues(alpha: 0.82)
                                  : p.raised),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: occupied >= 4
                              ? p.gold.withValues(alpha: 0.60)
                              : (dark
                                    ? Colors.white.withValues(alpha: 0.14)
                                    : p.border),
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        '$occupied/4',
                        style: text.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: occupied >= 4
                              ? (dark ? PitchColors.goldBright : p.gold)
                              : (dark
                                    ? Colors.white.withValues(alpha: 0.72)
                                    : p.muted),
                        ),
                      ),
                    ),
                    if (widget.loading) ...[
                      const SizedBox(width: 6),
                      const SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(strokeWidth: 1.7),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      (dark ? Colors.white : p.border).withValues(
                        alpha: dark ? 0.24 : 0.85,
                      ),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Single-piece floating smoky glass shelf platform.
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [
                        const Color(0xFF22323D).withValues(alpha: 0.60),
                        const Color(0xFF0C151C).withValues(alpha: 0.86),
                      ]
                    : [
                        p.surface.withValues(alpha: 0.92),
                        p.raised.withValues(alpha: 0.96),
                      ],
              ),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.14)
                    : p.border.withValues(alpha: 0.90),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.44 : 0.10),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Crisp 1.2px top glass specular rim.
                Container(
                  height: 1.2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: dark ? 0.28 : 0.70),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final textScale = MediaQuery.textScalerOf(
                        context,
                      ).scale(1);
                      final useTwoByTwo =
                          constraints.maxWidth < 300 || textScale > 1.35;
                      if (useTwoByTwo) {
                        return Column(
                          children: [
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _CrateSlotTile(
                                      slot: widget.snapshot.slots[0],
                                      nowMs: nowMs,
                                      onTap: () => widget.onSlotTap(
                                        widget.snapshot.slots[0],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _CrateSlotTile(
                                      slot: widget.snapshot.slots[1],
                                      nowMs: nowMs,
                                      onTap: () => widget.onSlotTap(
                                        widget.snapshot.slots[1],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _CrateSlotTile(
                                      slot: widget.snapshot.slots[2],
                                      nowMs: nowMs,
                                      onTap: () => widget.onSlotTap(
                                        widget.snapshot.slots[2],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _CrateSlotTile(
                                      slot: widget.snapshot.slots[3],
                                      nowMs: nowMs,
                                      onTap: () => widget.onSlotTap(
                                        widget.snapshot.slots[3],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < 4; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: _CrateSlotTile(
                                  slot: widget.snapshot.slots[i],
                                  nowMs: nowMs,
                                  compactRow: true,
                                  onTap: () => widget.onSlotTap(
                                    widget.snapshot.slots[i],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CrateSlotTile extends StatelessWidget {
  const _CrateSlotTile({
    required this.slot,
    required this.nowMs,
    required this.onTap,
    this.compactRow = false,
  });

  final MatchCrateSlot slot;
  final int nowMs;
  final VoidCallback onTap;
  final bool compactRow;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final status = slot.effectiveStatusAt(nowMs);

    if (status == MatchCrateStatus.empty) {
      return Semantics(
        label: 'Boş kasa slotu ${slot.slotIndex + 1}',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: ValueKey('match-crate-slot-${slot.slotIndex}'),
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: CustomPaint(
              painter: _DashedRectPainter(
                color: dark
                    ? Colors.white.withValues(alpha: 0.22)
                    : p.border.withValues(alpha: 0.90),
                radius: 12,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compactRow ? 4 : 6,
                  vertical: compactRow ? 10 : 14,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: dark
                          ? Colors.white.withValues(alpha: 0.45)
                          : p.muted.withValues(alpha: 0.78),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Maç kazan',
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: text.labelSmall?.copyWith(
                          color: dark
                              ? Colors.white.withValues(alpha: 0.54)
                              : p.muted,
                          fontWeight: FontWeight.w700,
                        ),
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

    final rStyle = MatchdayRarityStyle.fromKey(slot.rarity, p, dark: dark);
    final isReady = status == MatchCrateStatus.ready;
    final isUnlocking = status == MatchCrateStatus.unlocking;
    final showAdBadge = isUnlocking && slot.adSpeedupsUsed < slot.maxAdSpeedups;
    final remaining = slot.remainingAt(nowMs);
    final progress = slot.progressAt(nowMs);
    final iconData = switch (slot.crateId) {
      'match_champions' => Icons.workspace_premium_rounded,
      'match_derby' => Icons.local_fire_department_rounded,
      'match_tactics' => Icons.bolt_rounded,
      'match_stadium' => Icons.stadium_rounded,
      _ => Icons.sports_soccer_rounded,
    };
    final crateSize = compactRow ? 52.0 : 56.0;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('match-crate-slot-${slot.slotIndex}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compactRow ? 2 : 4,
                showAdBadge ? 14 : 4,
                compactRow ? 2 : 4,
                4,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: crateSize + 4,
                      height: crateSize + 4,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Soft ground aura beneath the 3D crate.
                          Container(
                            key: isReady
                                ? ValueKey(
                                    'match-crate-ready-glow-${slot.slotIndex}',
                                  )
                                : null,
                            width: crateSize + 4,
                            height: crateSize + 4,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: isReady
                                    ? [
                                        PitchColors.lime.withValues(
                                          alpha: dark ? 0.50 : 0.36,
                                        ),
                                        PitchColors.goldBright.withValues(
                                          alpha: dark ? 0.24 : 0.16,
                                        ),
                                        Colors.transparent,
                                      ]
                                    : [
                                        rStyle.borderColor.withValues(
                                          alpha: dark ? 0.24 : 0.14,
                                        ),
                                        Colors.transparent,
                                      ],
                              ),
                            ),
                          ),
                          ArenaJeCrateImage(
                            crateId: slot.crateId,
                            size: crateSize,
                            fallback: Center(
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: isReady
                                      ? PitchColors.lime.withValues(alpha: 0.22)
                                      : rStyle.badgeBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: (isReady
                                            ? PitchColors.lime
                                            : rStyle.borderColor)
                                        .withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Icon(
                                  iconData,
                                  size: 18,
                                  color: isReady ? p.limeInk : rStyle.badgeFg,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        slot.shortTitle.isNotEmpty
                            ? slot.shortTitle
                            : slot.title,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: text.labelSmall?.copyWith(
                          color: dark ? Colors.white : p.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (isReady)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          key: ValueKey('match-crate-ready-${slot.slotIndex}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PitchColors.lime,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: PitchColors.lime.withValues(
                                  alpha: dark ? 0.45 : 0.22,
                                ),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Text(
                            'AÇ!',
                            maxLines: 1,
                            style: text.labelSmall?.copyWith(
                              color: PitchColors.onAction,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      )
                    else if (isUnlocking) ...[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatCrateCountdown(remaining),
                          key: ValueKey('match-crate-timer-${slot.slotIndex}'),
                          maxLines: 1,
                          style: text.labelSmall?.copyWith(
                            color: p.accent,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: dark
                              ? Colors.white.withValues(alpha: 0.14)
                              : p.border.withValues(alpha: 0.55),
                          valueColor: AlwaysStoppedAnimation<Color>(p.accent),
                        ),
                      ),
                    ] else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatCrateDurationShort(slot.durationMs),
                          maxLines: 1,
                          style: text.labelSmall?.copyWith(
                            color: dark
                                ? Colors.white.withValues(alpha: 0.68)
                                : p.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (showAdBadge)
              Positioned(
                top: 0,
                child: Container(
                  key: ValueKey('match-crate-ad-badge-${slot.slotIndex}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? p.success.withValues(alpha: 0.26)
                        : PitchColors.lime.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: dark
                          ? PitchColors.lime.withValues(alpha: 0.78)
                          : p.limeInk.withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '-60dk',
                    maxLines: 1,
                    style: text.labelSmall?.copyWith(
                      fontSize: 8.5,
                      height: 1.0,
                      fontWeight: FontWeight.w900,
                      color: dark ? PitchColors.lime : PitchColors.onAction,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
          Radius.circular(radius),
        ),
      );
    const dashLength = 5.0;
    const gapLength = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// Compact home-screen strip showing active timed Meta Boosts (e.g. `2x Coin · 18s`).
class ActiveMetaBoostStrip extends StatelessWidget {
  const ActiveMetaBoostStrip({
    super.key,
    required this.snapshot,
    this.onTap,
    this.clock,
  });

  final MetaBoostsSnapshot? snapshot;
  final VoidCallback? onTap;
  final DateTime Function()? clock;

  static String _shortBadgeLabel(String boostId, Duration remaining) {
    final rem = formatMetaBoostRemaining(remaining);
    final prefix = switch (boostId) {
      'meta_double_coin' => '2x Coin',
      'meta_double_wheel' => '2x Çark',
      'meta_double_season_xp' => '2x Sezon',
      'meta_ad_free_day' => 'Reklamsız',
      _ => 'Takviye',
    };
    return '$prefix · $rem';
  }

  static IconData _iconFor(String boostId) => switch (boostId) {
    'meta_double_coin' => Icons.toll_rounded,
    'meta_double_wheel' => Icons.auto_awesome_rounded,
    'meta_double_season_xp' => Icons.military_tech_rounded,
    'meta_ad_free_day' => Icons.visibility_off_rounded,
    _ => Icons.bolt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    if (snap == null) return const SizedBox.shrink();
    final active = snap.activeTimedBoosts((clock ?? DateTime.now)());
    if (active.isEmpty) return const SizedBox.shrink();

    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('home-active-meta-boosts-strip'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: p.glass,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: p.accent.withValues(alpha: dark ? 0.45 : 0.35),
              ),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.bolt_rounded, size: 15, color: p.accent),
                for (final item in active)
                  Builder(
                    builder: (_) {
                      final st = metaBoostRarityStyle(
                        item.def.rarity,
                        p,
                        dark: dark,
                      );
                      return Container(
                        key: ValueKey('home-active-boost-${item.def.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: st.badgeBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: st.borderColor.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _iconFor(item.def.id),
                              size: 13,
                              color: st.badgeFg,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _shortBadgeLabel(item.def.id, item.remaining),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  color: st.badgeFg,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
