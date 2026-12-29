import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_copy.dart';
import '../app/app_feedback.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../models/mission_models.dart';
import '../models/progression_models.dart';
import '../models/store_models.dart';
import '../services/auth_service.dart';
import '../services/experience/progress_gateway.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'hub_ui.dart';
import 'stadium_backdrop.dart';

/// Label of a daily mission slot, or null for missions without one.
String? missionSlotLabel(BuildContext context, String slot) => switch (slot) {
  'knowledge' => appCopy(context, 'BİLGİ', 'KNOWLEDGE'),
  'rivalry' => appCopy(context, 'REKABET', 'RIVALRY'),
  'discovery' => appCopy(context, 'KEŞİF', 'DISCOVERY'),
  _ => null,
};

/// "Temel bilgi" for a support id.
String supportLabel(BuildContext context, String itemId) {
  final name = supportNames[itemId];
  return name == null ? itemId : appCopy(context, name.$1, name.$2);
}

/// "+1 Temel bilgi", or why the support did not land; null when there is
/// nothing to tell.
String? supportRewardNote(BuildContext context, SupportReward? r) {
  if (r == null) return null;
  final label = supportLabel(context, r.itemId);
  if (r.granted) return '+1 $label';
  if (r.full) {
    return r.coins > 0
        ? appCopy(
            context,
            'Destek çantan dolu (99): $label yerine +${r.coins} Link Coin.',
            'Support bag full (99): +${r.coins} Link Coin instead of $label.',
          )
        : appCopy(
            context,
            '$label eklenemedi: destek çantan dolu (99).',
            '$label not added: your support bag is full (99).',
          );
  }
  if (r.weeklyLimit) {
    return appCopy(
      context,
      'Bu haftanın iki bonus desteği alındı.',
      "This week's two bonus supports are claimed.",
    );
  }
  return null;
}

/// The check-in line under the claim button: the missed-day cover, then
/// tomorrow's reward once today's is claimed.
List<String> dailyReturnNotes(BuildContext context, DailyRewardStatus s) {
  String c(String tr, String en) => appCopy(context, tr, en);
  final notes = <String>[];
  if (s.canClaim && s.wouldUseStreakProtection) {
    notes.add(
      c(
        'Dün girmedin ama serin korunuyor (7 günde bir).',
        'You missed yesterday but your streak is covered (once a week).',
      ),
    );
  } else if (s.freeProtectionEnabled) {
    notes.add(
      s.freeProtectionReady
          ? c(
              'Seri koruması hazır: bir gün kaçırırsan serin bozulmaz.',
              'Streak cover ready: miss one day and keep your streak.',
            )
          : c(
              'Seri koruması ${s.freeProtectionReadyOn} tarihinde yenilenir.',
              'Streak cover renews on ${s.freeProtectionReadyOn}.',
            ),
    );
  }
  final days = s.scheduleCoins.length;
  if (!s.canClaim && days > 0) {
    final tomorrow = s.nextDayIndex % days + 1;
    final support = s.supportOn(tomorrow);
    final extra = support == null ? '' : ' + ${supportLabel(context, support)}';
    notes.add(
      c(
        'Yarın: +${s.scheduleCoins[tomorrow - 1]} Link Coin$extra',
        'Tomorrow: +${s.scheduleCoins[tomorrow - 1]} Link Coin$extra',
      ),
    );
  }
  return notes;
}

bool _ready(MissionItem m) =>
    m.enabled && m.claimable && !m.claimed && !m.limitReached;

/// "Günlük Ödüller": check-in calendar and today's missions, shown once a day
/// when something can be claimed.
class DailyRewardsSheet extends StatefulWidget {
  const DailyRewardsSheet({
    super.key,
    required this.progression,
    required this.missions,
    this.gateway = const ProgressGateway(),
    this.openGame = GameLauncher.open,
    this.onClaimed,
  });
  final ProgressionProfile progression;
  final MissionProfile missions;
  final ProgressGateway gateway;
  final Future<void> Function(BuildContext, GameEntry) openGame;
  final VoidCallback? onClaimed;

