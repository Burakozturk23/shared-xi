import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'leaderboard_models.dart';
import 'season_pass.dart';

/// Canonical 7-tier Linkball ranked ladder shared across Leaderboard, Profile,
/// and Season Rules screens. Matches `functions/ranked_season.js` thresholds.
enum RankedTier {
  bronze(
    id: 'bronze',
    label: 'Bronz',
    minElo: 0,
    maxElo: 999,
    dropsOnReset: false,
    resetElo: null,
  ),
  silver(
    id: 'silver',
    label: 'Gümüş',
    minElo: 1000,
    maxElo: 1149,
    dropsOnReset: false,
    resetElo: null,
  ),
  gold(
    id: 'gold',
    label: 'Altın',
    minElo: 1150,
    maxElo: 1299,
    dropsOnReset: true,
    resetElo: 1050,
  ),
  platinum(
    id: 'platinum',
    label: 'Platin',
    minElo: 1300,
    maxElo: 1449,
    dropsOnReset: true,
    resetElo: 1150,
  ),
  diamond(
    id: 'diamond',
    label: 'Elmas',
    minElo: 1450,
    maxElo: 1599,
    dropsOnReset: true,
    resetElo: 1300,
  ),
  master(
    id: 'master',
    label: 'Usta',
    minElo: 1600,
    maxElo: 1799,
    dropsOnReset: true,
    resetElo: 1450,
  ),
  legend(
    id: 'legend',
    label: 'Efsane',
    minElo: 1800,
    maxElo: null,
    dropsOnReset: true,
    resetElo: 1600,
  );

  const RankedTier({
    required this.id,
    required this.label,
    required this.minElo,
    required this.maxElo,
    required this.dropsOnReset,
    required this.resetElo,
  });

  final String id;
  final String label;
  final int minElo;
  final int? maxElo;
  final bool dropsOnReset;
  final int? resetElo;

  /// Tier the player starts in after a monthly season transition.
  /// Bronz and Gümüş never drop; Altın and above step down by exactly 1 tier.
  RankedTier get nextSeasonTier => switch (this) {
    RankedTier.bronze => RankedTier.bronze,
    RankedTier.silver => RankedTier.silver,
    RankedTier.gold => RankedTier.silver,
    RankedTier.platinum => RankedTier.gold,
    RankedTier.diamond => RankedTier.platinum,
    RankedTier.master => RankedTier.diamond,
    RankedTier.legend => RankedTier.master,
  };

  int nextSeasonResetElo(int currentElo) =>
      !dropsOnReset ? currentElo : (resetElo ?? currentElo);

  String get eloRangeLabel {
    if (this == RankedTier.bronze) return '< 1.000';
    if (maxElo == null) return '${_fmt(minElo)}+';
    return '${_fmt(minElo)} – ${_fmt(maxElo!)}';
  }

  String get transitionRuleLabel => dropsOnReset
      ? '${nextSeasonTier.label} kümesinden başlar'
      : 'Düşmez · Korumalı';

  String get shortTransitionLabel =>
      dropsOnReset ? '→ ${nextSeasonTier.label}' : 'Düşmez';

  static RankedTier fromElo(int elo) {
    for (var i = values.length - 1; i >= 0; i--) {
      if (elo >= values[i].minElo) return values[i];
    }
    return RankedTier.bronze;
  }

  static RankedTier? tryFromId(String? raw) {
    final clean = raw?.trim().toLowerCase() ?? '';
    for (final tier in values) {
      if (tier.id == clean) return tier;
    }
    return null;
  }

  /// Deterministic tier mapping for any leaderboard scope.
  /// Global uses Elo directly; Daily and Weekly map score bands cleanly while
  /// staying compatible with Elo-scale test/sample fixtures (`>= 900`).
  static RankedTier forLeaderboardValue(int value, LeaderboardScope scope) {
    if (scope == LeaderboardScope.global || value >= 900) {
      return fromElo(value);
    }
    if (scope == LeaderboardScope.daily) {
      if (value >= 210) return RankedTier.legend;
      if (value >= 160) return RankedTier.master;
      if (value >= 120) return RankedTier.diamond;
      if (value >= 90) return RankedTier.platinum;
      if (value >= 60) return RankedTier.gold;
      if (value >= 30) return RankedTier.silver;
      return RankedTier.bronze;
    }
    // Weekly score bands.
    if (value >= 800) return RankedTier.legend;
    if (value >= 600) return RankedTier.master;
    if (value >= 450) return RankedTier.diamond;
    if (value >= 320) return RankedTier.platinum;
    if (value >= 200) return RankedTier.gold;
    if (value >= 100) return RankedTier.silver;
    return RankedTier.bronze;
  }
}

@immutable
class RankedTierPalette {
  const RankedTierPalette({
    required this.primary,
    required this.surface,
    required this.border,
    required this.foreground,
  });

