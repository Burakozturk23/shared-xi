import 'package:flutter/material.dart';
import '../models/club.dart';
import '../theme/ortak_saha_theme.dart';
import 'club_badge.dart';

/// Content-driven cards; use a single column for narrow accessibility layouts.
class FakeClubOptions extends StatelessWidget {
  const FakeClubOptions({super.key, required this.options, required this.onSelected,
    this.selectedId, this.fakeClubId, this.eliminated = const [], this.confirmed = const []});
  final List<Map<String, dynamic>> options;
  final ValueChanged<int>? onSelected;
  final int? selectedId, fakeClubId;
  final List<int> eliminated, confirmed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final columns = constraints.maxWidth < 360 && MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 1 : 2;
    return Column(children: [
      for (var i = 0; i < options.length; i += columns)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: IntrinsicHeight(child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var column = 0; column < columns; column++) ...[
            if (column > 0) const SizedBox(width: 10),
            Expanded(child: i + column < options.length ? _card(context, options[i + column]) : const SizedBox()),
          ]],
        ))),
    ]);
  });
  Widget _card(BuildContext context, Map<String, dynamic> option) {
    final club = Club.fromJson(option), colors = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final removed = eliminated.contains(club.id), verified = confirmed.contains(club.id);
    final revealed = fakeClubId != null, fake = fakeClubId == club.id, selected = selectedId == club.id;
    final label = revealed ? fake ? 'Sahte kulüp' : 'Oynadı' : removed ? 'Elendi · oynadı' : verified ? 'Doğrulandı · oynadı' : selected ? 'Seçildi' : 'Seç';
    final icon = revealed ? fake ? Icons.search_off : Icons.check_circle_outline :
      removed ? Icons.remove_circle_outline : verified ? Icons.verified_outlined : selected ? Icons.radio_button_checked : Icons.radio_button_off;
    final Color edge = revealed
        ? (fake ? colors.success : (selected ? colors.error : (dark ? Colors.white.withValues(alpha: 0.12) : colors.border)))
        : selected
        ? colors.accent
        : (dark ? Colors.white.withValues(alpha: 0.14) : colors.border);
    final Color bg = dark
        ? (revealed && fake
              ? Color.lerp(const Color(0xFF0F1D26), colors.success, 0.22)!.withValues(alpha: 0.92)
              : revealed && selected && !fake
              ? Color.lerp(const Color(0xFF0F1D26), colors.error, 0.22)!.withValues(alpha: 0.92)
              : selected
              ? Color.lerp(const Color(0xFF0F1D26), colors.accent, 0.20)!.withValues(alpha: 0.92)
              : const Color(0xFF0F1D26).withValues(alpha: 0.88))
        : (selected || fake ? colors.tint : colors.surface.withValues(alpha: 0.96));
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      selected: selected,
      label: '${club.name}, $label',
      child: AnimatedContainer(
        duration: disableAnim ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.all(color: edge, width: selected || fake ? 1.8 : 1.0),
          boxShadow: selected || fake
              ? [BoxShadow(color: edge.withValues(alpha: dark ? 0.22 : 0.10), blurRadius: 12)]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onSelected == null || removed || verified ? null : () => onSelected!(club.id),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClubBadge(club: club, size: 42),
                  const SizedBox(height: 10),
                  Text(club.name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Icon(icon, size: 20, color: selected || fake ? edge : colors.muted),
                  const SizedBox(height: 4),
                  Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
