import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';

/// Explicit boundary for the 17B shell and the existing 17C game interiors.
/// Unnamed child routes inherit their entry route, including dialogs and setup
/// flows, so choosing light mode cannot put dark text on legacy dark canvases.
class LinkballRoute<T> extends MaterialPageRoute<T> {
  LinkballRoute({required super.builder, this.modern = true, super.settings});
  final bool modern;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final page = super.buildPage(context, animation, secondaryAnimation);
    return _RouteTunnelBackdrop(modern: modern, child: page);
  }
}

/// Private route-level VIP tunnel backdrop wrapped around every pushed
/// [LinkballRoute]. Kept distinct from [StadiumBackdrop] so screens that mount
/// their own [StadiumBackdrop] never duplicate its type in widget tests.
class _RouteTunnelBackdrop extends StatelessWidget {
  const _RouteTunnelBackdrop({required this.modern, required this.child});

  final bool modern;
  final Widget child;

  Widget _buildImage(PitchColors p, bool dark) {
    final fallbackGradient = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.stadiumTop, p.background, p.pitchTurf],
        ),
      ),
    );
    final skyboxFallback = Image.asset(
      kArenaJeSkyboxBgAsset,
      fit: BoxFit.cover,
      cacheWidth: 900,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => fallbackGradient,
    );
    return Image.asset(
      kArenaJeTunnelBgAsset,
      fit: BoxFit.cover,
      cacheWidth: 900,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => skyboxFallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final p = PitchColors.of(context);
    final imageOpacity = dark ? (modern ? 0.42 : 0.24) : 0.08;
    final scrimColors = dark
        ? (modern
              ? [
                  p.stadiumTop.withValues(alpha: 0.72),
                  p.background.withValues(alpha: 0.56),
                  p.pitchTurf.withValues(alpha: 0.76),
                ]
              : [
                  p.stadiumTop.withValues(alpha: 0.84),
                  p.background.withValues(alpha: 0.76),
                  p.pitchTurf.withValues(alpha: 0.88),
                ])
        : [
            p.stadiumTop.withValues(alpha: 0.90),
            p.background.withValues(alpha: 0.86),
            p.pitchTurf.withValues(alpha: 0.92),
          ];

    final routedTheme = theme.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: p.background),
                  Opacity(
                    opacity: imageOpacity,
                    child: _buildImage(p, dark),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.48, 1.0],
                        colors: scrimColors,
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.9, -0.95),
                        radius: 1.25,
                        colors: [
                          p.gold.withValues(
                            alpha: dark ? (modern ? 0.16 : 0.10) : 0.08,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.95, -0.9),
                        radius: 1.25,
                        colors: [
                          p.accent.withValues(
                            alpha: dark ? (modern ? 0.15 : 0.09) : 0.06,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Theme(data: routedTheme, child: child),
      ],
    );
  }
}

class RouteAppearanceObserver extends NavigatorObserver {
  final legacy = ValueNotifier<bool>(false);
  final List<(Route<dynamic>, bool)> _routes = [];
  bool _disposed = false;

  void _publish() {
    final value = _routes.isNotEmpty && _routes.last.$2;
    scheduleMicrotask(() {
      if (!_disposed) legacy.value = value;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final old = _routes.isNotEmpty && _routes.last.$2;
    _routes.add((route, route is LinkballRoute ? !route.modern : old));
    _publish();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.removeWhere((entry) => entry.$1 == route);
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.removeWhere((entry) => entry.$1 == route);
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = _routes.indexWhere((entry) => entry.$1 == oldRoute);
    if (index >= 0 && newRoute != null) {
      _routes[index] = (
        newRoute,
        newRoute is LinkballRoute ? !newRoute.modern : _routes[index].$2,
      );
    }
    _publish();
  }

  void dispose() {
    _disposed = true;
    legacy.dispose();
  }
}
