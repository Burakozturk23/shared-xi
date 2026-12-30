"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const RS = require("../ranked_season");

test("tierForElo maps all 7 ranked tiers with exact boundary values", () => {
  assert.equal(RS.TIERS.length, 7);
  const cases = [
    [0, "bronze", "Bronz"],
    [999, "bronze", "Bronz"],
    [1000, "silver", "Gümüş"],
    [1149, "silver", "Gümüş"],
    [1150, "gold", "Altın"],
    [1299, "gold", "Altın"],
    [1300, "platinum", "Platin"],
    [1449, "platinum", "Platin"],
    [1450, "diamond", "Elmas"],
    [1599, "diamond", "Elmas"],
    [1600, "master", "Usta"],
    [1799, "master", "Usta"],
    [1800, "legend", "Efsane"],
    [2400, "legend", "Efsane"],
  ];
  for (const [elo, id, title] of cases) {
    const tier = RS.tierForElo(elo);
    assert.equal(tier.id, id, `elo ${elo}`);
    assert.equal(tier.title, title, `elo ${elo}`);
  }
});

test("nextSeasonElo keeps Bronz and Gümüş intact and steps Altın+ down by 1 tier", () => {
  assert.equal(RS.nextSeasonElo(850), 850);
  assert.equal(RS.nextSeasonElo(1080), 1080);
  assert.equal(RS.nextSeasonElo(1240), 1050); // Altın -> Gümüş
  assert.equal(RS.nextSeasonElo(1380), 1150); // Platin -> Altın
  assert.equal(RS.nextSeasonElo(1510), 1300); // Elmas -> Platin
  assert.equal(RS.nextSeasonElo(1690), 1450); // Usta -> Elmas
  assert.equal(RS.nextSeasonElo(1920), 1600); // Efsane -> Usta
});

test("rolloverProfile records permanent seasonBadges and respects Gümüş floor across inactive months", () => {
  const dec1 = Date.parse("2026-12-01T10:00:00Z");
  const base = {
    elo: 1520,
    peakElo: 1560,
    seasonPeakElo: 1560,
    wins: 14,
    losses: 6,
    draws: 1,
    seasonId: "2026-11",
    seasonBadges: {},
  };

  // One-month transition: Elmas (1520) -> Platin (1300), records 2026-11 Elmas badge.
  const rolled = RS.rolloverProfile(base, dec1);
  assert.equal(rolled.seasonId, "2026-12");
  assert.equal(rolled.elo, 1300);
  assert.equal(RS.tierForElo(rolled.elo).id, "platinum");
  assert.equal(rolled.seasonBadges["2026-11"].tierId, "diamond");
  assert.equal(rolled.seasonBadges["2026-11"].finalElo, 1520);
  assert.equal(rolled.seasonBadges["2026-11"].peakElo, 1560);

  // Re-running within the same month does not reset again.
  const sameMonth = RS.rolloverProfile(rolled, Date.parse("2026-12-20T10:00:00Z"));
  assert.equal(sameMonth.elo, 1300);

  // Multi-month inactivity stops cleanly at Gümüş floor (1050) and never drops to Bronz.
  const muchLater = RS.rolloverProfile(rolled, Date.parse("2027-08-05T10:00:00Z"));
  assert.equal(muchLater.elo, 1050);
  assert.equal(RS.tierForElo(muchLater.elo).id, "silver");
  assert.equal(muchLater.seasonBadges["2026-12"].tierId, "platinum");

  // Bronz/Gümüş players never drop across seasons.
  const silver = RS.rolloverProfile({
    elo: 1090,
    peakElo: 1090,
    wins: 3,
    losses: 2,
    draws: 0,
    seasonId: "2026-11",
  }, dec1);
  assert.equal(silver.elo, 1090);
  assert.equal(silver.seasonBadges["2026-11"].tierId, "silver");
});

test("seasonInfoAt computes Europe/Istanbul month title and remaining days accurately", () => {
  const dec14 = RS.seasonInfoAt(Date.parse("2026-12-14T12:00:00Z"));
  assert.equal(dec14.id, "2026-12");
  assert.equal(dec14.title, "Sezon · Aralık");
  assert.equal(dec14.daysLeft, 18); // 31 - 14 + 1
  const dec31Late = RS.seasonInfoAt(Date.parse("2026-12-31T20:30:00Z")); // 23:30 TSİ
  assert.equal(dec31Late.id, "2026-12");
  assert.equal(dec31Late.daysLeft, 1);
  const jan1Early = RS.seasonInfoAt(Date.parse("2026-12-31T21:05:00Z")); // 00:05 TSİ Jan 1
  assert.equal(jan1Early.id, "2027-01");
  assert.equal(jan1Early.title, "Sezon · Ocak");
  assert.equal(jan1Early.daysLeft, 31);
});

test("syncMyRankedSeason rolls over on a new month without a match and is idempotent", async () => {
  const {harness} = require("./support/economy_harness");
  const h = harness({
    rankedState: {
      profiles: {
        alice: {
          elo: 1520,
          peakElo: 1560,
          seasonPeakElo: 1560,
          wins: 14,
          losses: 6,
          draws: 1,
          seasonId: "2026-11",
          seasonBadges: {},
        },
      },
    },
    users: {
      alice: {
        displayName: "Alice",
        normalizedName: "alice",
        elo: 1520,
        seasonId: "2026-11",
        seasonBadges: {},
      },
    },
    globalLeaderboard: {
      alice: {
        displayName: "Alice",
        normalizedName: "alice",
        elo: 1520,
        seasonId: "2026-11",
      },
    },
  });

  h.setTime(Date.parse("2026-12-01T10:00:00Z"));
  const first = await h.call("syncMyRankedSeason", {});
  assert.equal(first.ok, true);
  assert.equal(first.rolledOver, true);
  assert.equal(first.synced, true);
  assert.equal(first.seasonId, "2026-12");
  assert.equal(first.elo, 1300);
  assert.equal(first.tier.id, "platinum");
  assert.equal(first.seasonBadges["2026-11"].tierId, "diamond");
  assert.equal(h.read("rankedState/profiles/alice/elo"), 1300);
  assert.equal(h.read("rankedState/profiles/alice/seasonId"), "2026-12");
  assert.equal(h.read("users/alice/elo"), 1300);
  assert.equal(h.read("users/alice/seasonId"), "2026-12");
  assert.equal(h.read("users/alice/seasonBadges/2026-11/finalElo"), 1520);
  assert.equal(h.read("globalLeaderboard/alice/elo"), 1300);
  assert.equal(h.read("globalLeaderboard/alice/seasonId"), "2026-12");

  // Re-running within the same month is a no-op.
  h.setTime(Date.parse("2026-12-15T10:00:00Z"));
  const second = await h.call("syncMyRankedSeason", {});
  assert.equal(second.ok, true);
  assert.equal(second.rolledOver, false);
  assert.equal(second.synced, false);
  assert.equal(second.elo, 1300);
  assert.equal(second.seasonId, "2026-12");
  assert.equal(second.seasonBadges["2026-11"].finalElo, 1520);
});
