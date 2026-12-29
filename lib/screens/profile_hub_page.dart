import 'dart:async';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../models/solo_profile_summary.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'app_settings_page.dart';
import 'arcade_page.dart';
import 'community_center_page.dart';
import 'player_profile_page.dart';
import 'progression_center_page.dart';
import 'sign_in_page.dart';
import 'store_page.dart';
import 'story_collections_page.dart';

class ProfileHubPage extends StatefulWidget {
  const ProfileHubPage({
    super.key,
    this.gateway = const LiveProfileHubGateway(),
    this.onLinkGoogle,
  });

  final ProfileHubGateway gateway;
  final VoidCallback? onLinkGoogle;

  @override
  State<ProfileHubPage> createState() => _ProfileHubPageState();
}

class _ProfileHubPageState extends State<ProfileHubPage> {
  GuestProgressSnapshot _guestProgress = const GuestProgressSnapshot();

  @override
  void initState() {
    super.initState();
    if (!widget.gateway.hasPersistentAccount) {
      unawaited(_loadGuestProgress());
    }
  }

  Future<void> _loadGuestProgress() async {
    try {
      final snap = await widget.gateway.loadGuestProgress();
      if (mounted) setState(() => _guestProgress = snap);
    } catch (_) {}
  }

  Future<void> _open(Widget page, {bool modern = false}) async {
    await Navigator.of(
      context,
    ).push(LinkballRoute(builder: (_) => page, modern: modern));
    if (mounted) {
      setState(() {});
      if (!widget.gateway.hasPersistentAccount) {
        unawaited(_loadGuestProgress());
      }
    }
  }

  void _protectAccount() {
    if (widget.onLinkGoogle != null) {
      widget.onLinkGoogle!.call();
      return;
    }
    unawaited(
      _open(const LinkballSignInPage(allowSkip: false), modern: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.gateway.hasPersistentAccount) {
      return const PlayerProfilePage(embedded: true);
    }
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final snap = _guestProgress;
    final amber = dark ? PitchColors.goldBright : p.gold;

    return ListView(
      key: const PageStorageKey('profile'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            key: const ValueKey('guest-progress-risk-card'),
            decoration: BoxDecoration(
              color: dark
                  ? PitchColors.vipGlassSurface.withValues(alpha: 0.84)
                  : p.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: amber.withValues(alpha: dark ? 0.55 : 0.45),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.34 : 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        amber.withValues(alpha: dark ? 0.82 : 0.58),
                        p.accent.withValues(alpha: dark ? 0.65 : 0.42),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: amber.withValues(
                                alpha: dark ? 0.16 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: amber.withValues(alpha: 0.42),
                              ),
                            ),
                            child: Icon(
                              Icons.shield_outlined,
                              color: amber,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'KONUK PROFİL · YEREL ÖZET',
                                  style: text.labelSmall?.copyWith(
                                    color: amber,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'İlerlemen risk altında',
                                  style: text.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Hesabını bağlamazsan uygulamayı sildiğinde veya cihaz değiştirdiğinde bu yerel ilerlemen ve rekorların kaybolur.',
                        style: text.bodySmall?.copyWith(
                          color: p.muted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _GuestRiskMetricsRow(snapshot: snap),
                      const SizedBox(height: 16),
                      MatchdayActionButton(
                        key: const ValueKey('guest-protect-account-cta'),
                        label: 'Google ile Hesabını Koru',
                        leadingIcon: Icons.verified_user_outlined,
                        topColor: const Color(0xFFD4FF52),
                        bottomColor: const Color(0xFF7DD612),
                        lipColor: const Color(0xFF4C9900),
                        lipHeight: 4.5,
                        onPressed: _protectAccount,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const HubSectionHeader('Profilin ve ilerlemen'),
        PitchRow(
          title: 'Burst Rekor Merkezi',
          icon: Icons.bolt_outlined,
          onTap: () => _open(
            const ArcadePage(mode: 'burst', recordsInitially: true),
            modern: true,
          ),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Profilim ve istatistikler',
          subtitle: 'Başarıların, avatarların ve maç geçmişin',
          icon: Icons.bar_chart_rounded,
          onTap: () => _open(const PlayerProfilePage(), modern: true),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Görevler ve ödüller',
          icon: Icons.task_alt_rounded,
          onTap: () => _open(const ProgressionCenterPage(), modern: true),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Hikâye koleksiyonlarım',
          subtitle: 'Damgaların, kartların ve maç hatıraların',
          icon: Icons.auto_stories_outlined,
          onTap: () => _open(const StoryCollectionsPage(), modern: true),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Mağaza',
          icon: Icons.storefront_outlined,
          onTap: () => _open(const StorePage(), modern: true),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Topluluk',
          icon: Icons.forum_outlined,
          onTap: () => _open(const CommunityCenterPage(), modern: true),
        ),
        const SizedBox(height: 16),
        PitchRow(
          title: 'Ayarlar',
          icon: Icons.settings_outlined,
          onTap: () => _open(const AppSettingsPage(), modern: true),
        ),
      ],
    );
  }
}

class _GuestRiskMetricsRow extends StatelessWidget {
  const _GuestRiskMetricsRow({required this.snapshot});

  final GuestProgressSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final s = snapshot.solo;
    final items = <(String, String, String, Widget?)>[
      (
        'KARİYER',
        '${s.completedJourneys} / ${s.totalJourneys}',
        'Tamamlanan',
        Icon(Icons.auto_stories_outlined, size: 14, color: p.accent),
      ),
      (
        'KADRO',
        '${s.completedSquadThemes}',
        'Kadro teması',
        Icon(Icons.grid_view_rounded, size: 14, color: p.accent),
      ),
      (
        'MENAJER',
        '${s.managerWins}',
        'Galibiyet',
        Icon(Icons.emoji_events_outlined, size: 14, color: p.accent),
      ),
    ];

    Widget tile((String, String, String, Widget?) item) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0E1820).withValues(alpha: 0.80) : p.raised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? Colors.white.withValues(alpha: 0.10) : p.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (item.$4 != null) ...[item.$4!, const SizedBox(width: 4)],
              Expanded(
                child: Text(
                  item.$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(
                    color: p.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            item.$2,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: p.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            item.$3,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      key: const ValueKey('guest-risk-metrics-row'),
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 290 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                tile(items[i]),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: tile(items[i])),
              ],
            ],
          ),
        );
      },
    );
  }
}
