import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../online/online_mode_catalog.dart';
import '../online/online_mode_route.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'hub_ui.dart';

/// A mode's own menu links straight to a friend room, so a friend match does
/// not need the Online menu first. Each entry: online mode, title, short specs.
class FriendRoomSection extends StatelessWidget {
  const FriendRoomSection({super.key, required this.modes});
  final List<(OnlinePlayMode, String, String)> modes;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.groups_rounded, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Arkadaşınla oyna',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Oda kur, kodu paylaş veya arkadaşının koduyla katıl. Dostluk maçları '
          'Elo ve ödül vermez; Google hesabı gerekir.',
          style: text.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 12),
        for (final (mode, title, specs) in modes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MatchdayVipPanel(
              key: ValueKey('friend-room-${mode.wireName}'),
              accentColor: mode.color,
              borderRadius: 18,
              padding: const EdgeInsets.all(14),
              topHighlightColors: [
                Colors.transparent,
                PitchColors.goldBright.withValues(alpha: dark ? 0.45 : 0.26),
                mode.color.withValues(alpha: dark ? 0.62 : 0.34),
                Colors.transparent,
              ],
              onTap: () => Navigator.of(context).push(
                LinkballRoute(
                  modern: true,
                  builder: (_) => onlineModePage(mode, playKind: 'friend'),
                ),
              ),
              child: Row(
                children: [
                  Builder(
                    builder: (_) {
                      final assetPath = arenaJeAssetForOnlineWire(
                        mode.wireName,
                      );
                      final fallback = HubIconBox(
                        mode.icon,
                        size: 46,
                        color: mode.color,
                      );
                      if (assetPath == null) return fallback;
                      return ArenaJeEmblemBadge(
                        assetPath: assetPath,
                        size: 46,
                        accent: mode.color,
                        fallback: Icon(
                          mode.icon,
                          size: 22,
                          color: mode.color,
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          specs,
                          style: text.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, color: mode.color),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
