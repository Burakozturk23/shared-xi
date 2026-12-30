import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_copy.dart';
import '../app/app_feedback.dart';
import '../app/app_preferences.dart';
import '../services/auth_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'matchday_promo_dialog.dart';
import 'stadium_backdrop.dart';

@immutable
class WhatsNewSlide {
  const WhatsNewSlide({
    required this.title,
    required this.badge,
    required this.description,
    required this.icon,
    required this.highlights,
    this.accentColor,
  });

  final String title;
  final String badge;
  final String description;
  final IconData icon;
  final List<String> highlights;
  final Color? accentColor;
}

/// First-launch feature highlight carousel introducing the Free Rewards Hub,
/// Match Piggy Bank, and Daily Wheel to Ortak Saha players.
class WhatsNewCarouselDialog extends StatefulWidget {
  const WhatsNewCarouselDialog({
    super.key,
    this.slides = defaultSlides,
  });

  static const int currentVersion = 1;

  static const List<WhatsNewSlide> defaultSlides = <WhatsNewSlide>[
    WhatsNewSlide(
      title: 'Ücretsiz Ödüller',
      badge: '4 ÖDÜL YOLU',
      description:
          'Ücretsiz Hediye kutusu, Maç Kumbarası, Günün Bonusu ve Günlük Çark artık tek merkezde.',
      icon: Icons.card_giftcard_rounded,
      highlights: ['Link Coin', 'İpuçları'],
      accentColor: Color(0xFFE5B94C),
    ),
    WhatsNewSlide(
      title: 'Maç Kumbarası',
      badge: '%50 EK BİRİKİM',
      description:
          'Maçlardan kazandığın Link Coin’in %50’si kumbarada birikir. Reklam izleyerek 2x katlayıp 100 Coin’e kadar alabilirsin.',
      icon: Icons.savings_rounded,
      highlights: ['Günde 50 Coin', '2x = 100 Coin'],
      accentColor: Color(0xFFC8FF3D),
    ),
    WhatsNewSlide(
      title: 'Günlük Çark',
      badge: 'GÜNDE 1 ÜCRETSİZ',
      description:
          'Her gün 1 kez ücretsiz çevir; +10 ile +100 arası Link Coin veya Temel ve Güçlü İpuçları kazan.',
      icon: Icons.casino_rounded,
      highlights: ['+100 Büyük Ödül', 'Temel & Güçlü İpucu'],
      accentColor: Color(0xFF33E6FF),
    ),
  ];

  final List<WhatsNewSlide> slides;