  /// Shows the sheet at most once per account and day, only for linked
  /// accounts and only when a check-in reward or a mission is claimable.
  /// Any loading error keeps the app quiet: the sheet is a shortcut, not a gate.
  static Future<bool> maybeShow(
    BuildContext context, {
    ProgressGateway gateway = const ProgressGateway(),
    String? uid,
    DateTime? now,
  }) async {
    if (!gateway.connected) return false;
    final owner = uid ?? AuthService.uid;
    if (owner == null) return false;
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final istanbul = (now ?? DateTime.now()).toUtc().add(
      const Duration(hours: 3),
    );
    final todayKey =
        '${istanbul.year}-${istanbul.month.toString().padLeft(2, '0')}-${istanbul.day.toString().padLeft(2, '0')}';
    final localKey = 'daily_rewards_sheet_v1_${owner}_$todayKey';
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(localKey) == true) return false;
    } catch (_) {
      prefs = null;
    }
    ProgressionProfile progression;
    MissionProfile missions;
    try {
      progression = await gateway.progression();
      missions = await gateway.missions();
    } catch (_) {
      return false;
    }
    final daily = progression.dailyReward;
    final worth = daily.enabled && daily.canClaim || missions.daily.any(_ready);
    if (!worth ||
        !context.mounted ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final serverKey = daily.dateKey.isNotEmpty
        ? 'daily_rewards_sheet_v1_${owner}_${daily.dateKey}'
        : localKey;
    try {
      prefs ??= await SharedPreferences.getInstance();
      if (prefs.getBool(localKey) == true ||
          prefs.getBool(serverKey) == true) {
        return false;
      }
      await prefs.setBool(localKey, true);
      if (serverKey != localKey) {
        await prefs.setBool(serverKey, true);
      }
    } catch (_) {
      // Without storage the sheet may show again; still better than never.
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    var claimed = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      builder: (_) => DailyRewardsSheet(
        progression: progression,
        missions: missions,
        gateway: gateway,
        onClaimed: () => claimed = true,
      ),
    );
    return claimed;
  }

  @override
  State<DailyRewardsSheet> createState() => _DailyRewardsSheetState();
}

class _DailyRewardsSheetState extends State<DailyRewardsSheet> {
  late ProgressionProfile _progression = widget.progression;
  late MissionProfile _missions = widget.missions;
  bool _busy = false;
  String c(String tr, String en) => appCopy(context, tr, en);

