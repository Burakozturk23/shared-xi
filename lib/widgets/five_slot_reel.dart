import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'grid_criterion_label.dart';

/// Random Five rounds: the five clubs of the current five. A new five spins in
/// like a slot machine: each reel rolls through other clubs and lands on its
/// club, top to bottom. Dots after a club show whose answer covers it.
class FiveSlotReel extends StatefulWidget {
  const FiveSlotReel({
    super.key,
    required this.round,
    required this.clubs,
    this.decoys = const [],
    this.marks = const {},
  });

  /// The five's number; a new number spins the reels.
  final int round;
  final List<Map<String, dynamic>> clubs;

  /// Other clubs the reels roll through before they land.
  final List<Map<String, dynamic>> decoys;

  /// Club id -> the colours of the answers that cover it.
  final Map<String, List<Color>> marks;

  static const rowHeight = 58.0;
  static const spin = Duration(milliseconds: 1500);

  @override
  State<FiveSlotReel> createState() => _FiveSlotReelState();
}

class _FiveSlotReelState extends State<FiveSlotReel>
    with SingleTickerProviderStateMixin {
  late final AnimationController reels = AnimationController(
    vsync: this,
    duration: FiveSlotReel.spin,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!reels.isAnimating && reels.value == 0) _spin();
  }

  @override
  void didUpdateWidget(FiveSlotReel old) {
    super.didUpdateWidget(old);
    if (old.round != widget.round) _spin();
  }

  void _spin() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      reels.value = 1;
    } else {
      reels.forward(from: 0);
    }
  }

  @override
  void dispose() {
    reels.dispose();
    super.dispose();
  }

  /// Fallback popular clubs so Round 1 reels still spin when [decoys] is empty.
  static const List<Map<String, dynamic>> _fallbackDecoys = [
    {'id': 'club:141', 'type': 'club', 'value': '141', 'label': 'Galatasaray'},
    {'id': 'club:36', 'type': 'club', 'value': '36', 'label': 'Fenerbahçe'},
    {'id': 'club:114', 'type': 'club', 'value': '114', 'label': 'Beşiktaş'},
    {'id': 'club:418', 'type': 'club', 'value': '418', 'label': 'Real Madrid'},
    {'id': 'club:131', 'type': 'club', 'value': '131', 'label': 'Barcelona'},
    {'id': 'club:13', 'type': 'club', 'value': '13', 'label': 'Atlético Madrid'},
    {'id': 'club:11', 'type': 'club', 'value': '11', 'label': 'Arsenal'},
    {'id': 'club:31', 'type': 'club', 'value': '31', 'label': 'Liverpool'},
    {'id': 'club:631', 'type': 'club', 'value': '631', 'label': 'Chelsea'},
    {'id': 'club:281', 'type': 'club', 'value': '281', 'label': 'Manchester City'},
    {'id': 'club:27', 'type': 'club', 'value': '27', 'label': 'Bayern Münih'},
    {'id': 'club:16', 'type': 'club', 'value': '16', 'label': 'Borussia Dortmund'},
    {'id': 'club:5', 'type': 'club', 'value': '5', 'label': 'AC Milan'},
    {'id': 'club:46', 'type': 'club', 'value': '46', 'label': 'Inter'},
    {'id': 'club:506', 'type': 'club', 'value': '506', 'label': 'Juventus'},
    {'id': 'club:583', 'type': 'club', 'value': '583', 'label': 'PSG'},
  ];

  /// What reel [i] rolls through: other clubs, then its own.
  List<Map<String, dynamic>> strip(int i) {
    final target = widget.clubs[i];
    final filtered = [
      for (final d in widget.decoys)
        if (!widget.clubs.any((k) => k['id'] == d['id'])) d,
    ];
    final pool = filtered.isNotEmpty
        ? filtered
        : [
            for (final d in _fallbackDecoys)
              if (!widget.clubs.any((k) => k['id'] == d['id'])) d,
          ];
    final n = 7 + i * 2;
    return [
      for (var k = 0; k < n && pool.isNotEmpty; k++)
        pool[(widget.round * 11 + i * 5 + k * 3) % pool.length],
      target,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ArenaCard(
      glow: p.accent,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: AnimatedBuilder(
        animation: reels,
        builder: (context, _) => Column(
          children: [
            for (var i = 0; i < widget.clubs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _reel(context, i),
              ),
          ],
        ),
      ),
    );
  }

  Widget _reel(BuildContext context, int i) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Reels start together and land one after another.
    final end = (.55 + i * .1125).clamp(0.0, 1.0);
    final t = Curves.easeOutCubic.transform(
      (reels.value / end).clamp(0.0, 1.0),
    );
    final items = strip(i);
    final landed = t >= 1;
    final pos = t * (items.length - 1);
    final index = pos.floor().clamp(0, items.length - 1);
    final frac = pos - index;
    const h = FiveSlotReel.rowHeight;
    final id = '${widget.clubs[i]['id']}';
    final dots = landed ? widget.marks[id] ?? const <Color>[] : const <Color>[];
    final baseColor = dark
        ? (landed
              ? const Color(0xFF0F1D26).withValues(alpha: 0.92)
              : const Color(0xFF132430).withValues(alpha: 0.90))
        : (landed ? p.surface : p.raised);
    final rowColor = dots.isNotEmpty
        ? Color.alphaBlend(
            dots.first.withValues(alpha: dark ? 0.14 : 0.08),
            baseColor,
          )
        : baseColor;
    final topSheenColor = dots.isNotEmpty
        ? dots.first.withValues(alpha: dark ? 0.72 : 0.48)
        : !landed
        ? PitchColors.goldBright.withValues(alpha: dark ? 0.60 : 0.42)
        : Colors.white.withValues(alpha: dark ? 0.14 : 0.08);
    return Container(
      key: ValueKey('five-reel-$i'),
      height: h,
      decoration: BoxDecoration(
        color: rowColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dots.isNotEmpty
              ? dots.first.withValues(alpha: 0.78)
              : landed
              ? (dark ? Colors.white.withValues(alpha: 0.12) : p.border)
              : Arena.lime.withValues(alpha: 0.58),
          width: dots.isNotEmpty ? 1.4 : (!landed ? 1.25 : 1.0),
        ),
        boxShadow: [
          BoxShadow(
            color: dots.isNotEmpty
                ? dots.first.withValues(alpha: dark ? 0.22 : 0.10)
                : Colors.black.withValues(alpha: dark ? 0.24 : 0.05),
            blurRadius: dots.isNotEmpty ? 12 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 10,
            right: 10,
            top: 0,
            height: 1.4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    topSheenColor,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: -frac * h,
            height: h,
            child: _club(context, items[index], dots, spinning: !landed),
          ),
          if (!landed && index + 1 < items.length)
            Positioned(
              left: 0,
              right: 0,
              top: (1 - frac) * h,
              height: h,
              child: _club(context, items[index + 1], const [], spinning: true),
            ),
        ],
      ),
    );
  }

  Widget _club(
    BuildContext context,
    Map<String, dynamic> k,
    List<Color> dots, {
    required bool spinning,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final label = GridCriterionLabel.text(k);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Opacity(
            opacity: spinning ? .6 : 1,
            child: CriterionMark(
              ArenaCriterion({...k, 'label': label}),
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: spinning ? p.muted : p.text,
              ),
            ),
          ),
          for (final c in dots)
            Padding(
              padding: const EdgeInsets.only(left: 5),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.withValues(alpha: dark ? 0.22 : 0.14),
                  border: Border.all(
                    color: c.withValues(alpha: dark ? 0.85 : 0.72),
                    width: 1.3,
                  ),
                ),
                child: Icon(Icons.check_rounded, size: 15, color: c),
              ),
            ),
        ],
      ),
    );
  }
}
