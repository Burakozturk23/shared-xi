import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/models/leaderboard_models.dart';
import 'package:shared_xi/models/ranked_tier.dart';

void main() {
  test('RankedTier maps all 7 tiers across exact Elo thresholds and boundaries', () {
    expect(RankedTier.values.length, 7);
    final cases = <(int, RankedTier, String)>[
      (-50, RankedTier.bronze, 'Bronz'),
      (0, RankedTier.bronze, 'Bronz'),
      (999, RankedTier.bronze, 'Bronz'),
      (1000, RankedTier.silver, 'Gümüş'),
      (1149, RankedTier.silver, 'Gümüş'),
      (1150, RankedTier.gold, 'Altın'),
      (1299, RankedTier.gold, 'Altın'),
      (1300, RankedTier.platinum, 'Platin'),
      (1449, RankedTier.platinum, 'Platin'),
      (1450, RankedTier.diamond, 'Elmas'),
      (1599, RankedTier.diamond, 'Elmas'),
      (1600, RankedTier.master, 'Usta'),
      (1799, RankedTier.master, 'Usta'),
      (1800, RankedTier.legend, 'Efsane'),
      (2450, RankedTier.legend, 'Efsane'),
    ];
    for (final (elo, expectedTier, label) in cases) {
      final actual = RankedTier.fromElo(elo);
      expect(actual, expectedTier, reason: 'elo=$elo');
      expect(actual.label, label, reason: 'elo=$elo');
    }
  });

  test('Season-end transition keeps Bronz & Gümüş intact and drops Altın+ by 1 tier', () {
    expect(RankedTier.bronze.dropsOnReset, isFalse);
    expect(RankedTier.bronze.nextSeasonTier, RankedTier.bronze);
    expect(RankedTier.bronze.nextSeasonResetElo(920), 920);

    expect(RankedTier.silver.dropsOnReset, isFalse);
    expect(RankedTier.silver.nextSeasonTier, RankedTier.silver);
    expect(RankedTier.silver.nextSeasonResetElo(1090), 1090);

    expect(RankedTier.gold.dropsOnReset, isTrue);
    expect(RankedTier.gold.nextSeasonTier, RankedTier.silver);
    expect(RankedTier.gold.nextSeasonResetElo(1240), 1050);

    expect(RankedTier.platinum.nextSeasonTier, RankedTier.gold);
    expect(RankedTier.platinum.nextSeasonResetElo(1380), 1150);

    expect(RankedTier.diamond.nextSeasonTier, RankedTier.platinum);
    expect(RankedTier.diamond.nextSeasonResetElo(1520), 1300);

    expect(RankedTier.master.nextSeasonTier, RankedTier.diamond);
    expect(RankedTier.master.nextSeasonResetElo(1720), 1450);

    expect(RankedTier.legend.nextSeasonTier, RankedTier.master);
    expect(RankedTier.legend.nextSeasonResetElo(1950), 1600);
  });

  test('forLeaderboardValue maps global Elo and daily/weekly scores cleanly', () {
    expect(
      RankedTier.forLeaderboardValue(1480, LeaderboardScope.global),
      RankedTier.diamond,
    );
    expect(
      RankedTier.forLeaderboardValue(20, LeaderboardScope.daily),
      RankedTier.bronze,
    );
    expect(
      RankedTier.forLeaderboardValue(220, LeaderboardScope.daily),
      RankedTier.legend,
    );
    expect(
      RankedTier.forLeaderboardValue(350, LeaderboardScope.weekly),
      RankedTier.platinum,
    );
    expect(
      RankedTier.forLeaderboardValue(950, LeaderboardScope.weekly),
      RankedTier.legend,
    );
    expect(
      RankedTier.forLeaderboardValue(950, LeaderboardScope.daily),
      RankedTier.legend,
    );
  });

  test('RankedSeasonInfo aligns with Europe/Istanbul month boundaries and SeasonBadge parses cleanly', () {
    final dec14 = RankedSeasonInfo.at(DateTime.utc(2026, 12, 14, 12, 0));
    expect(dec14.id, '2026-12');
    expect(dec14.title, 'Sezon · Aralık');
    expect(dec14.monthYearLabel, 'Aralık 2026');
    expect(dec14.daysLeft, 18);

    // 2026-12-31 21:05 UTC == 2027-01-01 00:05 Türkiye (UTC+3).
    final jan1Tr = RankedSeasonInfo.at(DateTime.utc(2026, 12, 31, 21, 5));
    expect(jan1Tr.id, '2027-01');
    expect(jan1Tr.title, 'Sezon · Ocak');
    expect(jan1Tr.daysLeft, 31);

    final badges = SeasonBadge.parseMap(<String, dynamic>{
      '2026-10': {'tierId': 'gold', 'finalElo': 1210, 'peakElo': 1260},
      '2026-11': {'tierId': 'diamond', 'finalElo': 1520, 'peakElo': 1560},
    });
    expect(badges.length, 2);
    expect(badges.first.seasonId, '2026-11');
    expect(badges.first.tier, RankedTier.diamond);
    expect(badges.first.seasonLabel, 'Kasım 2026');
  });
}
