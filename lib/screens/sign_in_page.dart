import 'package:flutter/material.dart';

import '../app/app_copy.dart';
import '../services/auth_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/stadium_backdrop.dart';

class LinkballSignInPage extends StatefulWidget {
  final bool allowSkip;

  const LinkballSignInPage({super.key, this.allowSkip = true});

  @override
  State<LinkballSignInPage> createState() => _LinkballSignInPageState();
}

class _LinkballSignInPageState extends State<LinkballSignInPage> {
  bool _busy = false;
  String? _step;
  String? _error;
  String c(String tr, String en) => appCopy(context, tr, en);

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _step = '1/6';
      _error = null;
    });

    try {
      final result = await AuthService.signInWithGoogle(
        onStep: (step) {
          if (!mounted) return;
          setState(() => _step = step);
        },
      );
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _busy = false;
          _step = null;
        });
        return;
      }

      if (result.switchedToExistingGoogleAccount) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              c(
                'Mevcut Linkball hesabın açıldı. Bu cihazda misafir olarak oynadıkların ona eklenmedi.',
                'Your existing Linkball account is open. Guest play on this device was not added to it.',
              ),
            ),
          ),
        );
      } else if (result.linkedAnonymousAccount) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              c(
                'Misafir hesabın Google hesabına bağlandı. Mevcut Linkball kimliğin korundu.',
                'Your guest account is now linked to Google. Your Linkball identity was preserved.',
              ),
            ),
          ),
        );
      }

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _step = null;
        _error = AuthService.describeGoogleSignInError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = AuthService.isGoogleAccount;
    final colors = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final amber = dark ? PitchColors.goldBright : colors.gold;
    final glassFill = dark
        ? const Color(0xFF131F26).withValues(alpha: 0.84)
        : colors.surface.withValues(alpha: 0.94);

    return StadiumBackdrop(
      variant: StadiumBackdropVariant.arena,
      imageOpacity: 0.95,
      showPitchLines: false,
      tunnelVignette: false,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark
              ? const Color(0xFF071017).withValues(alpha: 0.42)
              : Colors.transparent,
        ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(c('Linkball hesabı', 'Linkball account')),
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 22).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Compact VIP smoky glass hero card with 3D gold crest.
                              ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: glassFill,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: amber.withValues(
                                        alpha: dark ? 0.42 : 0.34,
                                      ),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: dark ? 0.36 : 0.08,
                                        ),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        height: 2,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              amber.withValues(
                                                alpha: dark ? 0.85 : 0.55,
                                              ),
                                              colors.accent.withValues(
                                                alpha: dark ? 0.80 : 0.50,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          14,
                                          16,
                                          14,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 56,
                                              height: 56,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: RadialGradient(
                                                  colors: [
                                                    amber.withValues(
                                                      alpha: dark ? 0.34 : 0.22,
                                                    ),
                                                    Colors.transparent,
                                                  ],
                                                ),
                                              ),
                                              alignment: Alignment.center,
                                              child: Image.asset(
                                                kArenaJeHudCrestAsset,
                                                width: 50,
                                                height: 50,
                                                cacheWidth: 128,
                                                fit: BoxFit.contain,
                                                gaplessPlayback: true,
                                                filterQuality:
                                                    FilterQuality.medium,
                                                errorBuilder: (_, _, _) =>
                                                    Container(
                                                      width: 46,
                                                      height: 46,
                                                      decoration: BoxDecoration(
                                                        color: amber.withValues(
                                                          alpha: 0.16,
                                                        ),
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: amber
                                                              .withValues(
                                                                alpha: 0.55,
                                                              ),
                                                        ),
                                                      ),
                                                      child: Icon(
                                                        Icons.shield_rounded,
                                                        color: amber,
                                                        size: 26,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    connected
                                                        ? c(
                                                            'HESABIN BAĞLI',
                                                            'ACCOUNT CONNECTED',
                                                          )
                                                        : c(
                                                            'LINKBALL PROFİLİN',
                                                            'YOUR LINKBALL PROFILE',
                                                          ),
                                                    style: text.labelSmall
                                                        ?.copyWith(
                                                          color: amber,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          letterSpacing: 0.9,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    connected
                                                        ? c(
                                                            'Her zaman sahada.',
                                                            'Always in the game.',
                                                          )
                                                        : c(
                                                            'Sahada iz bırak.',
                                                            'Leave your mark.',
                                                          ),
                                                    style: text.titleLarge
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w900,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    connected
                                                        ? c(
                                                            'Online oyunlara ve kalıcı profiline bu hesapla erişebilirsin.',
                                                            'Access online games and your persistent profile with this account.',
                                                          )
                                                        : c(
                                                            'Google hesabını bağla; arkadaşlarınla oyna, profilini yanında taşı.',
                                                            'Connect Google to play with friends and take your profile with you.',
                                                          ),
                                                    style: text.bodySmall
                                                        ?.copyWith(
                                                          color: colors.muted,
                                                          height: 1.32,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              // Single compact smoky glass panel with 3 benefits.
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: glassFill,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: dark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : colors.border,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: dark ? 0.28 : 0.05,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    _Benefit(
                                      icon: Icons.emoji_events_outlined,
                                      title: c(
                                        'Rekabette yerini al',
                                        'Join the competition',
                                      ),
                                      detail: c(
                                        'Kupaların ve sıralaman tek profilde.',
                                        'Your trophies and ranking in one profile.',
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: dark
                                            ? Colors.white.withValues(
                                                alpha: 0.10,
                                              )
                                            : colors.border,
                                      ),
                                    ),
                                    _Benefit(
                                      icon: Icons.groups_2_outlined,
                                      title: c(
                                        'Arkadaşlarınla sahaya çık',
                                        'Play with friends',
                                      ),
                                      detail: c(
                                        'Arkadaş ekle, online oyunlara katıl.',
                                        'Add friends and join online games.',
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: dark
                                            ? Colors.white.withValues(
                                                alpha: 0.10,
                                              )
                                            : colors.border,
                                      ),
                                    ),
                                    _Benefit(
                                      icon: Icons.cloud_done_outlined,
                                      title: c(
                                        'Profilin seninle gelsin',
                                        'Take your profile with you',
                                      ),
                                      detail: c(
                                        'Yeni cihazında hesabına yeniden eriş.',
                                        'Access your account on your next device.',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Semantics(
                                  liveRegion: true,
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.errorContainer,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onErrorContainer,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              if (!connected && AuthService.isGuest) ...[
                                const SizedBox(height: 12),
                                // A Google account that already exists elsewhere opens as it is;
                                // say so before the player chooses, not only afterwards.
                                Container(
                                  key: const ValueKey('sign-in-merge-note'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? const Color(
                                            0xFF131F26,
                                          ).withValues(alpha: 0.86)
                                        : colors.tint,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: colors.accent.withValues(
                                        alpha: dark ? 0.45 : 0.35,
                                      ),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        amber.withValues(
                                          alpha: dark ? 0.14 : 0.08,
                                        ),
                                        colors.accent.withValues(
                                          alpha: dark ? 0.10 : 0.06,
                                        ),
                                      ],
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 17,
                                        color: amber,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          c(
                                            'Yeni bir Google hesabıyla bağlarsan bu cihazdaki misafir ilerlemen korunur. '
                                                'Daha önce başka bir cihazda kullandığın bir hesabı seçersen o hesap açılır; '
                                                'bu cihazdaki misafir ilerlemesi ona eklenmez.',
                                            'Link a new Google account and your guest progress here is kept. Pick an account you used '
                                                'on another device and that account opens; guest progress here is not added to it.',
                                          ),
                                          style: text.bodySmall?.copyWith(
                                            height: 1.32,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!connected) ...[
                                  MatchdayActionButton(
                                    label: _busy
                                        ? (_step != null
                                              ? c(
                                                  'Bağlanıyor ($_step)…',
                                                  'Connecting ($_step)…',
                                                )
                                              : c(
                                                  'Bağlanıyor…',
                                                  'Connecting…',
                                                ))
                                        : c(
                                            'Google ile devam et',
                                            'Continue with Google',
                                          ),
                                    leadingIcon: Icons.login_rounded,
                                    busy: _busy,
                                    topColor: const Color(0xFFD4FF52),
                                    bottomColor: const Color(0xFF7DD612),
                                    lipColor: const Color(0xFF4C9900),
                                    lipHeight: 4.5,
                                    onPressed: _busy ? null : _signIn,
                                  ),
                                  if (widget.allowSkip) ...[
                                    const SizedBox(height: 6),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => Navigator.pop(context, false),
                                      child: Text(
                                        c('Şimdilik atla', 'Skip for now'),
                                      ),
                                    ),
                                  ],
                                ] else
                                  MatchdayActionButton(
                                    label: c('Devam et', 'Continue'),
                                    leadingIcon:
                                        Icons.check_circle_outline_rounded,
                                    topColor: const Color(0xFFD4FF52),
                                    bottomColor: const Color(0xFF7DD612),
                                    lipColor: const Color(0xFF4C9900),
                                    lipHeight: 4.5,
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                  ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.shield_outlined,
                                      size: 16,
                                      color: colors.muted,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        c(
                                          'Oyuncular seni takma adınla görür. Google e-posta adresin ve fotoğrafın paylaşılmaz.',
                                          'Players see your nickname. Your Google email and photo are not shared with them.',
                                        ),
                                        style: text.bodySmall?.copyWith(
                                          color: colors.muted,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title, detail;
  @override
  Widget build(BuildContext context) {
    final colors = PitchColors.of(context);
    final hideIcon =
        MediaQuery.sizeOf(context).width < 360 &&
        MediaQuery.textScalerOf(context).scale(16) > 22;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hideIcon) ...[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.tint,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: colors.accent, size: 20),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
