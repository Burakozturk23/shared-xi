import 'dart:math';

import '../data/manager_league_clubs.dart';
import '../models/manager_rating.dart';
import '../models/manager_tactics.dart';

class ManagerOpponentService {
  ManagerOpponentService._();
  static final ManagerOpponentService instance = ManagerOpponentService._();
  static final _rng = Random();

  ManagerOpponent generate({
    required double homePower,
    required ManagerDifficulty difficulty,
  }) {
    final style = OpponentStyle.values[_rng.nextInt(OpponentStyle.values.length)];
    final offset = switch (difficulty) {
      ManagerDifficulty.easy => -6 - _rng.nextDouble() * 8,
      ManagerDifficulty.medium => -1 + _rng.nextDouble() * 7,
      ManagerDifficulty.hard => 5 + _rng.nextDouble() * 9,
    };
    final power = (homePower + offset).clamp(42.0, 96.0);
    // A real popular club, as in the season league; the power follows the user's.
    final club = managerLeagueClubs[_rng.nextInt(managerLeagueClubs.length)];
    return ManagerOpponent(
      name: club.name,
      leagueHint: club.league,
      style: style,
      basePower: double.parse(power.toStringAsFixed(0)),
      club: club,
    );
  }

  /// Taktik vs rakip tarzı uyumu → güç çarpanı (0.90 – 1.10).
  /// Varsayılan Dengeli (0.5/0.5/0.5) tüm stillerde nötr (1.00) döner;
  /// doğru karşı-plan >= 1.03 (yeşil), ters/çelişkili plan <= 0.96 (kırmızı) üretir.
  double matchupMultiplier(ManagerTactics t, OpponentStyle style) {
    switch (style) {
      case OpponentStyle.lowBlock:
        // Geniş + tempolu iyi; dar/yavaş ve aşırı press etkisiz.
        return (1.0 +
                (t.width - 0.5) * 0.09 +
                (t.tempo - 0.5) * 0.06 -
                (t.press - 0.5) * 0.05)
            .clamp(0.90, 1.10);
      case OpponentStyle.highPress:
        // Alçak blok + kontrollü tempo iyi; yüksek press + yüksek tempo riskli.
        return (1.0 + (0.5 - t.press) * 0.10 + (0.5 - t.tempo) * 0.06).clamp(
          0.90,
          1.10,
        );
      case OpponentStyle.possession:
        // Yüksek press + yüksek tempo bozar; alçak blok + yavaş tempo topu bırakır.
        return (1.0 + (t.press - 0.5) * 0.10 + (t.tempo - 0.5) * 0.06).clamp(
          0.90,
          1.10,
        );
      case OpponentStyle.counter:
        // Dar + kontrollü + alçak blok iyi; geniş/tempolu/yüksek press arkada alan bırakır.
        return (1.0 +
                (0.5 - t.width) * 0.08 +
                (0.5 - t.tempo) * 0.06 +
                (0.5 - t.press) * 0.04)
            .clamp(0.90, 1.10);
      case OpponentStyle.balanced:
        // Uyumlu taktik kimliği küçük ödül; çelişen uçlar (ör. alçak blok + yüksek tempo) risk getirir.
        final clash =
            (t.press - t.tempo).abs() + (t.tempo - t.width).abs() * 0.5;
        final commitment =
            ((t.press - 0.5).abs() +
                (t.tempo - 0.5).abs() +
                (t.width - 0.5).abs()) /
            3;
        return (1.0 + commitment * 0.08 - clash * 0.08).clamp(0.90, 1.08);
    }
  }
}
