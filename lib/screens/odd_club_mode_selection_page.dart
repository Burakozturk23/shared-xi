import 'package:flutter/material.dart';

import '../app/game_audio.dart';
import '../app/route_appearance.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'odd_club_page.dart';

class OddClubModeSelectionPage extends StatelessWidget {
  const OddClubModeSelectionPage({super.key});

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
        title: const Text('Sahte Kulüp'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: GameContent(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              HubHeroCard(
                accent: p.gold,
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ArenaJeEmblemBadge(
                      assetPath: kArenaJeModeFakeClubAsset,
                      size: 58,
                      accent: p.gold,
                      fallback: HubIconBox(
                        Icons.search_off_rounded,
                        size: 52,
                        color: p.gold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kariyerdeki yabancıyı bul',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Futbolcunun oynamadığı kulübü seç. Kendi hızında ilerle veya zamana karşı yarış.',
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
                title: 'Sonsuz Seri',
                icon: Icons.all_inclusive,
                specs: 'Süresiz · 3 can · 1 ücretsiz 50/50 · kalıcı rekor',
                onTap: () => Navigator.push(
                  context,
                  LinkballRoute(
                    modern: true,
                    builder: (_) => const OddClubPage(timed: false),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ModeStyleCard(
                title: 'Hız Serisi',
                icon: Icons.timer_outlined,
                specs: '10 soru · soru başına 10 saniye · 3 can · yardımsız',
                onTap: () => Navigator.push(
                  context,
                  LinkballRoute(
                    modern: true,
                    builder: (_) => const MusicScene(
                      track: MusicTrack.rush,
                      child: OddClubPage(timed: true),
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
