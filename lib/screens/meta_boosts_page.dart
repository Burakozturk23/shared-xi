import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_feedback.dart';
import '../models/match_crate_models.dart';
import '../models/meta_boost_models.dart';
import '../services/auth_service.dart';
import '../services/game_error.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/matchday_rarity.dart';
import '../widgets/social_ui.dart';
import '../widgets/stadium_backdrop.dart';

enum _MetaBoostFilter { all, active, timed, crateInstant }

/// Account-level Meta Takviyeler screen designed strictly in Ortak Saha / Matchday style.
class MetaBoostsPage extends StatefulWidget {
  const MetaBoostsPage({
    super.key,
    this.gateway = const FirebaseMetaBoostGateway(),
    this.crateGateway,
    this.onOpenCrates,
    this.onOpenFreeRewards,
    this.clock,
  });

  final MetaBoostGateway gateway;
  final MatchCrateGateway? crateGateway;
  final VoidCallback? onOpenCrates;
  final VoidCallback? onOpenFreeRewards;
  final DateTime Function()? clock;

  @override
  State<MetaBoostsPage> createState() => _MetaBoostsPageState();
}

class _MetaBoostsPageState extends State<MetaBoostsPage> {
  MetaBoostsSnapshot? _snapshot;
  bool _loading = true;
  bool _error = false;
  String? _activatingId;
  _MetaBoostFilter _filter = _MetaBoostFilter.all;
  Timer? _ticker;

