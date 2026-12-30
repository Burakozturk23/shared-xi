"use strict";

// Faz 4: Canonical 7-tier ranked ladder, Europe/Istanbul monthly season calendar,
// soft season-end Elo rollover, and permanent profile seasonBadges.

const {dayKey} = require("./rewarded_ads");

const DEFAULT_ELO = 1000;

const MONTHS_TR = Object.freeze([
  "Ocak",
  "Şubat",
  "Mart",
  "Nisan",
  "Mayıs",
  "Haziran",
  "Temmuz",
  "Ağustos",
  "Eylül",
  "Ekim",
  "Kasım",
  "Aralık",
]);

const TIERS = Object.freeze([
  Object.freeze({
    id: "bronze",
    title: "Bronz",
    minElo: 0,
    maxElo: 999,
    nextTierId: "bronze",
    resetElo: null,
    dropsOnReset: false,
  }),
  Object.freeze({
    id: "silver",
    title: "Gümüş",
    minElo: 1000,
    maxElo: 1149,
    nextTierId: "silver",
    resetElo: null,
    dropsOnReset: false,
  }),
  Object.freeze({
    id: "gold",
    title: "Altın",
    minElo: 1150,
    maxElo: 1299,
    nextTierId: "silver",
    resetElo: 1050,
    dropsOnReset: true,
  }),
  Object.freeze({
    id: "platinum",
    title: "Platin",
    minElo: 1300,
    maxElo: 1449,
    nextTierId: "gold",
    resetElo: 1150,
    dropsOnReset: true,
  }),
  Object.freeze({
    id: "diamond",
    title: "Elmas",
    minElo: 1450,
    maxElo: 1599,
    nextTierId: "platinum",
    resetElo: 1300,
    dropsOnReset: true,
  }),
  Object.freeze({
    id: "master",
    title: "Usta",
    minElo: 1600,
    maxElo: 1799,
    nextTierId: "diamond",
    resetElo: 1450,
    dropsOnReset: true,
  }),
  Object.freeze({
    id: "legend",
    title: "Efsane",
    minElo: 1800,
    maxElo: null,
    nextTierId: "master",
    resetElo: 1600,
    dropsOnReset: true,
  }),
]);

const TIER_BY_ID = Object.freeze(Object.fromEntries(TIERS.map((t) => [t.id, t])));

function tierForElo(rawElo) {
  const elo = Number.isFinite(Number(rawElo)) ? Number(rawElo) : DEFAULT_ELO;
  for (let i = TIERS.length - 1; i >= 0; i--) {
    if (elo >= TIERS[i].minElo) return TIERS[i];
  }
  return TIERS[0];
}

function nextSeasonElo(rawElo) {
  const elo = Number.isFinite(Number(rawElo)) ? Math.round(Number(rawElo)) : DEFAULT_ELO;
  const tier = tierForElo(elo);
  if (!tier.dropsOnReset || tier.resetElo == null) return elo;
  return tier.resetElo;
}

function seasonInfoAt(now = Date.now()) {
  const day = dayKey(now);
  const id = day.slice(0, 7);
  const [y, m] = id.split("-").map(Number);
  const last = new Date(Date.UTC(y, m, 0)).getUTCDate();
  const monthName = MONTHS_TR[Math.max(0, Math.min(11, m - 1))] || id;
  return {
    id,
    title: "Sezon · " + monthName,
    monthName,
    year: y,
    startsOn: id + "-01",
    endsOn: id + "-" + String(last).padStart(2, "0"),
    day,
    daysLeft: last - Number(day.slice(8)) + 1,
  };
}

function monthsBetween(fromId, toId) {
  if (!/^\d{4}-\d{2}$/.test(String(fromId || "")) || !/^\d{4}-\d{2}$/.test(String(toId || ""))) {
    return 0;
  }
  const [fy, fm] = fromId.split("-").map(Number);
  const [ty, tm] = toId.split("-").map(Number);
  return Math.max(0, (ty - fy) * 12 + (tm - fm));
}

function normalizeBadges(raw) {
  if (!raw || typeof raw !== "object") return {};
  const clean = {};
  for (const [seasonId, entry] of Object.entries(raw)) {
    if (!/^\d{4}-\d{2}$/.test(seasonId) || !entry || typeof entry !== "object") continue;
    const tierId = TIER_BY_ID[entry.tierId] ? entry.tierId : tierForElo(entry.finalElo).id;
    const tier = TIER_BY_ID[tierId];
    clean[seasonId] = {
      seasonId,
      tierId: tier.id,
      tierName: tier.title,
      finalElo: Number.isFinite(Number(entry.finalElo)) ? Math.round(Number(entry.finalElo)) : DEFAULT_ELO,
      peakElo: Number.isFinite(Number(entry.peakElo)) ? Math.round(Number(entry.peakElo)) : DEFAULT_ELO,
      awardedAt: Number.isFinite(Number(entry.awardedAt)) ? Math.round(Number(entry.awardedAt)) : 0,
    };
  }
  return clean;
}

function rolloverProfile(profile, now = Date.now()) {
  const current = seasonInfoAt(now);
  const badges = normalizeBadges(profile.seasonBadges);
  const baseElo = Number.isFinite(Number(profile.elo)) ? Math.round(Number(profile.elo)) : DEFAULT_ELO;
  const rawPeak = Number.isFinite(Number(profile.seasonPeakElo)) ?
    Math.max(Math.round(Number(profile.seasonPeakElo)), baseElo) : baseElo;
  const prevSeasonId = typeof profile.seasonId === "string" && /^\d{4}-\d{2}$/.test(profile.seasonId) ?
    profile.seasonId : "";

  if (!prevSeasonId) {
    return {
      ...profile,
      elo: baseElo,
      seasonId: current.id,
      seasonPeakElo: rawPeak,
      seasonBadges: badges,
    };
  }

  const elapsed = monthsBetween(prevSeasonId, current.id);
  if (elapsed <= 0) {
    return {
      ...profile,
      elo: baseElo,
      seasonId: prevSeasonId,
      seasonPeakElo: rawPeak,
      seasonBadges: badges,
    };
  }

  const played = (profile.wins || 0) + (profile.losses || 0) + (profile.draws || 0);
  if ((played > 0 || baseElo !== DEFAULT_ELO || Object.keys(badges).length > 0) && !badges[prevSeasonId]) {
    const finishedTier = tierForElo(baseElo);
    badges[prevSeasonId] = {
      seasonId: prevSeasonId,
      tierId: finishedTier.id,
      tierName: finishedTier.title,
      finalElo: baseElo,
      peakElo: rawPeak,
      awardedAt: now,
    };
  }

  let nextElo = baseElo;
  for (let i = 0; i < elapsed; i++) {
    const stepped = nextSeasonElo(nextElo);
    if (stepped === nextElo) break;
    nextElo = stepped;
  }

  return {
    ...profile,
    elo: nextElo,
    peakElo: Math.max(profile.peakElo || nextElo, nextElo),
    seasonId: current.id,
    seasonPeakElo: nextElo,
    seasonBadges: badges,
  };
}

module.exports = {
  DEFAULT_ELO,
  MONTHS_TR,
  TIERS,
  TIER_BY_ID,
  tierForElo,
  nextSeasonElo,
  seasonInfoAt,
  monthsBetween,
  normalizeBadges,
  rolloverProfile,
};