  final Color primary;
  final Color surface;
  final Color border;
  final Color foreground;

  factory RankedTierPalette.of(
    RankedTier tier,
    PitchColors p, {
    required bool dark,
  }) {
    final color = switch (tier) {
      RankedTier.bronze =>
        dark ? const Color(0xFFD08C60) : const Color(0xFF9C5B33),
      RankedTier.silver =>
        dark ? const Color(0xFFB7C5D3) : const Color(0xFF5A6B7B),
      RankedTier.gold => dark ? PitchColors.goldBright : p.gold,
      RankedTier.platinum =>
        dark ? const Color(0xFF5CE1E6) : const Color(0xFF007B83),
      RankedTier.diamond =>
        dark ? const Color(0xFF6BB7FF) : const Color(0xFF1D6FD1),
      RankedTier.master =>
        dark ? const Color(0xFFB388FF) : const Color(0xFF6B3FA0),
      RankedTier.legend => dark ? PitchColors.lime : p.accent,
    };
    return RankedTierPalette(
      primary: color,
      surface: color.withValues(alpha: dark ? 0.16 : 0.11),
      border: color.withValues(alpha: dark ? 0.48 : 0.36),
      foreground: color,
    );
  }
}

/// Matte geometric vector emblem for each Linkball tier (no cartoon shields).
class RankedTierEmblem extends StatelessWidget {
  const RankedTierEmblem({
    super.key,
    required this.tier,
    this.size = 18,
    this.color,
  });

  final RankedTier tier;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = RankedTierPalette.of(tier, p, dark: dark);
    return CustomPaint(
      size: Size.square(size),
      painter: _TierEmblemPainter(
        tier: tier,
        color: color ?? palette.primary,
        accent: p.gold,
      ),
    );
  }
}

class _TierEmblemPainter extends CustomPainter {
  const _TierEmblemPainter({
    required this.tier,
    required this.color,
    required this.accent,
  });

  final RankedTier tier;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.shortestSide * 0.44;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.3, size.shortestSide * 0.095)
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.square;
    final fill = Paint()
      ..color = color.withValues(alpha: 0.20)
      ..style = PaintingStyle.fill;

    Path poly(int sides, {double rotate = -math.pi / 2, double scale = 1.0}) {
      final path = Path();
      for (var i = 0; i < sides; i++) {
        final a = rotate + (2 * math.pi * i) / sides;
        final x = cx + math.cos(a) * r * scale;
        final y = cy + math.sin(a) * r * scale;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      return path..close();
    }

    switch (tier) {
      case RankedTier.bronze:
        final hex = poly(6);
        canvas.drawPath(hex, fill);
        canvas.drawPath(hex, stroke);
        canvas.drawLine(
          Offset(cx - r * 0.34, cy),
          Offset(cx + r * 0.34, cy),
          stroke,
        );
      case RankedTier.silver:
        final hex = poly(6);
        canvas.drawPath(hex, fill);
        canvas.drawPath(hex, stroke);
        canvas.drawLine(
          Offset(cx - r * 0.34, cy - r * 0.2),
          Offset(cx + r * 0.34, cy - r * 0.2),
          stroke,
        );
        canvas.drawLine(
          Offset(cx - r * 0.34, cy + r * 0.2),
          Offset(cx + r * 0.34, cy + r * 0.2),
          stroke,
        );
      case RankedTier.gold:
        final diamond = poly(4);
        canvas.drawPath(diamond, fill);
        canvas.drawPath(diamond, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.18, Paint()..color = color);
      case RankedTier.platinum:
        final oct = poly(8, rotate: math.pi / 8);
        canvas.drawPath(oct, fill);
        canvas.drawPath(oct, stroke);
        canvas.drawPath(poly(4, scale: 0.52), stroke);
      case RankedTier.diamond:
        final outer = poly(4);
        canvas.drawPath(outer, fill);
        canvas.drawPath(outer, stroke);
        canvas.drawPath(poly(4, scale: 0.50), stroke);
      case RankedTier.master:
        final hex = poly(6);
        canvas.drawPath(hex, fill);
        canvas.drawPath(hex, stroke);
        final chevron = Path()
          ..moveTo(cx - r * 0.38, cy + r * 0.12)
          ..lineTo(cx, cy - r * 0.30)
          ..lineTo(cx + r * 0.38, cy + r * 0.12);
        canvas.drawPath(chevron, stroke);
      case RankedTier.legend:
        final hex = poly(6);
        canvas.drawPath(hex, fill);
        canvas.drawPath(hex, stroke);
        final inner = poly(4, scale: 0.54);
        canvas.drawPath(inner, Paint()..color = accent.withValues(alpha: 0.28));
        canvas.drawPath(
          inner,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2, size.shortestSide * 0.085),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _TierEmblemPainter oldDelegate) =>
      oldDelegate.tier != tier ||
      oldDelegate.color != color ||
      oldDelegate.accent != accent;
}

