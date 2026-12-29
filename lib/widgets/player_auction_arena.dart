import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../data/club_visual_identity.dart';
import '../models/club.dart';
import '../models/rewarded_ad_models.dart';
import '../theme/design_tokens.dart';
import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'club_identity_badge.dart';
import 'club_race_arena.dart';
import 'cosmetic_frame.dart';
import 'country_badge.dart';
import 'hub_ui.dart';

/// Pre-match strategy tips shown during Açık Artırma setup and matchmaking.
class PlayerAuctionWaitingTips extends StatefulWidget {
  const PlayerAuctionWaitingTips({super.key});

  static const tips = <String>[
    'Bütçeni erken harcarsan son turlarda gelen yıldızları kaçırırsın.',
    'Kalan her boş slot için en az 1 birim otomatik ayrılır; kadron eksik kalmaz.',
    'Futbolcuların gerçek değer puanı maç sonuna kadar gizlidir; kulüp, mevki ve ülke ipuçlarını iyi oku.',
  ];

  @override
  State<PlayerAuctionWaitingTips> createState() =>
      _PlayerAuctionWaitingTipsState();
}

class _PlayerAuctionWaitingTipsState extends State<PlayerAuctionWaitingTips> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    return ArenaCard(
      key: const ValueKey('player-auction-waiting-tips'),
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
                child: Icon(
                  Icons.tips_and_updates_outlined,
                  size: 16,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'TRANSFER STRATEJİSİ',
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
                  setState(
                    () => _index =
                        (_index + 1) % PlayerAuctionWaitingTips.tips.length,
                  );
                },
                child: Text(
                  '${_index + 1}/${PlayerAuctionWaitingTips.tips.length}',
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
            PlayerAuctionWaitingTips.tips[_index],
            style: text.bodyMedium?.copyWith(color: p.text, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Top Ortak Saha Transfer Masası scoreboard:
/// `Futbolcu X/14`, CosmeticAvatarFrame, remaining budget chips, tappable 5-slot mini squads, and timer rail.
class PlayerAuctionScoreboard extends StatelessWidget {
  const PlayerAuctionScoreboard({
    super.key,
    required this.meName,
    required this.rivalName,
    required this.myBudget,
    required this.rivalBudget,
    required this.mySquad,
    required this.rivalSquad,
    required this.squadTarget,
    required this.lotIndex,
    required this.totalLots,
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
  final int myBudget;
  final int rivalBudget;
  final List<Map<String, dynamic>> mySquad;
  final List<Map<String, dynamic>> rivalSquad;
  final int squadTarget;
  final int lotIndex;
  final int totalLots;
  final String phase;
  final int secondsLeft;
  final int totalSeconds;
  final String myAvatarId;
  final String myFrameId;
  final String rivalAvatarId;
  final String rivalFrameId;
  final String rivalTag;
  final int? countdown;

  void _openSquadSheet(
    BuildContext context, {
    required String ownerName,
    required int budget,
    required List<Map<String, dynamic>> squad,
    required Color tone,
  }) {
    if (squad.isEmpty) {
      return;
    }
    AppFeedback.selection();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: PitchColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        final p = PitchColors.of(sheetCtx);
        final text = Theme.of(sheetCtx).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$ownerName · Kadro (${squad.length}/$squadTarget)',
                        style: text.titleMedium?.copyWith(
                          fontFamily: 'Satoshi',
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    ArenaPill(
                      color: tone,
                      child: Text('Kalan Bütçe: $budget'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: squad.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final entry = squad[idx];
                      final player = rewardMap(entry['player']);
                      final club = rewardMap(player['club']);
                      final clubName = '${club['name'] ?? ''}'.trim();
                      final clubId =
                          int.tryParse('${club['id'] ?? ''}') ??
                          clubName.hashCode;
                      final badgeKey = club['badgeKey']?.toString();
                      final price = (entry['price'] as num? ?? 0).toInt();
                      final pos = positionTr(player['position']);
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: p.raised,
                          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          children: [
                            if (clubName.isNotEmpty)
                              ClubIdentityBadge(
                                clubId: clubId,
                                clubName: clubName,
                                badgeKey:
                                    badgeKey != null && badgeKey.isNotEmpty
                                    ? badgeKey
                                    : null,
                                size: 28,
                              )
                            else
                              Icon(Icons.shield_outlined, size: 24, color: tone),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${player['name'] ?? 'Futbolcu'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleSmall?.copyWith(
                                      fontFamily: 'Satoshi',
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    [
                                      if (pos.isNotEmpty) pos,
                                      if (clubName.isNotEmpty) clubName,
                                    ].join(' · '),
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
                            ArenaPill(
                              color: tone,
                              child: Text('$price birim'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Değer puanları maç sonunda açılır.',
                  textAlign: TextAlign.center,
                  style: text.labelSmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    final shownSeconds = countdown ?? secondsLeft;
    final maxSec = (countdown != null ? 5 : totalSeconds).clamp(1, 999);
    final ratio = (shownSeconds / maxSec).clamp(0.0, 1.0);
    final urgent = countdown == null && phase == 'bid' && shownSeconds <= 2;
    final barColor = countdown != null
        ? p.accent
        : phase == 'sold'
        ? p.gold
        : urgent
        ? p.error
        : PitchColors.lime;

    final phaseLabel = countdown != null
        ? 'BAŞLIYOR'
        : switch (phase) {
            'bid' => 'TEKLİF',
            'sold' => 'SATILDI',
            _ => 'ARTIRMA',
          };

    Widget sideColumn({
      required bool mine,
      required String name,
      required int budget,
      required List<Map<String, dynamic>> squad,
      required String avatarId,
      required String frameId,
    }) {
      final tone = mine
          ? (dark ? PitchColors.lime : p.limeInk)
          : hubAmber(context);
      return Expanded(
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: mine
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.end,
              children: [
                if (mine) ...[
                  CosmeticAvatarFrame(
                    avatarId: avatarId.isEmpty ? 'starter_ball' : avatarId,
                    frameId: frameId,
                    radius: 14,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Column(
                    crossAxisAlignment: mine
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    children: [
                      Text(
                        mine ? 'SEN' : rivalTag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          color: tone,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!mine) ...[
                  const SizedBox(width: 6),
                  CosmeticAvatarFrame(
                    avatarId: avatarId.isEmpty ? 'starter_ball' : avatarId,
                    frameId: frameId,
                    radius: 14,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: mine ? WrapAlignment.start : WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  key: ValueKey(
                    mine
                        ? 'auction-my-budget'
                        : 'auction-rival-budget',
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: dark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(color: tone.withValues(alpha: 0.48)),
                  ),
                  child: Text(
                    'Bütçe $budget',
                    style: text.labelSmall?.copyWith(
                      fontFamily: 'Satoshi',
                      color: tone,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            PlayerAuctionSquadSlots(
              key: ValueKey(
                mine ? 'auction-my-squad-slots' : 'auction-rival-squad-slots',
              ),
              filled: squad.length,
              target: squadTarget,
              activeColor: tone,
              alignEnd: !mine,
              onTap: squad.isEmpty
                  ? null
                  : () => _openSquadSheet(
                      context,
                      ownerName: mine ? meName : rivalName,
                      budget: budget,
                      squad: squad,
                      tone: tone,
                    ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const ValueKey('player-auction-scoreboard'),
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
                        alpha: dark ? 0.72 : 0.42,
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
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ArenaPill(
                              color: p.accent,
                              child: Text(
                                countdown != null
                                    ? 'TRANSFER MASASI HAZIR'
                                    : 'Futbolcu ${lotIndex + 1}/$totalLots',
                              ),
                            ),
                            const SizedBox(width: 6),
                            ArenaPill(
                              color: barColor,
                              child: Text('$phaseLabel · ${shownSeconds}s'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        sideColumn(
                          mine: true,
                          name: meName,
                          budget: myBudget,
                          squad: mySquad,
                          avatarId: myAvatarId,
                          frameId: myFrameId,
                        ),
                        const SizedBox(width: 10),
                        sideColumn(
                          mine: false,
                          name: rivalName,
                          budget: rivalBudget,
                          squad: rivalSquad,
                          avatarId: rivalAvatarId,
                          frameId: rivalFrameId,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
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
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => FractionallySizedBox(
                      widthFactor: value.clamp(0.0, 1.0),
                      child: Container(color: barColor),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Interactive 5-slot mini squad counter (`0/5` .. `5/5`).
class PlayerAuctionSquadSlots extends StatelessWidget {
  const PlayerAuctionSquadSlots({
    super.key,
    required this.filled,
    this.target = 5,
    required this.activeColor,
    this.alignEnd = false,
    this.onTap,
  });

  final int filled;
  final int target;
  final Color activeColor;
  final bool alignEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final slots = [
      for (var i = 0; i < target; i++)
        AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.fast,
          width: 12,
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: i < filled ? activeColor : Colors.transparent,
            border: Border.all(
              color: i < filled
                  ? activeColor
                  : p.muted.withValues(alpha: 0.50),
              width: 1.3,
            ),
          ),
        ),
    ];
    final content = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
      children: [
        if (!alignEnd) ...slots,
        Text(
          '$filled/$target',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: filled > 0 ? activeColor : p.muted,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
        if (alignEnd) ...slots.reversed,
        if (onTap != null)
          Icon(
            Icons.visibility_outlined,
            size: 13,
            color: activeColor.withValues(alpha: 0.85),
          ),
      ],
    );
    return Semantics(
      button: onTap != null,
      label: '$filled / $target kadro slotu${onTap != null ? ', detay için dokun' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          child: content,
        ),
      ),
    );
  }
}

/// Main Açık Artırma stage: copyright-safe scout card, live bid strip,
/// 1.5s sale banner, and one-handed bid/pass control dock.
class PlayerAuctionArena extends StatelessWidget {
  const PlayerAuctionArena({
    super.key,
    required this.room,
    required this.myUid,
    required this.rivalName,
    required this.secondsLeft,
    required this.busy,
    required this.connected,
    required this.onBid,
    required this.onPass,
  });

  final Map<String, dynamic> room;
  final String myUid;
  final String rivalName;
  final int secondsLeft;
  final bool busy;
  final bool connected;
  final ValueChanged<int> onBid;
  final VoidCallback onPass;

  @override
  Widget build(BuildContext context) {
    final phase = '${room['phase'] ?? 'bid'}';
    final lotIndex = (room['lotIndex'] as num? ?? 0).toInt();
    final totalLots = (room['totalLots'] as num? ?? 14).toInt();

    if (phase == 'sold') {
      final outcome = rewardMap(room['lastOutcome']);
      return _SoldTransitionCard(
        outcome: outcome,
        myUid: myUid,
        rivalName: rivalName,
        lotIndex: lotIndex,
        totalLots: totalLots,
      );
    }

    final currentPlayer = rewardMap(room['currentPlayer']);
    final highBid = (room['highBid'] as num? ?? 0).toInt();
    final highBidder = room['highBidder']?.toString();
    final myBid = (room['myBid'] as num?)?.toInt();
    final rivalBid = (room['rivalBid'] as num?)?.toInt();
    final myPassed = room['myPassed'] == true;
    final rivalPassed = room['rivalPassed'] == true;
    final mySquad = [
      for (final raw in room['mySquad'] as List? ?? const []) rewardMap(raw),
    ];
    final rivalSquad = [
      for (final raw in room['rivalSquad'] as List? ?? const []) rewardMap(raw),
    ];
    final squadTarget = (room['squadTarget'] as num? ?? 5).toInt();
    final maxBid = (room['maxBid'] as num? ?? 0).toInt();
    final minBid = (room['minBid'] as num? ?? 0).toInt();
    final canBid = room['canBid'] == true;
    final canPass = room['canPass'] == true;
    final mustBid = room['mustBid'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TransferDeskPlayerCard(
          player: currentPlayer,
          lotIndex: lotIndex,
          totalLots: totalLots,
        ),
        const SizedBox(height: 12),
        _LiveBidStrip(
          myUid: myUid,
          rivalName: rivalName,
          highBid: highBid,
          highBidder: highBidder,
          myBid: myBid,
          rivalBid: rivalBid,
          myPassed: myPassed,
          rivalPassed: rivalPassed,
          myFull: mySquad.length >= squadTarget,
          rivalFull: rivalSquad.length >= squadTarget,
          secondsLeft: secondsLeft,
        ),
        const SizedBox(height: 12),
        _BidControlDock(
          lotIndex: lotIndex,
          highBid: highBid,
          leadingByMe: highBidder != null && highBidder == myUid,
          myPassed: myPassed,
          myFull: mySquad.length >= squadTarget,
          rivalFull: rivalSquad.length >= squadTarget,
          minBid: minBid,
          maxBid: maxBid,
          canBid: canBid && connected && !busy,
          canPass: canPass && connected && !busy,
          mustBid: mustBid,
          busy: busy,
          onBid: onBid,
          onPass: onPass,
        ),
      ],
    );
  }
}

/// Copyright-safe Linkball Transfer Masası scout card:
/// original symbolic jersey emblem, footballer name, ClubIdentityBadge, position & country.
class _TransferDeskPlayerCard extends StatelessWidget {
  const _TransferDeskPlayerCard({
    required this.player,
    required this.lotIndex,
    required this.totalLots,
  });

  final Map<String, dynamic> player;
  final int lotIndex;
  final int totalLots;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final name = '${player['name'] ?? 'Futbolcu'}';
    final posCode = '${player['position'] ?? ''}'.toUpperCase();
    final posLabel = positionTr(posCode);
    final country = '${player['country'] ?? ''}'.trim();
    final primaryCountry = country.split(' / ').first.trim();
    final club = rewardMap(player['club']);
    final clubName = '${club['name'] ?? ''}'.trim();
    final clubId = int.tryParse('${club['id'] ?? ''}') ?? clubName.hashCode;
    final badgeKey = club['badgeKey']?.toString();
    final identity = clubName.isNotEmpty
        ? ClubVisualIdentity.forClub(
            Club(id: clubId, name: clubName, league: '', country: ''),
          )
        : ClubVisualIdentity(
            posCode.isEmpty ? 'LB' : posCode,
            p.accent,
            p.gold,
          );

    return ArenaCard(
      key: const ValueKey('auction-player-card'),
      glow: PitchColors.goldBright,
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
                color: p.accent,
                child: Text('TRANSFER MASASI · ${lotIndex + 1}/$totalLots'),
              ),
              ArenaPill(
                color: p.muted,
                child: const Text('DEĞER GİZLİ · ?'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _AuctionJerseyCrest(
                primary: identity.primary,
                secondary: identity.secondary,
                posCode: posCode.isEmpty ? 'OYN' : posCode,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall?.copyWith(
                        fontFamily: 'Satoshi',
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (clubName.isNotEmpty)
                      Row(
                        children: [
                          ClubIdentityBadge(
                            clubId: clubId,
                            clubName: clubName,
                            badgeKey:
                                badgeKey != null && badgeKey.isNotEmpty
                                ? badgeKey
                                : null,
                            size: 22,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              clubName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: p.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (posLabel.isNotEmpty)
                          ArenaPill(
                            color: p.accent,
                            child: Text(posLabel),
                          ),
                        if (primaryCountry.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.raised,
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CountryBadge(
                                  country: primaryCountry,
                                  width: 18,
                                  height: 13,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    country,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.labelSmall?.copyWith(
                                      color: p.text,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Original symbolic Linkball jersey artwork tinted with club colors & position label.
class _AuctionJerseyCrest extends StatelessWidget {
  const _AuctionJerseyCrest({
    required this.primary,
    required this.secondary,
    required this.posCode,
  });

  final Color primary;
  final Color secondary;
  final String posCode;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 72,
        height: 80,
        decoration: BoxDecoration(
          color: p.raised,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: p.border),
        ),
        padding: const EdgeInsets.all(6),
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size(58, 64),
              painter: _SymbolicJerseyPainter(
                primary: primary,
                secondary: secondary,
              ),
            ),
            Positioned(
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF10191C),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  posCode,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontFamily: 'Satoshi',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF6F8F5),
                    letterSpacing: 0.5,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SymbolicJerseyPainter extends CustomPainter {
  const _SymbolicJerseyPainter({
    required this.primary,
    required this.secondary,
  });

  final Color primary;
  final Color secondary;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final shape = Path()
      ..moveTo(30, 12)
      ..lineTo(10, 26)
      ..lineTo(3, 47)
      ..lineTo(22, 56)
      ..lineTo(26, 46)
      ..lineTo(26, 92)
      ..lineTo(74, 92)
      ..lineTo(74, 46)
      ..lineTo(78, 56)
      ..lineTo(97, 47)
      ..lineTo(90, 26)
      ..lineTo(70, 12)
      ..quadraticBezierTo(50, 24, 30, 12)
      ..close();
    canvas.drawPath(shape, Paint()..color = primary);
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(
      const Rect.fromLTWH(44, 18, 12, 74),
      Paint()..color = secondary,
    );
    canvas.restore();
    canvas.drawPath(
      shape,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SymbolicJerseyPainter old) =>
      old.primary != primary || old.secondary != secondary;
}

class _LiveBidStrip extends StatelessWidget {
  const _LiveBidStrip({
    required this.myUid,
    required this.rivalName,
    required this.highBid,
    required this.highBidder,
    required this.myBid,
    required this.rivalBid,
    required this.myPassed,
    required this.rivalPassed,
    required this.myFull,
    required this.rivalFull,
    required this.secondsLeft,
  });

  final String myUid;
  final String rivalName;
  final int highBid;
  final String? highBidder;
  final int? myBid;
  final int? rivalBid;
  final bool myPassed;
  final bool rivalPassed;
  final bool myFull;
  final bool rivalFull;
  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final myTone = dark ? PitchColors.lime : p.limeInk;
    final oppTone = hubAmber(context);
    final myLeading = highBidder != null && highBidder == myUid;
    final oppLeading = highBidder != null && highBidder != myUid;

    Widget bidTile({
      required String label,
      required int? bid,
      required bool leading,
      required bool passed,
      required bool full,
      required Color tone,
    }) {
      final statusText = full
          ? '5/5 DOLU'
          : passed
          ? 'Geçti'
          : leading
          ? 'ÖNDE'
          : bid != null
          ? 'Teklif'
          : 'Bekliyor';
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: leading
                ? tone.withValues(alpha: dark ? 0.16 : 0.12)
                : p.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: leading ? tone : p.border,
              width: leading ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelSmall?.copyWith(
                  color: leading ? tone : p.muted,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  full
                      ? '5/5'
                      : passed
                      ? 'Geçti'
                      : bid != null
                      ? '$bid'
                      : '—',
                  style: text.headlineSmall?.copyWith(
                    fontFamily: 'Satoshi',
                    fontWeight: FontWeight.w900,
                    color: leading
                        ? tone
                        : passed || full
                        ? p.muted
                        : p.text,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: ArenaPill(
                  color: leading
                      ? tone
                      : passed || full
                      ? p.muted
                      : p.accent,
                  filled: leading,
                  child: Text(statusText),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ArenaCard(
      key: const ValueKey('auction-live-bid-strip'),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          bidTile(
            label: 'SENİN TEKLİFİN',
            bid: myBid,
            leading: myLeading,
            passed: myPassed,
            full: myFull,
            tone: myTone,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 46, maxWidth: 64),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      highBid > 0 ? 'MEVCUT' : 'AÇILIŞ',
                      style: text.labelSmall?.copyWith(
                        color: p.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 9.5,
                      ),
                    ),
                    Text(
                      highBid > 0 ? '$highBid' : '1+',
                      style: text.titleLarge?.copyWith(
                        fontFamily: 'Satoshi',
                        fontWeight: FontWeight.w900,
                        color: p.text,
                      ),
                    ),
                    Text(
                      '${secondsLeft}s',
                      style: text.labelSmall?.copyWith(
                        color: secondsLeft <= 2 ? p.error : p.accent,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          bidTile(
            label: rivalName.toUpperCase(),
            bid: rivalBid,
            leading: oppLeading,
            passed: rivalPassed,
            full: rivalFull,
            tone: oppTone,
          ),
        ],
      ),
    );
  }
}

class _BidControlDock extends StatefulWidget {
  const _BidControlDock({
    required this.lotIndex,
    required this.highBid,
    required this.leadingByMe,
    required this.myPassed,
    required this.myFull,
    required this.rivalFull,
    required this.minBid,
    required this.maxBid,
    required this.canBid,
    required this.canPass,
    required this.mustBid,
    required this.busy,
    required this.onBid,
    required this.onPass,
  });

  final int lotIndex;
  final int highBid;
  final bool leadingByMe;
  final bool myPassed;
  final bool myFull;
  final bool rivalFull;
  final int minBid;
  final int maxBid;
  final bool canBid;
  final bool canPass;
  final bool mustBid;
  final bool busy;
  final ValueChanged<int> onBid;
  final VoidCallback onPass;

  @override
  State<_BidControlDock> createState() => _BidControlDockState();
}

class _BidControlDockState extends State<_BidControlDock> {
  late int _selectedBid;

  @override
  void initState() {
    super.initState();
    _selectedBid = _clamped(widget.minBid);
  }

  @override
  void didUpdateWidget(covariant _BidControlDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lotIndex != widget.lotIndex ||
        oldWidget.minBid != widget.minBid ||
        oldWidget.maxBid != widget.maxBid ||
        oldWidget.rivalFull != widget.rivalFull) {
      _selectedBid = _clamped(
        oldWidget.lotIndex != widget.lotIndex || widget.rivalFull
            ? widget.minBid
            : _selectedBid,
      );
    }
  }

  int _clamped(int raw) {
    final cap = widget.maxBid > 0 ? widget.maxBid : 0;
    if (widget.minBid <= 0 || cap < widget.minBid) {
      return widget.minBid.clamp(0, cap);
    }
    if (widget.rivalFull) return widget.minBid;
    return raw.clamp(widget.minBid, cap);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final limeTone = dark ? PitchColors.lime : p.limeInk;

    if (widget.myFull) {
      return ArenaNote(
        key: const ValueKey('auction-dock-status'),
        icon: Icons.check_circle_outline_rounded,
        color: limeTone,
        text: 'Kadron 5/5 tamamlandı — rakibin kalan turları bekleniyor.',
      );
    }
    if (widget.myPassed) {
      return ArenaNote(
        key: const ValueKey('auction-dock-status'),
        icon: Icons.skip_next_rounded,
        color: p.muted,
        text: 'Bu futbolcudan çekildin — rakibin kararı bekleniyor.',
      );
    }

    final validBid =
        widget.canBid &&
        _selectedBid >= widget.minBid &&
        _selectedBid <= widget.maxBid &&
        _selectedBid > 0;
    final canDec = widget.canBid && !widget.rivalFull && _selectedBid > widget.minBid;
    final canInc = widget.canBid && !widget.rivalFull && _selectedBid < widget.maxBid;

    final reserveNote = widget.leadingByMe
        ? 'En yüksek teklif sende (${widget.highBid}) · En fazla ${widget.maxBid}'
        : widget.rivalFull && widget.canBid
        ? 'Rakip 5/5 dolu · ${widget.minBid} birime hemen alabilirsin'
        : widget.mustBid
        ? 'En fazla ${widget.maxBid} · Kadroyu tamamlamak için pas kapalı'
        : 'En fazla ${widget.maxBid} · Kalan boş slotlar için 1’er birim ayrılır';

    final quickLabel = widget.rivalFull && widget.canBid && widget.minBid > 0
        ? '${widget.minBid} Birime Al'
        : widget.highBid == 0 && widget.minBid > 0
        ? 'Açılış (${widget.minBid})'
        : '+1 (${widget.minBid > 0 ? widget.minBid : '-'})';

    return ArenaCard(
      key: const ValueKey('auction-bid-dock'),
      glow: widget.leadingByMe ? limeTone : null,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('auction-quick-plus-one'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.accent,
                  backgroundColor: dark
                      ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                      : p.tint,
                  side: BorderSide(
                    color: p.accent.withValues(alpha: widget.canBid ? 0.72 : 0.25),
                  ),
                  minimumSize: const Size(74, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: widget.canBid
                    ? () {
                        AppFeedback.selection();
                        AppFeedback.sfx(Sfx.softConfirm);
                        widget.onBid(widget.minBid);
                      }
                    : null,
                icon: const Icon(Icons.bolt_rounded, size: 17),
                label: Text(
                  quickLabel,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: dark
                      ? PitchColors.vipGlassRaised.withValues(alpha: 0.92)
                      : p.raised,
                  borderRadius: BorderRadius.circular(AppRadii.sm + 4),
                  border: Border.all(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.14)
                        : p.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('auction-bid-minus'),
                      tooltip: 'Teklifi azalt',
                      visualDensity: VisualDensity.compact,
                      onPressed: canDec
                          ? () {
                              AppFeedback.selection();
                              setState(() => _selectedBid--);
                            }
                          : null,
                      icon: const Icon(Icons.remove_rounded, size: 18),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 36),
                      child: Text(
                        widget.canBid ? '$_selectedBid' : '—',
                        key: const ValueKey('auction-selected-amount'),
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(
                          fontFamily: 'Satoshi',
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('auction-bid-plus'),
                      tooltip: 'Teklifi artır',
                      visualDensity: VisualDensity.compact,
                      onPressed: canInc
                          ? () {
                              AppFeedback.selection();
                              setState(() => _selectedBid++);
                            }
                          : null,
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            reserveNote,
            key: const ValueKey('auction-reserve-note'),
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(
              color: widget.mustBid ? hubAmber(context) : p.muted,
              fontWeight: widget.mustBid ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.sm + 4),
                    color: validBid
                        ? const Color(0xFF4C9900)
                        : (dark
                              ? const Color(0xFF17252E).withValues(alpha: 0.72)
                              : p.border),
                    boxShadow: validBid
                        ? [
                            BoxShadow(
                              color: PitchColors.lime.withValues(
                                alpha: dark ? 0.28 : 0.16,
                              ),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: validBid ? 3.5 : 0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.sm + 4),
                        gradient: validBid
                            ? const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFD4FF52), Color(0xFF7DD612)],
                              )
                            : LinearGradient(
                                colors: [
                                  PitchColors.lime.withValues(
                                    alpha: dark ? 0.14 : 0.20,
                                  ),
                                  PitchColors.lime.withValues(
                                    alpha: dark ? 0.10 : 0.16,
                                  ),
                                ],
                              ),
                        border: Border.all(
                          color: validBid
                              ? Colors.white.withValues(alpha: 0.36)
                              : (dark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : p.border),
                        ),
                      ),
                      child: FilledButton(
                        key: const ValueKey('auction-submit-bid'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          surfaceTintColor: Colors.transparent,
                          elevation: 0,
                          foregroundColor: PitchColors.onAction,
                          disabledForegroundColor: dark
                              ? p.muted
                              : PitchColors.onAction.withValues(alpha: 0.45),
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.sm + 4,
                            ),
                          ),
                        ),
                        onPressed: validBid
                            ? () {
                                AppFeedback.selection();
                                AppFeedback.sfx(Sfx.softConfirm);
                                widget.onBid(_selectedBid);
                              }
                            : null,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.leadingByMe
                                ? 'Öndesin · ${widget.highBid}'
                                : validBid
                                ? 'Teklif Ver · $_selectedBid'
                                : 'Teklif Kapalı',
                            style: const TextStyle(
                              fontFamily: 'Satoshi',
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  key: const ValueKey('auction-pass'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.text,
                    backgroundColor: dark
                        ? const Color(0xFF122029).withValues(alpha: 0.86)
                        : p.surface.withValues(alpha: 0.94),
                    side: BorderSide(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.20)
                          : p.border,
                      width: 1.2,
                    ),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.sm + 4),
                    ),
                  ),
                  onPressed: widget.canPass
                      ? () {
                          AppFeedback.selection();
                          AppFeedback.sfx(Sfx.uiTap);
                          widget.onPass();
                        }
                      : null,
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Geç',
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontWeight: FontWeight.w800,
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
  }
}

class _SoldTransitionCard extends StatelessWidget {
  const _SoldTransitionCard({
    required this.outcome,
    required this.myUid,
    required this.rivalName,
    required this.lotIndex,
    required this.totalLots,
  });

  final Map<String, dynamic> outcome;
  final String myUid;
  final String rivalName;
  final int lotIndex;
  final int totalLots;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unsold =
        outcome['unsold'] == true ||
        outcome['winnerUid'] == null ||
        '${outcome['winnerUid']}'.isEmpty;
    final wonByMe = !unsold && outcome['winnerUid'] == myUid;
    final price = (outcome['price'] as num? ?? 0).toInt();
    final player = rewardMap(outcome['player']);
    final club = rewardMap(player['club']);
    final clubName = '${club['name'] ?? ''}'.trim();
    final clubId = int.tryParse('${club['id'] ?? ''}') ?? clubName.hashCode;
    final badgeKey = club['badgeKey']?.toString();
    final pos = positionTr(player['position']);
    final tone = unsold
        ? p.muted
        : wonByMe
        ? (dark ? PitchColors.lime : p.limeInk)
        : hubAmber(context);
    final headline = unsold
        ? 'Satılmadı'
        : wonByMe
        ? 'Senin kadrona katıldı · $price'
        : '$rivalName kaptı · $price';

    return ArenaCard(
      key: const ValueKey('auction-sold-banner'),
      glow: unsold ? p.accent : tone,
      padding: const EdgeInsets.all(16),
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
                filled: !unsold,
                child: Text(headline),
              ),
              ArenaPill(
                color: p.accent,
                child: Text('${lotIndex + 1}/$totalLots'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.raised,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                if (clubName.isNotEmpty)
                  ClubIdentityBadge(
                    clubId: clubId,
                    clubName: clubName,
                    badgeKey: badgeKey != null && badgeKey.isNotEmpty
                        ? badgeKey
                        : null,
                    size: 32,
                  )
                else
                  Icon(Icons.shield_outlined, size: 28, color: tone),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${player['name'] ?? 'Futbolcu'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          fontFamily: 'Satoshi',
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        [
                          if (pos.isNotEmpty) pos,
                          if (clubName.isNotEmpty) clubName,
                          if ('${player['country'] ?? ''}'.isNotEmpty)
                            '${player['country']}',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sıradaki futbolcu sahneye geliyor…',
            textAlign: TextAlign.center,
            style: text.labelSmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }
}

/// Post-match 5v5 squad value reveal comparing both managers' rosters side by side.
class PlayerAuctionRecap extends StatelessWidget {
  const PlayerAuctionRecap({
    super.key,
    required this.myName,
    required this.rivalName,
    required this.mySquad,
    required this.rivalSquad,
    required this.myTotalValue,
    required this.rivalTotalValue,
    required this.myBudget,
    required this.rivalBudget,
  });

  final String myName;
  final String rivalName;
  final List<Map<String, dynamic>> mySquad;
  final List<Map<String, dynamic>> rivalSquad;
  final int myTotalValue;
  final int rivalTotalValue;
  final int myBudget;
  final int rivalBudget;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final myTone = dark ? PitchColors.lime : p.limeInk;
    final oppTone = hubAmber(context);
    final budgetTieBreak =
        myTotalValue == rivalTotalValue && myBudget != rivalBudget;

    Widget squadColumn({
      required String title,
      required int totalValue,
      required int remainingBudget,
      required List<Map<String, dynamic>> squad,
      required Color tone,
    }) {
      return ArenaCard(
        glow: tone,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(
                      fontFamily: 'Satoshi',
                      fontWeight: FontWeight.w900,
                      color: tone,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ArenaPill(
                  color: tone,
                  filled: true,
                  child: Text('$totalValue puan'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Kalan bütçe: $remainingBudget birim',
              style: text.labelSmall?.copyWith(color: p.muted),
            ),
            const SizedBox(height: 10),
            for (final item in squad) ...[
              _RecapPlayerRow(item: item, tone: tone),
              const SizedBox(height: 6),
            ],
            if (squad.isEmpty)
              Text(
                'Kadroda futbolcu yok.',
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
          ],
        ),
      );
    }

    return Column(
      key: const ValueKey('player-auction-recap'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ArenaSection(
          'Kadro değer açılımı',
          icon: Icons.assessment_outlined,
        ),
        if (budgetTieBreak) ...[
          ArenaNote(
            icon: Icons.balance_rounded,
            color: p.accent,
            text:
                'Toplam değerler eşit ($myTotalValue) — kalan bütçesi fazla olan kazandı ($myBudget vs $rivalBudget).',
          ),
          const SizedBox(height: 10),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final sideBySide = constraints.maxWidth >= 500 && scale <= 1.25;
            final left = squadColumn(
              title: myName,
              totalValue: myTotalValue,
              remainingBudget: myBudget,
              squad: mySquad,
              tone: myTone,
            );
            final right = squadColumn(
              title: rivalName,
              totalValue: rivalTotalValue,
              remainingBudget: rivalBudget,
              squad: rivalSquad,
              tone: oppTone,
            );
            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 10),
                  Expanded(child: right),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [left, const SizedBox(height: 10), right],
            );
          },
        ),
      ],
    );
  }
}

class _RecapPlayerRow extends StatelessWidget {
  const _RecapPlayerRow({required this.item, required this.tone});

  final Map<String, dynamic> item;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final player = rewardMap(item['player']);
    final club = rewardMap(player['club']);
    final clubName = '${club['name'] ?? ''}'.trim();
    final clubId = int.tryParse('${club['id'] ?? ''}') ?? clubName.hashCode;
    final badgeKey = club['badgeKey']?.toString();
    final price = (item['price'] as num? ?? 0).toInt();
    final val = (player['value'] as num?)?.toInt();
    final pos = positionTr(player['position']);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          if (clubName.isNotEmpty)
            ClubIdentityBadge(
              clubId: clubId,
              clubName: clubName,
              badgeKey: badgeKey != null && badgeKey.isNotEmpty
                  ? badgeKey
                  : null,
              size: 22,
            )
          else
            Icon(Icons.shield_outlined, size: 18, color: tone),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${player['name'] ?? 'Futbolcu'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge?.copyWith(
                    fontFamily: 'Satoshi',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  [
                    if (pos.isNotEmpty) pos,
                    'Ödenen: $price',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ArenaPill(
            color: tone,
            child: Text(val != null ? '$val' : '?'),
          ),
        ],
      ),
    );
  }
}