  MatchCrateGateway get _effectiveCrateGateway =>
      widget.crateGateway ?? const FirebaseMatchCrateGateway();

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _syncTicker() {
    final hasActiveTimed =
        _snapshot != null && _snapshot!.activeTimedBoosts(_now).isNotEmpty;
    if (hasActiveTimed && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _syncTicker();
        setState(() {});
      });
    } else if (!hasActiveTimed && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!widget.gateway.connected) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = _snapshot == null;
        _error = false;
      });
    }
    try {
      final data = await widget.gateway.fetch();
      MetaBoostService.instance.applySnapshot(data);
      if (!mounted) return;
      setState(() {
        _snapshot = data;
        _loading = false;
        _error = false;
      });
      _syncTicker();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _showInfoDialog() async {
    unawaited(AppFeedback.selection());
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        key: const ValueKey('meta-boosts-info-dialog'),
        title: Row(
          children: [
            Icon(Icons.bolt_rounded, color: p.accent, size: 22),
            const SizedBox(width: 8),
            const Expanded(child: Text('Meta Takviyeler Nasıl Çalışır?')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoBullet(
                icon: Icons.schedule_rounded,
                color: p.accent,
                text:
                    'Süreli takviyeler 24 saat boyunca geçerlidir; aktifken tekrar kullanıldığında kalan sürenin üstüne +24 saat eklenir.',
              ),
              const SizedBox(height: 10),
              _InfoBullet(
                icon: Icons.toll_rounded,
                color: p.gold,
                text:
                    'Stok tavanına ulaştığında kazanılan fazla takviyeler otomatik olarak Link Coin olarak hesabına eklenir.',
              ),
              const SizedBox(height: 10),
              _InfoBullet(
                icon: Icons.shield_rounded,
                color: p.success,
                text:
                    'Seri Kalkanı manuel kullanılmaz; günlük oyun serinde 1 gün kaçırdığında otomatik devreye girerek serini korur.',
              ),
              const SizedBox(height: 10),
              Text(
                'Takviyeleri Maç Kasaları, Mağaza Taktik Kasası, Günlük Çark ve Pro Aylık Kasası üzerinden kazanabilirsin.',
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('meta-boosts-info-close-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
  }

  Future<void> _showEarnSheet(MetaBoostDefinition def) async {
    unawaited(AppFeedback.selection());
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                def.title,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Bu takviyeyi Maç Kasaları, Mağaza Kasaları (Taktik Kasası), Günlük Çark ve Pro Aylık Kasası ödüllerinden kazanabilirsin. Stok doluysa +${def.overflowCoins} Link Coin olarak hesabına eklenir.',
                style: text.bodyMedium?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (widget.onOpenCrates != null)
                    FilledButton.icon(
                      key: const ValueKey('meta-boost-earn-crates-btn'),
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                        widget.onOpenCrates?.call();
                      },
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: const Text('Kasalara Git'),
                    ),
                  if (widget.onOpenFreeRewards != null)
                    OutlinedButton.icon(
                      key: const ValueKey('meta-boost-earn-wheel-btn'),
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        widget.onOpenFreeRewards?.call();
                      },
                      icon: const Icon(Icons.casino_outlined, size: 18),
                      label: const Text('Günlük Çark & Ödüller'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmProAdFree() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        key: const ValueKey('meta-boost-pro-warning-dialog'),
        title: const Text('Pro ile Zaten Reklamsızsın'),
        content: const Text(
          'Linkball Pro aboneliğin geçiş ve banner reklamlarını zaten kapatıyor. Ödüllü reklamlar ise isteğine bağlı kalır. Yine de Reklamsız Gün (+24 saat) takviyesini kullanmak istiyor musun?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            key: const ValueKey('meta-boost-pro-confirm-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Yine de Kullan'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<int?> _pickUpgradeSlot(List<MatchCrateSlot> eligible, int nowMs) async {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          key: const ValueKey('meta-boost-crate-slot-picker'),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Yükseltilecek Kasayı Seç',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Açılmakta olan kasalarda geçen süre korunur.',
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              for (final slot in eligible) ...[
                Builder(
                  builder: (_) {
                    final rStyle = MatchdayRarityStyle.fromKey(
                      slot.rarity,
                      p,
                      dark: dark,
                    );
                    final st = slot.effectiveStatusAt(nowMs);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        key: ValueKey('crate-upgrade-slot-${slot.slotIndex}'),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: rStyle.borderColor.withValues(alpha: 0.55),
                          ),
                        ),
                        tileColor: p.raised,
                        leading: Icon(
                          Icons.upgrade_rounded,
                          color: rStyle.badgeFg,
                        ),
                        title: Text(
                          'Slot ${slot.slotIndex + 1} · ${slot.title} → ${slot.nextUpgradeTitle ?? 'Üst Kademe'}',
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          st == MatchCrateStatus.unlocking
                              ? 'Açılıyor · Kalan ${formatCrateCountdown(slot.remainingAt(nowMs))}'
                              : 'Bekliyor · ${formatCrateDurationShort(slot.durationMs)}',
                          style: text.bodySmall?.copyWith(color: p.muted),
                        ),
                        onTap: () => Navigator.of(sheetCtx).pop(slot.slotIndex),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<MatchCratesSnapshot?> _loadCratesForBoost() async {
    if (_effectiveCrateGateway.connected) {
      try {
        final fresh = await _effectiveCrateGateway.fetch();
        MatchCrateService.instance.applySnapshot(fresh);
        return fresh;
      } catch (_) {}
    }
    return MatchCrateService.instance.snapshot;
  }

  Future<void> _activate(MetaBoostDefinition def) async {
    final snap = _snapshot;
    if (snap == null || _activatingId != null || def.isAuto) return;
    if (snap.stockOf(def.id) <= 0) {
      await _showEarnSheet(def);
      return;
    }
    if (def.id == 'meta_ad_free_day' && snap.proActive) {
      final proceed = await _confirmProAdFree();
      if (!proceed || !mounted) return;
    }

    int? selectedSlotIndex;
    if (def.id == 'meta_crate_speedup') {
      final crates = await _loadCratesForBoost();
      if (!mounted) return;
      final activeSlot = crates?.activeCountdownSlot(_now);
      if (activeSlot == null) {
        _notice(
          "Şu anda geri sayımda olan bir maç kasası yok. Arena Lobisi'nden bir kasanın açılışını başlat.",
        );
        return;
      }
      selectedSlotIndex = activeSlot.slotIndex;
    } else if (def.id == 'meta_crate_upgrade') {
      final crates = await _loadCratesForBoost();
      if (!mounted) return;
      final eligible = crates?.upgradeableSlots(_now) ?? const <MatchCrateSlot>[];
      if (eligible.isEmpty) {
        _notice(
          'Yükseltilebilecek bir maç kasası bulunamadı (Şampiyonlar Kasası en üst kademededir).',
        );
        return;
      }
      final chosen = await _pickUpgradeSlot(
        eligible,
        crates!.estimatedNowMs(_now),
      );
      if (chosen == null || !mounted) return;
      selectedSlotIndex = chosen;
    }

    unawaited(AppFeedback.selection());
    setState(() => _activatingId = def.id);
    final pendingKey =
        'linkball.meta_boost.pending.${AuthService.uid ?? 'local'}.${def.id}.${selectedSlotIndex ?? 'none'}';
    SharedPreferences? prefs;
    String requestId;
    try {
      prefs = await SharedPreferences.getInstance();
      final existing = prefs.getString(pendingKey);
      if (existing != null && existing.isNotEmpty) {
        requestId = existing;
      } else {
        requestId = MetaBoostService.newRequestId();
        await prefs.setString(pendingKey, requestId);
      }
    } catch (_) {
      requestId = MetaBoostService.newRequestId();
    }
    try {
      final result = await widget.gateway.activate(
        boostId: def.id,
        requestId: requestId,
        slotIndex: def.id == 'meta_crate_upgrade' ? selectedSlotIndex : null,
      );
      try {
        await prefs?.remove(pendingKey);
      } catch (_) {}
      MetaBoostService.instance.applySnapshot(result.snapshot);
      if (def.isCrateBoost && _effectiveCrateGateway.connected) {
        try {
          final fresh = await _effectiveCrateGateway.fetch();
          MatchCrateService.instance.applySnapshot(fresh);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _snapshot = result.snapshot;
        _activatingId = null;
      });
      _syncTicker();
      AppFeedback.answer(correct: true);
      final msg = switch (def.id) {
        'meta_extra_spin' =>
          'Ekstra Çevirme eklendi! Günlük Çark için ${result.snapshot.extraSpins} ekstra hakkın var.',
        'meta_pass_step' => "Sezon Rotası'nda +1 kademe ilerledin!",
        'meta_crate_speedup' =>
          'Kasa Hızlandırıcı kullanıldı! Açılan kasadan 2 saat düşüldü.',
        'meta_crate_upgrade' =>
          'Kasa Yükseltme tamamlandı! Seçili kasa bir üst kademeye çıktı.',
        _ => result.proWarning ?? '${def.title} etkinleştirildi (+24 saat).',
      };
      _notice(msg);
    } catch (error) {
      final isDefiniteRejection =
          (error is FirebaseFunctionsException &&
              const {
                'failed-precondition',
                'invalid-argument',
                'permission-denied',
                'not-found',
                'already-exists',
              }.contains(error.code)) ||
          error is ArgumentError ||
          error is StateError;
      if (isDefiniteRejection) {
        try {
          await prefs?.remove(pendingKey);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _activatingId = null);
      _notice(gameErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      child: !widget.gateway.connected
          ? SocialAccountGate(
              title: 'Takviyelerin hesabında güvende.',
              message:
                  'Çifte Link Coin, Seri Kalkanı ve diğer hesap takviyelerini kullanmak için Google hesabınla giriş yap.',
              onReturn: _load,
            )
          : _loading && _snapshot == null
          ? const Center(child: CircularProgressIndicator())
          : _snapshot == null && _error
          ? SocialNotice(
              title: 'Takviyeler yüklenemedi',
              message: 'Bağlantını kontrol edip tekrar dene.',
              onAction: _load,
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: _buildContent(_snapshot!),
            ),
    );

    return StadiumBackdrop(
      imageOpacity: 0.35,
      showPitchLines: false,
      variant: StadiumBackdropVariant.hub,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Takviyeler'),
          actions: [
            IconButton(
              key: const ValueKey('meta-boosts-info-btn'),
              tooltip: 'Takviye bilgisi',
              onPressed: _showInfoDialog,
              icon: const Icon(Icons.info_outline_rounded),
            ),
            IconButton(
              tooltip: 'Yenile',
              onPressed: _loading || _activatingId != null ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: body,
      ),
    );
  }

  List<MetaBoostDefinition> _filteredAndSortedCatalog(
    MetaBoostsSnapshot snap,
    DateTime now,
  ) {
    final nowMs = snap.estimatedNowMs(now);
    bool matches(MetaBoostDefinition def) {
      switch (_filter) {
        case _MetaBoostFilter.all:
          return true;
        case _MetaBoostFilter.active:
          final act = snap.activeEntryOf(def.id, now);
          return (act != null && act.isActiveAt(nowMs)) ||
              (def.isAuto && snap.stockOf(def.id) > 0);
        case _MetaBoostFilter.timed:
          return def.isTimed;
        case _MetaBoostFilter.crateInstant:
          return def.isInstant || def.isCrateBoost;
      }
    }

    final indexed = <(int index, MetaBoostDefinition def)>[];
    for (var i = 0; i < snap.catalog.length; i++) {
      final def = snap.catalog[i];
      if (matches(def)) indexed.add((i, def));
    }

    int priority(MetaBoostDefinition def) {
      final act = snap.activeEntryOf(def.id, now);
      if (act != null && act.isActiveAt(nowMs)) return 0;
      if (snap.stockOf(def.id) > 0) return 1;
      return 2;
    }

    indexed.sort((a, b) {
      final pCmp = priority(a.$2).compareTo(priority(b.$2));
      return pCmp != 0 ? pCmp : a.$1.compareTo(b.$1);
    });
    return [for (final item in indexed) item.$2];
  }

  Widget _buildFilterChips(PitchColors p) {
    const items = <(_MetaBoostFilter, String, String)>[
      (_MetaBoostFilter.all, 'Tümü', 'all'),
      (_MetaBoostFilter.active, 'Aktif', 'active'),
      (_MetaBoostFilter.timed, 'Süreli', 'timed'),
      (_MetaBoostFilter.crateInstant, 'Kasa & Anlık', 'crate_instant'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('meta-boost-filter-${items[i].$3}'),
              label: Text(items[i].$2),
              selected: _filter == items[i].$1,
              onSelected: (_) {
                if (_filter != items[i].$1) {
                  setState(() => _filter = items[i].$1);
                }
              },
              selectedColor: p.tint,
              side: BorderSide(
                color: _filter == items[i].$1 ? p.accent : p.border,
              ),
              labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: _filter == items[i].$1 ? p.accent : p.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(MetaBoostsSnapshot snap) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final now = _now;
    final activeList = snap.activeTimedBoosts(now);
    final visibleCatalog = _filteredAndSortedCatalog(snap, now);

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          sliver: SliverList.list(
            children: [
              _ActiveSummaryStrip(
                activeList: activeList,
                extraSpins: snap.extraSpins,
                proActive: snap.proActive,
                onOpenFreeRewards: widget.onOpenFreeRewards,
              ),
              const SizedBox(height: 12),
              _buildFilterChips(p),
              const SizedBox(height: 12),
              if (visibleCatalog.isEmpty)
                Container(
                  key: const ValueKey('meta-boosts-filter-empty'),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: p.surface.withValues(alpha: dark ? 0.85 : 0.95),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    'Bu filtrede şu anda aktif takviye bulunmuyor.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: p.muted,
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1);
                    final twoCols =
                        constraints.maxWidth >= 340 && textScale <= 1.35;
                    if (!twoCols) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < visibleCatalog.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            _MetaBoostCard(
                              def: visibleCatalog[i],
                              stock: snap.stockOf(visibleCatalog[i].id),
                              activeEntry: snap.activeEntryOf(
                                visibleCatalog[i].id,
                                now,
                              ),
                              nowMs: snap.estimatedNowMs(now),
                              proActive: snap.proActive,
                              busy: _activatingId == visibleCatalog[i].id,
                              anyBusy: _activatingId != null,
                              onAction: () => _activate(visibleCatalog[i]),
                              onEarnTap: () => _showEarnSheet(visibleCatalog[i]),
                            ),
                          ],
                        ],
                      );
                    }

                    final rows = <Widget>[];
                    for (var i = 0; i < visibleCatalog.length; i += 2) {
                      final first = visibleCatalog[i];
                      final second = i + 1 < visibleCatalog.length
                          ? visibleCatalog[i + 1]
                          : null;
                      if (rows.isNotEmpty) rows.add(const SizedBox(height: 12));
                      rows.add(
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _MetaBoostCard(
                                  def: first,
                                  stock: snap.stockOf(first.id),
                                  activeEntry: snap.activeEntryOf(
                                    first.id,
                                    now,
                                  ),
                                  nowMs: snap.estimatedNowMs(now),
                                  proActive: snap.proActive,
                                  busy: _activatingId == first.id,
                                  anyBusy: _activatingId != null,
                                  onAction: () => _activate(first),
                                  onEarnTap: () => _showEarnSheet(first),
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (second != null)
                                Expanded(
                                  child: _MetaBoostCard(
                                    def: second,
                                    stock: snap.stockOf(second.id),
                                    activeEntry: snap.activeEntryOf(
                                      second.id,
                                      now,
                                    ),
                                    nowMs: snap.estimatedNowMs(now),
                                    proActive: snap.proActive,
                                    busy: _activatingId == second.id,
                                    anyBusy: _activatingId != null,
                                    onAction: () => _activate(second),
                                    onEarnTap: () => _showEarnSheet(second),
                                  ),
                                )
                              else
                                const Expanded(child: SizedBox.shrink()),
                            ],
                          ),
                        ),
                      );
                    }
                    return Column(children: rows);
                  },
                ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: dark ? 0.72 : 0.92),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.stadium_outlined, size: 18, color: p.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Maç içi ipucu desteklerin Mağaza › Tekli & Destek bölümünde ayrı olarak yönetilir.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: p.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActiveSummaryStrip extends StatelessWidget {
  const _ActiveSummaryStrip({
    required this.activeList,
    required this.extraSpins,
    required this.proActive,
    this.onOpenFreeRewards,
  });

  final List<({MetaBoostDefinition def, ActiveMetaBoost active, Duration remaining})>
  activeList;
  final int extraSpins;
  final bool proActive;
  final VoidCallback? onOpenFreeRewards;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final hasAny = activeList.isNotEmpty || extraSpins > 0;

    return Container(
      key: const ValueKey('meta-boosts-active-strip'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.glass,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasAny
              ? p.accent.withValues(alpha: dark ? 0.50 : 0.35)
              : p.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasAny ? Icons.bolt_rounded : Icons.schedule_rounded,
                size: 18,
                color: hasAny ? p.accent : p.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasAny ? 'Aktif Takviyeler' : 'Aktif Süreli Takviye Yok',
                  style: text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: p.text,
                  ),
                ),
              ),
              if (proActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.goldSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.gold.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    'PRO',
                    style: text.labelSmall?.copyWith(
                      color: dark ? PitchColors.goldBright : p.gold,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (!hasAny)
            Text(
              'Çantandaki süreli takviyeleri maçlara başlamadan önce buradan etkinleştirebilirsin.',
              style: text.bodySmall?.copyWith(color: p.muted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in activeList)
                  _ActiveTimerChip(
                    key: ValueKey('active-boost-chip-${item.def.id}'),
                    icon: _iconForBoost(item.def.id),
                    label:
                        '${item.def.shortTitle} · ${formatMetaBoostRemaining(item.remaining)}',
                    color: metaBoostRarityStyle(item.def.rarity, p, dark: dark)
                        .badgeFg,
                    bg: metaBoostRarityStyle(item.def.rarity, p, dark: dark)
                        .badgeBg,
                    border: metaBoostRarityStyle(item.def.rarity, p, dark: dark)
                        .borderColor,
                  ),
                if (extraSpins > 0)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onOpenFreeRewards,
                    child: _ActiveTimerChip(
                      key: const ValueKey('active-extra-spins-chip'),
                      icon: Icons.casino_rounded,
                      label: 'Ekstra Çark · $extraSpins',
                      color: p.limeInk,
                      bg: p.tint,
                      border: p.accent,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ActiveTimerChip extends StatelessWidget {
  const _ActiveTimerChip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.bg,
    required this.border,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color bg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaBoostCard extends StatelessWidget {
  const _MetaBoostCard({
    required this.def,
    required this.stock,
    required this.activeEntry,
    required this.nowMs,
    required this.proActive,
    required this.busy,
    required this.anyBusy,
    required this.onAction,
    required this.onEarnTap,
  });

  final MetaBoostDefinition def;
  final int stock;
  final ActiveMetaBoost? activeEntry;
  final int nowMs;
  final bool proActive;
  final bool busy;
  final bool anyBusy;
  final VoidCallback onAction;
  final VoidCallback onEarnTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final rStyle = metaBoostRarityStyle(def.rarity, p, dark: dark);
    final isActive = activeEntry != null && activeEntry!.isActiveAt(nowMs);
    final remaining = isActive ? activeEntry!.remainingAt(nowMs) : Duration.zero;
    final hasStock = stock > 0;

    return MatchdayRarityCard(
      key: ValueKey('meta-boost-card-${def.id}'),
      style: rStyle,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MatchdayRarityBadge(style: rStyle),
                    Container(
                      key: ValueKey('meta-boost-stock-${def.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: hasStock ? p.raised : p.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: hasStock
                              ? rStyle.borderColor.withValues(alpha: 0.45)
                              : p.border,
                        ),
                      ),
                      child: Text(
                        '$stock / ${def.maxStock}',
                        style: text.labelSmall?.copyWith(
                          color: hasStock ? p.text : p.muted,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: rStyle.badgeBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: rStyle.borderColor.withValues(alpha: 0.42),
                  ),
                ),
                child: Icon(
                  _iconForBoost(def.id),
                  size: 22,
                  color: rStyle.badgeFg,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                def.title,
                style: text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                def.description,
                style: text.bodySmall?.copyWith(color: p.muted, height: 1.3),
              ),
              if (isActive) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.success.withValues(alpha: dark ? 0.20 : 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.success.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule_rounded, size: 12, color: p.success),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Aktif · ${formatMetaBoostRemaining(remaining)}',
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(
                            color: p.success,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (def.id == 'meta_ad_free_day' && proActive) ...[
                const SizedBox(height: 6),
                Text(
                  'Pro ile zaten reklamsız',
                  style: text.labelSmall?.copyWith(
                    color: dark ? PitchColors.goldBright : p.gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _buildActionFooter(context, p, dark, isActive, hasStock),
          ),
        ],
      ),
    );
  }

  Widget _buildActionFooter(
    BuildContext context,
    PitchColors p,
    bool dark,
    bool isActive,
    bool hasStock,
  ) {
    final text = Theme.of(context).textTheme;

    if (def.isAuto) {
      return InkWell(
        key: ValueKey('meta-boost-cta-${def.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: hasStock ? null : onEarnTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: hasStock
                ? p.success.withValues(alpha: dark ? 0.18 : 0.12)
                : p.raised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasStock
                  ? p.success.withValues(alpha: 0.48)
                  : p.border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                hasStock ? Icons.verified_user_rounded : Icons.shield_outlined,
                size: 15,
                color: hasStock ? p.success : p.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Otomatik Koruma',
                  textAlign: TextAlign.center,
                  style: text.labelMedium?.copyWith(
                    color: hasStock ? p.success : p.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!hasStock) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          key: ValueKey('meta-boost-cta-${def.id}'),
          style: OutlinedButton.styleFrom(
            foregroundColor: p.muted,
            side: BorderSide(color: p.border),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: anyBusy ? null : onEarnTap,
          child: Text(
            'Kasalar ve Ödüllerden Kazan',
            textAlign: TextAlign.center,
            style: text.labelSmall?.copyWith(
              color: p.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    final ctaLabel = (def.isTimed && isActive) ? '+24s Uzat' : 'Kullan';
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: ValueKey('meta-boost-cta-${def.id}'),
        style: FilledButton.styleFrom(
          backgroundColor: PitchColors.lime,
          foregroundColor: PitchColors.onAction,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: anyBusy ? null : onAction,
        child: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: PitchColors.onAction,
                ),
              )
            : Text(
                ctaLabel,
                textAlign: TextAlign.center,
                style: text.labelMedium?.copyWith(
                  color: PitchColors.onAction,
                  fontWeight: FontWeight.w900,
                ),
              ),
      ),
    );
  }
}

class _InfoBullet extends StatelessWidget {
  const _InfoBullet({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

IconData _iconForBoost(String id) => switch (id) {
  'meta_extra_spin' => Icons.rotate_right_rounded,
  'meta_pass_step' => Icons.route_rounded,
  'meta_double_coin' => Icons.toll_rounded,
  'meta_double_wheel' => Icons.donut_large_rounded,
  'meta_streak_shield' => Icons.shield_rounded,
  'meta_double_season_xp' => Icons.military_tech_rounded,
  'meta_ad_free_day' => Icons.visibility_off_rounded,
  'meta_crate_speedup' => Icons.fast_forward_rounded,
  'meta_crate_upgrade' => Icons.upgrade_rounded,
  _ => Icons.bolt_rounded,
};
