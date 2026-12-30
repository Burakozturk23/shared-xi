import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'cosmetic_frame.dart';
import 'hub_ui.dart';

/// Online Club-Club / Club-Country race: both players name shared players of
/// two criteria at once; the first to name one takes its point.

String positionTr(Object? code) =>
    const {
      'GK': 'Kaleci',
      'DEF': 'Defans',
      'MID': 'Orta saha',
      'ATT': 'Forvet',
      'FWD': 'Forvet',
    }['$code'] ??
    '';

/// One side of the scoreboard.
class ClubRaceSide {
  const ClubRaceSide({
    required this.name,
    required this.score,
    required this.wrong,
    this.caption,
    this.display,
    this.avatarId,
    this.frameId,
  });
  final String name;
  final int score, wrong;

  /// Shown in place of the score (Club Manager: "7/11", "✓").
  final String? display;

  /// Replaces the wrong-move line (duels show right answers instead).
  final String? caption;

  /// Optional equipped cosmetic identity rendered beside the player header.
  final String? avatarId, frameId;
}

/// Me | clock ring | rival, with each side's wrong moves (as pips when the
/// match caps them) and an optional turn or round line under the clock.
class ClubRaceScoreCard extends StatelessWidget {
  const ClubRaceScoreCard({
    super.key,
    required this.me,
    required this.rival,
    required this.maxWrong,
    required this.secondsLeft,
    required this.totalSeconds,
    this.countdown,
    this.status,
    this.myTurn,
    this.rivalTag = 'RAKİP',
  });
  final ClubRaceSide me, rival;
  final int? maxWrong;

  /// Null for an untimed match (the bot Grid): a VS badge stands in for the clock ring.
  final int? secondsLeft, totalSeconds;

  /// Label over the right side ("RAKİP", or "BOT" against the bot).
  final String rivalTag;

  /// "SIRA SENDE", "RAKİPTE" or "TUR 2/5"; [myTurn] colours a turn line.
  final String? status;
  final bool? myTurn;

  /// Seconds to the start while the match is counting down.
  final int? countdown;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final timed = countdown != null || secondsLeft != null;
    final left = secondsLeft ?? 0;
    final shown = countdown ?? left;
    final clock = countdown != null
        ? p.accent
        : !timed
        ? (myTurn == false ? hubAmber(context) : Arena.lime)
        : left <= 5
        ? p.error
        : left <= 15
        ? hubAmber(context)
        : Arena.lime;
    final turnGlow = myTurn == true
        ? Arena.lime
        : myTurn == false
        ? hubAmber(context)
        : p.accent;
    final statusBg = myTurn == true
        ? PitchColors.lime
        : myTurn == false
        ? hubAmber(context).withValues(alpha: dark ? 0.22 : 0.15)
        : p.tint;
    final statusFg = myTurn == true
        ? PitchColors.onAction
        : myTurn == false
        ? hubAmber(context)
        : p.accent;

