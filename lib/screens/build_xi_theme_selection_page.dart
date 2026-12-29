import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../data/build_xi_formations.dart';
import '../models/squad_challenge.dart';
import '../services/profile_service.dart';
import '../services/squad_challenge_progress_service.dart';
import '../services/squad_challenge_service.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'build_xi_formation_selection_page.dart';
import 'build_xi_page.dart';
import 'premium_page.dart';
import 'sign_in_page.dart';
import 'store_page.dart';

class BuildXiThemeSelectionPage extends StatefulWidget {
  const BuildXiThemeSelectionPage({
    super.key,
    this.gateway,
    this.loadCatalog,
    this.drafts,
    this.progress,
    this.onSignIn,
    this.onPremium,
    this.onStore,
  });
  final SquadGateway? gateway;
  final SquadCatalogLoader? loadCatalog;
  final SquadDraftStore? drafts;
  final SquadChallengeProgressService? progress;
  final Future<void> Function(BuildContext)? onSignIn, onPremium, onStore;
  @override
  State<BuildXiThemeSelectionPage> createState() =>
      _BuildXiThemeSelectionPageState();
}

class _BuildXiThemeSelectionPageState extends State<BuildXiThemeSelectionPage>
    with SingleTickerProviderStateMixin {
  late final SquadGateway _gateway = widget.gateway ?? FirebaseSquadGateway();
  late final SquadDraftStore _drafts = widget.drafts ?? SquadDraftStore();
  late final SquadChallengeProgressService _progress =
      widget.progress ?? SquadChallengeProgressService.instance;
  late final TabController _tabs = TabController(length: 2, vsync: this);
  SquadCatalog? _catalog;
  SquadHub? _hub;
  Map<String, int> _records = {};
  final Map<String, String> _requests = {};
  bool _loading = true, _cloudLoading = false, _busy = false;
  String? _error, _cloudError;
  String _category = 'leagues';
  int _legacy = 0;

  @override
  void initState() {
    super.initState();
    if (widget.gateway == null) {
      WarmUp.functions(const ['startSquadChallenge', 'finishSquadChallenge']);
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _catalog = await (widget.loadCatalog ?? SquadCatalogService.load)();
      _records = await _progress.records();
      _legacy = await _progress.legacyCompletedThemes();
    } catch (e) {
      _error = managerError(e);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_catalog != null) await _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted || _cloudLoading) return;
    if (_gateway.userId == null) {
      setState(() {
        _hub = null;
        _cloudError = null;
      });
      return;
    }
    setState(() {
      _cloudLoading = true;
      _cloudError = null;
    });
    try {
      final hub = await _gateway.load(_catalog!.version);
      if (hub.version != _catalog!.version) {
        throw StateError('Görevler güncellendi. Uygulamanı güncelle.');
      }
      if (mounted) setState(() => _hub = hub);
    } catch (e) {
      if (mounted) setState(() => _cloudError = managerError(e));
    } finally {
      if (mounted) setState(() => _cloudLoading = false);
    }
  }

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onSignIn != null) {
        await widget.onSignIn!(context);
      } else {
        final ok = await Navigator.of(context).push<bool>(
          LinkballRoute(
            builder: (_) => const LinkballSignInPage(allowSkip: false),
          ),
        );
        if (ok == true) await ProfileService.ensureCanonicalProfile();
      }
      await _refresh();
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _premium() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onPremium != null) {
        await widget.onPremium!(context);
      } else {
        await Navigator.of(
          context,
        ).push(LinkballRoute<void>(builder: (_) => const PremiumPage()));
      }
      await _refresh();
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _store() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onStore != null) {
        await widget.onStore!(context);
      } else {
        await Navigator.of(
          context,
        ).push(LinkballRoute<void>(builder: (_) => const StorePage()));
      }
      await _refresh();
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(managerError(error))));
    }
  }

  Future<void> _openRun(SquadRun run) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      LinkballRoute<void>(
        builder: (_) => BuildXiPage(
          catalog: _catalog!,
          theme: _catalog!.themes[run.mission.themeId]!,
          formation: _catalog!.formations[run.mission.formationId]!,
          run: run,
          gateway: _gateway,
          ownerId: _gateway.userId!,
          drafts: _drafts,
          progress: _progress,
        ),
      ),
    );
  }

  Future<void> _start(SquadMission mission) async {
    if (_busy || _cloudLoading) return;
    setState(() => _busy = true);
    try {
      final active = _hub!.active;
      if (active == null && !_hub!.enabled) {
        throw StateError(
          'Günlük ödüllü görevler kapalı. Ücretsiz antrenman açık.',
        );
      }
      if (active != null) {
        if (active.mission.id != mission.id) {
          throw StateError('Önce açık görevine dön veya onu bırak.');
        }
        await _openRun(active);
      } else {
        var spend = false;
        int? quotedPrice;
        if (!_hub!.premium && _hub!.freeRemaining == 0) {
          if (_hub!.extraRemaining == 0) {
            throw StateError(
              'Bugünkü ek denemelerin bitti. Antrenman her zaman açık.',
            );
          }
          final price = _priceOf(mission, _hub!);
          if (_hub!.coins < price) {
            throw StateError(
              'Link Coin’in yetersiz. Yeni ücretsiz haklar 00.00’da gelir.',
            );
          }
          quotedPrice = price;
          spend =
              await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('$price Link Coinle ek deneme?'),
                  content: Text(
                    'Bu görevi başlatmak hesabından $price Link Coin düşürür. '
                    'Görevden çıkarsan aynı denemeye ücretsiz dönebilirsin.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Vazgeç'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text('$price Link Coin kullan'),
                    ),
                  ],
                ),
              ) ??
              false;
          if (!spend || !mounted) return;
        }
        final request = _requests.putIfAbsent(
          mission.id,
          () => _gateway.requestId(mission.day),
        );
        final response = await _gateway.start(
          _catalog!.version,
          mission.id,
          request,
          spendCoins: spend,
          expectedPriceCoins: spend ? quotedPrice : null,
        );
        _requests.remove(mission.id);
        if (!mounted) return;
        setState(() => _hub = response.hub);
        final run = response.run;
        if (run != null && run.status != 'abandoned') await _openRun(run);
      }
      await _refresh();
    } catch (e) {
      _toast(e);
      // A timed-out response may already have opened the run. Status recovers
      // it without charging again; retry keeps the same request id as well.
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _abandon() async {
    if (_busy || _hub?.active == null) return;
    final run = _hub!.active!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Açık deneme bırakılsın mı?'),
        content: const Text(
          'Bu deneme kapanır. Kullanılan hak veya Link Coin geri verilmez. '
          'Kadronu kaybedip yeni deneme açmak yerine mevcut kadronu düzenlemeye devam edebilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Devam et'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Denemeyi bırak'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final response = await _gateway.abandon(_catalog!.version, run.id);
      await _drafts.clear(_gateway.userId!, run.id);
      if (mounted) setState(() => _hub = response.hub);
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _practice(SquadTheme theme) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final formation = await Navigator.of(context).push<Formation>(
        LinkballRoute(
          builder: (_) =>
              BuildXiFormationSelectionPage(theme: theme, catalog: _catalog!),
        ),
      );
      if (formation != null && mounted) {
        await Navigator.of(context).push(
          LinkballRoute<void>(
            builder: (_) => BuildXiPage(
              catalog: _catalog!,
              theme: theme,
              formation: formation,
              progress: _progress,
            ),
          ),
        );
        final records = await _progress.records();
        if (mounted) setState(() => _records = records);
      }
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ManagerVipScaffold(
      variant: StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Squad Challenge'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight + 1.2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: p.accent,
                indicatorWeight: 2.5,
                labelColor: dark ? Colors.white : p.text,
                unselectedLabelColor: p.muted,
                labelStyle: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                dividerColor: Colors.transparent,
                tabs: const [
                  Tab(text: 'Günün görevleri'),
                  Tab(text: 'Antrenman'),
                ],
              ),
              const ManagerAppBarHairline(),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading || _error != null
            ? ManagerMessage(
                title: _error == null
                    ? 'Görev tahtası hazırlanıyor'
                    : 'Görev tahtası açılamadı',
                message: _error ?? 'Temalar ve oyuncular yükleniyor.',
                loading: _error == null,
                onRetry: _error == null ? null : _load,
              )
            : TabBarView(controller: _tabs, children: [_daily(), _training()]),
      ),
    );
  }

  Widget _daily() {
    final p = PitchColors.of(context);
    final hub = _hub;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        key: const PageStorageKey<String>('squad-daily-list'),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          HubHeroCard(
            accent: p.gold,
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ArenaJeEmblemBadge(
                  assetPath: kArenaJeModeSquadChallengeAsset,
                  size: 56,
                  accent: p.gold,
                  fallback: HubIconBox(
                    Icons.groups_rounded,
                    size: 52,
                    color: p.gold,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bilgini kadroya dönüştür.',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Her gün 3 görev. Hedefleri tamamla, Link Coinlerini koleksiyonunda kullan.',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_cloudLoading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: const LinearProgressIndicator(minHeight: 4),
            ),
            const SizedBox(height: 14),
          ],
          if (_gateway.userId == null) ...[
            MatchdayVipPanel(
              accentColor: p.accent,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Coinlerin hesabında kalsın.',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Günlük 3 ücretsiz deneme ve Link Coin görevleri için hesabını bağla. Antrenman için giriş gerekmez.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 14),
                  PitchAction(
                    label: 'Google ile bağlan',
                    busy: _busy,
                    onPressed: _signIn,
                  ),
                ],
              ),
            ),
          ] else if (_cloudError != null) ...[
            MatchdayVipPanel(
              accentColor: p.error,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_cloudError!),
                  const SizedBox(height: 12),
                  PitchAction(
                    label: 'Görevleri yeniden yükle',
                    onPressed: _cloudLoading ? null : _refresh,
                  ),
                ],
              ),
            ),
          ] else if (hub != null) ...[
            ManagerMetrics(
              values: [
                (label: 'Coin bakiyesi', value: '${hub.coins}'),
                (
                  label: 'Ücretsiz deneme',
                  value: hub.premium
                      ? 'Sınırsız'
                      : '${hub.freeRemaining}/${hub.freeTotal}',
                ),
                (
                  label: 'Görev ödülleri',
                  value:
                      '${hub.missions.where((m) => m.completed).fold<int>(0, (n, m) => n + m.reward)}/${hub.dailyMaxCoins}',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Görevler ve ücretsiz haklar Türkiye saatiyle 00.00’da yenilenir. Her görevin Link Coin ödülü bir kez alınır.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
            if (hub.active != null) ...[
              const SizedBox(height: 16),
              MatchdayVipPanel(
                accentColor: p.accent,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        HubIconBox(
                          Icons.play_circle_outline_rounded,
                          color: p.accent,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Yarım kalan kadron',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _catalog!
                                    .themes[hub.active!.mission.themeId]!
                                    .name,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: p.accent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    PitchAction(
                      label: 'Göreve devam et · Ücretsiz',
                      onPressed: _busy
                          ? null
                          : () => _start(hub.active!.mission),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _abandon,
                      child: const Text('Bu denemeyi bırak'),
                    ),
                  ],
                ),
              ),
            ],
            const PitchSectionTitle('Bugünün hedefleri'),
            for (final m in hub.missions) ...[
              _missionCard(m, hub),
              const SizedBox(height: 12),
            ],
            if (!hub.premium) ...[
              MatchdayVipPanel(
                accentColor: PitchColors.goldBright,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Daha fazla denemek ister misin?',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ücretsiz haklardan sonra görev ödülünün yarısı kadar Link Coinle ek deneme açabilirsin. '
                      'Bugün ${hub.extraRemaining} ek deneme kaldı. Premium ile deneme sınırı kalkar.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Günlük Link Coin ödülü sınırı ve kadro koşulları herkes için aynıdır.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 12),
                    PitchAction(
                      label: 'Premium avantajını incele',
                      secondary: true,
                      neutral: true,
                      onPressed: _busy ? null : _premium,
                    ),
                  ],
                ),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: ManagerTag(
                  'Premium · Sınırsız deneme',
                  active: true,
                  color: PitchColors.goldBright,
                ),
              ),
            const SizedBox(height: 14),
            MatchdayVipPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: _busy ? null : _store,
              child: Row(
                children: [
                  HubIconBox(
                    Icons.storefront_outlined,
                    color: PitchColors.goldBright,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Coin mağazası',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Kazandığın Link Coinlerle avatar koleksiyonunu büyüt',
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
          const SizedBox(height: 16),
          PitchAction(
            label: 'Ücretsiz antrenmana geç',
            secondary: true,
            neutral: true,
            onPressed: () => _tabs.animateTo(1),
          ),
          const SizedBox(height: 10),
          Text(
            'Antrenmanda tüm temalar açık. İnternet, Link Coin veya deneme hakkı gerekmez.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }

  /// Extra attempt price of this mission (older servers: one hub price).
  int _priceOf(SquadMission m, SquadHub hub) =>
      m.extraPrice > 0 ? m.extraPrice : hub.extraPrice;

  Widget _missionCard(SquadMission m, SquadHub hub) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final theme = _catalog!.themes[m.themeId]!;
    final price = _priceOf(m, hub);
    final blocked =
        !hub.premium &&
        hub.freeRemaining == 0 &&
        (hub.extraRemaining == 0 || hub.coins < price);
    final activeHere = hub.active?.mission.id == m.id;
    final label = m.completed
        ? 'Tamamlandı · Antrenman yap'
        : activeHere
        ? 'Kadroya dön'
        : hub.premium
        ? 'Göreve başla · Premium'
        : hub.freeRemaining > 0
        ? 'Başla · 1 ücretsiz deneme'
        : blocked
        ? 'Yeni haklar 00.00’da'
        : 'Başla · $price Link Coin';
    final cardAccent = m.completed
        ? p.success
        : activeHere
        ? p.accent
        : PitchColors.goldBright;
    return MatchdayVipPanel(
      accentColor: cardAccent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ManagerTag(m.label),
              ManagerTag(
                m.completed ? 'Ödül alındı' : '+${m.reward} Link Coin',
                active: true,
                color: m.completed ? p.success : PitchColors.goldBright,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            theme.name,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            theme.description,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ManagerTag(m.formationId),
              ManagerTag('${m.budget} kredi'),
              ManagerTag(
                m.maxLinks > 0
                    ? '${m.links}/${m.maxLinks} bağ'
                    : '${m.links} bağ',
              ),
              ManagerTag('${m.countries} ülke'),
            ],
          ),
          if (m.twoStar > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: amber.withValues(alpha: dark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: amber.withValues(alpha: dark ? 0.34 : 0.24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '★★ ${m.twoStar} bağ · +${m.starBonus[2] ?? 0} coin   '
                    '★★★ ${m.threeStar} bağ · +${m.starBonus[3] ?? 0} coin',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: amber,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Her kulüp en fazla ${m.clubLinkCap} bağ verir.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          PitchAction(
            label: label,
            icon: m.completed
                ? Icons.check_rounded
                : Icons.arrow_forward_rounded,
            onPressed:
                _busy ||
                    _cloudLoading ||
                    (!m.completed && !activeHere && blocked)
                ? null
                : m.completed
                ? () => _practice(theme)
                : () => _start(m),
          ),
        ],
      ),
    );
  }

  IconData _categoryIcon(String category) => switch (category) {
    'leagues' => Icons.emoji_events_outlined,
    'regions' => Icons.public_rounded,
    'rivalries' => Icons.local_fire_department_outlined,
    _ => Icons.auto_awesome_outlined,
  };

  Color _categoryColor(String category, PitchColors p) => switch (category) {
    'leagues' => p.accent,
    'regions' => p.success,
    'rivalries' => hubAmber(context),
    _ => PitchColors.goldBright,
  };

  Widget _training() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      key: const PageStorageKey<String>('squad-practice-list'),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        MatchdayVipPanel(
          accentColor: p.accent,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kendi 11’ini keşfet.',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '32 tema, 7 diziliş. İstediğin kadar dene; en iyi kadro puanın burada kalsın. Antrenman Link Coin kazandırmaz.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
              if (_legacy > 0) ...[
                const SizedBox(height: 10),
                Text(
                  'Önceki ilerlemen korundu: $_legacy temada başarın vardı. Artık tüm temalar antrenmana açık.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.accent),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, label) in const [
              ('leagues', 'Ligler'),
              ('regions', 'Bölgeler'),
              ('rivalries', 'Derbiler'),
              ('special', 'Özel'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _category == id,
                showCheckmark: false,
                backgroundColor: dark
                    ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                    : p.surface,
                selectedColor: p.accent.withValues(alpha: dark ? 0.24 : 0.16),
                side: BorderSide(
                  color: _category == id
                      ? p.accent.withValues(alpha: dark ? 0.85 : 0.72)
                      : (dark
                            ? Colors.white.withValues(alpha: 0.14)
                            : p.border),
                  width: _category == id ? 1.4 : 1.0,
                ),
                labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: _category == id
                      ? (dark ? Colors.white : p.accent)
                      : p.text,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (_) => setState(() => _category = id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final t in _catalog!.themes.values.where(
          (t) => t.category == _category,
        ))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _themeRow(t),
          ),
      ],
    );
  }

  Widget _themeRow(SquadTheme t) {
    final p = PitchColors.of(context);
    final record = _records[t.id];
    final tone = _categoryColor(t.category, p);
    return MatchdayVipPanel(
      accentColor: record != null ? PitchColors.goldBright : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      onTap: _busy ? null : () => _practice(t),
      child: Row(
        children: [
          HubIconBox(_categoryIcon(t.category), color: tone, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  t.description,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                if (record != null) ...[
                  const SizedBox(height: 7),
                  ManagerTag(
                    'Rekor: $record puan',
                    active: true,
                    color: PitchColors.goldBright,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
    );
  }
}
