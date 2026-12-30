import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../app/app_copy.dart';
import '../screens/sign_in_page.dart';
import '../theme/ortak_saha_theme.dart';
import 'pitch_ui.dart';
import 'stadium_backdrop.dart';

// The brand lime is decorative on light surfaces; use the darker secondary
// ink for readable labels and icons in light mode.
Color socialAccent(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.dark
      ? theme.colorScheme.primary
      : theme.colorScheme.secondary;
}

/// Shared, theme-aware vocabulary for the social and support screens.
class SocialHero extends StatelessWidget {
  const SocialHero({
    super.key,
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.message,
    this.footer,
  });
  final IconData icon;
  final String eyebrow, title, message;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = socialAccent(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: dark
            ? const Color(0xFF0E1B24).withValues(alpha: 0.88)
            : p.surface.withValues(alpha: 0.96),
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.46 : 0.30),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : accent).withValues(
              alpha: dark ? 0.36 : 0.08,
            ),
            blurRadius: 20,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -0.95),
                      radius: 1.25,
                      colors: [
                        accent.withValues(alpha: dark ? 0.20 : 0.10),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.35, 1.0],
                      colors: [
                        Colors.white.withValues(alpha: dark ? 0.08 : 0.35),
                        Colors.transparent,
                        Colors.black.withValues(alpha: dark ? 0.18 : 0.02),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1.6,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        PitchColors.goldBright.withValues(
                          alpha: dark ? 0.72 : 0.42,
                        ),
                        Colors.white.withValues(alpha: dark ? 0.50 : 0.55),
                        accent.withValues(alpha: dark ? 0.80 : 0.48),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: accent, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          eyebrow,
                          style: Theme.of(
                            context,
                          ).textTheme.labelLarge?.copyWith(color: accent),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  if (footer != null) ...[const SizedBox(height: 16), footer!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SocialStatus extends StatelessWidget {
  const SocialStatus(this.label, {super.key, this.complete = false});
  final String label;
  final bool complete;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = complete ? colors.onSurfaceVariant : socialAccent(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: dark
            ? Color.alphaBlend(
                color.withValues(alpha: 0.14),
                const Color(0xFF152530).withValues(alpha: 0.82),
              )
            : color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: dark ? 0.34 : 0.22),
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}

class SocialNotice extends StatelessWidget {
  const SocialNotice({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.actionLabel,
    this.onAction,
  });
  final String title, message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => PitchPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, size: 32, color: socialAccent(context)),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (onAction != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onAction,
            child: Text(
              actionLabel ?? appCopy(context, 'Tekrar dene', 'Retry'),
            ),
          ),
        ],
      ],
    ),
  );
}

class SocialAccountGate extends StatelessWidget {
  const SocialAccountGate({
    super.key,
    required this.onReturn,
    this.title,
    this.message,
  });
  final String? title, message;
  final VoidCallback onReturn;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      SocialHero(
        icon: Icons.groups_outlined,
        eyebrow: appCopy(context, 'LINKBALL PROFİLİN', 'YOUR LINKBALL PROFILE'),
        title: title ?? 'Profilini bağla,\narkadaşlarına katıl.',
        message:
            message ??
            'Arkadaşların, davetlerin ve güvenlik tercihlerin Google hesabına bağlı Linkball profilinde tutulur.',
      ),
      const SizedBox(height: 20),
      MatchdayActionButton(
        leadingIcon: Icons.login_rounded,
        label: appCopy(
          context,
          'Google hesabını bağla',
          'Connect Google account',
        ),
        onPressed: () async {
          await Navigator.of(context).push(
            LinkballRoute<void>(
              builder: (_) => const LinkballSignInPage(allowSkip: false),
            ),
          );
          if (context.mounted) onReturn();
        },
      ),
    ],
  );
}

String socialDate(int? milliseconds) {
  if (milliseconds == null || milliseconds <= 0) return 'Tarih bilgisi yok';
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year} · ${two(date.hour)}:${two(date.minute)}';
}
