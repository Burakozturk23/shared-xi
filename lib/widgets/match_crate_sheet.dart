import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/match_crate_models.dart';
import '../models/meta_boost_models.dart';
import '../models/rewarded_ad_models.dart';
import '../services/game_error.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../services/rewarded_ads_gateway.dart';
import '../services/rewarded_ads_player.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'matchday_rarity.dart';
import 'store_showcase_sheets.dart';

/// Opens the Ortak Saha Match Crate detail bottom sheet with all 4 unlock/speedup actions
/// plus quick Kasa Hızlandırıcı / Kasa Yükseltme Meta Boost shortcuts.
Future<void> showMatchCrateDetailSheet(
  BuildContext context, {
  required MatchCratesSnapshot initialSnapshot,
  required int slotIndex,
  required MatchCrateGateway gateway,
  MetaBoostGateway metaBoostGateway = const FirebaseMetaBoostGateway(),
  RewardedAdsGateway? adsGateway,
  RewardedAdsPlayer? adsPlayer,
  String avatarForFrame = 'starter_ball',
  ValueChanged<MatchCratesSnapshot>? onSnapshotChanged,
  VoidCallback? onRewardsClaimed,
  DateTime Function()? clock,
}) async {
  final reward = await showModalBottomSheet<MatchCrateReward>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _MatchCrateDetailSheet(
      initialSnapshot: initialSnapshot,
      slotIndex: slotIndex,
      gateway: gateway,
      metaBoostGateway: metaBoostGateway,
      adsGateway: adsGateway ?? FirebaseRewardedAdsGateway(),
      adsPlayer: adsPlayer ?? AdMobRewardedAdsPlayer(),
      onSnapshotChanged: onSnapshotChanged,
      onRewardsClaimed: onRewardsClaimed,
      clock: clock,
    ),
  );
  if (reward != null && context.mounted) {
    await showMatchCrateRevealDialog(
      context,
      reward: reward,
      avatarForFrame: avatarForFrame,
    );
  }
}

class _MatchCrateDetailSheet extends StatefulWidget {
  const _MatchCrateDetailSheet({
    required this.initialSnapshot,
    required this.slotIndex,
    required this.gateway,
    required this.metaBoostGateway,
    required this.adsGateway,
    required this.adsPlayer,
    this.onSnapshotChanged,
    this.onRewardsClaimed,
    this.clock,
  });

  final MatchCratesSnapshot initialSnapshot;
  final int slotIndex;
  final MatchCrateGateway gateway;
  final MetaBoostGateway metaBoostGateway;
  final RewardedAdsGateway adsGateway;
  final RewardedAdsPlayer adsPlayer;
  final ValueChanged<MatchCratesSnapshot>? onSnapshotChanged;
  final VoidCallback? onRewardsClaimed;
  final DateTime Function()? clock;

  @override
  State<_MatchCrateDetailSheet> createState() => _MatchCrateDetailSheetState();
}

