import 'dart:async';
import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/route_appearance.dart';
import '../models/free_rewards_models.dart';
import '../models/rewarded_ad_models.dart';
import '../screens/meta_boosts_page.dart';
import '../screens/sign_in_page.dart';
import '../services/free_rewards_gateway.dart';
import '../services/game_error.dart';
import '../services/rewarded_ad_analytics.dart';
import '../services/rewarded_ads_gateway.dart';
import '../services/rewarded_ads_player.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'daily_wheel_dialog.dart';
import 'matchday_promo_dialog.dart';
import 'stadium_backdrop.dart';

Future<void> showFreeRewardsHubDialog(
  BuildContext context, {
  FreeRewardsGateway gateway = const FirebaseFreeRewardsGateway(),
  RewardedAdsGateway? adsGateway,
  RewardedAdsPlayer? player,
  Duration pollInterval = const Duration(seconds: 2),
  VoidCallback? onChanged,
  VoidCallback? onOpenSignIn,
}) => showDialog<void>(
  context: context,
  barrierDismissible: true,
  builder: (_) => FreeRewardsHubDialog(
    gateway: gateway,
    adsGateway: adsGateway,
    player: player,
    pollInterval: pollInterval,
    onChanged: onChanged,
    onOpenSignIn: onOpenSignIn,
  ),
);

/// Matchday Free Rewards Hub combining Free Gift Ad, Match Piggy Bank,
/// Daily Bonus Ad, and Daily Wheel under a single frosted dialog.
class FreeRewardsHubDialog extends StatefulWidget {
  const FreeRewardsHubDialog({
    super.key,
    this.gateway = const FirebaseFreeRewardsGateway(),
    this.adsGateway,
    this.player,
    this.pollInterval = const Duration(seconds: 2),
    this.onChanged,
    this.onOpenSignIn,
  });

  final FreeRewardsGateway gateway;
  final RewardedAdsGateway? adsGateway;
  final RewardedAdsPlayer? player;
  final Duration pollInterval;
  final VoidCallback? onChanged;
  final VoidCallback? onOpenSignIn;

  @override
  State<FreeRewardsHubDialog> createState() => _FreeRewardsHubDialogState();
}

class _FreeRewardsHubDialogState extends State<FreeRewardsHubDialog> {
  late final RewardedAdsGateway _adsGateway =
      widget.adsGateway ?? FirebaseRewardedAdsGateway();
  late final RewardedAdsPlayer _player =
      widget.player ?? AdMobRewardedAdsPlayer();

