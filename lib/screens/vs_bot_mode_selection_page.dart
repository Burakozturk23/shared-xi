import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/bot_game_catalog.dart';
import '../app/route_appearance.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_mode_card.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_tile.dart';
import '../widgets/stadium_backdrop.dart';
import 'bot_game_detail_page.dart';
import 'vs_bot_grid_mode_selection_page.dart';

class VsBotModeSelectionPage extends StatelessWidget {
  const VsBotModeSelectionPage({super.key});

  void _open(BuildContext context, Widget page) {
    AppFeedback.selection();
    Navigator.of(context).push(LinkballRoute(builder: (_) => page));
  }

  Widget _card(
    BuildContext context,
    BotGameDefinition game, {
    String? badge,
    String? assetPath,
    bool featured = false,
    bool accentFooter = true,
  }) => BotModeCard(
    title: game.entry.title,
    subtitle: game.entry.subtitle,
    icon: game.entry.icon,
    tags: game.tags,
    badge: badge,
    assetPath: assetPath,
    featured: featured,
    fillHeight: !featured,
    accentFooter: accentFooter,
    onTap: () => _open(context, BotGameDetailPage(game: game)),
  );

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final glassPillBg = dark
        ? const Color(0xFF10202A).withValues(alpha: 0.88)
        : p.raised;
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Botla oyna'),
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
            key: const PageStorageKey('bot-games'),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text('Rakibin hazır.', style: text.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Bir oyun seç, kurallara göz at ve sahaya çık.',
                style: text.bodyMedium?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 16),
              MatchdayVipPanel(
                accentColor: p.accent,
                borderRadius: 22,
                padding: const EdgeInsets.all(16),
                topHighlightColors: [
                  Colors.transparent,
                  PitchColors.goldBright.withValues(alpha: dark ? 0.68 : 0.38),
                  p.accent.withValues(alpha: dark ? 0.76 : 0.45),
                  Colors.transparent,
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: dark
                                ? const Color(
                                    0xFF10202A,
                                  ).withValues(alpha: 0.92)
                                : p.tint,
                            gradient: RadialGradient(
                              center: const Alignment(0, -0.3),
                              radius: 0.95,
                              colors: [
                                p.accent.withValues(alpha: dark ? 0.28 : 0.16),
                                Colors.transparent,
                              ],
                            ),
                            border: Border.all(
                              color: p.accent.withValues(
                                alpha: dark ? 0.55 : 0.42,
                              ),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: p.accent.withValues(
                                  alpha: dark ? 0.22 : 0.10,
                                ),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.smart_toy_outlined,
                            color: p.accent,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TAKTİK BOT',
                                style: hubCaps(context, color: p.accent),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Seviyeni sen seç',
                                style: text.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Zorluk seçilen oyunlarda botun hızı ve isabeti seviyene göre değişir.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: dark
                          ? Colors.white.withValues(alpha: 0.10)
                          : p.border,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        HubPill(
                          'Kolay · Orta · Zor',
                          icon: Icons.tune_rounded,
                          color: p.text,
                          background: glassPillBg,
                        ),
                        HubPill(
                          'Hesap gerekmez',
                          icon: Icons.sports_soccer_outlined,
                          color: p.text,
                          background: glassPillBg,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _card(
                context,
                BotGameCatalog.loto,
                featured: true,
                badge: 'SÜRELİ',
                assetPath: kArenaJeModeLotoAsset,
              ),
              const SizedBox(height: 16),
              PitchTileGrid(
                children: [
                  _card(
                    context,
                    BotGameCatalog.teamRace,
                    badge: 'DÜELLO',
                    assetPath: kArenaJeModeDuelAsset,
                  ),
                  BotModeCard(
                    title: 'Grid',
                    subtitle: 'Klasik, Tersten veya Rastgele Grid ile yarış.',
                    icon: Icons.grid_view_rounded,
                    tags: const ['3 oyun türü', 'Sıra tabanlı'],
                    badge: 'KLASİK',
                    assetPath: kArenaJeModeGridAsset,
                    fillHeight: true,
                    accentFooter: false,
                    onTap: () =>
                        _open(context, const VsBotGridModeSelectionPage()),
                  ),
                  _card(
                    context,
                    BotGameCatalog.cinko,
                    badge: 'STRATEJİ',
                    assetPath: kArenaJeModeCinkoAsset,
                  ),
                  _card(
                    context,
                    BotGameCatalog.five,
                    badge: 'KULÜP',
                    assetPath: kArenaJeHudCrestAsset,
                    accentFooter: false,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
