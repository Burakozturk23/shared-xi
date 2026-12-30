import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../controllers/build_xi_controller.dart';
import '../data/build_xi_formations.dart';
import '../models/build_xi_state.dart';
import '../models/rewarded_ad_models.dart';
import '../models/squad_challenge.dart';
import '../services/auth_service.dart';
import '../services/squad_challenge_progress_service.dart';
import '../services/squad_challenge_service.dart';
import '../services/story_support_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../utils/country_names.dart';
import '../widgets/hint_panel.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

class BuildXiPage extends StatefulWidget {
  const BuildXiPage({
    super.key,
    required this.catalog,
    required this.theme,
    required this.formation,
    this.run,
    this.gateway,
    this.ownerId,
    this.drafts,
    this.progress,
    this.supportService,
  });
  final StorySupportService? supportService;
  final SquadCatalog catalog;
  final SquadTheme theme;
  final Formation formation;
  final SquadRun? run;
  final SquadGateway? gateway;
  final String? ownerId;
  final SquadDraftStore? drafts;
  final SquadChallengeProgressService? progress;
  @override
  State<BuildXiPage> createState() => _BuildXiPageState();
}

class _BuildXiPageState extends State<BuildXiPage> {
  BuildXiController? _controller;
  late final SquadDraftStore _drafts = widget.drafts ?? SquadDraftStore();
  late final SquadChallengeProgressService _progress =
      widget.progress ?? SquadChallengeProgressService.instance;
  bool _busy = false, _allowExit = false, _leaving = false;
  String? _error, _saveError;
  SquadResult? _result;
  int? _walletCoins;
  late final StorySupportService _support =
      widget.supportService ??
      StorySupportService(
        useCallable: 'useSquadSupport',
        loadCallable: 'getSquadSupport',
        watchPlacement: 'squad_support_hint',
      );
  Map<String, dynamic>? _supportData;
  String? _supportError;
  bool _supportLoading = false;
  String get _supportTarget =>
      widget.run?.id ?? '${widget.theme.id}_${widget.formation.id}';
  Map<String, dynamic> get _supportContext => {
    'catalogVersion': widget.catalog.version,
    'themeId': widget.theme.id,
    'formationId': widget.formation.id,
    if (widget.run != null) 'runId': widget.run!.id,
  };

  Future<void> _loadSupport({bool resetPractice = false}) async {
    if (widget.supportService == null && AuthService.uid == null) return;
    if (mounted) {
      setState(() {
        _supportLoading = true;
        _supportError = null;
      });
    }
    try {
      final value = await _support.load(
        'squad_challenge',
        _supportTarget,
        context: {
          ..._supportContext,
          if (resetPractice) 'resetPractice': true,
        },
      );
      if (mounted) setState(() => _supportData = value);
    } catch (e) {
      if (mounted) setState(() => _supportError = managerError(e));
    } finally {
      if (mounted) setState(() => _supportLoading = false);
    }
  }

  bool get _rewarded => widget.run != null;

  @override
  void initState() {
    super.initState();
    _load();
    _loadSupport(resetPractice: !_rewarded);
  }

