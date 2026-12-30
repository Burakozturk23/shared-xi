import 'package:flutter/material.dart';

import '../app/app_copy.dart';
import '../app/app_preferences.dart';
import '../services/auth_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onComplete});
  final VoidCallback onComplete;
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pages = PageController();
  int _step = 0;
  bool _saving = false;
  static const _titles = [
    (tr: 'İki kulüp.\nTek bağlantı.', en: 'Two clubs.\nOne link.'),
    (tr: 'Her gün\nyeni bir meydan okuma.', en: 'A fresh challenge\nevery single day.'),
    (tr: 'Bağlantıyı\nsen seç.', en: 'Pick the link\nyou want.'),
    (tr: 'Futbolu bildiğin\ngibi oyna.', en: 'Play football\nyour way.'),
  ];
  static const _bodies = [
    (
      tr: 'Her iki kulüpte de forma giymiş futbolcuyu bul. Bağlantıyı tamamla.',
      en: 'Find a player who represented both clubs. Complete the link.',
    ),
    (
      tr: 'Günün eşleşmelerini çöz. Futbol bilgini her gün oyuna taşı.',
      en: 'Solve daily matchups and bring your football knowledge to the pitch.',
    ),
    (
      tr: 'İki kulüp veya bir kulüp ve ülke seç. Merak ettiğin ortak futbolcuları keşfet.',
      en: 'Pick two clubs or a club and a country. Discover shared players.',
    ),
    (
      tr: 'Bulmacaları çöz, kelimeleri bul, kendi kadronu kur. Hepsi Modlar’da.',
      en: 'Solve puzzles, find words, and build your squad. All in Modes.',
    ),
  ];
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(step);
    } else {
      _pages.animateToPage(
        step,
        duration: const Duration(milliseconds: 190),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await PreferencesScope.of(context).finishOnboarding();
      if (mounted) widget.onComplete();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              appCopy(
                context,
                'Tercihin kaydedilemedi. Tekrar deneyebilirsin.',
                'Could not save your preference. Please try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _step == 0 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving && _step > 0) _go(_step - 1);
      },
      child: StadiumBackdrop(
        variant: StadiumBackdropVariant.hub,
        imageOpacity: 0.35,
        showPitchLines: false,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
                  child: Row(
                    children: [
                      const Expanded(child: BrandWordmark()),
                      TextButton(
                        onPressed: _saving ? null : _finish,
                        child: Text(appCopy(context, 'Atla', 'Skip')),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: 4,
                    onPageChanged: (index) => setState(() => _step = index),
                    itemBuilder: (context, index) => SingleChildScrollView(
                      key: ValueKey('onboarding-$index'),
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            appCopy(
                              context,
                              'FUTBOLUN ORTAK NOKTASI',
                              'WHERE FOOTBALL CONNECTS',
                            ),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: dark ? PitchColors.goldBright : p.gold,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                ),
                          ),
                          const SizedBox(height: 18),
                          _Illustration(step: index),
                          const SizedBox(height: 28),
                          Semantics(
                            header: true,
                            child: Text(
                              appCopy(
                                context,
                                _titles[index].tr,
                                _titles[index].en,
                              ),
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            appCopy(
                              context,
                              _bodies[index].tr,
                              _bodies[index].en,
                            ),
                            style: Theme.of(
                              context,
                            ).textTheme.bodyLarge?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: _step > 0
                            ? IconButton(
                                tooltip: appCopy(
                                  context,
                                  'Önceki adım',
                                  'Previous step',
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => _go(_step - 1),
                                icon: const Icon(Icons.arrow_back_rounded),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Semantics(
                          label: appCopy(
                            context,
                            'Tanıtım adımı',
                            'Onboarding step',
                          ),
                          value: '${_step + 1} / 4',
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < 4; i++)
                                AnimatedContainer(
                                  duration: disableAnim
                                      ? Duration.zero
                                      : const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  width: i == _step ? 24 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    gradient: i == _step
                                        ? const LinearGradient(
                                            colors: [
                                              PitchColors.goldBright,
                                              PitchColors.lime,
                                            ],
                                          )
                                        : null,
                                    color: i == _step
                                        ? null
                                        : (dark
                                              ? Colors.white.withValues(
                                                  alpha: 0.20,
                                                )
                                              : p.border),
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: i == _step
                                        ? [
                                            BoxShadow(
                                              color: PitchColors.lime
                                                  .withValues(
                                                    alpha: dark ? 0.45 : 0.22,
                                                  ),
                                              blurRadius: 8,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MatchdayActionButton(
                        label: _step == 3
                            ? appCopy(context, 'Başlayalım', "Let's go")
                            : appCopy(context, 'Devam', 'Continue'),
                        trailingIcon: Icons.arrow_forward_rounded,
                        busy: _saving,
                        topColor: const Color(0xFFD4FF52),
                        bottomColor: const Color(0xFF7DD612),
                        lipColor: const Color(0xFF4C9900),
                        lipHeight: 4.5,
                        onPressed: _step == 3 ? _finish : () => _go(_step + 1),
                      ),
                      if (!AuthService.isGoogleAccount) ...[
                        const SizedBox(height: 14),
                        Text(
                          appCopy(
                            context,
                            'Hesabını daha sonra bağlayabilirsin.',
                            'You can link your account later.',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration({required this.step});
  final int step;

  Widget _showcaseCard(BuildContext context, {required Widget child}) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: BoxDecoration(
          color: dark
              ? PitchColors.vipGlassSurface.withValues(alpha: 0.84)
              : p.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: dark ? Colors.white.withValues(alpha: 0.13) : p.border,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.36 : 0.08),
              blurRadius: 18,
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
                    PitchColors.goldBright.withValues(
                      alpha: dark ? 0.80 : 0.52,
                    ),
                    PitchColors.lime.withValues(alpha: dark ? 0.78 : 0.48),
                    p.accent.withValues(alpha: dark ? 0.75 : 0.48),
                  ],
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.all(16), child: child),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (step == 3) {
      return _showcaseCard(
        context,
        child: Column(
          children: [
            for (final (icon, title, caption) in [
              (
                Icons.search_rounded,
                appCopy(context, 'Bilmeceyi çöz', 'Solve the puzzle'),
                'Gizemli Futbolcu · Kadro Kasası',
              ),
              (
                Icons.text_fields_rounded,
                appCopy(context, 'Kelimelerle oyna', 'Play with words'),
                'Futbol Lingo · Passaparola',
              ),
              (
                Icons.groups_outlined,
                appCopy(context, 'Kendi takımını kur', 'Build your squad'),
                'Squad Challenge · Club Manager',
              ),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Container(
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF0E1820).withValues(alpha: 0.82)
                        : p.raised,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.08)
                          : p.border,
                    ),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(icon, color: p.accent, size: 26),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              caption,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return _showcaseCard(
      context,
      child: Column(
        children: [
          if (step == 1) ...[
            Row(
              children: [
                Icon(Icons.calendar_today_outlined, color: p.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    appCopy(context, 'Günün Maçları', 'Daily Matches'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          if (step == 2) ...[
            Text(
              appCopy(context, 'Kulüp + Ülke', 'Club + Country'),
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: p.accent),
            ),
            const SizedBox(height: 20),
          ],
          PitchField(
            height: 176,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _Badge(step == 2 ? 'barcelona' : 'arsenal'),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: p.tint,
                  child: Text(
                    step == 1 ? '?' : 'TH',
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: p.accent),
                  ),
                ),
                step == 2
                    ? Semantics(
                        label: appCopy(context, 'Fransa', 'France'),
                        child: const Text(
                          '🇫🇷',
                          style: TextStyle(fontSize: 40),
                        ),
                      )
                    : const _Badge('barcelona'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            step == 1
                ? appCopy(
                    context,
                    'Her gün yeni bir ortak oyuncu.',
                    'A new shared player every day.',
                  )
                : 'Thierry Henry',
            textAlign: TextAlign.center,
            style: step == 1
                ? Theme.of(context).textTheme.bodyMedium
                : Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            step == 2
                ? appCopy(
                    context,
                    'Barcelona · Fransa',
                    'Barcelona · France',
                  )
                : 'Arsenal · Barcelona',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/onboarding_$name.png',
    semanticLabel: name == 'arsenal' ? 'Arsenal' : 'Barcelona',
    width: 48,
    height: 56,
    fit: BoxFit.contain,
  );
}
