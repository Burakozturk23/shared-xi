import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import '../theme/ortak_saha_theme.dart';
import 'cosmetic_frame.dart';
import 'matchday_vs_card.dart';

/// Immutable cosmetic player summary built safely from online room payloads
/// (`room['cosmetics'][uid]`) with clean fallbacks for legacy/unpaired rooms.
class MatchdayPlayerIdentity {
  final String uid;
  final String displayName;
  final String subtitle;
  final String avatarId;
  final String frameId;
  final String vsCardId;
  final String kitId;
  final bool ready;
  final bool isBot;
  final bool waiting;
  final int? score;

  const MatchdayPlayerIdentity({
    required this.uid,
    required this.displayName,
    this.subtitle = '',
    this.avatarId = 'starter_ball',
    this.frameId = starterFrameId,
    this.vsCardId = starterVsCardId,
    this.kitId = '',
    this.ready = false,
    this.isBot = false,
    this.waiting = false,
    this.score,
  });

  factory MatchdayPlayerIdentity.fromRoomCosmetic({
    required String uid,
    required String displayName,
    Map<String, dynamic>? cosmetic,
    String? subtitle,
    bool ready = false,
    bool isBot = false,
    bool waiting = false,
    int? score,
  }) {
    final m = cosmetic ?? const <String, dynamic>{};
    final eloRaw = m['elo'];
    final elo = eloRaw is num ? eloRaw.toInt() : int.tryParse('$eloRaw');
    final avatar = m['avatarId']?.toString().trim() ?? '';
    final frame = m['frameId']?.toString().trim() ?? '';
    final vs = m['vsCardId']?.toString().trim() ?? '';
    final kit = m['kitId']?.toString().trim() ?? '';
    final sub = subtitle ??
        (waiting
            ? 'Rakip bekleniyor'
            : isBot
            ? 'Linkball Botu · Yapay Zekâ'
            : elo != null
            ? '$elo Elo${ready ? ' · Hazır ✓' : ''}'
            : ready
            ? 'Hazır ✓'
            : 'Maçta');

    return MatchdayPlayerIdentity(
      uid: uid,
      displayName: displayName,
      subtitle: sub,
      avatarId: avatar.isEmpty ? 'starter_ball' : avatar,
      frameId: frame.isEmpty ? starterFrameId : frame,
      vsCardId: vs.isEmpty ? starterVsCardId : vs,
      kitId: kit,
      ready: ready,
      isBot: isBot,
      waiting: waiting,
      score: score,
    );
  }
}

/// Side-by-side / vertical Matchday VS Entrance Banner shown in online 1v1
/// ready rooms, countdown gates, and duel match intros.
class MatchdayVsBanner extends StatelessWidget {
  final MatchdayPlayerIdentity me;
  final MatchdayPlayerIdentity opponent;
  final String? modeTitle;
  final String eyebrow;
  final bool animateEntrance;
  final bool waitingForOpponent;

  const MatchdayVsBanner({
    super.key,
    required this.me,
    required this.opponent,
    this.modeTitle,
    this.eyebrow = 'MAÇ EŞLEŞMESİ',
    this.animateEntrance = false,
    this.waitingForOpponent = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    Widget buildBody(double t) {
      final slideMe = (1 - t) * -14.0;
      final slideOpp = (1 - t) * 14.0;
      final crestScale = 0.85 + 0.15 * t;

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  eyebrow,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: p.gold,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                if (modeTitle != null && modeTitle!.trim().isNotEmpty)
                  Text(
                    modeTitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Transform.translate(
              offset: Offset(slideMe, 0),
              child: MatchIdentityCard(
                compact: true,
                eyebrow: me.ready ? 'SEN · HAZIR ✓' : 'SEN',
                displayName: me.displayName,
                subtitle: me.subtitle,
                avatarId: me.avatarId,
                frameId: me.frameId,
                vsCardId: me.vsCardId,
                kitId: me.kitId,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 1,
                      color: p.gold.withValues(alpha: 0.35),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Transform.scale(
                    scale: crestScale,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            p.gold.withValues(alpha: 0.24),
                            p.limeTint,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: p.gold.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        'VS',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: p.gold,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 1,
                      color: p.gold.withValues(alpha: 0.35),
                    ),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: Offset(slideOpp, 0),
              child: waitingForOpponent || opponent.waiting
                  ? Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.raised,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: p.tint,
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Icon(
                              Icons.radar_rounded,
                              size: 18,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  opponent.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  opponent.subtitle.isNotEmpty
                                      ? opponent.subtitle
                                      : 'Rakip eşleşmesi bekleniyor…',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: p.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : MatchIdentityCard(
                      compact: true,
                      eyebrow: opponent.isBot
                          ? 'YAPAY ZEKÂ RAKİP'
                          : opponent.ready
                          ? 'RAKİP · HAZIR ✓'
                          : 'RAKİP',
                      displayName: opponent.displayName,
                      subtitle: opponent.subtitle,
                      avatarId: opponent.avatarId,
                      frameId: opponent.frameId,
                      vsCardId: opponent.vsCardId,
                      kitId: opponent.kitId,
                    ),
            ),
          ],
        ),
      );
    }

    if (!animateEntrance || disableMotion) {
      return buildBody(1.0);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (_, t, __) => buildBody(t),
    );
  }
}

/// Compact inline cosmetic avatar + score badge for live PvP and duel HUDs.
class MatchdayPlayerScoreChip extends StatelessWidget {
  final String displayName;
  final int score;
  final String avatarId;
  final String frameId;
  final bool activeTurn;
  final bool isMe;

  const MatchdayPlayerScoreChip({
    super.key,
    required this.displayName,
    required this.score,
    required this.avatarId,
    this.frameId = '',
    this.activeTurn = false,
    this.isMe = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final border = activeTurn
        ? p.limeInk
        : isMe
        ? p.accent.withValues(alpha: 0.65)
        : p.border;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
      decoration: BoxDecoration(
        color: activeTurn ? p.limeTint : p.raised,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: activeTurn ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CosmeticAvatarFrame(
            avatarId: avatarId,
            frameId: frameId,
            radius: 13,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              '$displayName: $score',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
