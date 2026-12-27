import 'package:flutter/material.dart';

import '../models/club.dart';
import '../theme/ortak_saha_theme.dart';
import 'club_badge.dart';

/// Content-driven cards; use a single column for narrow accessibility layouts.
class FakeClubOptions extends StatelessWidget {
  const FakeClubOptions({
    super.key,
    required this.options,
    required this.onSelected,
    this.selectedId,
    this.fakeClubId,
    this.eliminated = const [],
    this.confirmed = const [],
  });
  final List<Map<String, dynamic>> options;
  final ValueChanged<int>? onSelected;
  final int? selectedId, fakeClubId;
  final List<int> eliminated, confirmed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          constraints.maxWidth < 360 &&
              MediaQuery.textScalerOf(context).scale(1) > 1.3
          ? 1
          : 2;
      return Column(
        children: [
          for (var i = 0; i < options.length; i += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < columns; column++) ...[
                      if (column > 0) const SizedBox(width: 10),
                      Expanded(
                        child: i + column < options.length
                            ? _card(context, options[i + column])
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _card(BuildContext context, Map<String, dynamic> option) {
    final club = Club.fromJson(option), colors = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final removed = eliminated.contains(club.id),
        verified = confirmed.contains(club.id);
    final revealed = fakeClubId != null,
        fake = fakeClubId == club.id,
        selected = selectedId == club.id;
    final label = revealed
        ? (fake ? 'Sahte kulüp' : 'Oynadı')
        : removed
        ? 'Elendi · oynadı'
        : verified
        ? 'Doğrulandı · oynadı'
        : selected
        ? 'Seçildi'
        : 'Seç';
    final icon = revealed
        ? (fake ? Icons.search_off : Icons.check_circle_outline)
        : removed
        ? Icons.remove_circle_outline
        : verified
        ? Icons.verified_outlined
        : selected
        ? Icons.radio_button_checked
        : Icons.radio_button_off;

    final isWrongChoice = revealed && selected && !fake;
    final isDimmed = (revealed && !fake && !selected) || (!revealed && removed);
    final Color edge = revealed
        ? (fake
              ? colors.success
              : isWrongChoice
              ? colors.error
              : (dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : colors.border.withValues(alpha: 0.7)))
        : selected
        ? colors.accent
        : verified
        ? colors.accent.withValues(alpha: dark ? 0.65 : 0.50)
        : removed
        ? (dark ? Colors.white.withValues(alpha: 0.08) : colors.border)
        : (dark ? Colors.white.withValues(alpha: 0.15) : colors.border);

    final baseGlass = dark
        ? colors.glass.withValues(alpha: isDimmed ? 0.62 : 0.90)
        : colors.surface.withValues(alpha: isDimmed ? 0.72 : 0.96);
    final Color bg = revealed && fake
        ? Color.alphaBlend(
            colors.success.withValues(alpha: dark ? 0.22 : 0.13),
            baseGlass,
          )
        : isWrongChoice
        ? Color.alphaBlend(
            colors.error.withValues(alpha: dark ? 0.22 : 0.13),
            baseGlass,
          )
        : !revealed && selected
        ? Color.alphaBlend(
            colors.accent.withValues(alpha: dark ? 0.20 : 0.12),
            baseGlass,
          )
        : !revealed && verified
        ? Color.alphaBlend(
            colors.accent.withValues(alpha: dark ? 0.10 : 0.07),
            baseGlass,
          )
        : baseGlass;

    final emphasized =
        (revealed && (fake || isWrongChoice)) || (!revealed && selected);
    final topSheen = emphasized
        ? edge.withValues(alpha: dark ? 0.85 : 0.55)
        : verified
        ? colors.accent.withValues(alpha: dark ? 0.45 : 0.30)
        : Colors.white.withValues(alpha: dark ? 0.14 : 0.08);
    final radius = BorderRadius.circular(16);

    return Semantics(
      button: true,
      selected: selected,
      label: '${club.name}, $label',
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.all(
            color: edge,
            width: emphasized ? 2.0 : (verified ? 1.3 : 1.0),
          ),
          boxShadow: [
            BoxShadow(
              color: emphasized
                  ? edge.withValues(alpha: dark ? 0.24 : 0.12)
                  : Colors.black.withValues(alpha: dark ? 0.22 : 0.05),
              blurRadius: emphasized ? 14 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onSelected == null || removed || verified
                ? null
                : () => onSelected!(club.id),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 12,
                  right: 12,
                  height: 1.4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          topSheen,
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Opacity(
                  opacity: isDimmed ? 0.64 : 1.0,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClubBadge(club: club, size: 42),
                          const SizedBox(height: 10),
                          Text(
                            club.name,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            icon,
                            size: 20,
                            color: emphasized || verified ? edge : colors.muted,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: emphasized || verified
                                      ? edge
                                      : colors.muted,
                                  fontWeight: emphasized
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                          ),
                        ],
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
