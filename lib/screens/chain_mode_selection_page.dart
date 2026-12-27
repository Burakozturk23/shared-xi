import 'package:flutter/material.dart';

import '../app/game_audio.dart';
import '../app/route_appearance.dart';
import '../models/chain_state.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'chain_page.dart';

class ChainModeSelectionPage extends StatelessWidget {
  const ChainModeSelectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ManagerVipScaffold(
      variant: StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Kariyer Zinciri'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: GameContent(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              HubHeroCard(
                accent: p.accent,
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ArenaJeEmblemBadge(
                      assetPath: kArenaJeModeCareerChainAsset,
                      size: 58,
                      accent: p.accent,
                      fallback: HubIconBox(
                        Icons.hub_outlined,
                        size: 52,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kulüpler arasında bir bağ kur.',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Ortak futbolcuları bul. Kendi hızında en kısa yolu çöz veya zamana karşı yarış.',
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Oyun tarzını seç',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              ModeStyleCard(
                title: 'Zincir Ustalığı',
                specs: 'Süre yok · En az hamle · PAR hedefi',
                icon: Icons.psychology_outlined,
                onTap: () => Navigator.push(
                  context,
                  LinkballRoute(
                    builder: (_) =>
                        const ChainPage(mode: ChainGameMode.mastermind),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ModeStyleCard(
                title: 'Zincir Sprinti',
                specs:
                    '60 sn başlangıç · Zincir başına +5 sn · En fazla 180 sn',
                icon: Icons.timer_outlined,
                onTap: () => Navigator.push(
                  context,
                  LinkballRoute(
                    builder: (_) => const MusicScene(
                      track: MusicTrack.rush,
                      child: ChainPage(mode: ChainGameMode.blitz),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