  FreeRewardsSnapshot? _snapshot;
  bool _loading = true;
  bool _loadFailed = false;
  bool _testMode = false;
  String? _busyRow;
  String? _notice;
  String? _loadError;
  bool _noticeIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool preserveNotice = false}) async {
    if (!mounted) return;
    setState(() {
      _loading = _snapshot == null;
      _loadFailed = false;
      _loadError = null;
      if (!preserveNotice) _notice = null;
    });

    try {
      var test = false;
      try {
        test = await _player.testMode;
      } catch (_) {}
      final snapshot = await widget.gateway.status();
      if (!mounted) return;
      setState(() {
        _testMode = test;
        _snapshot = snapshot;
        _loading = false;
      });
      final pending = snapshot.pendingTicket;
      if (snapshot.linked &&
          pending != null &&
          pending.status == 'pending' &&
          _busyRow == null) {
        unawaited(_resumePendingTicket(pending));
      }
    } catch (error) {
      if (!mounted) return;
      final message = gameErrorMessage(error);
      setState(() {
        _loading = false;
        _loadFailed = _snapshot == null;
        _loadError = _snapshot == null ? message : null;
        if (_snapshot != null) {
          _notice = message;
          _noticeIsError = true;
        }
      });
    }
  }

  void _setNotice(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _notice = message;
      _noticeIsError = isError;
    });
  }

  Future<void> _openSignIn() async {
    if (widget.onOpenSignIn != null) {
      widget.onOpenSignIn!.call();
      return;
    }
    await Navigator.of(context).push(
      LinkballRoute(builder: (_) => const LinkballSignInPage(allowSkip: false)),
    );
    if (mounted) {
      unawaited(_load(preserveNotice: true));
      widget.onChanged?.call();
    }
  }

  String _newRequestId() => List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  Future<void> _resumePendingTicket(RewardedAdTicket ticket) async {
    if (!mounted || _busyRow != null) return;
    final placement = ticket.placement;
    final rowKey = placement == 'free_gift_ad'
        ? 'gift'
        : (placement == 'piggy_bank_double' ? 'piggy_double' : 'bonus');
    setState(() {
      _busyRow = rowKey;
      _notice = 'Önceki reklamın doğrulaması kontrol ediliyor…';
      _noticeIsError = false;
    });
    try {
      await _pollAdTicket(ticket, placement: placement);
    } catch (_) {
      _setNotice(
        'Doğrulama bekleniyor. Bağlantı kurulunca ödülün kaydedilir.',
      );
    } finally {
      if (mounted) setState(() => _busyRow = null);
    }
  }

  Future<void> _runAdPlacement({
    required String rowKey,
    required String placement,
  }) async {
    if (_busyRow != null || _snapshot == null) return;
    if (!_snapshot!.linked) {
      await _openSignIn();
      return;
    }
    unawaited(AppFeedback.selection());
    setState(() {
      _busyRow = rowKey;
      _notice = 'Ödül hazırlanıyor…';
      _noticeIsError = false;
    });

    LoadedRewardedAd? ad;
    RewardedAdTicket? ticket;
    var earned = false;
    try {
      final fresh = await _adsGateway.status();
      if (!mounted) return;
      final pending = fresh.ticket?.status == 'pending'
          ? fresh.ticket
          : (fresh.freeRewardsPendingTicket?.status == 'pending'
                ? fresh.freeRewardsPendingTicket
                : null);
      if (pending != null) {
        _setNotice('Önceki reklamın doğrulaması kontrol ediliyor…');
        await _pollAdTicket(
          pending,
          placement: pending.placement.isNotEmpty
              ? pending.placement
              : placement,
        );
        return;
      }
      if (placement == 'free_rewards_daily_bonus' && !fresh.enabled) {
        throw StateError('Ödüllü reklamlar şu anda kapalı.');
      }
      final testing = _testMode && !fresh.pro;
      if (placement == 'free_rewards_daily_bonus' &&
          !testing &&
          fresh.remaining < 1) {
        throw StateError('Bugünkü bonus hakların tamamlandı.');
      }
      if (!fresh.pro) {
        if (!testing && fresh.testingOnly) {
          throw StateError('Reklam bağlantısı henüz hazır değil.');
        }
        if (!_player.supported) {
          throw StateError('Reklam oynatıcı bu cihazda desteklenmiyor.');
        }
        _setNotice('Reklam yükleniyor…');
        ad = await _player.load();
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      if (!testing) {
        ticket = await _adsGateway.prepare(placement, _newRequestId());
        if (ticket.credited || ticket.verified) {
          await _pollAdTicket(ticket, placement: placement);
          return;
        }
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) {
        if (ticket != null) await _adsGateway.cancel(ticket.id);
        return;
      }
      earned = await ad!.show(
        ticket,
        onStarted: () {
          unawaited(RewardedAdAnalytics.log('reward_ad_started', placement));
        },
      );
      if (testing) {
        _setNotice(
          earned
              ? 'Test reklamı tamamlandı. Bu önizlemede gerçek ödül verilmez.'
              : 'Test reklamı kapatıldı. Hakkın kullanılmadı.',
        );
      } else if (earned) {
        _setNotice('Reklam tamamlandı. Ödül sunucuda doğrulanıyor…');
        await _pollAdTicket(ticket!, placement: placement);
      } else {
        await _adsGateway.cancel(ticket!.id);
        _setNotice('Reklam tamamlanmadı. Ödül hakkın kullanılmadı.');
      }
    } catch (error) {
      if (!earned && ticket != null) {
        try {
          await _adsGateway.cancel(ticket.id);
        } catch (_) {}
      }
      _setNotice(
        earned
            ? 'Doğrulama bekleniyor. Bağlantı kurulunca ödülün kaydedilir.'
            : _friendlyError(error, fallback: 'Reklam yüklenemedi. Tekrar dene.'),
        isError: true,
      );
      unawaited(
        RewardedAdAnalytics.log(
          'reward_ad_failed',
          placement,
          reason: earned ? 'verification_pending' : 'unavailable',
        ),
      );
    } finally {
      try {
        await ad?.dispose();
      } catch (_) {}
      if (mounted) {
        setState(() => _busyRow = null);
      }
    }
  }

  Future<void> _pollAdTicket(
    RewardedAdTicket ticket, {
    required String placement,
  }) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      final status = await _adsGateway.status(ticketId: ticket.id);
      if (!mounted) return;
      final t = status.ticket;
      if (t?.credited == true || t?.verified == true) {
        final before = _snapshot;
        await _load(preserveNotice: true);
        if (!mounted) return;
        widget.onChanged?.call();

        var message = '+${t!.amount} Link Coin cüzdanına eklendi.';
        var coinCue = t.amount;
        if (placement == 'free_gift_ad') {
          final giftReward = _snapshot?.freeGift.reward;
          if (giftReward != null) {
            message = 'Ücretsiz Hediye: ${giftReward.title}';
            if (giftReward.overflowCoins > 0) {
              message =
                  '$message · Destek çantan dolu, +${giftReward.overflowCoins} Link Coin eklendi.';
            }
            coinCue = giftReward.coins + giftReward.overflowCoins;
          } else {
            message = 'Ücretsiz Hediye alındı!';
          }
        } else if (placement == 'piggy_bank_double') {
          final paid = _snapshot?.piggyBank.paidCoins ??
              before?.piggyBank.doubledAmount ??
              t.amount;
          message = 'Maç Kumbarası 2x katlandı: +$paid Link Coin!';
          coinCue = paid;
        }
        if (coinCue > 0) {
          unawaited(AppFeedback.earned(coins: coinCue));
        } else {
          AppFeedback.hint();
        }
        _setNotice(message);
        if (!status.pro) {
          unawaited(
            RewardedAdAnalytics.log(
              'reward_ad_completed',
              placement,
              reward: t.amount,
            ),
          );
        }
        if (t.credited) {
          unawaited(
            RewardedAdAnalytics.coinEarned(
              placement,
              t.amount,
              pro: status.pro,
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      await Future<void>.delayed(widget.pollInterval);
    }
    _setNotice(
      'Doğrulama bekleniyor. Oyuna devam edebilirsin; tekrar izlemen gerekmiyor.',
    );
  }

  Future<void> _claimPiggy() async {
    if (_busyRow != null || _snapshot == null) return;
    if (!_snapshot!.linked) {
      await _openSignIn();
      return;
    }
    unawaited(AppFeedback.selection());
    setState(() {
      _busyRow = 'piggy';
      _notice = null;
      _noticeIsError = false;
    });
    try {
      final result = await widget.gateway.claimPiggy();
      if (!mounted) return;
      setState(() {
        _snapshot = result.status;
        _busyRow = null;
      });
      widget.onChanged?.call();
      if (result.coins > 0) {
        unawaited(AppFeedback.earned(coins: result.coins));
      }
      _setNotice(
        result.alreadyClaimed
            ? 'Bugünkü kumbara ödülün zaten alındı.'
            : 'Maç Kumbarası’ndan +${result.coins} Link Coin alındı!',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyRow = null);
      _setNotice(
        _friendlyError(error, fallback: 'Kumbara ödülü alınamadı.'),
        isError: true,
      );
    }
  }

  Future<void> _openWheel() async {
    final snapshot = _snapshot;
    if (_busyRow != null || snapshot == null) return;
    if (!snapshot.linked) {
      await _openSignIn();
      return;
    }
    unawaited(AppFeedback.selection());
    final result = await showDailyWheelDialog(
      context,
      initialState: snapshot.dailyWheel,
      gateway: widget.gateway,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() => _snapshot = result.status);
      widget.onChanged?.call();
      _setNotice('Günlük Çark: ${result.reward.title}!');
    } else {
      unawaited(_load(preserveNotice: true));
      widget.onChanged?.call();
    }
  }

  String _friendlyError(Object error, {required String fallback}) {
    if (error is FirebaseFunctionsException || error is StateError) {
      return gameErrorMessage(error);
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final snapshot = _snapshot;

    return MatchdayPromoDialog(
      title: 'Ücretsiz Ödüller',
      subtitle: 'Link Coin ve ipuçlarını her gün topla',
      heroIcon: Icons.card_giftcard_rounded,
      heroAsset: kArenaJeHudGiftAsset,
      accentColor: p.gold,
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          : _loadFailed || snapshot == null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _loadError ??
                      'Ödül bilgileri yüklenemedi. İnternet bağlantını kontrol et.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 12),
                MatchdayActionButton(
                  label: 'Tekrar Dene',
                  leadingIcon: Icons.refresh_rounded,
                  onPressed: _load,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!snapshot.linked) ...[
                  Container(
                    key: const ValueKey('free-rewards-guest-banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.tint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final stacked =
                            constraints.maxWidth < 250 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.3;
                        final prompt = Text(
                          'Ödülleri almak için Google hesabını bağla.',
                          style: text.bodySmall?.copyWith(
                            color: p.text,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                        final linkBtn = _RowActionButton(
                          actionKey: const ValueKey('free-rewards-link-btn'),
                          label: 'Bağlan',
                          accent: p.limeInk,
                          onPressed: _openSignIn,
                        );
                        return stacked
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  prompt,
                                  const SizedBox(height: 8),
                                  linkBtn,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: prompt),
                                  const SizedBox(width: 8),
                                  linkBtn,
                                ],
                              );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_notice != null) ...[
                  Container(
                    key: const ValueKey('free-rewards-notice'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: (_noticeIsError ? p.error : p.success).withValues(
                        alpha: dark ? 0.16 : 0.11,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (_noticeIsError ? p.error : p.success).withValues(
                          alpha: 0.4,
                        ),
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
                  const SizedBox(height: 10),
                ],
                _buildGiftRow(snapshot),
                const SizedBox(height: 10),
                _buildPiggyRow(snapshot),
                const SizedBox(height: 10),
                _buildDailyBonusRow(snapshot),
                const SizedBox(height: 10),
                _buildWheelRow(snapshot),
                const SizedBox(height: 10),
                _buildMetaBoostsRow(snapshot),
              ],
            ),
    );
  }

  Widget _buildGiftRow(FreeRewardsSnapshot snapshot) {
    final p = PitchColors.of(context);
    final gift = snapshot.freeGift;
    final busy = _busyRow == 'gift';
    final sub = gift.claimed
        ? (gift.reward?.title ?? 'Bugünkü sürpriz hediye alındı')
        : snapshot.pro
        ? 'Pro avantajı: Reklamsız anında al'
        : 'Reklam izle ve rastgele Link Coin / İpucu aç';

    return _RewardRowCard(
      rowKey: const ValueKey('free-reward-gift-row'),
      icon: Icons.card_giftcard_rounded,
      assetPath: kArenaJeHudGiftAsset,
      accent: p.gold,
      title: 'Ücretsiz Hediye',
      subtitle: sub,
      badge: gift.ready ? 'Hazır' : (gift.claimed ? 'Alındı' : null),
      badgeColor: gift.ready ? p.limeInk : p.muted,
      actions: [
        _RowActionButton(
          actionKey: const ValueKey('free-reward-gift-cta'),
          label: gift.claimed ? 'Alındı' : 'Aç',
          busy: busy,
          accent: p.limeInk,
          onPressed: (!gift.claimed && _busyRow == null)
              ? () => _runAdPlacement(
                  rowKey: 'gift',
                  placement: 'free_gift_ad',
                )
              : null,
        ),
      ],
    );
  }

  Widget _buildPiggyRow(FreeRewardsSnapshot snapshot) {
    final p = PitchColors.of(context);
    final piggy = snapshot.piggyBank;
    final busy = _busyRow == 'piggy';
    final ratio = piggy.cap > 0
        ? (piggy.accumulated / piggy.cap).clamp(0.0, 1.0)
        : 0.0;
    final subtitle = piggy.claimed
        ? 'Bugün +${piggy.paidCoins} Link Coin alındı'
        : piggy.accumulated > 0
        ? '${piggy.accumulated}/${piggy.cap} Link Coin (${piggy.matches} maç)'
        : '0/${piggy.cap} Link Coin · Maç ödüllerinin %50’si birikir';

    final actions = <Widget>[
      if (piggy.canClaim) ...[
        _RowActionButton(
          actionKey: const ValueKey('free-reward-piggy-double-cta'),
          label: '2x Katla',
          busy: busy,
          accent: p.gold,
          onPressed: _busyRow == null
              ? () => _runAdPlacement(
                  rowKey: 'piggy',
                  placement: 'piggy_bank_double',
                )
              : null,
        ),
        _RowActionButton(
          actionKey: const ValueKey('free-reward-piggy-claim-cta'),
          label: '+${piggy.accumulated} Al',
          outlined: true,
          accent: p.accent,
          onPressed: _busyRow == null ? _claimPiggy : null,
        ),
      ] else
        _RowActionButton(
          actionKey: const ValueKey('free-reward-piggy-claim-cta'),
          label: piggy.claimed ? 'Alındı (+${piggy.paidCoins})' : 'Maç Oyna',
          outlined: true,
          accent: p.muted,
          onPressed: null,
        ),
    ];

    return _RewardRowCard(
      rowKey: const ValueKey('free-reward-piggy-row'),
      icon: Icons.savings_rounded,
      assetPath: kArenaJeHudCoinAsset,
      accent: p.limeInk,
      title: 'Maç Kumbarası',
      subtitle: subtitle,
      badge: piggy.canClaim ? '2x: +${piggy.doubledAmount}' : null,
      badgeColor: p.gold,
      extraContent: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: LinearProgressIndicator(
          value: ratio,
          minHeight: 6,
          backgroundColor: p.border,
          valueColor: AlwaysStoppedAnimation<Color>(
            piggy.canClaim ? PitchColors.limeDeep : p.accent,
          ),
        ),
      ),
      actions: actions,
    );
  }

  Widget _buildDailyBonusRow(FreeRewardsSnapshot snapshot) {
    final p = PitchColors.of(context);
    final bonus = snapshot.dailyBonus;
    final busy = _busyRow == 'daily_bonus';
    final sub = bonus.enabled
        ? '+${bonus.amount} Link Coin · ${bonus.remaining}/${bonus.dailyLimit} hak'
        : 'Şu anda kapalı';

    return _RewardRowCard(
      rowKey: const ValueKey('free-reward-daily-bonus-row'),
      icon: Icons.play_circle_fill_rounded,
      assetPath: kArenaJeHudCoinAsset,
      accent: p.accent,
      title: 'Günün Bonusu',
      subtitle: sub,
      badge: bonus.ready ? '+${bonus.amount}' : null,
      badgeColor: p.accent,
      actions: [
        _RowActionButton(
          actionKey: const ValueKey('free-reward-daily-bonus-cta'),
          label: !bonus.enabled
              ? 'Kapalı'
              : bonus.remaining < 1
              ? 'Bitti'
              : snapshot.pro
              ? 'Al'
              : 'İzle',
          busy: busy,
          accent: p.accent,
          onPressed: (bonus.ready && _busyRow == null)
              ? () => _runAdPlacement(
                  rowKey: 'daily_bonus',
                  placement: 'free_rewards_daily_bonus',
                )
              : null,
        ),
      ],
    );
  }

  Widget _buildWheelRow(FreeRewardsSnapshot snapshot) {
    final p = PitchColors.of(context);
    final wheel = snapshot.dailyWheel;
    final sub = wheel.extraSpins > 0 && wheel.spun
        ? '${wheel.extraSpins} ekstra çevirme hakkın hazır${wheel.doubleActive ? ' · 2x Çark Aktif' : ''}'
        : wheel.spun
        ? (wheel.reward?.title ?? 'Bugünkü çark çevrildi')
        : wheel.doubleActive
        ? 'Çifte Çark aktif (2x) · +100 Coin & Takviye şansı'
        : 'Her gün 1 ücretsiz çevirme · +100 Coin & Takviye şansı';
    final canSpin = wheel.canSpinNow;

    return _RewardRowCard(
      rowKey: const ValueKey('free-reward-wheel-row'),
      icon: Icons.casino_rounded,
      accent: p.accent,
      title: 'Günlük Çark',
      subtitle: sub,
      badge: wheel.extraSpins > 0
          ? '+${wheel.extraSpins} Hak'
          : (wheel.ready ? 'Hazır' : (wheel.spun ? 'Çevrildi' : null)),
      badgeColor: wheel.ready ? p.limeInk : p.muted,
      actions: [
        _RowActionButton(
          actionKey: const ValueKey('free-reward-wheel-cta'),
          label: canSpin ? 'Çevir' : 'İncele',
          outlined: !canSpin,
          accent: canSpin ? p.gold : p.muted,
          onPressed: _busyRow == null ? _openWheel : null,
        ),
      ],
    );
  }

  Widget _buildMetaBoostsRow(FreeRewardsSnapshot snapshot) {
    final p = PitchColors.of(context);
    return _RewardRowCard(
      rowKey: const ValueKey('free-reward-meta-boosts-row'),
      icon: Icons.bolt_rounded,
      assetPath: kArenaJeHudEnergyAsset,
      accent: p.gold,
      title: 'Meta Takviyeler',
      subtitle: snapshot.linked
          ? 'Çifte Coin, Çifte Çark, Seri Kalkanı ve diğer takviyelerin'
          : 'Takviyelerini görmek için Google hesabını bağla',
      actions: [
        _RowActionButton(
          actionKey: const ValueKey('free-rewards-open-meta-boosts-btn'),
          label: 'Aç',
          outlined: true,
          accent: p.accent,
          onPressed: _busyRow == null
              ? () async {
                  if (!snapshot.linked) {
                    await _openSignIn();
                    return;
                  }
                  await Navigator.of(context).push(
                    LinkballRoute(builder: (_) => const MetaBoostsPage()),
                  );
                  if (mounted) {
                    unawaited(_load(preserveNotice: true));
                    widget.onChanged?.call();
                  }
                }
              : null,
        ),
      ],
    );
  }
}

class _RewardRowCard extends StatelessWidget {
  const _RewardRowCard({
    required this.rowKey,
    required this.icon,
    this.assetPath,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.badge,
    this.badgeColor,
    this.extraContent,
    required this.actions,
  });

  final Key rowKey;
  final IconData icon;
  final String? assetPath;
  final Color accent;
  final String title;
  final String subtitle;
  final String? badge;
  final Color? badgeColor;
  final Widget? extraContent;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark
        ? const Color(0xFF0F1B22).withValues(alpha: 0.86)
        : p.surface.withValues(alpha: 0.96);

    return Container(
      key: rowKey,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.36 : 0.26),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.24 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1.4,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        accent.withValues(alpha: dark ? 0.55 : 0.32),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow =
                      constraints.maxWidth < 290 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3;

                  final leading = Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: dark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Center(
                      child: assetPath != null
                          ? Image.asset(
                              assetPath!,
                              width: 28,
                              height: 28,
                              cacheWidth: 96,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) =>
                                  Icon(icon, size: 22, color: accent),
                            )
                          : Icon(icon, size: 22, color: accent),
                    ),
                  );

                  final titleBlock = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: p.text,
                            ),
                          ),
                          if (badge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (badgeColor ?? accent).withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: (badgeColor ?? accent).withValues(
                                    alpha: 0.38,
                                  ),
                                ),
                              ),
                              child: Text(
                                badge!,
                                style: text.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: badgeColor ?? accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                      if (extraContent != null) ...[
                        const SizedBox(height: 6),
                        extraContent!,
                      ],
                    ],
                  );

                  final actionWrap = Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: narrow
                        ? WrapAlignment.start
                        : WrapAlignment.end,
                    children: actions,
                  );

                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            leading,
                            const SizedBox(width: 10),
                            Expanded(child: titleBlock),
                          ],
                        ),
                        const SizedBox(height: 10),
                        actionWrap,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      leading,
                      const SizedBox(width: 10),
                      Expanded(child: titleBlock),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 112),
                        child: actionWrap,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RowActionButton extends StatelessWidget {
  const _RowActionButton({
    required this.actionKey,
    required this.label,
    required this.accent,
    this.busy = false,
    this.outlined = false,
    this.onPressed,
  });

  final Key actionKey;
  final String label;
  final Color accent;
  final bool busy;
  final bool outlined;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final enabled = onPressed != null && !busy;
    final labelStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );

    final labelChild = busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label, textAlign: TextAlign.center);

    if (outlined) {
      return OutlinedButton(
        key: actionKey,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: labelStyle,
          foregroundColor: onPressed == null ? p.muted : accent,
          side: BorderSide(
            color: (onPressed == null ? p.border : accent).withValues(
              alpha: 0.6,
            ),
          ),
        ),
        onPressed: busy ? null : onPressed,
        child: labelChild,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: enabled ? const Color(0xFF4C8E00) : p.border,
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
        padding: EdgeInsets.only(bottom: enabled ? 3 : 0),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: actionKey,
            borderRadius: BorderRadius.circular(12),
            onTap: enabled ? onPressed : null,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: enabled ? null : p.border,
                gradient: enabled
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      )
                    : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 64, minHeight: 34),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: DefaultTextStyle.merge(
                      style: labelStyle?.copyWith(
                        color: enabled ? PitchColors.onAction : p.muted,
                      ),
                      child: labelChild,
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

/// Compact Matchday banner card linking to [FreeRewardsHubDialog] from Lobby
/// and Store screens. Overflow-safe at 320px and 2.0x text scaling.
class FreeRewardsEntryBanner extends StatelessWidget {
  const FreeRewardsEntryBanner({
    super.key,
    required this.subtitle,
    required this.onTap,
    this.title = 'Ücretsiz Ödüller',
    this.ctaLabel = 'Aç',
  });

  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;

    return MatchdayGlassCard(
      borderRadius: 18,
      padding: EdgeInsets.zero,
      backgroundColor: dark
          ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
          : p.surface.withValues(alpha: 0.94),
      borderColor: p.gold.withValues(alpha: dark ? 0.50 : 0.34),
      glowColor: p.gold,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    constraints.maxWidth < 250 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3;
                final iconBox = Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: p.gold.withValues(alpha: dark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.gold.withValues(alpha: 0.40)),
                  ),
                  child: Center(
                    child: Image.asset(
                      kArenaJeHudGiftAsset,
                      width: 28,
                      height: 28,
                      cacheWidth: 96,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.card_giftcard_rounded,
                        size: 22,
                        color: dark ? PitchColors.goldBright : p.gold,
                      ),
                    ),
                  ),
                );
                final copy = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                );
                final cta = DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF4C8E00),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: PitchColors.lime.withValues(alpha: 0.24),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2.5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [PitchColors.lime, PitchColors.limeDeep],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            ctaLabel,
                            style: text.labelMedium?.copyWith(
                              color: PitchColors.onAction,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: PitchColors.onAction,
                          ),
                        ],
                      ),
                    ),
                  ),
                );

                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          iconBox,
                          const SizedBox(width: 12),
                          Expanded(child: copy),
                        ],
                      ),
                      const SizedBox(height: 10),
                      cta,
                    ],
                  );
                }

                return Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(child: copy),
                    const SizedBox(width: 10),
                    cta,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