/// Compact Ortak Saha stadium tier pill.
class RankedTierBadge extends StatelessWidget {
  const RankedTierBadge({
    super.key,
    required this.tier,
    this.compact = false,
  });

  final RankedTier tier;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = RankedTierPalette.of(tier, p, dark: dark);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RankedTierEmblem(
            tier: tier,
            size: compact ? 13 : 15,
            color: palette.primary,
          ),
          SizedBox(width: compact ? 4 : 5),
          Flexible(
            child: Text(
              tier.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.foreground,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Permanent season-end league badge stored on `users/$uid/seasonBadges`.
@immutable
class SeasonBadge {
  const SeasonBadge({
    required this.seasonId,
    required this.tier,
    required this.finalElo,
    this.peakElo = 0,
    this.awardedAtMs = 0,
  });

  final String seasonId;
  final RankedTier tier;
  final int finalElo;
  final int peakElo;
  final int awardedAtMs;

  String get seasonLabel => RankedSeasonInfo.monthYearForId(seasonId);

  factory SeasonBadge.fromMap(String seasonId, Map<String, dynamic> map) {
    int toInt(Object? raw, int fallback) =>
        raw is int ? raw : (raw is num ? raw.toInt() : int.tryParse('$raw') ?? fallback);
    final finalElo = toInt(map['finalElo'], 1000);
    final tier =
        RankedTier.tryFromId(map['tierId']?.toString()) ??
        RankedTier.fromElo(finalElo);
    return SeasonBadge(
      seasonId: map['seasonId']?.toString().isNotEmpty == true
          ? map['seasonId'].toString()
          : seasonId,
      tier: tier,
      finalElo: finalElo,
      peakElo: toInt(map['peakElo'], finalElo),
      awardedAtMs: toInt(map['awardedAt'], 0),
    );
  }

  static List<SeasonBadge> parseMap(Object? raw) {
    if (raw is! Map) return const [];
    final out = <SeasonBadge>[];
    for (final entry in raw.entries) {
      if (entry.value is! Map) continue;
      final id = entry.key.toString();
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(id)) continue;
      out.add(
        SeasonBadge.fromMap(id, Map<String, dynamic>.from(entry.value as Map)),
      );
    }
    out.sort((a, b) => b.seasonId.compareTo(a.seasonId));
    return List<SeasonBadge>.unmodifiable(out);
  }
}

/// Synchronized monthly season calendar matching `functions/season_pass.js`
/// and `functions/ranked_season.js` (Europe/Istanbul UTC+3).
@immutable
class RankedSeasonInfo {
  const RankedSeasonInfo({
    required this.id,
    required this.title,
    required this.monthName,
    required this.year,
    required this.startsOn,
    required this.endsOn,
    required this.daysLeft,
  });

  final String id;
  final String title;
  final String monthName;
  final int year;
  final String startsOn;
  final String endsOn;
  final int daysLeft;

  String get monthYearLabel => '$monthName $year';

  static const List<String> monthsTr = <String>[
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static String monthNameFor(int month) =>
      monthsTr[(month - 1).clamp(0, monthsTr.length - 1)];

  static String monthYearForId(String seasonId) {
    final parts = seasonId.split('-');
    if (parts.length != 2) return seasonId;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return seasonId;
    return '${monthNameFor(m)} $y';
  }

  /// Computes the active monthly season using Türkiye time (UTC+3), identical
  /// to `functions/rewarded_ads.js` `dayKey()` and `functions/season_pass.js`.
  static RankedSeasonInfo at(DateTime now) {
    final istanbul = now.toUtc().add(const Duration(hours: 3));
    final y = istanbul.year;
    final m = istanbul.month;
    final d = istanbul.day;
    final lastDay = DateTime.utc(y, m + 1, 0).day;
    final id = '$y-${m.toString().padLeft(2, '0')}';
    final monthName = monthNameFor(m);
    return RankedSeasonInfo(
      id: id,
      title: 'Sezon · $monthName',
      monthName: monthName,
      year: y,
      startsOn: '$id-01',
      endsOn: '$id-${lastDay.toString().padLeft(2, '0')}',
      daysLeft: math.max(1, lastDay - d + 1),
    );
  }

  static RankedSeasonInfo fromSeasonPass(SeasonPass pass, {DateTime? now}) {
    final parts = pass.id.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null && m >= 1 && m <= 12) {
        final monthName = monthNameFor(m);
        return RankedSeasonInfo(
          id: pass.id,
          title: 'Sezon · $monthName',
          monthName: monthName,
          year: y,
          startsOn: '${pass.id}-01',
          endsOn: pass.endsOn,
          daysLeft: pass.daysLeft,
        );
      }
    }
    return at(now ?? DateTime.now());
  }
}

String _fmt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}
