import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'brand_mark.dart';

/// Unified 5-tab Matchday curved bottom bar:
/// Mağaza | Modlar | [ARENA crest] | Günlük | Profil.
class MatchdayBottomNav extends StatelessWidget {
  const MatchdayBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.labels,
    this.dailyBadgeCount = 0,
  }) : assert(labels.length == 5);

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<String> labels;
  final int dailyBadgeCount;

  static const double _dockHeight = 66;
  static const double _archRise = 18;
  static const double _totalHeight = _dockHeight + _archRise;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final dockFill = dark ? p.surface.withValues(alpha: 0.92) : p.surface;

    return SizedBox(
      height: _totalHeight + bottomPadding,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (bottomPadding > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: bottomPadding + 2,
              child: ColoredBox(color: dockFill),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomPadding,
            height: _totalHeight,
            child: CustomPaint(
              painter: _CurvedDockPainter(
                fillColor: dockFill,
                wingBorderColor: p.border,
                leftGoldColor: PitchColors.goldBright.withValues(
                  alpha: dark ? 0.42 : 0.28,
                ),
                rightCyanColor: p.accent.withValues(alpha: dark ? 0.40 : 0.26),
                archGoldColor: p.gold.withValues(alpha: dark ? 0.72 : 0.52),
                archRise: _archRise,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _NavTabButton(
                      key: const ValueKey('nav-tab-0'),
                      label: labels[0],
                      icon: Icons.storefront_outlined,
                      selectedIcon: Icons.storefront_rounded,
                      selected: selectedIndex == 0,
                      onTap: () => onSelected(0),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      key: const ValueKey('nav-tab-1'),
                      label: labels[1],
                      icon: Icons.grid_view_outlined,
                      selectedIcon: Icons.grid_view_rounded,
                      selected: selectedIndex == 1,
                      onTap: () => onSelected(1),
                    ),
                  ),
                  Expanded(
                    child: _ArenaCenterTab(
                      key: const ValueKey('nav-tab-2'),
                      label: labels[2],
                      selected: selectedIndex == 2,
                      onTap: () => onSelected(2),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      key: const ValueKey('nav-tab-3'),
                      label: labels[3],
                      icon: Icons.calendar_month_outlined,
                      selectedIcon: Icons.calendar_month_rounded,
                      selected: selectedIndex == 3,
                      showDot: dailyBadgeCount > 0,
                      onTap: () => onSelected(3),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      key: const ValueKey('nav-tab-4'),
                      label: labels[4],
                      icon: Icons.emoji_events_outlined,
                      selectedIcon: Icons.emoji_events_rounded,
                      selected: selectedIndex == 4,
                      onTap: () => onSelected(4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
    this.showDot = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final bool showDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = p.accent;
    final fgColor = selected ? activeColor : p.muted;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: MatchdayBottomNav._dockHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: selected
                            ? activeColor.withValues(alpha: dark ? 0.14 : 0.10)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        selected ? selectedIcon : icon,
                        size: 22,
                        color: fgColor,
                      ),
                    ),
                    if (showDot)
                      Positioned(
                        right: 4,
                        top: 2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: PitchColors.lime,
                            border: Border.all(
                              color: p.surface,
                              width: 1.4,
                            ),
                            boxShadow: dark
                                ? [
                                    BoxShadow(
                                      color: PitchColors.lime.withValues(
                                        alpha: 0.7,
                                      ),
                                      blurRadius: 6,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? p.text : p.muted,
                      ),
                    ),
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

class _ArenaCenterTab extends StatelessWidget {
  const _ArenaCenterTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: MatchdayBottomNav._totalHeight,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  padding: const EdgeInsets.all(2.8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: selected
                          ? [
                              PitchColors.goldBright,
                              p.gold,
                              const Color(0xFF8F6A1E),
                            ]
                          : [
                              p.gold.withValues(alpha: 0.72),
                              p.border,
                              const Color(0xFF4F462C),
                            ],
                    ),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: p.gold.withValues(
                                alpha: dark ? 0.34 : 0.20,
                              ),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                            BoxShadow(
                              color: PitchColors.lime.withValues(
                                alpha: dark ? 0.22 : 0.10,
                              ),
                              blurRadius: 12,
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: dark ? 0.35 : 0.12,
                              ),
                              blurRadius: 8,
                            ),
                          ],
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: PitchColors.onAction,
                      border: Border.all(
                        color: selected
                            ? PitchColors.lime.withValues(alpha: 0.45)
                            : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const ClipOval(
                      child: BrandMark(size: 44, semanticLabel: null),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: selected ? p.limeInk : p.muted,
                      ),
                    ),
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

class _CurvedDockPainter extends CustomPainter {
  const _CurvedDockPainter({
    required this.fillColor,
    required this.wingBorderColor,
    required this.leftGoldColor,
    required this.rightCyanColor,
    required this.archGoldColor,
    required this.archRise,
  });

  final Color fillColor;
  final Color wingBorderColor;
  final Color leftGoldColor;
  final Color rightCyanColor;
  final Color archGoldColor;
  final double archRise;

  Path _topOutline(Size size) {
    final w = size.width;
    final cx = w * 0.5;
    final archHalf = (w * 0.18).clamp(54.0, 78.0);
    final shoulder = (archHalf * 0.62).clamp(28.0, 48.0);
    final baseY = archRise;

    return Path()
      ..moveTo(0, baseY)
      ..lineTo(cx - archHalf - shoulder, baseY)
      ..cubicTo(
        cx - archHalf * 0.78,
        baseY,
        cx - archHalf * 0.56,
        2,
        cx,
        2,
      )
      ..cubicTo(
        cx + archHalf * 0.56,
        2,
        cx + archHalf * 0.78,
        baseY,
        cx + archHalf + shoulder,
        baseY,
      )
      ..lineTo(w, baseY);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final top = _topOutline(size);
    final bodyPath = Path.from(top)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..shader = LinearGradient(
        colors: [
          leftGoldColor,
          wingBorderColor,
          archGoldColor,
          wingBorderColor,
          rightCyanColor,
        ],
        stops: const [0.0, 0.28, 0.50, 0.72, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(top, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedDockPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.wingBorderColor != wingBorderColor ||
      oldDelegate.leftGoldColor != leftGoldColor ||
      oldDelegate.rightCyanColor != rightCyanColor ||
      oldDelegate.archGoldColor != archGoldColor ||
      oldDelegate.archRise != archRise;
}