class _MatchCrateDetailSheetState extends State<_MatchCrateDetailSheet> {
  late MatchCratesSnapshot _snapshot = widget.initialSnapshot;
  bool _busy = false;
  String? _notice;
  bool _noticeIsError = false;
  Timer? _ticker;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  void _syncTicker() {
    final slot = widget.slotIndex >= 0 && widget.slotIndex < _snapshot.slots.length
        ? _snapshot.slots[widget.slotIndex]
        : null;
    final needsTick =
        slot != null &&
        slot.effectiveStatusAt(_snapshot.estimatedNowMs(_now)) ==
            MatchCrateStatus.unlocking;
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _syncTicker();
        setState(() {});
      });
    } else if (!needsTick && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  MatchCrateSlot get _slot => _snapshot.slots[widget.slotIndex];

  void _apply(MatchCratesSnapshot next, {String? notice, bool isError = false}) {
    MatchCrateService.instance.applySnapshot(next);
    widget.onSnapshotChanged?.call(next);
    if (!mounted) return;
    setState(() {
      _snapshot = next;
      _notice = notice;
      _noticeIsError = isError;
    });
    _syncTicker();
  }

  Future<void> _startUnlock() async {
    if (_busy) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final next = await widget.gateway.startUnlock(widget.slotIndex);
      _apply(next, notice: 'Kasa açılış geri sayımı başladı.');
      AppFeedback.answer(correct: true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _notice = gameErrorMessage(error);
          _noticeIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFree() async {
    if (_busy) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final res = await widget.gateway.open(
        slotIndex: widget.slotIndex,
        requestId: MatchCrateService.newRequestId(),
      );
      _apply(res.snapshot);
      widget.onRewardsClaimed?.call();
      AppFeedback.answer(correct: true);
      if (!mounted) return;
      Navigator.of(context).pop(res.reward);
    } catch (error) {
      if (mounted) {
        setState(() {
          _notice = gameErrorMessage(error);
          _noticeIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _instantOpen(int priceCoins) async {
    if (_busy || priceCoins <= 0) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final res = await widget.gateway.instantOpen(
        slotIndex: widget.slotIndex,
        expectedPriceCoins: priceCoins,
        requestId: MatchCrateService.newRequestId(),
      );
      _apply(res.snapshot);
      widget.onRewardsClaimed?.call();
      AppFeedback.answer(correct: true);
      if (!mounted) return;
      Navigator.of(context).pop(res.reward);
    } catch (error) {
      if (mounted) {
        setState(() {
          _notice = gameErrorMessage(error);
          _noticeIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _watchAdSpeedup() async {
    if (_busy) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _busy = true;
      _notice = 'Ödüllü reklam hazırlanıyor…';
      _noticeIsError = false;
    });
    LoadedRewardedAd? ad;
    RewardedAdTicket? ticket;
    var earned = false;
    try {
      if (!widget.adsPlayer.supported) {
        throw StateError('Ödüllü reklam oynatıcısı bu cihazda desteklenmiyor.');
      }
      ad = await widget.adsPlayer.load();
      final ads = widget.adsGateway;
      ticket = ads is FirebaseRewardedAdsGateway
          ? await ads.prepareWithContext(
              'match_crate_speedup',
              MatchCrateService.newRequestId(),
              <String, dynamic>{'slotIndex': widget.slotIndex},
            )
          : await ads.prepare(
              'match_crate_speedup',
              MatchCrateService.newRequestId(),
            );
      earned = await ad.show(ticket, onStarted: () {});
      if (!earned) {
        await widget.adsGateway.cancel(ticket.id);
        if (mounted) {
          setState(() {
            _notice = 'Reklam tamamlanmadı; süre değişmedi.';
            _noticeIsError = true;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _notice = 'Reklam doğrulaması kontrol ediliyor…';
          _noticeIsError = false;
        });
      }
      // Poll briefly for SSV callback before calling speedupMatchCrateWithAd.
      for (var attempt = 0; attempt < 12; attempt++) {
        final st = await widget.adsGateway.status(ticketId: ticket.id);
        if (st.ticket?.verified == true || st.ticket?.credited == true) {
          break;
        }
        if (!mounted) return;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (!mounted) return;
      }
      final res = await widget.gateway.speedupWithAd(
        ticketId: ticket.id,
        slotIndex: widget.slotIndex,
      );
      _apply(res.snapshot, notice: 'Kasa süresi 1 saat kısaltıldı!');
      AppFeedback.answer(correct: true);
    } catch (error) {
      if (!earned && ticket != null) {
        try {
          await widget.adsGateway.cancel(ticket.id);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _notice = gameErrorMessage(error);
          _noticeIsError = true;
        });
      }
    } finally {
      try {
        await ad?.dispose();
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useMetaBoost(String boostId) async {
    if (_busy) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await widget.metaBoostGateway.activate(
        boostId: boostId,
        requestId: MetaBoostService.newRequestId(),
        slotIndex: boostId == 'meta_crate_upgrade' ? widget.slotIndex : null,
      );
      final fresh = await widget.gateway.fetch();
      _apply(
        fresh,
        notice: boostId == 'meta_crate_speedup'
            ? 'Kasa Hızlandırıcı uygulandı (-2 saat)!'
            : 'Kasa bir üst kademeye yükseltildi!',
      );
      AppFeedback.answer(correct: true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _notice = gameErrorMessage(error);
          _noticeIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    if (widget.slotIndex < 0 || widget.slotIndex >= _snapshot.slots.length) {
      return const SizedBox.shrink();
    }
    final slot = _slot;
    final nowMs = _snapshot.estimatedNowMs(_now);
    final status = slot.effectiveStatusAt(nowMs);
    if (status == MatchCrateStatus.empty) {
      return const SizedBox.shrink();
    }
    final def = _snapshot.definitionFor(slot.crateId);
    final rStyle = MatchdayRarityStyle.fromKey(slot.rarity, p, dark: dark);
    final remaining = slot.remainingAt(nowMs);
    final instantPrice = slot.instantOpenCoinsAt(nowMs);
    final hasOtherReady = _snapshot.slots.any(
      (s) =>
          s.slotIndex != slot.slotIndex &&
          s.effectiveStatusAt(nowMs) == MatchCrateStatus.ready,
    );
    final hasOtherCounting = _snapshot.slots.any(
      (s) =>
          s.slotIndex != slot.slotIndex &&
          s.effectiveStatusAt(nowMs) == MatchCrateStatus.unlocking,
    );
    final hasOtherUnlocking = hasOtherReady || hasOtherCounting;
    final canAffordInstant = _snapshot.walletCoins >= instantPrice;
    final adRemaining = (slot.maxAdSpeedups - slot.adSpeedupsUsed).clamp(0, 2);

    return SafeArea(
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Container(
          key: const ValueKey('match-crate-detail-sheet'),
          decoration: BoxDecoration(
            color: dark ? p.glass.withValues(alpha: 0.95) : p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: rStyle.borderColor.withValues(alpha: dark ? 0.42 : 0.28),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Thin rarity -> gold sheen along top edge.
              Container(
                height: 2.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      rStyle.borderColor.withValues(alpha: dark ? 0.90 : 0.72),
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.85 : 0.65,
                      ),
                      p.accent.withValues(alpha: dark ? 0.65 : 0.45),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: p.border.withValues(
                              alpha: dark ? 0.90 : 0.75,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            key: const ValueKey('match-crate-sheet-visual'),
                            width: 74,
                            height: 74,
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  rStyle.borderColor.withValues(
                                    alpha: dark ? 0.34 : 0.22,
                                  ),
                                  PitchColors.goldBright.withValues(
                                    alpha: dark ? 0.14 : 0.08,
                                  ),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: ArenaJeCrateImage(
                              crateId: slot.crateId,
                              size: 68,
                              fallbackIconColor: rStyle.badgeFg,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    MatchdayRarityBadge(style: rStyle),
                                    if (slot.specialTag != null &&
                                        slot.specialTag!.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.tint,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: p.accent.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          slot.specialTag!,
                                          style: text.labelSmall?.copyWith(
                                            color: p.accent,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  slot.title,
                                  style: text.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (slot.subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    slot.subtitle,
                                    style: text.bodySmall?.copyWith(
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Kapat',
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
              const SizedBox(height: 12),
              // Status & live countdown bar.
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.raised,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: status == MatchCrateStatus.ready
                        ? PitchColors.lime
                        : rStyle.borderColor.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          status == MatchCrateStatus.ready
                              ? Icons.lock_open_rounded
                              : status == MatchCrateStatus.unlocking
                              ? Icons.timer_outlined
                              : Icons.lock_outline_rounded,
                          size: 18,
                          color: status == MatchCrateStatus.ready
                              ? p.limeInk
                              : rStyle.badgeFg,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            status == MatchCrateStatus.ready
                                ? 'Kasa açılmaya hazır!'
                                : status == MatchCrateStatus.unlocking
                                ? 'Kalan süre: ${formatCrateCountdown(remaining)}'
                                : 'Açılma süresi: ${formatCrateDurationShort(slot.durationMs)}',
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: status == MatchCrateStatus.ready
                                  ? p.limeInk
                                  : p.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (status == MatchCrateStatus.unlocking) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: slot.progressAt(nowMs),
                          minHeight: 5,
                          backgroundColor: p.border.withValues(alpha: 0.45),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            rStyle.borderColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (def != null) ...[
                const SizedBox(height: 12),
                Text(
                  'İÇİNDEN ÇIKABİLECEKLER & OLASILIKLAR',
                  style: text.labelSmall?.copyWith(
                    color: p.muted,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 6),
                _OddsRow(
                  icon: Icons.toll_rounded,
                  iconColor: dark ? PitchColors.goldBright : p.gold,
                  label: 'Link Coin',
                  value: '${def.coinsMin}–${def.coinsMax} Coin · %100',
                ),
                _OddsRow(
                  icon: Icons.bolt_rounded,
                  iconColor: p.accent,
                  label: 'Meta Takviye',
                  value: def.guaranteedMetaBoost
                      ? 'Garantili · %100'
                      : '%${(def.metaBoostChance * 100).round()} şans',
                ),
                if (def.supportChance > 0)
                  _OddsRow(
                    icon: Icons.auto_awesome_rounded,
                    iconColor: p.limeInk,
                    label: 'Maç İçi Destek',
                    value: def.supportChance >= 1.0
                        ? 'Garantili · %100'
                        : '%${(def.supportChance * 100).round()} şans',
                  ),
                if (def.cosmeticChance > 0)
                  _OddsRow(
                    icon: Icons.style_rounded,
                    iconColor: rStyle.badgeFg,
                    label: 'Kozmetik Öğe',
                    value: '%${(def.cosmeticChance * 100).round()} şans',
                  ),
              ],
              if (_notice != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _noticeIsError
                        ? p.error.withValues(alpha: 0.14)
                        : p.tint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (_noticeIsError ? p.error : p.accent)
                          .withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    _notice!,
                    style: text.bodySmall?.copyWith(
                      color: _noticeIsError ? p.error : p.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              // Primary state actions.
              if (status == MatchCrateStatus.ready)
                FilledButton.icon(
                  key: const ValueKey('crate-sheet-open-free-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PitchColors.lime,
                    foregroundColor: PitchColors.onAction,
                    minimumSize: const Size.fromHeight(46),
                  ),
                  onPressed: _busy ? null : _openFree,
                  icon: const Icon(Icons.lock_open_rounded, size: 19),
                  label: const Text('Kasayı Aç'),
                )
              else if (status == MatchCrateStatus.locked) ...[
                FilledButton.icon(
                  key: const ValueKey('crate-sheet-start-unlock-btn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                  onPressed: _busy || hasOtherUnlocking ? null : _startUnlock,
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: Text(
                    hasOtherReady
                        ? 'Önce Hazır Kasayı Aç'
                        : hasOtherCounting
                        ? 'Başka Kasa Açılıyor'
                        : 'Açılışı Başlat (${formatCrateDurationShort(slot.durationMs)})',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('crate-sheet-instant-open-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: _busy || !canAffordInstant
                      ? null
                      : () => _instantOpen(instantPrice),
                  icon: const Icon(Icons.toll_rounded, size: 18),
                  label: Text(
                    canAffordInstant
                        ? 'Hemen Aç · $instantPrice Link Coin'
                        : 'Hemen Aç · $instantPrice Coin (Yetersiz)',
                  ),
                ),
              ] else if (status == MatchCrateStatus.unlocking) ...[
                FilledButton.icon(
                  key: const ValueKey('crate-sheet-ad-speedup-btn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                  onPressed: _busy || adRemaining <= 0 ? null : _watchAdSpeedup,
                  icon: const Icon(Icons.ondemand_video_rounded, size: 18),
                  label: Text(
                    adRemaining > 0
                        ? 'Reklam İzle · 1 Saat Kısalt ($adRemaining/${slot.maxAdSpeedups})'
                        : 'Reklamla Kısaltma Sınırı Doldu',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('crate-sheet-instant-open-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: _busy || !canAffordInstant
                      ? null
                      : () => _instantOpen(instantPrice),
                  icon: const Icon(Icons.toll_rounded, size: 18),
                  label: Text(
                    canAffordInstant
                        ? 'Hemen Aç · $instantPrice Link Coin'
                        : 'Hemen Aç · $instantPrice Coin (Yetersiz)',
                  ),
                ),
              ],
              // Quick Meta Boost V2 shortcuts when owned.
              if (status == MatchCrateStatus.unlocking &&
                  _snapshot.speedupBoostStock > 0) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('crate-sheet-boost-speedup-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _useMetaBoost('meta_crate_speedup'),
                  child: Row(
                    children: [
                      const Icon(Icons.fast_forward_rounded, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Hızlandır (-2s)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.tint,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'Stok: ${_snapshot.speedupBoostStock}',
                          maxLines: 1,
                          style: text.labelSmall?.copyWith(
                            color: p.accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (slot.canUpgradeAt(nowMs) &&
                  _snapshot.upgradeBoostStock > 0) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('crate-sheet-boost-upgrade-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _useMetaBoost('meta_crate_upgrade'),
                  child: Row(
                    children: [
                      const Icon(Icons.upgrade_rounded, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Yükselt → ${slot.nextUpgradeTitle ?? 'Üst Kademe'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.goldSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.50),
                          ),
                        ),
                        child: Text(
                          'Stok: ${_snapshot.upgradeBoostStock}',
                          maxLines: 1,
                          style: text.labelSmall?.copyWith(
                            color: dark ? PitchColors.goldBright : p.gold,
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OddsRow extends StatelessWidget {
  const _OddsRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: p.raised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: text.bodySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              value,
              style: text.labelSmall?.copyWith(
                color: p.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated Ortak Saha reward reveal dialog when a timed Match Crate is opened.
Future<void> showMatchCrateRevealDialog(
  BuildContext context, {
  required MatchCrateReward reward,
  String avatarForFrame = 'starter_ball',
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      final p = PitchColors.of(dialogCtx);
      final dark = Theme.of(dialogCtx).brightness == Brightness.dark;
      final text = Theme.of(dialogCtx).textTheme;
      final rStyle = MatchdayRarityStyle.fromKey(
        reward.crateRarity,
        p,
        dark: dark,
      );

      final headerIcon = Container(
        key: const ValueKey('match-crate-reveal-visual'),
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              rStyle.borderColor.withValues(alpha: dark ? 0.36 : 0.24),
              PitchColors.goldBright.withValues(alpha: dark ? 0.16 : 0.10),
              Colors.transparent,
            ],
          ),
        ),
        alignment: Alignment.center,
        child: ArenaJeCrateImage(
          crateId: reward.crateId,
          size: 80,
          fallbackIconColor: rStyle.badgeFg,
        ),
      );

      return AlertDialog(
        key: const ValueKey('match-crate-reveal-dialog'),
        backgroundColor: dark ? p.glass.withValues(alpha: 0.96) : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: rStyle.borderColor.withValues(alpha: dark ? 0.50 : 0.36),
            width: 1.2,
          ),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MatchdayRarityBadge(style: rStyle),
            const SizedBox(height: 8),
            Text(
              '${reward.crateTitle} Açıldı!',
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: MediaQuery.disableAnimationsOf(dialogCtx)
                    ? headerIcon
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.78, end: 1.0),
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutBack,
                        builder: (_, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: headerIcon,
                      ),
              ),
              const SizedBox(height: 14),
              _RevealLine(
                icon: Icons.toll_rounded,
                color: dark ? PitchColors.goldBright : p.gold,
                bg: p.goldSoft,
                title: '+${reward.coins} Link Coin',
                subtitle: 'Cüzdanına eklendi',
              ),
              if (reward.metaBoost != null) ...[
                const SizedBox(height: 8),
                Builder(
                  builder: (_) {
                    final mb = reward.metaBoost!;
                    final bStyle = metaBoostRarityStyle(
                      mb.rarity,
                      p,
                      dark: dark,
                    );
                    return _RevealLine(
                      icon: mb.overflow ? Icons.toll_rounded : Icons.bolt_rounded,
                      color: mb.overflow
                          ? (dark ? PitchColors.goldBright : p.gold)
                          : bStyle.badgeFg,
                      bg: mb.overflow ? p.goldSoft : bStyle.badgeBg,
                      title: mb.overflow
                          ? "+${mb.convertedCoins} Link Coin'e dönüştü"
                          : '+1 Takviye · ${mb.title}',
                      subtitle: mb.overflow
                          ? '${mb.title} stoğu dolu'
                          : 'Takviyeler çantana eklendi',
                    );
                  },
                ),
              ],
              if (reward.support != null) ...[
                const SizedBox(height: 8),
                _RevealLine(
                  icon: Icons.auto_awesome_rounded,
                  color: p.accent,
                  bg: p.tint,
                  title: reward.support!.overflowCoins > 0
                      ? "+${reward.support!.overflowCoins} Link Coin'e dönüştü"
                      : '+1 ${reward.support!.title}',
                  subtitle: reward.support!.overflowCoins > 0
                      ? 'Destek stoğu dolu'
                      : 'Maç içi destek eklendi',
                ),
              ],
              if (reward.cosmetic != null) ...[
                const SizedBox(height: 8),
                Builder(
                  builder: (_) {
                    final cos = reward.cosmetic!;
                    final cStyle = MatchdayRarityStyle.fromKey(
                      cos.rarity,
                      p,
                      dark: dark,
                    );
                    return Container(
                      key: const ValueKey('match-crate-reveal-cosmetic'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cos.isNew ? cStyle.badgeBg : p.goldSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: (cos.isNew ? cStyle.borderColor : p.gold)
                              .withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (cos.isNew && cos.itemId.isNotEmpty)
                            buildCosmeticItemVisual(
                              itemType: cos.itemType,
                              itemId: cos.itemId,
                              avatarForFrame: avatarForFrame,
                              size: 42,
                            )
                          else
                            Icon(
                              Icons.toll_rounded,
                              color: dark ? PitchColors.goldBright : p.gold,
                              size: 24,
                            ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (cos.isNew)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 3),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PitchColors.lime,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'YENİ!',
                                      style: text.labelSmall?.copyWith(
                                        color: PitchColors.onAction,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                Text(
                                  cos.isNew
                                      ? cos.title
                                      : "+${cos.fallbackCoins} Link Coin'e dönüştü",
                                  style: text.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: cos.isNew
                                        ? cStyle.badgeFg
                                        : (dark
                                              ? PitchColors.goldBright
                                              : p.gold),
                                  ),
                                ),
                                Text(
                                  cos.isNew
                                      ? '${cosmeticItemTypeLabel(cos.itemType)} dolabına eklendi'
                                      : 'Bu havuzdaki tüm kozmetikler zaten sende',
                                  style: text.bodySmall?.copyWith(
                                    color: p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('match-crate-reveal-ok-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Harika'),
          ),
        ],
      );
    },
  );
}

class _RevealLine extends StatelessWidget {
  const _RevealLine({
    required this.icon,
    required this.color,
    required this.bg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final Color bg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
