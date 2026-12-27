import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/bot_game_catalog.dart';
import '../app/route_appearance.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_mode_card.dart';
import '../widgets/grid_club_pool_picker.dart';
import '../widgets/grid_friend_section.dart';
import '../widgets/stadium_backdrop.dart';
import 'bot_game_detail_page.dart';

class VsBotGridModeSelectionPage extends StatelessWidget {
  const VsBotGridModeSelectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Grid'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    PitchColors.goldBright.withValues(
                      alpha: dark ? 0.55 : 0.34,
                    ),
                    p.border.withValues(alpha: dark ? 0.65 : 0.85),
                    p.accent.withValues(alpha: dark ? 0.55 : 0.34),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Text('Tahtayı sen çöz.', style: text.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Oyuncuyu bul, kriteri çöz veya bağlantıyı kendin kur.',
                style: text.bodyMedium?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 18),
              const GridClubPoolPicker(),
              const SizedBox(height: 16),
              for (final game in BotGameCatalog.gridVariants)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: BotModeCard(
                    title: game.entry.title,
                    subtitle: game.entry.subtitle,
                    icon: game.entry.icon,
                    assetPath: kArenaJeModeGridAsset,
                    tags: game.tags,
                    onTap: () {
                      AppFeedback.selection();
                      Navigator.of(context).push(
                        LinkballRoute(
                          builder: (_) => BotGameDetailPage(game: game),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              const GridFriendSection(),
            ],
          ),
        ),
      ),
    );
  }
}
