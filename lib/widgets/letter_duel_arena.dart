import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../models/rewarded_ad_models.dart';
import '../theme/design_tokens.dart';
import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'club_identity_badge.dart';
import 'club_race_arena.dart';
import 'cosmetic_frame.dart';
import 'country_badge.dart';
import 'hub_ui.dart';

/// Pre-match tactical tips shown during Harf Düellosu setup and matchmaking.
class LetterDuelWaitingTips extends StatefulWidget {
  const LetterDuelWaitingTips({super.key});

  static const tips = <String>[
    'Sık kullanılan harfler rakibe de kolaylık sağlar; sürpriz harfler avantaj kazandırır.',
    'Sıra fark etmez: A × J kesişiminde hem A… J… hem de J… A… baş harfleri geçerlidir.',
    'Yanlış denemede elenmezsin; ancak önceki ellerde kullanılan bir futbolcu aynı maçta tekrar kabul edilmez.',
  ];

  @override
  State<LetterDuelWaitingTips> createState() => _LetterDuelWaitingTipsState();
}

class _LetterDuelWaitingTipsState extends State<LetterDuelWaitingTips> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    return ArenaCard(
      key: const ValueKey('letter-duel-waiting-tips'),
      glow: p.accent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: p.tint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.accent.withValues(alpha: 0.45)),
                ),
                child: Icon(Icons.tips_and_updates_outlined, size: 16, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'TAKTİK İPUCU',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(
                    color: p.accent,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(36, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  AppFeedback.selection();
                  setState(() => _index = (_index + 1) % LetterDuelWaitingTips.tips.length);
                },
                child: Text(
                  '${_index + 1}/${LetterDuelWaitingTips.tips.length}',
                  style: text.labelSmall?.copyWith(
                    color: p.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            LetterDuelWaitingTips.tips[_index],
            style: text.bodyMedium?.copyWith(color: p.text, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Matte Ortak Saha top scoreboard for Harf Düellosu:
/// Cosmetic-framed avatars, 3-dot set pips (`● ○ ○`), round tag, and thin animated timer bar.
class LetterDuelScoreboard extends StatelessWidget {
  const LetterDuelScoreboard({
    super.key,
    required this.meName,
    required this.rivalName,
    required this.myScore,
    required this.rivalScore,
    required this.targetWins,
    required this.round,
    required this.phase,
    required this.secondsLeft,
    required this.totalSeconds,
    this.myAvatarId = 'starter_ball',
    this.myFrameId = '',
    this.rivalAvatarId = 'starter_ball',
    this.rivalFrameId = '',
    this.rivalTag = 'RAKİP',
    this.countdown,
  });

  final String meName;
  final String rivalName;
  final int myScore;
  final int rivalScore;
  final int targetWins;
  final int round;
  final String phase;
  final int secondsLeft;
  final int totalSeconds;
  final String myAvatarId;
  final String myFrameId;
  final String rivalAvatarId;
  final String rivalFrameId;
  final String rivalTag;
  final int? countdown;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;

    final shownSeconds = countdown ?? secondsLeft;
    final maxSec = (countdown != null ? 5 : totalSeconds).clamp(1, 999);
    final ratio = (shownSeconds / maxSec).clamp(0.0, 1.0);
    final urgent = countdown == null && phase != 'reveal' && shownSeconds <= 3;
    final barColor = countdown != null
        ? p.accent
        : phase == 'reveal'
        ? p.gold
        : urgent
        ? p.error
        : phase == 'pick'
        ? p.accent
        : PitchColors.lime;

    final phaseLabel = countdown != null
        ? 'BAŞLIYOR'
        : switch (phase) {
            'pick' => 'HARF SEÇ',
            'guess' => 'KESİŞİM',
            'reveal' => 'EL ÖZETİ',
            _ => 'DÜELLO',
          };

    Widget playerColumn({
      required bool mine,
      required String name,
      required int score,
      required String avatarId,
      required String frameId,
    }) {
      final tone = mine ? (dark ? PitchColors.lime : p.limeInk) : hubAmber(context);
      return Expanded(
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: mine ? MainAxisAlignment.start : MainAxisAlignment.end,
              children: [
                if (mine) ...[
                  CosmeticAvatarFrame(
                    avatarId: avatarId.isEmpty ? 'starter_ball' : avatarId,
                    frameId: frameId,
                    radius: 15,
                  ),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Column(
                    crossAxisAlignment: mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                    children: [
                      Text(
                        mine ? 'SEN' : rivalTag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          color: tone,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                          fontSize: 10.5,
                        ),
                      ),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!mine) ...[
                  const SizedBox(width: 7),
                  CosmeticAvatarFrame(
                    avatarId: avatarId.isEmpty ? 'starter_ball' : avatarId,
                    frameId: frameId,
                    radius: 15,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            LetterDuelSetPips(
              wins: score,
              target: targetWins,
              activeColor: tone,
              alignEnd: !mine,
              semanticsLabel: '${mine ? 'Sen' : rivalName}: $score / $targetWins el',
            ),
          ],
        ),
      );
    }

    final fullBoard = Container(
      key: const ValueKey('letter-duel-scoreboard-full'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg + 2),
        color: dark
            ? PitchColors.vipGlass.withValues(alpha: 0.90)
            : p.surface.withValues(alpha: 0.96),
        border: Border.all(
          color: urgent
              ? p.error.withValues(alpha: 0.78)
              : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
          width: urgent ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1.5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.65 : 0.38,
                      ),
                      barColor.withValues(alpha: dark ? 0.85 : 0.55),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    playerColumn(
                      mine: true,
                      name: meName,
                      score: myScore,
                      avatarId: myAvatarId,
                      frameId: myFrameId,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 74,
                          maxWidth: 102,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                countdown != null ? 'HAZIR OL' : '${round + 1}. EL',
                                style: text.labelSmall?.copyWith(
                                  color: p.muted,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${shownSeconds}s',
                                style: text.headlineSmall?.copyWith(
                                  fontFamily: 'Satoshi',
                                  fontWeight: FontWeight.w900,
                                  color: barColor,
                                  height: 1.05,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: barColor.withValues(
                                    alpha: dark ? 0.16 : 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.pill,
                                  ),
                                  border: Border.all(
                                    color: barColor.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  phaseLabel,
                                  style: text.labelSmall?.copyWith(
                                    color: barColor,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    playerColumn(
                      mine: false,
                      name: rivalName,
                      score: rivalScore,
                      avatarId: rivalAvatarId,
                      frameId: rivalFrameId,
                    ),
                  ],
                ),
              ),
              // Thin animated stadium timer rail
              Semantics(
                label: 'Kalan süre $shownSeconds saniye',
                excludeSemantics: true,
                child: Container(
                  height: 4,
                  width: double.infinity,
                  color: dark
                      ? Colors.white.withValues(alpha: 0.10)
                      : p.border.withValues(alpha: 0.7),
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: ratio),
                    duration: disableMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => FractionallySizedBox(
                      widthFactor: value.clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: barColor,
                          boxShadow: [
                            BoxShadow(
                              color: barColor.withValues(alpha: 0.45),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final myTone = dark ? PitchColors.lime : p.limeInk;
    final oppTone = hubAmber(context);
    final miniBoard = ArenaCard(
      key: const ValueKey('letter-duel-scoreboard-mini'),
      glow: barColor,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          CosmeticAvatarFrame(
            avatarId: myAvatarId.isEmpty ? 'starter_ball' : myAvatarId,
            frameId: myFrameId,
            radius: 11,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              meName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            '$myScore',
            style: text.titleSmall?.copyWith(
              color: myTone,
              fontWeight: FontWeight.w900,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: barColor.withValues(alpha: dark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: barColor.withValues(alpha: 0.50)),
              ),
              child: Text(
                '${shownSeconds}s',
                style: text.labelSmall?.copyWith(
                  color: barColor,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          Text(
            '$rivalScore',
            style: text.titleSmall?.copyWith(
              color: oppTone,
              fontWeight: FontWeight.w900,
            ),
          ),
          Expanded(
            child: Text(
              rivalName,
              maxLines: 1,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: text.labelMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 6),
          CosmeticAvatarFrame(
            avatarId: rivalAvatarId.isEmpty ? 'starter_ball' : rivalAvatarId,
            frameId: rivalFrameId,
            radius: 11,
          ),
        ],
      ),
    );

    final content = keyboardOpen ? miniBoard : fullBoard;
    return KeyedSubtree(
      key: const ValueKey('letter-duel-scoreboard'),
      child: disableMotion
          ? content
          : AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                child: content,
              ),
            ),
    );
  }
}

/// 3-dot set win indicator (`● ○ ○`).
class LetterDuelSetPips extends StatelessWidget {
  const LetterDuelSetPips({
    super.key,
    required this.wins,
    this.target = 3,
    required this.activeColor,
    this.alignEnd = false,
    this.semanticsLabel,
  });

  final int wins;
  final int target;
  final Color activeColor;
  final bool alignEnd;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final pips = [
      for (var i = 0; i < target; i++)
        AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.normal,
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < wins ? activeColor : Colors.transparent,
            border: Border.all(
              color: i < wins ? activeColor : p.muted.withValues(alpha: 0.55),
              width: 1.8,
            ),
            boxShadow: i < wins
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.38),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
        ),
    ];
    return Semantics(
      label: semanticsLabel ?? '$wins / $target el',
      excludeSemantics: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        children: alignEnd ? pips.reversed.toList() : pips,
      ),
    );
  }
}

/// Main Harf Düellosu tactical stage switching cleanly across pick, guess, and reveal phases.
class LetterDuelArena extends StatelessWidget {
  const LetterDuelArena({
    super.key,
    required this.room,
    required this.myUid,
    required this.rivalName,
    required this.busy,
    required this.connected,
    required this.onPickLetter,
  });

  final Map<String, dynamic> room;
  final String myUid;
  final String rivalName;
  final bool busy;
  final bool connected;
  final ValueChanged<String> onPickLetter;

  @override
  Widget build(BuildContext context) {
    final phase = '${room['phase'] ?? 'pick'}';
    final pastRounds = [
      for (final raw in room['rounds'] as List? ?? const []) rewardMap(raw),
    ];

    if (phase == 'pick') {
      final board = [
        for (final ch in room['myBoard'] as List? ?? const []) '$ch',
      ];
      final myLetter = room['myLetter']?.toString();
      final myPicked = room['myPicked'] == true || (myLetter != null && myLetter.isNotEmpty);
      final opponentReady = room['opponentReady'] == true || room['opponentPicked'] == true;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PickPhaseBoard(
            letters: board,
            myLetter: myLetter,
            myPicked: myPicked,
            opponentReady: opponentReady,
            enabled: connected && !busy && !myPicked,
            onPickLetter: onPickLetter,
          ),
          if (pastRounds.isNotEmpty) ...[
            const SizedBox(height: 12),
            _UsedHistoryStrip(rounds: pastRounds, myUid: myUid),
          ],
        ],
      );
    }

    if (phase == 'guess') {
      final pair = [for (final ch in room['pair'] as List? ?? const []) '$ch'];
      final myLetter = pair.isNotEmpty ? pair[0] : '${room['myLetter'] ?? '?'}';
      final oppLetter = pair.length > 1 ? pair[1] : '${room['opponentLetter'] ?? '?'}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GuessIntersectionCard(
            round: (room['round'] as num? ?? 0).toInt(),
            myLetter: myLetter,
            opponentLetter: oppLetter,
          ),
          if (pastRounds.isNotEmpty) ...[
            const SizedBox(height: 12),
            _UsedHistoryStrip(rounds: pastRounds, myUid: myUid),
          ],
        ],
      );
    }

    final reveal = rewardMap(room['currentReveal']);
    return _RevealPhaseCard(
      reveal: reveal,
      myUid: myUid,
      rivalName: rivalName,
    );
  }
}

class _PickPhaseBoard extends StatelessWidget {
  const _PickPhaseBoard({
    required this.letters,
    required this.myLetter,
    required this.myPicked,
    required this.opponentReady,
    required this.enabled,
    required this.onPickLetter,
  });

  final List<String> letters;
  final String? myLetter;
  final bool myPicked;
  final bool opponentReady;
  final bool enabled;
  final ValueChanged<String> onPickLetter;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return ArenaCard(
      key: const ValueKey('letter-duel-pick-board'),
      glow: myPicked ? PitchColors.lime : p.accent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'GİZLİ HARFİNİ SEÇ',
                    style: text.labelSmall?.copyWith(
                      color: p.accent,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                  Text(
                    'Rakip faz bitene kadar harfini göremez.',
                    style: text.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
              if (opponentReady)
                const _PulsingReadyBadge()
              else
                ArenaPill(
                  color: p.muted,
                  child: const Text('Rakip seçiyor…'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = (constraints.maxWidth < 305 || scale >= 1.55) ? 2 : 3;
              final tileHeight = 76.0 + (scale - 1.0).clamp(0.0, 1.4) * 28.0;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: letters.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: tileHeight,
                ),
                itemBuilder: (context, index) {
                  final ch = letters[index];
                  final isSelected = myPicked && myLetter == ch;
                  final dimmed = myPicked && !isSelected;
                  return _TacticalLetterTile(
                    key: ValueKey('letter-tile-$ch'),
                    letter: ch,
                    indexTag: '0${index + 1}',
                    selected: isSelected,
                    dimmed: dimmed,
                    enabled: enabled,
                    onTap: () {
                      AppFeedback.selection();
                      AppFeedback.sfx(Sfx.slotLock);
                      onPickLetter(ch);
                    },
                  );
                },
              );
            },
          ),
          if (myPicked) ...[
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('letter-duel-locked-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: p.limeTint,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(
                  color: (dark ? PitchColors.lime : p.limeInk).withValues(alpha: 0.65),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_rounded,
                    size: 18,
                    color: dark ? PitchColors.lime : p.limeInk,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      myLetter != null && myLetter!.isNotEmpty
                          ? 'Harfin kilitlendi ($myLetter) — Rakip bekleniyor'
                          : 'Harfin kilitlendi — Rakip bekleniyor',
                      style: text.labelLarge?.copyWith(
                        color: dark ? PitchColors.lime : p.limeInk,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TacticalLetterTile extends StatelessWidget {
  const _TacticalLetterTile({
    super.key,
    required this.letter,
    required this.indexTag,
    required this.selected,
    required this.dimmed,
    required this.enabled,
    required this.onTap,
  });

  final String letter;
  final String indexTag;
  final bool selected;
  final bool dimmed;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accentTone = dark ? PitchColors.lime : p.limeInk;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: '$letter harfi${selected ? ', kilitlendi' : ''}',
      child: Opacity(
        opacity: dimmed ? 0.42 : 1.0,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm + 4),
            color: selected
                ? (dark
                      ? Color.lerp(
                          PitchColors.vipGlassRaised,
                          PitchColors.lime,
                          0.22,
                        )!.withValues(alpha: 0.94)
                      : p.limeTint)
                : (dark
                      ? PitchColors.vipGlassRaised.withValues(alpha: 0.92)
                      : p.raised.withValues(alpha: 0.96)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.34, 1.0],
              colors: [
                (selected ? accentTone : Colors.white).withValues(
                  alpha: dark ? (selected ? 0.20 : 0.08) : 0.45,
                ),
                Colors.transparent,
                Colors.black.withValues(alpha: dark ? 0.16 : 0.02),
              ],
            ),
            border: Border.all(
              color: selected
                  ? accentTone
                  : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
              width: selected ? 2.0 : 1.1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: accentTone.withValues(alpha: dark ? 0.34 : 0.18),
                      blurRadius: 14,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.24 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: CustomPaint(
                painter: _PitchCornerPainter(
                  color: selected
                      ? accentTone.withValues(alpha: 0.72)
                      : p.accent.withValues(alpha: dark ? 0.28 : 0.22),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 2,
                        child: Text(
                          indexTag,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? accentTone
                                : p.muted.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      if (selected)
                        Positioned(
                          top: 0,
                          right: 2,
                          child: Icon(
                            Icons.lock_rounded,
                            size: 14,
                            color: accentTone,
                          ),
                        ),
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            letter,
                            style: TextStyle(
                              fontFamily: 'Satoshi',
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4,
                              color: selected ? accentTone : p.text,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsingReadyBadge extends StatelessWidget {
  const _PulsingReadyBadge();

  @override
  Widget build(BuildContext context) {
    final amber = hubAmber(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    Widget badge(double pulse) {
      final scale = 1.0 + 0.045 * pulse;
      return Transform.scale(
        scale: scale,
        child: Container(
          key: const ValueKey('letter-duel-opponent-ready'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: amber.withValues(alpha: dark ? 0.18 + 0.08 * pulse : 0.12 + 0.06 * pulse),
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: amber.withValues(alpha: 0.65 + 0.25 * pulse)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: amber),
              ),
              const SizedBox(width: 6),
              Text(
                'Rakip hazır',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: amber,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (disableMotion) return badge(0.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 2400),
      builder: (_, t, _) => badge(math.sin(t * math.pi * 6).abs()),
    );
  }
}

class _GuessIntersectionCard extends StatelessWidget {
  const _GuessIntersectionCard({
    required this.round,
    required this.myLetter,
    required this.opponentLetter,
  });

  final int round;
  final String myLetter;
  final String opponentLetter;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final myTone = dark ? PitchColors.lime : p.limeInk;
    final oppTone = hubAmber(context);
    final same = myLetter == opponentLetter;
    final ruleHint = same
        ? '$myLetter... $myLetter... · Ad ve soyadı $myLetter ile başlayan'
        : '$myLetter... $opponentLetter... veya $opponentLetter... $myLetter...';

    Widget placard(String label, String letter, Color tone, {required bool mine}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            color: mine
                ? p.limeTint.withValues(alpha: dark ? 0.72 : 0.85)
                : tone.withValues(alpha: dark ? 0.12 : 0.09),
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: tone.withValues(alpha: 0.65), width: 1.4),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  letter,
                  style: TextStyle(
                    fontFamily: 'Satoshi',
                    fontSize: 44,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    color: tone,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final body = ArenaCard(
      key: const ValueKey('letter-duel-intersection-card'),
      glow: p.accent,
      padding: EdgeInsets.zero,
      child: CustomPaint(
        painter: _CenterCircleWatermarkPainter(
          color: p.accent.withValues(alpha: dark ? 0.09 : 0.08),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ArenaPill(
                    color: p.accent,
                    child: Text('${round + 1}. EL · BAŞ HARF KESİŞİMİ'),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  placard('SENİN HARFİN', myLetter, myTone, mine: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.tint,
                        border: Border.all(color: p.accent.withValues(alpha: 0.7), width: 1.4),
                      ),
                      child: Text(
                        '×',
                        style: TextStyle(
                          fontFamily: 'Satoshi',
                          fontSize: 22,
                          height: 1.0,
                          fontWeight: FontWeight.w900,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ),
                  placard('RAKİBİN HARFİ', opponentLetter, oppTone, mine: false),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: p.background.withValues(alpha: dark ? 0.62 : 0.80),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  children: [
                    Text(
                      ruleHint,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontFamily: 'Satoshi',
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ad ve soyad baş harfi · İlk geçerli futbolcuyu gönderen eli alır',
                      textAlign: TextAlign.center,
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Türkçe harfler temel harfle eşleşir (Ç→C, Ş→S, Ö→O, Ü→U, İ→I, Ğ→G)',
                      textAlign: TextAlign.center,
                      style: text.labelSmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (disableMotion) return body;
    return TweenAnimationBuilder<double>(
      key: ValueKey('intersection-anim-$round-$myLetter-$opponentLetter'),
      tween: Tween(begin: 0.94, end: 1.0),
      duration: AppMotion.slow,
      curve: Curves.easeOutCubic,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
      child: body,
    );
  }
}

class _RevealPhaseCard extends StatelessWidget {
  const _RevealPhaseCard({
    required this.reveal,
    required this.myUid,
    required this.rivalName,
  });

  final Map<String, dynamic> reveal;
  final String myUid;
  final String rivalName;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final winnerUid = reveal['winnerUid']?.toString();
    final draw = reveal['draw'] == true || winnerUid == null || winnerUid.isEmpty;
    final wonByMe = !draw && winnerUid == myUid;
    final myL = '${reveal['myLetter'] ?? '?'}';
    final oppL = '${reveal['opponentLetter'] ?? '?'}';
    final player = rewardMap(reveal['player']);
    final examples = [
      for (final raw in reveal['examples'] as List? ?? const []) rewardMap(raw),
    ];
    final elapsedSec = reveal['elapsedSeconds'];
    final tone = draw
        ? p.muted
        : wonByMe
        ? (dark ? PitchColors.lime : p.limeInk)
        : hubAmber(context);

    return ArenaCard(
      key: const ValueKey('letter-duel-reveal-card'),
      glow: draw ? p.accent : tone,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ArenaPill(
                color: tone,
                filled: !draw,
                child: Text(
                  draw
                      ? 'SÜRE DOLDU · BERABERE'
                      : wonByMe
                      ? 'BU ELİ SEN ALDIN · +1'
                      : '$rivalName BU ELİ ALDI · +1',
                ),
              ),
              ArenaPill(
                color: p.accent,
                child: Text('$myL × $oppL'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!draw && player.isNotEmpty)
            LetterDuelPlayerCard(
              player: player,
              accentColor: tone,
              elapsedSeconds: elapsedSec is num ? elapsedSec.toDouble() : null,
              winnerLabel: wonByMe ? 'Sen buldun' : '$rivalName buldu',
            )
          else ...[
            Text(
              'Örnek cevaplar:',
              style: text.labelLarge?.copyWith(
                color: p.muted,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final ex in examples) ...[
              LetterDuelPlayerCard(
                player: ex,
                accentColor: p.accent,
                compact: true,
              ),
              const SizedBox(height: 8),
            ],
            if (examples.isEmpty)
              ArenaNote(
                icon: Icons.info_outline_rounded,
                text: 'Bu el berabere bitti; kimse puan almadı.',
              ),
          ],
          const SizedBox(height: 4),
          Text(
            'Sıradaki el hazırlanıyor…',
            textAlign: TextAlign.center,
            style: text.labelSmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }
}

/// Signature Linkball footballer card: portrait, name, country flag, symbolic club badge, and time stamp.
class LetterDuelPlayerCard extends StatelessWidget {
  const LetterDuelPlayerCard({
    super.key,
    required this.player,
    required this.accentColor,
    this.elapsedSeconds,
    this.winnerLabel,
    this.compact = false,
  });

  final Map<String, dynamic> player;
  final Color accentColor;
  final double? elapsedSeconds;
  final String? winnerLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final club = rewardMap(player['club']);
    final country = '${player['country'] ?? ''}'.trim();
    final primaryCountry = country.split(' / ').first.trim();
    final pos = positionTr(player['position']);
    final clubName = '${club['name'] ?? ''}'.trim();
    final clubId = int.tryParse('${club['id'] ?? ''}') ?? clubName.hashCode;
    final badgeKey = club['badgeKey']?.toString();

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: dark ? p.raised : p.raised.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ArenaPlayerAvatar(
            id: player['id'],
            name: '${player['name'] ?? '?'}',
            size: compact ? 42 : 52,
            ring: accentColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${player['name'] ?? 'Futbolcu'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (compact ? text.titleSmall : text.titleMedium)?.copyWith(
                    fontFamily: 'Satoshi',
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (primaryCountry.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CountryBadge(country: primaryCountry, width: 18, height: 13),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              country,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(color: p.muted),
                            ),
                          ),
                        ],
                      ),
                    if (pos.isNotEmpty)
                      Text(
                        pos,
                        style: text.labelSmall?.copyWith(color: p.muted),
                      ),
                  ],
                ),
                if (clubName.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClubIdentityBadge(
                        clubId: clubId,
                        clubName: clubName,
                        badgeKey: badgeKey != null && badgeKey.isNotEmpty ? badgeKey : null,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          clubName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(
                            color: p.text.withValues(alpha: 0.88),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (winnerLabel != null || elapsedSeconds != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (winnerLabel != null)
                        ArenaPill(color: accentColor, child: Text(winnerLabel!)),
                      if (elapsedSeconds != null)
                        ArenaPill(
                          color: p.accent,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.timer_outlined, size: 13, color: p.accent),
                              const SizedBox(width: 4),
                              Text('${elapsedSeconds!.toStringAsFixed(1)} sn'),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UsedHistoryStrip extends StatelessWidget {
  const _UsedHistoryStrip({required this.rounds, required this.myUid});
  final List<Map<String, dynamic>> rounds;
  final String myUid;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ÖNCEKİ ELLER (TEKRAR KULLANILAMAZ)',
          style: text.labelSmall?.copyWith(
            color: p.muted,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in rounds)
              Builder(
                builder: (context) {
                  final player = rewardMap(r['player']);
                  final wonByMe = r['winnerUid'] == myUid;
                  final draw = r['draw'] == true || player.isEmpty;
                  final tone = draw
                      ? p.muted
                      : wonByMe
                      ? (dark ? PitchColors.lime : p.limeInk)
                      : hubAmber(context);
                  final label = draw
                      ? '${(r['round'] as num? ?? 0).toInt() + 1}. El · ${r['myLetter']}×${r['opponentLetter']} · Berabere'
                      : '${r['myLetter']}×${r['opponentLetter']} · ${player['name']}';
                  return ArenaPill(color: tone, child: Text(label));
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// Post-match round-by-round summary cards for Harf Düellosu.
class LetterDuelRecap extends StatelessWidget {
  const LetterDuelRecap({
    super.key,
    required this.rounds,
    required this.myUid,
    required this.rivalName,
  });

  final List<Map<String, dynamic>> rounds;
  final String myUid;
  final String rivalName;

  @override
  Widget build(BuildContext context) {
    if (rounds.isEmpty) return const SizedBox.shrink();
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      key: const ValueKey('letter-duel-recap'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ArenaSection('El özeti', icon: Icons.spellcheck_rounded),
        for (final r in rounds) ...[
          Builder(
            builder: (context) {
              final n = (r['round'] as num? ?? 0).toInt() + 1;
              final player = rewardMap(r['player']);
              final examples = [
                for (final raw in r['examples'] as List? ?? const []) rewardMap(raw),
              ];
              final draw = r['draw'] == true || player.isEmpty;
              final wonByMe = !draw && r['winnerUid'] == myUid;
              final tone = draw
                  ? p.muted
                  : wonByMe
                  ? (dark ? PitchColors.lime : p.limeInk)
                  : hubAmber(context);
              final pairText = '${r['myLetter'] ?? '?'} × ${r['opponentLetter'] ?? '?'}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            '$n. El · $pairText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: tone,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (draw) ...[
                          const SizedBox(width: 8),
                          Text(
                            'Berabere',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: p.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (!draw)
                      LetterDuelPlayerCard(
                        player: player,
                        accentColor: tone,
                        compact: true,
                        elapsedSeconds: (r['elapsedSeconds'] as num?)?.toDouble(),
                        winnerLabel: wonByMe ? 'Sen' : rivalName,
                      )
                    else
                      ArenaNote(
                        icon: Icons.lightbulb_outline_rounded,
                        text: examples.isNotEmpty
                            ? 'Örnek cevaplar: ${examples.map((e) => '${e['name']}').join(' · ')}'
                            : 'Bu elde geçerli cevap çıkmadı.',
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _PitchCornerPainter extends CustomPainter {
  const _PitchCornerPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const len = 8.0;
    const pad = 5.0;
    // Top-left & bottom-right tactical framing brackets
    canvas.drawLine(const Offset(pad, pad + len), const Offset(pad, pad), paint);
    canvas.drawLine(const Offset(pad, pad), const Offset(pad + len, pad), paint);
    canvas.drawLine(
      Offset(size.width - pad - len, size.height - pad),
      Offset(size.width - pad, size.height - pad),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - pad, size.height - pad),
      Offset(size.width - pad, size.height - pad - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(_PitchCornerPainter old) => old.color != color;
}

class _CenterCircleWatermarkPainter extends CustomPainter {
  const _CenterCircleWatermarkPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.34;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), paint);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_CenterCircleWatermarkPainter old) => old.color != color;
}