  Future<void> _load() async {
    try {
      final saved = _rewarded
          ? widget.run!.status == 'finished'
                ? widget.run!.playerIds
                : await _drafts.load(widget.ownerId!, widget.run!.id)
          : null;
      if (!mounted) return;
      _controller = BuildXiController(
        catalog: widget.catalog,
        theme: widget.theme,
        formation: widget.formation,
        mission: widget.run?.mission,
        draft: saved,
      );
      _result = widget.run?.result;
      if (_result != null) _controller!.finish();
      _controller!.addListener(_changed);
      setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = managerError(e));
    }
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_rewarded && !_controller!.state.isFinished) {
      unawaited(
        _saveDraft().catchError((Object e) {
          if (mounted) setState(() => _saveError = managerError(e));
        }),
      );
    }
  }

  Future<void> _saveDraft() async {
    if (!_rewarded || _result != null || _controller == null) return;
    await _drafts.save(widget.ownerId!, widget.run!.id, _controller!.playerIds);
    if (mounted && _saveError != null) setState(() => _saveError = null);
  }

  Future<void> _exit() async {
    if (_busy || _leaving) return;
    _leaving = true;
    try {
      if (_rewarded) {
        await _saveDraft();
      } else if (_result == null && (_controller?.state.filledCount ?? 0) > 0) {
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Antrenmandan çıkılsın mı?'),
            content: const Text(
              'Bu kadro taslağı silinir. Yeniden ücretsiz oynayabilirsin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Devam et'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Çık'),
              ),
            ],
          ),
        );
        if (leave != true) return;
      }
      if (!mounted) return;
      setState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (e) {
      if (mounted) setState(() => _saveError = managerError(e));
    } finally {
      _leaving = false;
    }
  }

  Future<void> _finish() async {
    final c = _controller!;
    if (_busy ||
        (_rewarded && (_supportLoading || _supportError != null)) ||
        !c.state.isComplete) {
      return;
    }
    if (_error == null && _rewarded && !c.meetsGoal) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hedefler henüz tamamlanmadı'),
          content: const Text(
            'Bu kadroyla coin kazanamazsın. Kadronu düzenleyebilir veya denemeyi sonuçlandırabilirsin.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Kadroyu düzenle'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sonuçlandır'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_rewarded) {
        if (widget.gateway!.userId != widget.ownerId) {
          throw StateError('Hesabın değişti. Görevlerine geri dön.');
        }
        final response = await widget.gateway!.finish(
          widget.catalog.version,
          widget.run!.id,
          c.playerIds.cast<int>(),
        );
        if (widget.gateway!.userId != widget.ownerId) {
          throw StateError('Hesabın değişti. Görevlerine geri dön.');
        }
        _result = response.run!.result!;
        _walletCoins = response.hub.coins;
        await _drafts.clear(widget.ownerId!, widget.run!.id);
      } else if (_supportData?['legacy'] == false &&
          _supportError == null &&
          !_supportLoading) {
        final value = await _support.finish('finishSquadPractice', {
          'catalogVersion': widget.catalog.version,
          'sessionId': rewardMap(_supportData?['session'])['id'],
          'playerIds': c.playerIds.cast<int>(),
        });
        _supportData = value;
        _result = SquadResult.fromJson(rewardMap(value['result']));
        await _progress.saveScore(
          widget.theme.id,
          _result!.score,
          assisted: _result!.assisted,
        );
      } else {
        final b = c.previewBreakdown();
        final session = rewardMap(_supportData?['session']);
        final assisted =
            rewardMap(session['support'])['assisted'] == true ||
            rewardMap(session['hintMenu'])['assisted'] == true;
        final penalty = assisted
            ? ((_supportData?['penalty'] as num?)?.toInt() ?? 0)
            : 0;
        final finalScore = max(0, b.total - penalty);
        await _progress.saveScore(
          widget.theme.id,
          finalScore,
          assisted: assisted,
        );
        _result = SquadResult(
          won: true,
          reward: 0,
          score: finalScore,
          cost: b.cost,
          links: b.links,
          countries: b.countries,
          penalty: penalty,
          assisted: assisted,
        );
      }
      c.finish();
      AppFeedback.answer(correct: _result?.won == true);
    } catch (e) {
      if (mounted) _error = managerError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(int index) async {
    if (_busy || _error != null) return;
    final c = _controller!;
    var query = '';
    var cheapest = false;
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return FractionallySizedBox(
          heightFactor: 0.94,
          child: MatchdaySheetFrame(
            accentColor: p.accent,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: StatefulBuilder(
                builder: (ctx, update) {
                  final candidates = c.eligiblePlayersFor(
                    index,
                    query,
                    cheapestFirst: cheapest,
                  );
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.formation.slots[index].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ManagerTag(
                                    '${c.state.remainingBudget} kredi',
                                    active: true,
                                    color: PitchColors.goldBright,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Oyuncu bedelleri bu görevin kadro kredisidir. Hesabındaki coin harcanmaz.',
                                style: Theme.of(
                                  ctx,
                                ).textTheme.bodySmall?.copyWith(color: p.muted),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                key: const Key('squad-player-search'),
                                // Let the field own its controller until the sheet
                                // has finished its closing transition.
                                onChanged: (value) =>
                                    update(() => query = value),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'Oyuncu ara',
                                  prefixIcon: Icon(
                                    Icons.search_rounded,
                                    color: p.accent,
                                  ),
                                  filled: true,
                                  fillColor: dark
                                      ? PitchColors.vipGlassDeep.withValues(alpha: 0.92)
                                      : p.surface,
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: dark
                                          ? Colors.white.withValues(alpha: 0.16)
                                          : p.border,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: p.accent,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                title: Text(
                                  'Uygun fiyatlılar önce',
                                  style: Theme.of(ctx).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                value: cheapest,
                                onChanged: (v) => update(() => cheapest = v),
                              ),
                              if (_supportData?['legacy'] == false)
                                _supportControls(index, (fn) {
                                  if (ctx.mounted) update(fn);
                                }),
                              if (c.state.slotPlayers[index] != null)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () => Navigator.pop(ctx, -1),
                                    icon: const Icon(
                                      Icons.person_remove_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Mevkiyi boşalt'),
                                  ),
                                ),
                              if (candidates.isEmpty) ...[
                                const SizedBox(height: 8),
                                MatchdayVipPanel(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    'Uygun oyuncu yok. Aramayı değiştir veya başka bir mevkide kredi aç.',
                                    style: Theme.of(ctx).textTheme.bodyMedium
                                        ?.copyWith(color: p.muted),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: candidates.length,
                        itemBuilder: (ctx, i) {
                          final player = candidates[i];
                          final gain = c.linkGainIf(index, player);
                          final gainColor = gain > 0
                              ? p.success
                              : gain < 0
                              ? p.error
                              : null;
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: MatchdayVipPanel(
                              accentColor: gain > 0 ? p.success : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onTap: () => Navigator.pop(ctx, player.id),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          player.name,
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          player.countries
                                              .map(countryNameTr)
                                              .join(' · '),
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(color: p.muted),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            ManagerTag(
                                              '${c.state.costOf(player)} kredi',
                                              active: true,
                                            ),
                                            if (gain != 0)
                                              ManagerTag(
                                                gain > 0
                                                    ? '+$gain bağ'
                                                    : '$gain bağ',
                                                active: gain > 0,
                                                color: gainColor,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: gain > 0 ? p.success : p.muted,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    try {
      if (selected == -1) {
        c.removePlayer(index);
      } else {
        c.assignPlayer(index, widget.catalog.players[selected]!);
        AppFeedback.selection();
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(managerError(e))));
    }
  }

  Widget _supportControls(int slot, StateSetter update) {
    final session = rewardMap(_supportData?['session']);
    final hints = rewardMap(_supportData?['hints']);
    Future<void> run(Future<void> Function() action) async {
      if (_busy) return;
      setState(() => _busy = true);
      update(() {});
      _supportError = null;
      try {
        await action();
      } catch (e) {
        _supportError = managerError(e);
      } finally {
        if (mounted) {
          setState(() => _busy = false);
          update(() {});
        }
      }
    }

    return MatchdayVipPanel(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kriter listesi: −10 puan. Tek aday: −20 puan. Yardımlı rekor ayrı kaydolur. Her ürün kadro başına bir kez.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PitchColors.of(context).muted,
            ),
          ),
          if (_supportError != null) ...[
            const SizedBox(height: 6),
            Text(_supportError!),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => run(
                      () => _loadSupport(
                        resetPractice: !_rewarded && _supportData == null,
                      ),
                    ),
              child: const Text('Destek işlemini eşitle'),
            ),
          ],
          const SizedBox(height: 6),
          if (hintEntry(
                session,
                disabled:
                    _busy ||
                    _supportError != null ||
                    session['finished'] == true,
                send: (p) => run(() async {
                  _supportData = await _support.use({
                    ..._supportContext,
                    'mode': 'squad_challenge',
                    'targetId': _supportTarget,
                    'sessionId': session['id'],
                    'revision': session['revision'],
                    'slot': slot,
                    'playerIds': _controller!.playerIds,
                    ...p,
                  });
                }),
                watch: (id) => run(() async {
                  await _support.watch({
                    'sessionId': session['id'],
                    'catalogVersion': widget.catalog.version,
                    'itemId': id,
                  });
                  await _loadSupport();
                }),
              )
              case final w?)
            w
          else
            for (final sku in const ['boost_basic', 'boost_strong']) ...[
              PaidHintButton(
                session: session,
                sku: sku,
                label: sku == 'boost_basic'
                    ? 'Kriterlere uygun aday listesi'
                    : 'Bir aday öner',
                disabled:
                    _busy ||
                    _supportError != null ||
                    hints[sku] != null ||
                    session['finished'] == true,
                onUse: (payment) => run(() async {
                  _supportData = await _support.use({
                    ..._supportContext,
                    'mode': 'squad_challenge',
                    'targetId': _supportTarget,
                    'sessionId': session['id'],
                    'revision': session['revision'],
                    'slot': slot,
                    'playerIds': _controller!.playerIds,
                    ...payment,
                  });
                }),
                onWatch: sku == 'boost_strong'
                    ? null
                    : () => run(() async {
                        await _support.watch({
                          'sessionId': session['id'],
                          'catalogVersion': widget.catalog.version,
                          'boostId': sku,
                        });
                        await _loadSupport();
                      }),
              ),
              if (hints[sku] != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${rewardMap(hints[sku])['slotLabel']} · Yardım alındığındaki kadroya göre',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                for (final candidate
                    in (rewardMap(hints[sku])['candidates'] as List? ??
                        const []))
                  Text(
                    '${rewardMap(candidate)['name']} · ${rewardMap(candidate)['cost']} kredi · '
                    '${rewardMap(candidate)['links']} bağ · ${rewardMap(candidate)['newCountries']} yeni ülke',
                  ),
                Text('${rewardMap(hints[sku])['explanation']}'),
              ],
            ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return PopScope(
      canPop: _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: ManagerVipScaffold(
        variant: StadiumBackdropVariant.match,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(_rewarded ? 'Günlük görev' : 'Antrenman'),
          bottom: const ManagerAppBarHairline(),
        ),
        body: SafeArea(
          top: false,
          child: c == null
              ? ManagerMessage(
                  title: 'Kadron hazırlanıyor',
                  message: _error ?? 'Oyuncular ve görev bilgileri yükleniyor.',
                  loading: _error == null,
                  onRetry: _error == null ? null : _load,
                )
              : _result != null
              ? _resultBody(_result!)
              : _playBody(c),
        ),
        bottomNavigationBar: c == null
            ? null
            : ManagerBottomBar(
                child: () {
                  final dailySupportBlocked =
                      _rewarded && _supportError != null;
                  final dailySupportLoading = _rewarded && _supportLoading;
                  if (_result == null &&
                      c.state.isComplete &&
                      dailySupportBlocked) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Destek bağlantısı eşitlenmeden görev onaylanamaz.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: PitchColors.of(context).muted),
                        ),
                        const SizedBox(height: 8),
                        PitchAction(
                          label: 'Destek işlemini yeniden dene',
                          busy: _supportLoading,
                          onPressed: _supportLoading
                              ? null
                              : () => _loadSupport(resetPractice: false),
                        ),
                      ],
                    );
                  }
                  return PitchAction(
                    label: _result != null
                        ? (_rewarded ? 'Görevlere dön' : 'Antrenmana dön')
                        : _error != null
                        ? 'Aynı kadroyu yeniden gönder'
                        : c.state.isComplete
                        ? 'Kadroyu onayla'
                        : 'İlk 11’i tamamla · ${c.state.filledCount}/11',
                    busy: _busy || (c.state.isComplete && dailySupportLoading),
                    onPressed: _result != null
                        ? _exit
                        : (c.state.isComplete && !dailySupportLoading)
                        ? _finish
                        : null,
                  );
                }(),
              ),
      ),
    );
  }

  Widget _playBody(BuildXiController c) {
    final p = PitchColors.of(context);
    final b = c.previewBreakdown();
    final m = widget.run?.mission;
    final allMet = m != null && c.meetsGoal;
    return ListView(
      key: const PageStorageKey<String>('squad-play-body'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(
          widget.theme.name,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          widget.theme.description,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ManagerTag(widget.formation.name),
            ManagerTag(
              m == null ? 'Ücretsiz · Ödülsüz' : 'Hedef: +${m.reward} coin',
              active: true,
              color: m == null ? p.accent : PitchColors.goldBright,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ManagerMetrics(
          values: [
            (label: 'İlk 11', value: '${c.state.filledCount}/11'),
            (label: 'Kalan kredi', value: '${c.state.remainingBudget}'),
            (label: 'Bağ', value: '${b.links}'),
          ],
        ),
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: allMet
              ? p.success
              : m != null
              ? p.accent
              : null,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m != null) ...[
                Row(
                  children: [
                    Icon(
                      allMet
                          ? Icons.verified_rounded
                          : Icons.flag_outlined,
                      size: 18,
                      color: allMet ? p.success : p.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Görev hedefleri',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: allMet ? p.success : p.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _goal('En fazla ${m.budget} kadro kredisi', b.cost <= m.budget),
                _goal(
                  'Komşu oyuncularda ortak kulüp: ${b.links}/${m.links} bağ',
                  b.links >= m.links,
                ),
                _goal(
                  'Farklı ülkeler: ${b.countries}/${m.countries}',
                  b.countries >= m.countries,
                ),
                if (m.twoStar > 0) _stars(m, b),
                _capHint(c, b),
                const SizedBox(height: 6),
                Text(
                  'Süre sınırı yok. Çıkarsan kadron kaydedilir; aynı denemeye ücretsiz dönersin.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ] else ...[
                const Text(
                  'Mevkileri doldur, komşu oyuncular arasında ortak kulüp bağı kur. Rekorunu geliştirebilirsin.',
                ),
                _capHint(c, b),
              ],
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          MatchdayVipPanel(
            accentColor: p.error,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_error!),
                const SizedBox(height: 8),
                Text(
                  'Sonuç kesinleşene kadar kadron korunuyor. Yeniden göndermek ikinci ödül veya ücret oluşturmaz.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ],
        if (_supportLoading) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: const LinearProgressIndicator(minHeight: 4),
          ),
        ],
        if (_supportError != null) ...[
          const SizedBox(height: 10),
          Text(_supportError!),
          if (!_rewarded) ...[
            const SizedBox(height: 4),
            Text(
              'Antrenmanı çevrimdışı tamamlayabilirsin.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
          TextButton(
            onPressed: () =>
                _loadSupport(resetPractice: !_rewarded && _supportData == null),
            child: const Text('Destek işlemini eşitle'),
          ),
        ],
        if (_supportData?['legacy'] == false) ...[
          const SizedBox(height: 10),
          Text(
            () {
              final session = rewardMap(_supportData?['session']);
              final assisted =
                  rewardMap(session['support'])['assisted'] == true ||
                  rewardMap(session['hintMenu'])['assisted'] == true;
              return assisted
                  ? 'Yardımlı kadro · ${_supportData?['penalty'] ?? 0} puan indirimi · Ayrı rekor'
                  : 'Oyuncu seçerken isteğe bağlı kriter listesi veya tek aday önerisi alabilirsin.';
            }(),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
        if (_saveError != null) ...[
          const SizedBox(height: 12),
          Text(_saveError!),
        ],
        const SizedBox(height: 16),
        _pitch(c),
        const SizedBox(height: 12),
        Text(
          'Kadro kredisi yalnızca bu kadroda kullanılır. Oyuncu değiştirmenin coin bedeli yoktur.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 14),
        MatchdayVipPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: () => _showLinks(c),
          child: Row(
            children: [
              HubIconBox(Icons.hub_outlined, color: p.accent, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bağları gör',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Komşuların ortak kulüp geçmişleri',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
        ),
      ],
    );
  }

  /// Star ladder for the mission; the reached step is highlighted.
  Widget _stars(SquadMission m, BuildXiScoreBreakdown b) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reached = m.starsFor(b.links, b.countries);
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final (stars, need) in [
            (1, m.links),
            (2, m.twoStar),
            (3, m.threeStar),
          ])
            Semantics(
              label: '$stars yıldız: $need bağ',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: reached >= stars
                      ? PitchColors.goldBright.withValues(
                          alpha: dark ? 0.22 : 0.14,
                        )
                      : (dark
                            ? PitchColors.vipGlassDeep.withValues(alpha: 0.85)
                            : p.raised),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: reached >= stars
                        ? PitchColors.goldBright.withValues(
                            alpha: dark ? 0.72 : 0.50,
                          )
                        : (dark
                              ? Colors.white.withValues(alpha: 0.12)
                              : p.border),
                  ),
                ),
                child: Text(
                  '${'★' * stars} $need bağ'
                  '${(m.starBonus[stars] ?? 0) > 0 ? ' · +${m.starBonus[stars]}' : ''}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: reached >= stars ? PitchColors.goldBright : p.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Explains the per-club cap once it actually drops links.
  Widget _capHint(BuildXiController c, BuildXiScoreBreakdown b) {
    final lost = b.rawLinks - b.links;
    final names = [
      for (final id in b.cappedClubs) ?widget.catalog.clubNames[id],
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Text(
        lost > 0
            ? '$lost bağ sayılmadı: bir kulüp en fazla ${c.clubLinkCap} bağ verir'
                  '${names.isEmpty ? '' : ' (${names.take(2).join(', ')} dolu)'}. '
                  'Farklı kulüplerde birleşen oyuncular bul.'
            : 'Her kulüp en fazla ${c.clubLinkCap} bağ verir; bağları farklı kulüplerden kur.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: lost > 0 ? hubAmber(context) : PitchColors.of(context).muted,
        ),
      ),
    );
  }

  Widget _goal(String label, bool done) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          color: done
              ? PitchColors.of(context).success
              : PitchColors.of(context).muted,
          size: 19,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
      ],
    ),
  );

  Widget _pitch(BuildXiController c) => LayoutBuilder(
    builder: (context, box) {
      final sorted = List.generate(11, (i) => i)
        ..sort(
          (a, b) => widget.formation.slots[b].y.compareTo(
            widget.formation.slots[a].y,
          ),
        );
      final rows = <List<int>>[];
      for (final i in sorted) {
        if (rows.isEmpty ||
            (widget.formation.slots[rows.last.first].y -
                        widget.formation.slots[i].y)
                    .abs() >
                .14) {
          rows.add([i]);
        } else {
          rows.last.add(i);
        }
      }
      for (final row in rows) {
        row.sort(
          (a, b) => widget.formation.slots[b].x.compareTo(
            widget.formation.slots[a].x,
          ),
        );
      }
      final count = rows.map((r) => r.length).reduce(max);
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final innerWidth = max(box.maxWidth - 24, count * 88.0 * scale);
      final slotWidth = innerWidth / count - 8;
      final p = PitchColors.of(context);
      final dark = Theme.of(context).brightness == Brightness.dark;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: innerWidth + 24,
          child: TacticalPitchCanvas(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            child: Column(
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final i in row)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: SizedBox(
                              width: slotWidth,
                              child: _slotCard(context, c, i, p, dark),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _slotCard(
    BuildContext context,
    BuildXiController c,
    int i,
    PitchColors p,
    bool dark,
  ) {
    final slot = widget.formation.slots[i];
    final player = c.state.slotPlayers[i];
    final filled = player != null;
    final links = filled ? c.linksAt(i) : 0;
    final borderTone = !filled
        ? p.accent.withValues(alpha: dark ? 0.36 : 0.34)
        : links > 0
        ? p.success.withValues(alpha: dark ? 0.78 : 0.62)
        : p.accent.withValues(alpha: dark ? 0.72 : 0.58);
    final bg = !filled
        ? (dark
              ? PitchColors.vipGlass.withValues(alpha: 0.78)
              : p.surface.withValues(alpha: 0.88))
        : (dark
              ? const Color(0xFF0E212A).withValues(alpha: 0.92)
              : p.surface.withValues(alpha: 0.97));
    return Semantics(
      button: true,
      label: '${slot.label}: ${player?.name ?? 'Boş'}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderTone, width: filled ? 1.3 : 1.0),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('squad-slot-$i'),
          onTap: _busy || _error != null ? null : () => _pick(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (filled ? p.accent : p.muted).withValues(
                      alpha: dark ? 0.18 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    slot.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: filled ? p.accent : p.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (!filled) ...[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.accent.withValues(alpha: dark ? 0.16 : 0.10),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(Icons.add_rounded, size: 17, color: p.accent),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Oyuncu seç',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: p.muted),
                  ),
                ] else ...[
                  Text(
                    player.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      Text(
                        '${c.state.costOf(player)} kr',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: p.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (links > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: p.success.withValues(
                              alpha: dark ? 0.22 : 0.14,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$links bağ',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: p.success,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showLinks(BuildXiController c) async {
    final b = c.previewBreakdown();
    String club(int id) => widget.catalog.clubNames[id] ?? 'Ortak kulüp';
    final pairs = <({String a, String b, List<String> clubs})>[];
    for (var i = 0; i < 11; i++) {
      final a = c.state.slotPlayers[i];
      if (a == null) continue;
      for (final j in widget.formation.adjacency[i]) {
        final other = c.state.slotPlayers[j];
        if (j <= i || other == null) continue;
        final shared = a.clubs.where(other.clubs.contains).toList();
        if (shared.isEmpty) continue;
        pairs.add((
          a: a.name,
          b: other.name,
          clubs: [
            for (final id in shared.take(3))
              '${club(id)}${b.cappedClubs.contains(id) ? ' (dolu)' : ''}',
          ],
        ));
      }
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        return FractionallySizedBox(
          heightFactor: 0.72,
          child: MatchdaySheetFrame(
            accentColor: p.accent,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Row(
                  children: [
                    HubIconBox(Icons.hub_outlined, color: p.accent, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Takım bağları',
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'Sayılan bağ: ${b.links} · Ortak kulüplü komşu: ${b.rawLinks}',
                            style: Theme.of(
                              ctx,
                            ).textTheme.bodySmall?.copyWith(color: p.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Dizilişte komşu iki oyuncunun aynı kulüpte oynamış olması bir bağ kazandırır; '
                  'aynı dönemde oynamaları gerekmez. Bir kulüp en fazla ${c.clubLinkCap} bağ verir.',
                  style: Theme.of(
                    ctx,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 16),
                if (pairs.isEmpty)
                  MatchdayVipPanel(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Henüz bağ kurulmadı.',
                      style: Theme.of(
                        ctx,
                      ).textTheme.bodyMedium?.copyWith(color: p.muted),
                    ),
                  ),
                for (final pair in pairs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MatchdayVipPanel(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${pair.a} ↔ ${pair.b}',
                            style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final label in pair.clubs)
                                ManagerTag(
                                  label,
                                  active: !label.endsWith('(dolu)'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _resultBody(SquadResult r) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final notes = <String>[
      if (_rewarded && r.won && r.stars > 0)
        '${'★' * r.stars}${'☆' * (3 - r.stars)}'
            '${r.stars > 1 ? ' · Yıldız bonusu dahil' : ''}',
      if (r.assisted) 'Yardımlı · ${r.penalty} puan indirimi · Ayrı rekor',
      if (_rewarded)
        'Her günlük görevin ödülü bir kez alınır. Yeni görevler Türkiye saatiyle 00.00’da gelir.',
    ];
    final filledSlots = [
      for (final (i, player) in _controller!.state.slotPlayers.indexed)
        if (player != null) (code: widget.formation.slots[i].code, player: player),
    ];
    return ListView(
      key: const PageStorageKey<String>('squad-result-body'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        HubResultCard(
          tone: _rewarded
              ? (r.won ? HubResultTone.win : HubResultTone.neutral)
              : HubResultTone.good,
          icon: _rewarded && r.won
              ? Icons.emoji_events_outlined
              : Icons.fact_check_outlined,
          kicker: _rewarded ? 'GÜNLÜK GÖREV' : 'ANTRENMAN',
          title: _rewarded
              ? (r.won ? 'Görev tamamlandı!' : 'Bir sonraki kadroda.')
              : 'Kadro hazır.',
          subtitle: _rewarded
              ? (r.won
                    ? '+${r.reward} coin hesabına eklendi.'
                    : 'Hedefler tamamlanmadığı için bu denemede coin kazanılmadı.')
              : 'Antrenman rekorun kaydedildi. Coin için günlük görevlere katıl.',
          coins: _rewarded && r.won && r.reward > 0 ? r.reward : null,
          notes: notes,
        ),
        const SizedBox(height: 16),
        ManagerMetrics(
          values: [
            (label: 'Kadro puanı', value: '${r.score}'),
            (label: 'Bağ', value: '${r.links}'),
            (label: 'Ülke', value: '${r.countries}'),
            (label: 'Kullanılan kredi', value: '${r.cost}'),
            if (_walletCoins != null)
              (label: 'Coin bakiyesi', value: '$_walletCoins'),
          ],
        ),
        const PitchSectionTitle('Senin 11’in'),
        MatchdayVipPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            children: [
              for (var i = 0; i < filledSlots.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 14,
                    color: dark
                        ? Colors.white.withValues(alpha: 0.08)
                        : p.border,
                  ),
                Row(
                  children: [
                    ManagerTag(filledSlots[i].code, active: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        filledSlots[i].player.name,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