  /// Shows the carousel once per `currentVersion`. Returns `true` when the user
  /// taps the final CTA (`Ücretsiz Ödülleri Aç`).
  static Future<bool> maybeShow(
    BuildContext context, {
    AppPreferences? prefs,
    VoidCallback? onOpenFreeRewards,
  }) async {
    final resolvedPrefs = prefs ?? PreferencesScope.maybeOf(context);
    if (resolvedPrefs == null ||
        resolvedPrefs.whatsNewSeenVersion >= currentVersion) {
      return false;
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    try {
      await resolvedPrefs.markWhatsNewSeen(currentVersion);
    } catch (_) {
      return false;
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final openHub = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const WhatsNewCarouselDialog(),
    );
    if (openHub == true) {
      onOpenFreeRewards?.call();
      return true;
    }
    return false;
  }

  @override
  State<WhatsNewCarouselDialog> createState() => _WhatsNewCarouselDialogState();
}

class _WhatsNewCarouselDialogState extends State<WhatsNewCarouselDialog> {
  late final PageController _pageController = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _goToPage(int target) async {
    unawaited(AppFeedback.selection());
    final clamped = target.clamp(0, widget.slides.length - 1);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(clamped);
    } else {
      await _pageController.animateToPage(
        clamped,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _handleNext() async {
    final isLast = _index >= widget.slides.length - 1;
    if (isLast) {
      Navigator.of(context).pop(true);
      return;
    }
    await _goToPage(_index + 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final slides = identical(widget.slides, WhatsNewCarouselDialog.defaultSlides)
        ? <WhatsNewSlide>[
            WhatsNewSlide(
              title: appCopy(context, 'Ücretsiz Ödüller', 'Free Rewards'),
              badge: appCopy(context, '4 ÖDÜL YOLU', '4 REWARD PATHS'),
              description: appCopy(
                context,
                'Ücretsiz Hediye kutusu, Maç Kumbarası, Günün Bonusu ve Günlük Çark artık tek merkezde.',
                'Free Gift box, Match Piggy Bank, Daily Bonus and Daily Wheel are now in one hub.',
              ),
              icon: Icons.card_giftcard_rounded,
              highlights: [
                'Link Coin',
                appCopy(context, 'İpuçları', 'Hints'),
              ],
              accentColor: const Color(0xFFE5B94C),
            ),
            WhatsNewSlide(
              title: appCopy(context, 'Maç Kumbarası', 'Match Piggy Bank'),
              badge: appCopy(context, '%50 EK BİRİKİM', '50% BONUS BANK'),
              description: appCopy(
                context,
                'Maçlardan kazandığın Link Coin’in %50’si kumbarada birikir. Reklam izleyerek 2x katlayıp 100 Coin’e kadar alabilirsin.',
                '50% of the Link Coins you earn from matches collect here. Watch an ad to double up to 100 Coins.',
              ),
              icon: Icons.savings_rounded,
              highlights: [
                appCopy(context, 'Günde 50 Coin', '50 Coins / day'),
                '2x = 100 Coin',
              ],
              accentColor: const Color(0xFFC8FF3D),
            ),
            WhatsNewSlide(
              title: appCopy(context, 'Günlük Çark', 'Daily Wheel'),
              badge: appCopy(context, 'GÜNDE 1 ÜCRETSİZ', '1 FREE DAILY'),
              description: appCopy(
                context,
                'Her gün 1 kez ücretsiz çevir; +10 ile +100 arası Link Coin veya Temel ve Güçlü İpuçları kazan.',
                'Spin free once a day to win +10 to +100 Link Coins or Basic and Strong Hints.',
              ),
              icon: Icons.casino_rounded,
              highlights: [
                appCopy(context, '+100 Büyük Ödül', '+100 Jackpot'),
                appCopy(
                  context,
                  'Temel & Güçlü İpucu',
                  'Basic & Strong Hints',
                ),
              ],
              accentColor: const Color(0xFF33E6FF),
            ),
          ]
        : widget.slides;
    final current = slides[_index.clamp(0, slides.length - 1)];
    final isLast = _index >= slides.length - 1;
    final slideHeight = math.min(
      290.0,
      math.max(190.0, MediaQuery.sizeOf(context).height * 0.40),
    );

    return MatchdayPromoDialog(
      ribbonLabel: appCopy(context, 'YENİ', 'NEW'),
      heroIcon: Icons.auto_awesome_rounded,
      accentColor: current.accentColor ?? p.gold,
      showCloseButton: false,
      topTrailing: TextButton(
        key: const ValueKey('whats-new-skip'),
        style: TextButton.styleFrom(
          foregroundColor: p.muted,
          minimumSize: const Size(48, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(appCopy(context, 'Geç', 'Skip')),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < slides.length; i++)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _goToPage(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 6,
                    ),
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      width: i == _index ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: i == _index
                            ? p.gold
                            : p.muted.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          MatchdayActionButton(
            key: const ValueKey('whats-new-next'),
            label: isLast
                ? appCopy(context, 'Ücretsiz Ödülleri Aç', 'Open Free Rewards')
                : appCopy(context, 'Sonraki', 'Next'),
            trailingIcon: isLast
                ? Icons.card_giftcard_rounded
                : Icons.arrow_forward_rounded,
            onPressed: _handleNext,
          ),
          if (isLast && !AuthService.isGoogleAccount) ...[
            const SizedBox(height: 8),
            Text(
              appCopy(
                context,
                'Ödülleri inceleyebilir, toplamak için Google bağlayabilirsin.',
                'Preview rewards now; connect Google to claim them.',
              ),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ],
      ),
      child: SizedBox(
        height: slideHeight,
        child: PageView.builder(
          controller: _pageController,
          itemCount: slides.length,
          onPageChanged: (value) {
            if (mounted && _index != value) {
              setState(() => _index = value);
            }
          },
          itemBuilder: (context, index) {
            final slide = slides[index];
            final tone = _slideTone(context, slide.accentColor);
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          tone.withValues(alpha: dark ? 0.32 : 0.20),
                          tone.withValues(alpha: dark ? 0.10 : 0.06),
                        ],
                      ),
                      border: Border.all(
                        color: tone.withValues(alpha: dark ? 0.65 : 0.45),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(slide.icon, size: 34, color: tone),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: dark ? 0.18 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tone.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      slide.badge,
                      style: text.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: tone,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    slide.title,
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    slide.description,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                      color: p.muted,
                      height: 1.4,
                    ),
                  ),
                  if (slide.highlights.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final chip in slide.highlights)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: p.raised,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              chip,
                              style: text.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Color _slideTone(BuildContext context, Color? preferred) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) return preferred ?? p.gold;
    if (preferred == null) return p.gold;
    if (preferred.toARGB32() == const Color(0xFFC8FF3D).toARGB32()) {
      return p.limeInk;
    }
    if (preferred.toARGB32() == const Color(0xFF33E6FF).toARGB32()) {
      return p.accent;
    }
    return p.gold;
  }
}
