import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_copy.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/stadium_backdrop.dart';

/// Animated Matchday Stadium splash screen matching the "Ortak Saha: Maç Günü"
/// visual identity while respecting the STEP 08D.7Q.2 non-blocking startup path.
class MatchdaySplashPage extends StatefulWidget {
  const MatchdaySplashPage({
    super.key,
    required this.onReady,
    this.bootstrap,
    this.minDuration = const Duration(milliseconds: 1200),
    this.maxWait = const Duration(milliseconds: 2200),
    this.versionLabel = 'v1.0.1',
    this.tipIndex,
  });

  final VoidCallback onReady;
  final Future<void> Function()? bootstrap;
  final Duration minDuration;
  final Duration maxWait;
  final String versionLabel;
  final int? tipIndex;

  @override
  State<MatchdaySplashPage> createState() => _MatchdaySplashPageState();
}

class _MatchdaySplashPageState extends State<MatchdaySplashPage>
    with SingleTickerProviderStateMixin {
  static const _tips = <({String tr, String en})>[
    (
      tr: 'Grid modunda artık 50 efsane teknik direktör ve tam kariyer eşleşmesi seni bekliyor.',
      en: '50 iconic managers and complete career records now await you in Grid mode.',
    ),
    (
      tr: 'Günlük Maç Günü oyunları 0 enerji ile oynanır; her gün girerek serini katla.',
      en: 'Daily Matchday games cost 0 energy — check in every day to grow your streak.',
    ),
    (
      tr: 'Çinko 5×5 tahtasında hem satır hem sütun yakalayarak ekstra hamle bonusu açabilirsin.',
      en: 'In 5×5 Çinko, completing rows and columns together unlocks extra move bonuses.',
    ),
    (
      tr: 'Club Manager modunda kurduğun rüya kadroyu savun ve en yüksek reytinge ulaş.',
      en: 'Build and defend your dream squad in Club Manager to reach the highest rating.',
    ),
    (
      tr: '1v1 Arena Düello maçlarında seri galibiyetler seni Şampiyonlar Ligi potasına taşır.',
      en: 'Winning streaks in 1v1 Arena Duels propel you up into the Championship tier.',
    ),
  ];

  late final AnimationController _controller;
  bool _started = false;
  bool _completed = false;
  late final int _resolvedTipIndex;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 0.0);
    _resolvedTipIndex =
        (widget.tipIndex ?? (DateTime.now().millisecondsSinceEpoch ~/ 60000)) %
        _tips.length;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_startBoot(MediaQuery.disableAnimationsOf(context)));
    }
  }

  Future<void> _startBoot(bool disableAnimations) async {
    final bootFuture = widget.bootstrap == null
        ? Future<void>.value()
        : Future<void>.sync(widget.bootstrap!).catchError((_) {});
    final boundedBoot = widget.maxWait > Duration.zero
        ? bootFuture.timeout(widget.maxWait, onTimeout: () {})
        : bootFuture;

    if (disableAnimations || widget.minDuration <= Duration.zero) {
      _controller.value = 1.0;
      await boundedBoot;
      _completeOnce();
      return;
    }

    final barAnimation = _controller.animateTo(
      0.86,
      duration: widget.minDuration,
      curve: Curves.easeOutCubic,
    );

    await Future.wait([barAnimation.orCancel.catchError((_) {}), boundedBoot]);

    if (!mounted) return;
    await _controller
        .animateTo(
          1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        )
        .orCancel
        .catchError((_) {});

    _completeOnce();
  }

  void _completeOnce() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onReady();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tip = _tips[_resolvedTipIndex < 0 ? 0 : _resolvedTipIndex];

    return Scaffold(
      body: StadiumBackdrop(
        imageOpacity: 0.65,
        showPitchLines: true,
        tunnelVignette: true,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SizedBox(height: 8),
                            // Center Hero: Emblem Halo + LINKBALL Wordmark + Accent Bar
                            AnimatedBuilder(
                              animation: _controller,
                              builder: (context, child) {
                                final t = Curves.easeOutBack.transform(
                                  (_controller.value / 0.45).clamp(0.0, 1.0),
                                );
                                final scale = 0.92 + (0.08 * t);
                                return Transform.scale(
                                  scale: scale,
                                  child: child,
                                );
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _EmblemHalo(p: p, dark: dark),
                                  const SizedBox(height: 20),
                                  Text(
                                    'LINKBALL',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Satoshi',
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 3.0,
                                      height: 1.05,
                                      color: p.text,
                                      shadows: dark
                                          ? [
                                              Shadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.65,
                                                ),
                                                blurRadius: 16,
                                                offset: const Offset(0, 4),
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    width: 128,
                                    height: 2.5,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(2),
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.transparent,
                                          p.gold,
                                          PitchColors.lime,
                                          p.accent,
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    appCopy(
                                      context,
                                      'ORTAK SAHA · FUTBOL ARENASI',
                                      'SHARED PITCH · FOOTBALL ARENA',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 2.2,
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Bottom Boot Progress Card + Maç Notu Pill + Version
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedBuilder(
                                  animation: _controller,
                                  builder: (context, _) {
                                    final progress = _controller.value.clamp(
                                      0.0,
                                      1.0,
                                    );
                                    final percent = (progress * 100).round();
                                    final filledCount = (progress * 10)
                                        .ceil()
                                        .clamp(0, 10);
                                    return MatchdayGlassCard(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        14,
                                        16,
                                        16,
                                      ),
                                      borderRadius: 18,
                                      borderColor: p.gold.withValues(
                                        alpha: dark ? 0.45 : 0.35,
                                      ),
                                      glowColor: PitchColors.lime,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  appCopy(
                                                    context,
                                                    'SAHAYA ÇIKILIYOR...',
                                                    'ENTERING THE PITCH...',
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: 'Satoshi',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 1.4,
                                                    color: p.text,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '%$percent',
                                                style: TextStyle(
                                                  fontFamily: 'Satoshi',
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                  color: p.limeInk,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          _SegmentedProgressBar(
                                            filledCount: filledCount,
                                            p: p,
                                            dark: dark,
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 12),
                                MatchdayGlassCard(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  borderRadius: 16,
                                  borderColor: p.border,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: p.goldSoft,
                                          border: Border.all(
                                            color: p.gold.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.lightbulb_rounded,
                                          size: 18,
                                          color: p.gold,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              appCopy(
                                                context,
                                                'MAÇ NOTU',
                                                'MATCH NOTE',
                                              ),
                                              style: TextStyle(
                                                fontFamily: 'Satoshi',
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.5,
                                                color: p.gold,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              appCopy(context, tip.tr, tip.en),
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 12.5,
                                                height: 1.35,
                                                color: p.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    widget.versionLabel,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.muted.withValues(alpha: 0.72),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _EmblemHalo extends StatelessWidget {
  const _EmblemHalo({required this.p, required this.dark});

  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      height: 148,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            p.gold.withValues(alpha: dark ? 0.22 : 0.14),
            p.accent.withValues(alpha: dark ? 0.16 : 0.08),
            p.glass.withValues(alpha: dark ? 0.35 : 0.55),
          ],
          stops: const [0.35, 0.72, 1.0],
        ),
        border: Border.all(
          color: p.gold.withValues(alpha: dark ? 0.55 : 0.42),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: p.accent.withValues(alpha: dark ? 0.24 : 0.10),
            blurRadius: 24,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: p.gold.withValues(alpha: dark ? 0.18 : 0.08),
            blurRadius: 14,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const BrandMark(size: 112),
    );
  }
}

class _SegmentedProgressBar extends StatelessWidget {
  const _SegmentedProgressBar({
    required this.filledCount,
    required this.p,
    required this.dark,
  });

  final int filledCount;
  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List<Widget>.generate(10, (index) {
        final filled = index < filledCount;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index == 9 ? 0 : 4),
            child: Container(
              height: 11,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                gradient: filled
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      )
                    : null,
                color: filled ? null : p.raised,
                border: Border.all(
                  color: filled
                      ? Colors.white.withValues(alpha: dark ? 0.22 : 0.35)
                      : p.border,
                  width: 0.9,
                ),
                boxShadow: filled
                    ? [
                        BoxShadow(
                          color: PitchColors.lime.withValues(
                            alpha: dark ? 0.35 : 0.22,
                          ),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
        );
      }),
    );
  }
}
