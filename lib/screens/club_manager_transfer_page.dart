import 'package:flutter/material.dart';

import '../models/manager_formation.dart';
import '../models/manager_pool.dart';
import '../models/manager_rating.dart';
import '../services/manager_career_store.dart';
import '../services/manager_roster_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

class ClubManagerTransferPage extends StatefulWidget {
  const ClubManagerTransferPage({
    super.key,
    required this.difficulty,
    this.store,
    this.loadRoster,
  });
  final ManagerDifficulty difficulty;
  final ManagerCareerStore? store;
  final ManagerRosterLoader? loadRoster;
  @override
  State<ClubManagerTransferPage> createState() =>
      _ClubManagerTransferPageState();
}

class _ClubManagerTransferPageState extends State<ClubManagerTransferPage> {
  ManagerCareerStore get _store => widget.store ?? ManagerCareerStore.instance;
  ManagerCareerState? _career;
  ManagerRoster? _roster;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final roster = await (widget.loadRoster ?? ManagerRoster.load)();
      var career = await _store.startIfNeeded(widget.difficulty);
      if (career.currentMarketKey.isEmpty) {
        throw StateError('Sezon tamamlandı. Yeni sezona geç.');
      }
      if (career.marketKey != career.currentMarketKey) {
        career = await _store.prepareMarket(
          difficulty: widget.difficulty,
          marketKey: career.currentMarketKey,
          offers: roster.offers(career.currentMarketKey, career.ownedIds),
        );
      }
      if (!mounted) return;
      _roster = roster;
      _career = career;
    } catch (e) {
      _error = managerError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _trade(
    Future<ManagerCareerState> Function() action,
    String message,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() => _career = updated);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(managerError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sell(ManagerPoolPlayer p) async {
    final value = (p.costLink * .7).floor();
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Oyuncu satılsın mı?'),
        content: Text(
          '${p.name} kadrodan ayrılır; kasana $value LINK eklenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sat'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await _trade(
        () => _store.sellReserve(
          widget.difficulty,
          p,
          rosterById: _roster?.byId,
        ),
        '${p.name} satıldı · +$value LINK',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return PopScope(
      canPop: !_busy,
      child: ManagerVipScaffold(
        variant: StadiumBackdropVariant.hub,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Transfer piyasası'),
          bottom: const ManagerAppBarHairline(),
        ),
        body: SafeArea(
          top: false,
          child: _loading || _error != null
              ? ManagerMessage(
                  title: _error == null
                      ? 'Gözlemci raporu hazırlanıyor'
                      : 'Piyasa açılamadı',
                  message:
                      _error ??
                      'Bu haftanın teklifleri ve oyuncuların yükleniyor.',
                  loading: _error == null,
                  onRetry: _error == null ? null : _load,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Text(
                      'Hafta ${_career!.season!.nextFixture!.week} teklifleri',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 12),
                    ManagerMetrics(
                      values: [
                        (label: 'Kasa', value: '${_career!.budgetLink} LINK'),
                        (
                          label: 'Oyuncular',
                          value: '${_career!.ownedIds.length}/25',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Teklifler yeni haftada yenilenir. Satın aldığın oyuncular '
                      'yedeklerine katılır; ilk 11’e ücretsiz yerleştirebilirsin.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: p.muted),
                    ),
                    const PitchSectionTitle('Gözlemcinin listesi'),
                    for (final offer in _career!.marketOffers)
                      if (_roster!.byId[offer.playerId] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _offer(_roster!.byId[offer.playerId]!, offer),
                        ),
                    if (_career!.marketOffers.isEmpty)
                      MatchdayVipPanel(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Bu hafta uygun teklif yok.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: p.muted),
                        ),
                      ),
                    const PitchSectionTitle('Yedeklerin'),
                    Text(
                      'Yedekler piyasa değerinin %70’ine satılır. İlk 11’deki '
                      'oyuncuyu satmak için önce kadro ekranında yedeğe alıp kaydet.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 12),
                    if (_career!.benchPlayerIds.isEmpty)
                      MatchdayVipPanel(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Şu an yedek oyuncun yok.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: p.muted),
                        ),
                      ),
                    for (final id in _career!.benchPlayerIds)
                      if (_roster!.byId[id] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _reserveCard(_roster!.byId[id]!),
                        ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _reserveCard(ManagerPoolPlayer player) {
    final p = PitchColors.of(context);
    final sellValue = (player.costLink * .7).floor();
    final blockReason = ManagerCareerStore.sellBlockReason(
      _career!,
      player,
      rosterById: _roster?.byId,
    );
    return MatchdayVipPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ManagerOvrBadge(rating: player.overall.round(), size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${ManagerFormation.groupLabel(player.positionGroup)} · Güç ${player.overall.round()}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy || blockReason != null
                  ? null
                  : () => _sell(player),
              child: Text('Sat · +$sellValue LINK'),
            ),
          ),
          if (blockReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                blockReason,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _offer(ManagerPoolPlayer player, StoredManagerOffer offer) {
    final p = PitchColors.of(context);
    final owned = _career!.ownedIds.contains(player.playerId);
    final canBuy =
        !_busy &&
        !owned &&
        _career!.budgetLink >= offer.askLink &&
        _career!.ownedIds.length < ManagerCareerStore.maxRoster;
    return MatchdayVipPanel(
      accentColor: owned ? p.success : PitchColors.goldBright,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ManagerOvrBadge(rating: player.overall.round(), size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ManagerTag(
                          ManagerFormation.groupLabel(player.positionGroup),
                        ),
                        ManagerTag('Güç ${player.overall.round()}'),
                        ManagerTag(
                          '${offer.askLink} LINK',
                          active: true,
                          color: owned ? p.success : PitchColors.goldBright,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            offer.note,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 12),
          PitchAction(
            label: owned ? 'Kadronda' : 'Transfer et · ${offer.askLink} LINK',
            icon: owned ? Icons.check_rounded : Icons.person_add_alt_rounded,
            onPressed: canBuy
                ? () => _trade(
                    () => _store.buy(widget.difficulty, player.playerId),
                    '${player.name} yedeklerine katıldı.',
                  )
                : null,
          ),
          if (!owned && _career!.budgetLink < offer.askLink)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Bu teklif için kasa yetersiz.',
                style: TextStyle(color: p.muted),
              ),
            ),
        ],
      ),
    );
  }
}
