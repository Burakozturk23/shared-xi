import 'package:flutter/material.dart';

import '../app/bot_game_catalog.dart';
import '../app/game_launcher.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

/// A controller, board and timer are created only after the play action.
class BotGameDetailPage extends StatefulWidget {
  const BotGameDetailPage({super.key, required this.game});
  final BotGameDefinition game;

  @override
  State<BotGameDetailPage> createState() => _BotGameDetailPageState();
}

class _BotGameDetailPageState extends State<BotGameDetailPage> {
  bool _launching = false;

  Future<void> _start() async {
    if (_launching) return;
    setState(() => _launching = true);
    try {
      await GameLauncher.open(context, widget.game.entry);
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  String? _assetFor(BotGameDefinition game) {
    if (game == BotGameCatalog.loto) return kArenaJeModeLotoAsset;
    if (game == BotGameCatalog.cinko) return kArenaJeModeCinkoAsset;
    if (game == BotGameCatalog.teamRace) return kArenaJeModeDuelAsset;
    if (game == BotGameCatalog.five) return kArenaJeHudCrestAsset;
    if (BotGameCatalog.gridVariants.contains(game)) {
      return kArenaJeModeGridAsset;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final type = Theme.of(context).textTheme;
    final emblemAsset = _assetFor(game);
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(game.entry.title),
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
          bottom: false,
          child: ListView(
            key: PageStorageKey('bot-rules-${game.entry.title}'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              MatchdayVipPanel(
                accentColor: p.accent,
                borderRadius: 22,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (emblemAsset != null)
                      ArenaJeEmblemBadge(
                        assetPath: emblemAsset,
                        size: 62,
                        accent: p.accent,
                        fallback: Icon(
                          game.entry.icon,
                          color: p.accent,
                          size: 30,
                        ),
                      )
                    else
                      HubIconBox(game.entry.icon, size: 60, color: p.accent),
                    const SizedBox(height: 14),
                    Text(game.goal, style: type.headlineSmall),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in game.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: dark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : p.raised,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: dark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : p.border,
                              ),
                            ),
                            child: Text(tag, style: type.labelSmall),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const PitchSectionTitle('Nasıl oynanır?'),
              MatchdayVipPanel(
                borderRadius: 18,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(
                  children: [
                    for (var i = 0; i < game.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(
                                  alpha: dark ? 0.16 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                (i + 1).toString().padLeft(2, '0'),
                                style: type.labelMedium?.copyWith(
                                  color: p.accent,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    game.steps[i].$1,
                                    style: type.titleSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    game.steps[i].$2,
                                    style: type.bodyMedium?.copyWith(
                                      color: p.muted,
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
              ),
              const SizedBox(height: 12),
              MatchdayVipPanel(
                accentColor: PitchColors.goldBright,
                borderRadius: 18,
                padding: const EdgeInsets.all(16),
                topHighlightColors: [
                  Colors.transparent,
                  PitchColors.goldBright.withValues(alpha: dark ? 0.70 : 0.40),
                  Colors.white.withValues(alpha: dark ? 0.25 : 0.45),
                  Colors.transparent,
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.emoji_events_outlined,
                          size: 18,
                          color: dark ? PitchColors.goldBright : p.gold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Skor ve kazanma',
                            style: type.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      game.scoring,
                      style: type.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Material(
          color: dark
              ? const Color(0xFF0B161E).withValues(alpha: 0.94)
              : p.surface.withValues(alpha: 0.96),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 1.2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.52 : 0.30,
                      ),
                      p.accent.withValues(alpha: dark ? 0.60 : 0.38),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: PitchAction(
                  label: _launching ? 'Oyun hazırlanıyor…' : game.action,
                  icon: Icons.play_arrow_rounded,
                  busy: _launching,
                  onPressed: _launching ? null : _start,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