  Future<void> _claimDaily() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await widget.gateway.claimDaily();
      if (!mounted) return;
      setState(() => _progression = r.profile);
      if (r.granted) {
        widget.onClaimed?.call();
        AppFeedback.earned(
          coins: r.amount,
          xp: r.xp,
          streak: r.profile.dailyReward.currentStreak > 1,
        );
      }
      final note = supportRewardNote(context, r.support);
      _snack(
        r.granted
            ? '+${r.amount} Link Coin · +${r.xp} XP${note == null ? '' : ' · $note'}'
            : c('Bugünün ödülü zaten alındı.', 'Already claimed today.'),
      );
    } catch (_) {
      _snack(c('Ödül alınamadı, tekrar dene.', 'Could not claim, retry.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claimMission(MissionItem m) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await widget.gateway.claimMission(m.id, periodKey: m.periodKey);
      if (!mounted) return;
      setState(() => _missions = r.profile);
      if (r.granted) {
        widget.onClaimed?.call();
        AppFeedback.earned(coins: r.amount, xp: m.rewardXp);
      }
      final note = supportRewardNote(context, r.supportBonus);
      _snack(
        r.granted
            ? '+${r.amount} Link Coin${m.rewardXp > 0 ? ' · +${m.rewardXp} XP' : ''}'
                  '${note == null ? '' : ' · $note'}'
            : c('Ödül zaten alındı.', 'Already claimed.'),
      );
    } catch (_) {
      _snack(c('Ödül alınamadı, tekrar dene.', 'Could not claim, retry.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _go(GameEntry game) async {
    final navigator = Navigator.of(context);
    final host = navigator.context;
    navigator.pop();
    await widget.openGame(host, game);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final daily = _progression.dailyReward;
    final missionsReady = _missions.daily.where(_ready).length;
    final sheetHeight = (MediaQuery.sizeOf(context).height * 0.80).clamp(
      360.0,
      720.0,
    );

    return MatchdaySheetFrame(
      accentColor: p.gold,
      child: SizedBox(
        height: sheetHeight,
        child: DefaultTabController(
          length: 2,
          initialIndex: daily.enabled && daily.canClaim ? 0 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 14, 10),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: p.gold.withValues(alpha: dark ? 0.16 : 0.12),
                        border: Border.all(
                          color: p.gold.withValues(alpha: dark ? 0.42 : 0.30),
                        ),
                      ),
                      child: Image.asset(
                        kArenaJeHudGiftAsset,
                        width: 26,
                        height: 26,
                        cacheWidth: 96,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.card_giftcard_rounded,
                          size: 20,
                          color: dark ? PitchColors.goldBright : p.gold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        c('Günlük Ödüller', 'Daily Rewards'),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: c('Kapat', 'Close'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(Icons.close_rounded, color: p.muted),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF0C151B).withValues(alpha: 0.85)
                        : p.raised,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.12)
                          : p.border,
                    ),
                  ),
                  child: TabBar(
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorPadding: EdgeInsets.zero,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                    labelColor: PitchColors.onAction,
                    unselectedLabelColor: p.muted,
                    labelStyle: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                    unselectedLabelStyle: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                    indicator: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: PitchColors.lime.withValues(
                            alpha: dark ? 0.28 : 0.18,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    tabs: [
                      _tab(
                        c('Giriş Takvimi', 'Check-in'),
                        daily.enabled && daily.canClaim,
                      ),
                      _tab(c('Görevler', 'Missions'), missionsReady > 0),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: TabBarView(children: [_calendar(daily), _missionList()]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(String label, bool dot) => Tab(
    height: 38,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        if (dot) ...[
          const SizedBox(width: 6),
          Container(
            key: ValueKey('daily-dot-$label'),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: PitchColors.of(context).error,
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.75),
                width: 1,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _calendar(DailyRewardStatus s) {
    final pc = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final days = s.scheduleCoins.length;
    final streak = s.activeStreak ?? 0;
    final goldInk = dark ? PitchColors.goldBright : pc.gold;

    Widget buildDayCard(int index, {bool grand = false}) {
      final dayNumber = index + 1;
      final claimed = dayNumber < s.nextDayIndex;
      final current = dayNumber == s.nextDayIndex;
      final support = s.supportOn(dayNumber);

      final cardBg = grand
          ? (dark
                ? const Color(0xFF1B231D).withValues(alpha: 0.90)
                : pc.goldSoft.withValues(alpha: 0.75))
          : current
          ? (dark
                ? const Color(0xFF15292E).withValues(alpha: 0.92)
                : pc.tint)
          : (dark
                ? const Color(0xFF0E1820).withValues(alpha: 0.84)
                : pc.surface);

      final borderColor = grand
          ? goldInk.withValues(alpha: dark ? 0.72 : 0.55)
          : current
          ? PitchColors.lime.withValues(alpha: dark ? 0.85 : 0.72)
          : claimed
          ? pc.success.withValues(alpha: dark ? 0.42 : 0.34)
          : (dark ? Colors.white.withValues(alpha: 0.12) : pc.border);

      final statusIcon = claimed
          ? Icons.check_circle_rounded
          : current
          ? Icons.redeem_rounded
          : Icons.lock_outline_rounded;

      final statusColor = claimed
          ? pc.success
          : current
          ? (grand ? goldInk : PitchColors.lime)
          : pc.muted;

      if (grand) {
        return Container(
          key: ValueKey('sheet-day-$dayNumber'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: cardBg,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      pc.gold.withValues(alpha: 0.24),
                      PitchColors.vipGlassSurface.withValues(alpha: 0.92),
                    ]
                  : [pc.goldSoft, pc.surface],
            ),
            border: Border.all(color: borderColor, width: current ? 1.8 : 1.4),
            boxShadow: [
              BoxShadow(
                color: pc.gold.withValues(alpha: dark ? 0.24 : 0.14),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: pc.gold.withValues(alpha: dark ? 0.24 : 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: goldInk.withValues(alpha: 0.55),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        c('BÜYÜK ÖDÜL', 'GRAND PRIZE'),
                        maxLines: 1,
                        style: text.labelSmall?.copyWith(
                          color: goldInk,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(statusIcon, size: 17, color: statusColor),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c('$dayNumber. gün', 'Day $dayNumber'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(
                            color: pc.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '+${s.scheduleCoins[index]}',
                            style: text.titleMedium?.copyWith(
                              color: claimed ? pc.muted : goldInk,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (support != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: hubAmber(context).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: hubAmber(context).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Tooltip(
                        message: supportLabel(context, support),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              storeBoostIcon(support),
                              key: ValueKey('sheet-support-$dayNumber'),
                              size: 15,
                              color: hubAmber(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '+1',
                              style: text.labelSmall?.copyWith(
                                color: hubAmber(context),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      }

      return Container(
        key: ValueKey('sheet-day-$dayNumber'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: cardBg,
          border: Border.all(color: borderColor, width: current ? 1.6 : 1.0),
          boxShadow: current
              ? [
                  BoxShadow(
                    color: PitchColors.lime.withValues(
                      alpha: dark ? 0.18 : 0.12,
                    ),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                c('$dayNumber. gün', 'Day $dayNumber'),
                maxLines: 1,
                style: text.labelSmall?.copyWith(
                  color: current ? pc.text : pc.muted,
                  fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '+${s.scheduleCoins[index]}',
                maxLines: 1,
                style: text.titleSmall?.copyWith(
                  color: claimed ? pc.muted : (current ? pc.limeInk : pc.text),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 15, color: statusColor),
                  if (support != null) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: supportLabel(context, support),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: hubAmber(context).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          storeBoostIcon(support),
                          key: ValueKey('sheet-support-$dayNumber'),
                          size: 13,
                          color: hubAmber(context),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MatchdayVipPanel(
            accentColor: pc.gold,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 19,
                  color: goldInk,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    streak > 0
                        ? c(
                            '$streak günlük seri · ${s.nextDayIndex}. günü kaçırma',
                            '$streak-day streak · don’t miss day ${s.nextDayIndex}',
                          )
                        : c(
                            'Her gün gir, ödül büyüsün.',
                            'Check in daily to grow the reward.',
                          ),
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: pc.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (days == 7) ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: buildDayCard(i)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: buildDayCard(4)),
                  const SizedBox(width: 8),
                  Expanded(child: buildDayCard(5)),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: buildDayCard(6, grand: true)),
                ],
              ),
            ),
          ] else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < days; i++)
                  SizedBox(width: 78, child: buildDayCard(i)),
              ],
            ),
          const SizedBox(height: 12),
          if (s.canClaim)
            MatchdayActionButton(
              label: c(
                'Bugünkü Ödülü Al · +${s.rewardCoins} Link Coin',
                "Claim today's reward · +${s.rewardCoins} Link Coin",
              ),
              leadingIcon: Icons.redeem_rounded,
              busy: _busy,
              onPressed: !_busy && s.enabled ? _claimDaily : null,
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: pc.success.withValues(alpha: dark ? 0.14 : 0.10),
                border: Border.all(
                  color: pc.success.withValues(alpha: dark ? 0.42 : 0.32),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, size: 19, color: pc.success),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      c('Bugünün ödülü alındı', "Today's reward claimed"),
                      style: text.titleSmall?.copyWith(
                        color: pc.success,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (s.canClaim && s.rewardSupport.isNotEmpty) ...[
            const SizedBox(height: 8),
            MatchdayVipPanel(
              key: const ValueKey('sheet-today-support'),
              accentColor: hubAmber(context),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    storeBoostIcon(s.rewardSupport),
                    size: 18,
                    color: hubAmber(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c(
                        'Bugün ayrıca: 1 ${supportLabel(context, s.rewardSupport)} destek çantana.',
                        'Also today: 1 ${supportLabel(context, s.rewardSupport)} for your bag.',
                      ),
                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ],
          for (final note in dailyReturnNotes(context, s)) ...[
            const SizedBox(height: 6),
            Text(note, style: text.bodyMedium?.copyWith(color: pc.text)),
          ],
          const SizedBox(height: 6),
          Text(
            c(
              'Ödül her gün +${s.xpReward} XP ve 10 Sezon Puanı da verir.',
              'Each day also gives +${s.xpReward} XP and 10 Season Points.',
            ),
            style: text.bodySmall?.copyWith(color: pc.muted),
          ),
        ],
      ),
    );
  }

  Widget _missionList() {
    final missions = _missions.daily;
    if (missions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          _missions.availabilityNotice.isNotEmpty
              ? _missions.availabilityNotice
              : c('Bugün görev yok.', 'No missions today.'),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        for (final m in missions)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _mission(m),
          ),
      ],
    );
  }

  Widget _mission(MissionItem m) {
    final pc = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final game = m.bonus ? null : GameCatalog.missionRoute(m.routeKey);
    final isReady = _ready(m);
    final accent = m.bonus
        ? hubAmber(context)
        : isReady
        ? PitchColors.lime
        : pc.accent;

    return MatchdayVipPanel(
      key: ValueKey('sheet-mission-${m.id}'),
      accentColor: m.bonus || isReady ? accent : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (missionSlotLabel(context, m.slot) case final slot?) ...[
            Text(slot, style: hubCaps(context, color: accent)),
            const SizedBox(height: 2),
          ],
          Row(
            children: [
              if (m.bonus) ...[
                Icon(Icons.card_giftcard_rounded, color: hubAmber(context)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  m.title,
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isReady ? PitchColors.lime : pc.raised).withValues(
                    alpha: isReady ? (dark ? 0.18 : 0.22) : 1.0,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isReady
                        ? PitchColors.lime.withValues(alpha: 0.55)
                        : pc.border,
                  ),
                ),
                child: Text(
                  '${m.progress}/${m.target}',
                  style: text.labelSmall?.copyWith(
                    color: isReady ? pc.limeInk : pc.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: m.target <= 0 ? 0 : (m.progress / m.target).clamp(0, 1),
              minHeight: 7,
              color: m.bonus
                  ? hubAmber(context)
                  : isReady
                  ? PitchColors.lime
                  : pc.accent,
              backgroundColor: dark
                  ? Colors.white.withValues(alpha: 0.10)
                  : pc.raised,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: pc.gold.withValues(alpha: dark ? 0.15 : 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: pc.gold.withValues(alpha: dark ? 0.36 : 0.26),
                      ),
                    ),
                    child: Text(
                      '+${m.rewardCoins} Link Coin'
                      '${m.rewardXp > 0 ? ' · +${m.rewardXp} XP' : ''}'
                      '${m.rewardSp > 0 ? ' · +${m.rewardSp} SP' : ''}',
                      style: text.labelSmall?.copyWith(
                        color: dark ? PitchColors.goldBright : pc.gold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (m.claimed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: pc.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: pc.success.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    c('Alındı', 'Claimed'),
                    style: text.labelMedium?.copyWith(
                      color: pc.success,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else if (isReady)
                _BevelClaimChip(
                  label: c('Al', 'Claim'),
                  onPressed: _busy ? null : () => _claimMission(m),
                )
              else if (game != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(56, 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    side: BorderSide(color: pc.accent.withValues(alpha: 0.55)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _busy ? null : () => _go(game),
                  child: Text(c('Git', 'Go')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BevelClaimChip extends StatelessWidget {
  const _BevelClaimChip({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: enabled ? const Color(0xFF4C8E00) : PitchColors.of(context).border,
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: PitchColors.lime.withValues(alpha: 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onPressed,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: enabled
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      )
                    : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 68, minHeight: 35),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: enabled
                            ? PitchColors.onAction
                            : PitchColors.of(context).muted,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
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
