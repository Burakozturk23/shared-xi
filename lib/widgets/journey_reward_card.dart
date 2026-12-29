import 'package:flutter/material.dart';
import '../controllers/journey_rewards_controller.dart';
import '../models/rewarded_ad_models.dart';
import '../services/journey_v2_store.dart';
import '../theme/ortak_saha_theme.dart';
import 'hub_ui.dart';
import 'manager_ui.dart';
import 'story_archive_ui.dart';

class JourneyRewardCard extends StatelessWidget {
  const JourneyRewardCard({
    super.key,
    required this.rewards,
    required this.journeyId,
    required this.chapter,
  });

  final JourneyRewardsController rewards;
  final String journeyId;
  final int chapter;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final receipt = rewardMap(rewards.rewards['player__$journeyId']);
    final paid = receipt['settled'] == true;
    final chapterPaid =
        rewardMap(rewards.rewards['chapter__$chapter'])['settled'] == true;
    final doubled =
        rewardMap(rewards.rewards['double__$chapter'])['settled'] == true;

    return StoryGlassPanel(
      accent: gold,
      highlighted: paid,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (paid) ...[
            Row(
              children: [
                Semantics(
                  label: 'Kariyer damgası kazanıldı',
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.limeInk.withValues(alpha: dark ? 0.18 : 0.12),
                      border: Border.all(
                        color: p.limeInk.withValues(alpha: dark ? 0.55 : 0.42),
                      ),
                    ),
                    child: Icon(
                      Icons.verified_rounded,
                      size: 28,
                      color: p.limeInk,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Kariyer damgan hazır',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ] else
            Text(
              'Kariyerini koleksiyonuna ekle',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              HubPill(
                '20 Coin',
                icon: Icons.toll_rounded,
                color: gold,
                background: gold.withValues(alpha: 0.14),
              ),
              HubPill(
                '40 XP',
                icon: Icons.bolt_rounded,
                color: p.accent,
                background: p.accent.withValues(alpha: 0.14),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            paid
                ? 'Ödül hesabına işlendi. Tekrar oynamak ikinci ödül vermez.'
                : 'Ödül, dört görevin sunucuda doğrulanmasından sonra bir kez hesabına eklenir. Bağlantı yoksa eşitlemeyi yeniden deneyebilirsin.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted, height: 1.5),
          ),
          if (chapterPaid) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: ManagerAppBarHairline(),
            ),
            Text(
              'Bölüm $chapter tamamlandı',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              doubled ? '160 bölüm coini · 120 XP' : '80 bölüm coini · 120 XP',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: gold,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'XP değişmez. İsteğe bağlı bonus bölüm başına bir kez alınır.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
            if (!doubled) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  side: BorderSide(color: gold.withValues(alpha: 0.55)),
                ),
                onPressed: rewards.busy
                    ? null
                    : () => rewards.action(
                        'story_double',
                        {'chapter': chapter},
                        ad: true,
                      ),
                icon: Icon(
                  rewards.pro
                      ? Icons.workspace_premium
                      : Icons.play_circle_outline,
                  color: gold,
                ),
                label: Text(
                  rewards.pro
                      ? 'Pro bonusunu al · +80 Coin'
                      : 'Reklam izle · +80 Coin',
                ),
              ),
            ],
          ],
          if (rewards.legend) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: ManagerAppBarHairline(),
            ),
            Row(
              children: [
                Icon(Icons.workspace_premium_rounded, color: gold, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Linkball Kariyer Efsanesi',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: gold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '32 kariyer tamamlandı. Final: 150 Coin + 300 XP, unvan ve vitrin çerçevesi.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: ManagerAppBarHairline(),
          ),
          Row(
            key: const ValueKey('journey-expansion-final'),
            children: [
              Icon(
                rewards.expansionFinalEarned
                    ? Icons.verified_rounded
                    : Icons.flag_outlined,
                color: rewards.expansionFinalEarned ? gold : p.muted,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${rewards.expansionFinalEarned ? '✓ ' : ''}$journeyCareerCount kariyer tam finali: '
                      '+${rewards.expansionFinalCoins} Coin · +${rewards.expansionFinalXp} XP',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: rewards.expansionFinalEarned ? gold : null,
                      ),
                    ),
                    Text(
                      rewards.expansionFinalEarned
                          ? 'Ödül hesabına işlendi.'
                          : 'Tüm $journeyCareerCount kariyer tamamlanınca bir kez verilir.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (rewards.message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                rewards.message!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.accent),
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: rewards.busy ? null : rewards.refresh,
              icon: const Icon(Icons.sync),
              label: Text(
                rewards.busy ? 'Ödüller eşitleniyor…' : 'Ödülleri kontrol et',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