    Widget side(ClubRaceSide s, {required bool mine}) {
      final tone = mine ? (dark ? Arena.lime : p.limeInk) : hubAmber(context);
      final scoreValue = s.display ?? '${s.score}';
      final avatar = s.avatarId?.trim() ?? '';
      final frame = s.frameId?.trim() ?? '';
      final hasCosmetic = avatar.isNotEmpty || frame.isNotEmpty;
      final wrongRatio = maxWrong == null || maxWrong! <= 0
          ? 0.0
          : (s.wrong / maxWrong!).clamp(0.0, 1.0);
      final identityLabels = Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            mine ? 'SEN' : rivalTag,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(
              color: tone,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
            ),
          ),
          Text(
            s.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      );
      return Expanded(
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            if (!hasCosmetic)
              identityLabels
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (mine) ...[
                    CosmeticAvatarFrame(
                      avatarId: avatar.isEmpty ? 'starter_ball' : avatar,
                      frameId: frame,
                      radius: 14,
                    ),
                    const SizedBox(width: 7),
                    Expanded(child: identityLabels),
                  ] else ...[
                    Expanded(child: identityLabels),
                    const SizedBox(width: 7),
                    CosmeticAvatarFrame(
                      avatarId: avatar.isEmpty ? 'starter_ball' : avatar,
                      frameId: frame,
                      radius: 14,
                    ),
                  ],
                ],
              ),
            const SizedBox(height: 2),
            // Large type: the score shrinks to its side instead of wrapping.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
              child: AnimatedSwitcher(
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.18),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Text(
                  scoreValue,
                  key: ValueKey(scoreValue),
                  maxLines: 1,
                  style: text.displaySmall?.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w900,
                    height: 1.08,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (maxWrong != null) ...[
              Semantics(
                label: '${s.wrong} / $maxWrong yanlış',
                excludeSemantics: true,
                child: Align(
                  alignment: mine
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 88),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 4,
                        color: dark
                            ? Colors.white.withValues(alpha: 0.12)
                            : p.border,
                        alignment: mine
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: wrongRatio,
                          child: Container(
                            height: 4,
                            color: wrongRatio >= 0.7
                                ? p.error
                                : hubAmber(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
            ],
            Text(
              s.caption ??
                  (maxWrong == null
                      ? 'Yanlış ${s.wrong}'
                      : 'Yanlış ${s.wrong}/$maxWrong'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: p.muted),
            ),
          ],
        ),
      );
    }

    Widget miniSide(ClubRaceSide s, {required bool mine}) {
      final tone = mine ? (dark ? Arena.lime : p.limeInk) : hubAmber(context);
      final scoreValue = s.display ?? '${s.score}';
      final avatar = s.avatarId?.trim() ?? '';
      final frame = s.frameId?.trim() ?? '';
      final hasCosmetic = avatar.isNotEmpty || frame.isNotEmpty;
      final scoreChip = Text(
        scoreValue,
        maxLines: 1,
        style: text.titleMedium?.copyWith(
          color: tone,
          fontWeight: FontWeight.w900,
        ),
      );
      final nameLabel = Flexible(
        child: Text(
          s.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.labelLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      );
      return Expanded(
        child: Row(
          mainAxisAlignment: mine
              ? MainAxisAlignment.start
              : MainAxisAlignment.end,
          children: [
            if (mine) ...[
              if (hasCosmetic) ...[
                CosmeticAvatarFrame(
                  avatarId: avatar.isEmpty ? 'starter_ball' : avatar,
                  frameId: frame,
                  radius: 11,
                ),
                const SizedBox(width: 6),
              ],
              nameLabel,
              const SizedBox(width: 6),
              scoreChip,
            ] else ...[
              scoreChip,
              const SizedBox(width: 6),
              nameLabel,
              if (hasCosmetic) ...[
                const SizedBox(width: 6),
                CosmeticAvatarFrame(
                  avatarId: avatar.isEmpty ? 'starter_ball' : avatar,
                  frameId: frame,
                  radius: 11,
                ),
              ],
            ],
          ],
        ),
      );
    }

    final miniBar = ArenaCard(
      key: const ValueKey('club-race-score-mini'),
      glow: turnGlow,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          miniSide(me, mine: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: clock.withValues(alpha: dark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: clock.withValues(alpha: dark ? 0.50 : 0.40),
                ),
              ),
              child: Text(
                timed ? '$shown sn' : (status ?? 'VS'),
                maxLines: 1,
                style: text.labelSmall?.copyWith(
                  color: clock,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          miniSide(rival, mine: false),
        ],
      ),
    );

    final fullCard = ClipRRect(
      key: const ValueKey('club-race-score-full'),
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          ArenaCard(
            glow: turnGlow,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side(me, mine: true),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      if (!timed)
                        _Versus(color: clock)
                      else
                        Semantics(
                          label: countdown != null
                              ? 'Başlamasına $shown saniye'
                              : 'Kalan süre $shown saniye',
                          excludeSemantics: true,
                          child: RepaintBoundary(
                            child: Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dark
                                    ? const Color(
                                        0xFF0A141C,
                                      ).withValues(alpha: 0.86)
                                    : p.surface.withValues(alpha: 0.94),
                                gradient: RadialGradient(
                                  colors: [
                                    clock.withValues(alpha: dark ? 0.22 : 0.10),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CircularProgressIndicator(
                                    value: countdown != null
                                        ? 1
                                        : (left /
                                                  (totalSeconds ?? 1).clamp(
                                                    1,
                                                    9999,
                                                  ))
                                              .clamp(0.0, 1.0),
                                    strokeWidth: 5,
                                    strokeCap: StrokeCap.round,
                                    backgroundColor: dark
                                        ? Colors.white.withValues(alpha: 0.10)
                                        : p.border,
                                    color: clock,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: FittedBox(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '$shown',
                                            style: text.titleLarge?.copyWith(
                                              fontWeight: FontWeight.w900,
                                              color: clock,
                                            ),
                                          ),
                                          Text(
                                            countdown != null
                                                ? 'BAŞLIYOR'
                                                : 'SN',
                                            style: text.labelSmall?.copyWith(
                                              color: p.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (status != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 96),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: statusBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: myTurn == true
                                      ? null
                                      : Border.all(
                                          color: statusFg.withValues(
                                            alpha: 0.45,
                                          ),
                                        ),
                                ),
                                child: Text(
                                  status!,
                                  style: text.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: .7,
                                    color: statusFg,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                side(rival, mine: false),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 16,
            right: 16,
            height: 2,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      PitchColors.lime.withValues(alpha: dark ? 0.72 : 0.50),
                      Colors.white.withValues(alpha: dark ? 0.25 : 0.40),
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.72 : 0.50,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final content = keyboardOpen ? miniBar : fullCard;
    if (disableAnim) return content;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: content,
      ),
    );
  }
}

/// The two criteria: mark × mark, the shared-player count and the task.
class ClubRaceVersus extends StatelessWidget {
  const ClubRaceVersus({
    super.key,
    required this.left,
    required this.right,
    required this.answerCount,
    this.task,
    this.footnote,
  });
  final Map<dynamic, dynamic> left, right;
  final int? answerCount;

  /// Overrides the Club-Club / Club-Country task and rule lines (Grid Random).
  final String? task, footnote;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;
    final text = Theme.of(context).textTheme;
    final a = ArenaCriterion(left), b = ArenaCriterion(right);
    final country = b.type == 'country';

    Widget emblemBox(ArenaCriterion k, {required Color ringColor, double box = 66, double iconSize = 44}) =>
        Container(
          width: box,
          height: box,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFF12222C).withValues(alpha: 0.92)
                : p.raised.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(box * 0.27),
            gradient: RadialGradient(
              center: const Alignment(0, -0.25),
              radius: 0.95,
              colors: [
                ringColor.withValues(alpha: dark ? 0.20 : 0.12),
                Colors.transparent,
              ],
            ),
            border: Border.all(
              color: ringColor.withValues(alpha: dark ? 0.34 : 0.28),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.28 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: CriterionMark(k, size: iconSize),
        );

    Widget side(ArenaCriterion k, {required Color ringColor}) => Expanded(
      child: Column(
        children: [
          emblemBox(k, ringColor: ringColor),
          const SizedBox(height: 8),
          Text(
            k.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            // A long single word (Mönchengladbach) gets a smaller size
            // instead of breaking mid-word.
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              fontSize: k.label.split(' ').any((w) => w.length > 11)
                  ? 13
                  : null,
            ),
          ),
          Text(
            const {
                  'country': 'Milli takım',
                  'coach': 'Teknik direktör',
                  'league': 'Lig',
                  'position': 'Mevki',
                }[k.type] ??
                'Kulüp',
            style: text.labelSmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );

    final fullCard = ArenaCard(
      key: const ValueKey('club-race-versus-full'),
      glow: p.accent,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: '${a.label} × ${b.label}',
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side(a, ringColor: PitchColors.goldBright),
                Padding(
                  padding: const EdgeInsets.only(top: 13),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dark
                          ? PitchColors.vipGlassRaised.withValues(alpha: 0.94)
                          : p.tint,
                      border: Border.all(
                        color: p.accent.withValues(alpha: dark ? 0.62 : 0.48),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: dark ? 0.24 : 0.12),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.compare_arrows_rounded,
                      color: p.accent,
                      size: 21,
                    ),
                  ),
                ),
                side(b, ringColor: p.accent),
              ],
            ),
          ),
          if (answerCount != null) ...[
            const SizedBox(height: 10),
            Center(
              child: ArenaPill(
                filled: true,
                color: Arena.lime,
                child: Text('$answerCount ortak oyuncu'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            task ??
                (country
                    ? '${a.label} forması giymiş ${b.label} uyruklu oyuncuyu yaz.'
                    : 'İki kulüpte de oynamış ortak futbolcuyu yaz.'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(
              color: p.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (footnote != null) ...[
            const SizedBox(height: 3),
            Text(
              footnote!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: p.muted),
            ),
          ],
        ],
      ),
    );

    final compactCard = ArenaCard(
      key: const ValueKey('club-race-versus-compact'),
      glow: p.accent,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: '${a.label} × ${b.label}',
            child: Row(
              children: [
                emblemBox(
                  a,
                  ringColor: PitchColors.goldBright,
                  box: 34,
                  iconSize: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    a.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    Icons.compare_arrows_rounded,
                    size: 18,
                    color: p.accent,
                  ),
                ),
                Expanded(
                  child: Text(
                    b.label,
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                emblemBox(b, ringColor: p.accent, box: 34, iconSize: 22),
              ],
            ),
          ),
          if (answerCount != null) ...[
            const SizedBox(height: 6),
            ArenaPill(
              filled: true,
              color: Arena.lime,
              child: Text('$answerCount ortak oyuncu'),
            ),
          ],
        ],
      ),
    );

    final content = keyboardOpen ? compactCard : fullCard;
    if (disableAnim) return content;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: content,
      ),
    );
  }
}

/// A found shared player: portrait, flag line, who took it and when.
class ClubRaceFoundTile extends StatelessWidget {
  const ClubRaceFoundTile({
    super.key,
    required this.player,
    required this.mine,
    this.points = 1,
    this.detail,
    this.rivalLabel = 'Rakip',
  });
  final Map<dynamic, dynamic> player;
  final bool mine;
  final int points;

  /// Replaces the country · position line (Random Five: the clubs it covers).
  final String? detail;

  /// Who the other side is ("Rakip", or "Bot" against the bot).
  final String rivalLabel;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final tone = mine ? (dark ? Arena.lime : p.limeInk) : hubAmber(context);
    final second = player['second'];
    final info =
        detail ??
        [
          if (player['country'] != null) '${player['country']}',
          positionTr(player['position']),
        ].where((x) => x.isNotEmpty).join(' · ');
    final radius = BorderRadius.circular(16);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFF0F1D26).withValues(alpha: 0.86)
                : p.surface.withValues(alpha: 0.96),
            borderRadius: radius,
            border: Border.all(
              color: tone.withValues(alpha: dark ? 0.34 : 0.30),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.24 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: tone),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
                child: Row(
                  children: [
                    ArenaPlayerAvatar(
                      id: player['id'],
                      name: '${player['name']}',
                      size: 42,
                      ring: tone,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${player['name']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (info.isNotEmpty)
                            Text(
                              info,
                              maxLines: detail == null ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(color: p.muted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        ArenaPill(
                          filled: true,
                          color: tone,
                          child: Text('${mine ? 'Sen' : rivalLabel} +$points'),
                        ),
                        if (second is num)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${second ~/ 60}:${'${second % 60}'.padLeft(2, '0')}',
                              style: text.labelSmall?.copyWith(
                                color: p.muted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The input bar pinned above the keyboard: suggestions open upwards and a
/// tap on one sends it.
class ClubRaceInputBar extends StatelessWidget {
  const ClubRaceInputBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.results,
    required this.onPick,
    required this.onSend,
    required this.selected,
    required this.searching,
    required this.noMatch,
    required this.lockSeconds,
    required this.outOfWrong,
    required this.sending,
    this.blocked,
    this.hint = 'En az 2 harf; öneriye dokun, gitsin',
    this.label = 'Futbolcu ara',
    this.showSend = true,
    this.searchError,
  });

  /// False when a tap on a suggestion is the only way to answer (the bot Grid):
  /// the always-disabled send button would only cover the board.
  final bool showSend;

  /// Why nothing can be sent now ("Rakibin sırası"); null when open.
  final String? blocked;

  /// Non-blocking error from a transient search failure; keeps the board usable.
  final String? searchError;
  final String hint, label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged, onSubmitted;
  final List<Map<String, dynamic>> results;
  final ValueChanged<Map<String, dynamic>> onPick;
  final VoidCallback onSend;
  final Map<String, dynamic>? selected;
  final bool searching, noMatch, outOfWrong, sending;
  final int lockSeconds;

  /// A club or country row (Grid Reverse) rather than a player.
  static bool _criterion(Map<String, dynamic> r) =>
      ['club:', 'country:', 'coach:', 'position:'].any('${r['id']}'.startsWith);

  bool get _open =>
      !outOfWrong && lockSeconds == 0 && !sending && blocked == null;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final lockBanner = lockSeconds > 0 ? '$lockSeconds sn bekle' : null;
    final blockedBanner = lockSeconds == 0 ? blocked : null;
    final status = outOfWrong
        ? 'Yanlış hakkın doldu; bu maçta yeni hamle yapamazsın.'
        : noMatch && results.isEmpty
        ? 'Bu isimle futbolcu bulunamadı. Soyadını ya da kısa adını dene.'
        : null;

    Widget statusStrip(String message, {required Color color, required IconData icon}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: dark
                  ? Color.lerp(
                      const Color(0xFF101D26),
                      color,
                      0.18,
                    )!.withValues(alpha: 0.92)
                  : color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: color.withValues(alpha: dark ? 0.52 : 0.42),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      color: dark ? p.text : color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Material(
      color: dark
          ? const Color(0xFF0B161E).withValues(alpha: 0.94)
          : p.surface.withValues(alpha: 0.96),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: _open
                  ? LinearGradient(
                      colors: [
                        PitchColors.goldBright.withValues(
                          alpha: dark ? 0.65 : 0.38,
                        ),
                        p.accent.withValues(alpha: dark ? 0.72 : 0.46),
                      ],
                    )
                  : null,
              color: _open ? null : p.border,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (results.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .3,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      reverse: true,
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final r = results[index];
                        final subtitle = _criterion(r)
                            ? (const {
                                    'country': 'Milli takım',
                                    'coach': 'Teknik direktör',
                                    'position': 'Mevki',
                                  }[ArenaCriterion(r).type] ??
                                  'Kulüp')
                            : [
                                '${r['country'] ?? ''}',
                                positionTr(r['position']),
                              ].where((x) => x.isNotEmpty).join(' · ');
                        return Opacity(
                          opacity: _open ? 1 : .45,
                          child: Material(
                            color: dark
                                ? PitchColors.vipGlassRaised.withValues(alpha: 0.94)
                                : p.surface.withValues(alpha: 0.98),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: _open
                                    ? p.accent.withValues(
                                        alpha: dark ? 0.32 : 0.26,
                                      )
                                    : p.border,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _open ? () => onPick(r) : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    _criterion(r)
                                        ? CriterionMark(
                                            ArenaCriterion(r),
                                            size: 32,
                                          )
                                        : ArenaPlayerAvatar(
                                            id: r['id'],
                                            name: '${r['name']}',
                                            size: 36,
                                          ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${r['name']}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.titleSmall?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if (subtitle.isNotEmpty)
                                            Text(
                                              subtitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.bodySmall?.copyWith(
                                                color: p.muted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      width: 30,
                                      height: 30,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Arena.lime.withValues(
                                          alpha: dark ? 0.18 : 0.14,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Arena.lime.withValues(
                                            alpha: dark ? 0.55 : 0.45,
                                          ),
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.send_rounded,
                                        size: 15,
                                        color: dark ? Arena.lime : p.limeInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (lockBanner != null)
                  statusStrip(
                    lockBanner,
                    color: Color.lerp(hubAmber(context), p.error, 0.45)!,
                    icon: Icons.hourglass_top_rounded,
                  )
                else if (blockedBanner != null)
                  statusStrip(
                    blockedBanner,
                    color: p.accent,
                    icon: Icons.info_outline_rounded,
                  )
                else if (searchError != null)
                  statusStrip(
                    searchError!,
                    color: hubAmber(context),
                    icon: Icons.wifi_off_rounded,
                  ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      status,
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                  ),
                TextField(
                  controller: controller,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  enabled: !outOfWrong,
                  maxLength: 80,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    labelText: label,
                    hintText: hint,
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: dark
                        ? const Color(0xFF101E28).withValues(alpha: 0.92)
                        : p.background,
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: _open ? p.accent : p.muted,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: _open
                            ? p.accent.withValues(alpha: dark ? 0.48 : 0.38)
                            : p.border,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: p.accent, width: 1.6),
                    ),
                    suffixIcon: searching
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : controller.text.isEmpty
                        ? Icon(
                            Icons.send_rounded,
                            size: 18,
                            color: p.muted.withValues(alpha: 0.55),
                          )
                        : IconButton(
                            tooltip: 'Temizle',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              controller.clear();
                              onChanged('');
                            },
                          ),
                  ),
                ),
                if (showSend && selected != null && _open) ...[
                  const SizedBox(height: 8),
                  ArenaPrimaryButton(
                    label: 'Gönder · ${selected!['name']}',
                    icon: Icons.send_rounded,
                    onPressed: onSend,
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

/// A 3×3 board with its criteria (or axes) along the top and left, as in the
/// bot Grid: a corner badge, three column heads, three rows of cells.
class ArenaGrid extends StatelessWidget {
  const ArenaGrid({
    super.key,
    required this.top,
    required this.left,
    required this.cell,
  });
  final List<Widget> top, left;
  final Widget Function(int i) cell;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0C1820).withValues(alpha: 0.88)
            : p.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.12)
              : p.border.withValues(alpha: 0.78),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.raised.withValues(alpha: dark ? 0.72 : 0.90),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Icon(
                        Icons.grid_3x3_rounded,
                        color: p.accent.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ),
                for (final w in top) Expanded(child: w),
              ],
            ),
          ),
          for (var row = 0; row < 3; row++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: left[row]),
                  for (var col = 0; col < 3; col++)
                    Expanded(child: cell(row * 3 + col)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Centre of an untimed scoreboard: a VS badge in the colour of whoever moves.
class _Versus extends StatelessWidget {
  const _Versus({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 68,
      height: 68,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: dark ? 0.24 : 0.16),
            color.withValues(alpha: 0.05),
          ],
        ),
        border: Border.all(color: color, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: dark ? 0.24 : 0.12),
            blurRadius: 12,
          ),
        ],
      ),
      child: Text(
        'VS',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w900,
          color: p.text,
          letterSpacing: 1,
        ),
      ),
    );
  }
}
