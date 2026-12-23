"use strict";
// Günün maçları — tek kaynak GOAL API (goal-api.com), tek anahtar (GOAL_API_KEY),
// tek çağıran (Cloud Functions). Bütün çalıştırmalar RTDB'deki ortak günlük bütçeyi
// paylaşır ve birbirleriyle çakışmaz. Yazılan biçim `daily_fixtures/{YYYY-MM-DD}`
// uygulamanın okuduğu sözleşmedir (matches, topMatch, sources).
const {createHash, randomUUID} = require("node:crypto");
const {dayKey} = require("./rewarded_ads");
const {fixtureClub} = require("./fixture_clubs");

const GOAL_API_BASE = "https://api.goal-api.com/v1";
const PAGE_LIMIT = 100;
const MAX_PAGES = 10;

// leagueId → [ad, ülke, önem] (uygulama sözleşmesiyle birebir uyumlu 12 lig)
const LEAGUES = {
  2: ["Şampiyonlar Ligi", "World", 100], 3: ["Avrupa Ligi", "World", 70], 848: ["Konferans Ligi", "World", 50],
  203: ["Süper Lig", "Turkey", 55], 39: ["Premier League", "England", 45], 140: ["La Liga", "Spain", 45],
  135: ["Serie A", "Italy", 40], 78: ["Bundesliga", "Germany", 40], 61: ["Ligue 1", "France", 40],
  88: ["Eredivisie", "Netherlands", 25], 94: ["Primeira Liga", "Portugal", 25], 40: ["Championship", "England", 15],
};
const DERBIES = new Set(["36-141", "114-141", "36-114", "131-418", "13-418", "281-985", "31-985",
  "29-31", "11-148", "5-46", "12-398", "16-27", "244-583", "294-720"]);
const FINAL = new Set(["FT", "AET", "PEN", "CANC", "PST", "AWD", "WO", "ABD"]);
// GOAL API ücretsiz 1.000 istek/gün planında el ile kullanım ve yeniden deneme için 200 istek boşta kalır.
const DAILY_LIMIT = 800;
const LEASE_MS = 5 * 60000;
const STALE_MS = 30 * 3600000;
const CONTROL = "daily_fixture_control/api";
const rows = (value) => Array.isArray(value) ? value : Object.values(value || {});

const normText = (value) => String(value || "").toLocaleLowerCase("tr").replace(/ı/g, "i")
    .normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9. ]/g, " ")
    .replace(/\s+/g, " ").trim();

const EXCLUDE_LEAGUE = new RegExp("\\b(" + [
  "women", "woman", "frauen", "feminine", "femenina", "femminile", "kadin",
  "u17", "u18", "u19", "u20", "u21", "u23", "youth", "reserve", "amateur",
  "cup", "kupa", "super cup", "supercopa", "pokal",
  "2\\. bundesliga", "liga 2", "ligue 2", "serie b", "segunda",
].join("|") + ")\\b");
const UEFA_COUNTRIES = new Set(["", "world", "europe", "international", "uefa"]);

/** Maps a GOAL API (leagueName, countryName) pair to one of our 12 canonical league IDs. */
function matchLeagueId(leagueName, countryName) {
  const name = normText(leagueName);
  const country = normText(countryName);
  if (!name || EXCLUDE_LEAGUE.test(name)) return null;
  if (UEFA_COUNTRIES.has(country)) {
    if (name.includes("champions league") && !name.includes("afc") && !name.includes("caf") &&
        !name.includes("concacaf") && !name.includes("ofc")) return 2;
    if (name.includes("europa conference league") || name.includes("conference league")) return 848;
    if (name.includes("europa league")) return 3;
  }
  if ((country === "turkey" || country === "turkiye") && name.includes("super lig")) return 203;
  if (country === "england" && name === "premier league") return 39;
  if (country === "england" && (name === "championship" || name === "efl championship")) return 40;
  if (country === "spain" && (name === "la liga" || name === "laliga" || name === "primera division")) return 140;
  if (country === "italy" && name === "serie a") return 135;
  if (country === "germany" && name === "bundesliga") return 78;
  if (country === "france" && name === "ligue 1") return 61;
  if (country === "netherlands" && name === "eredivisie") return 88;
  if (country === "portugal" && (name === "primeira liga" || name === "liga portugal" ||
      name === "liga portugal betclic")) return 94;
  return null;
}

/** Normalizes GOAL API matchStatus / matchPeriod into the short status codes expected by the app. */
function mapStatus(rawStatus, rawPeriod) {
  const s = String(rawStatus || "").toUpperCase().trim();
  const p = String(rawPeriod || "").toUpperCase().trim();
  if (["FT", "FINISHED", "ENDED", "COMPLETE", "COMPLETED"].includes(s) || p === "FINISHED") return "FT";
  if (["AET", "AFTER_EXTRA_TIME"].includes(s)) return "AET";
  if (["PEN", "PENALTIES", "AFTER_PENALTIES"].includes(s) || p === "PENALTIES") return "PEN";
  if (["HT", "HALF_TIME", "HALFTIME"].includes(s) || p === "HALF_TIME") return "HT";
  if (["1H", "FIRST_HALF"].includes(s) || p === "FIRST_HALF") return "1H";
  if (["2H", "SECOND_HALF"].includes(s) || p === "SECOND_HALF") return "2H";
  if (["ET", "EXTRA_TIME"].includes(s) || p === "EXTRA_TIME") return "ET";
  if (["LIVE", "IN_PLAY", "INPLAY"].includes(s)) return "LIVE";
  if (["PST", "POSTPONED"].includes(s)) return "PST";
  if (["CANC", "CANCELLED", "CANCELED"].includes(s)) return "CANC";
  if (["ABD", "ABANDONED"].includes(s)) return "ABD";
  if (["SUSP", "SUSPENDED"].includes(s)) return "SUSP";
  if (["AWD", "AWARDED"].includes(s)) return "AWD";
  if (["WO", "WALKOVER"].includes(s)) return "WO";
  if (["TBD", "TO_BE_DETERMINED"].includes(s)) return "TBD";
  if (["NS", "NOT_STARTED", "SCHEDULED", "TIMED", "UPCOMING", ""].includes(s)) return "NS";
  return "NS";
}

/** Stable positive safe integer fixtureId derived from a GOAL API match ID (numeric or string). */
function numericFixtureId(rawId) {
  const text = String(rawId || "").trim();
  if (!text) return 0;
  if (/^\d+$/.test(text)) {
    const n = Number(text);
    if (Number.isSafeInteger(n) && n > 0) return n;
  }
  const hex = createHash("sha256").update("goal-api:" + text).digest("hex").slice(0, 12);
  return parseInt(hex, 16) + 1;
}

function parseScore(raw) {
  if (raw === null || raw === undefined || raw === "") return null;
  const n = Number(raw);
  return Number.isSafeInteger(n) && n >= 0 ? n : null;
}

function assertDate(date) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) ||
      new Date(date + "T12:00:00Z").toISOString().slice(0, 10) !== date) throw Error("Invalid fixture date");
}
function decorate(m) {
  const ids = [fixtureClub(m, "home"), fixtureClub(m, "away")];
  const isDerby = ids.every(Boolean) && DERBIES.has(ids.sort((a, b) => a - b).join("-"));
  return {...m, isDerby, importance: (LEAGUES[m.leagueId]?.[2] || 10) + (isDerby ? 80 : 0)};
}

/** Fetches all pages for one date from GOAL API and keeps only the 12 agreed leagues. */
async function fetchDay(date, apiKey, request = fetch) {
  assertDate(date);
  const matches = [];
  const seen = new Set();
  let offset = 0;

  for (let page = 0; page < MAX_PAGES; page++) {
    const query = new URLSearchParams({limit: String(PAGE_LIMIT), offset: String(offset)});
    const response = await request(`${GOAL_API_BASE}/fixtures/date/${date}?${query}`, {
      headers: {Authorization: `Bearer ${apiKey}`},
      signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) throw Error("Fixture HTTP " + response.status);
    const body = await response.json();
    if (body?.success === false || body?.error) {
      throw Error("Fixture request rejected: " + JSON.stringify(body.error || body));
    }
    if (!Array.isArray(body?.data)) throw Error("Fixture response incomplete");

    for (const item of body.data) {
      const leagueName = item?.league?.name ?? item?.leagueName ?? "";
      const countryName = item?.league?.country ?? item?.countryName ?? item?.country?.name ?? "";
      const leagueId = matchLeagueId(leagueName, countryName);
      if (!leagueId) continue;

      const league = LEAGUES[leagueId];
      const sourceFixtureId = String(item?.id ?? "").trim();
      const fixtureId = numericFixtureId(sourceFixtureId);
      const kickoff = item?.kickoffUtc ?? item?.kickoff ?? item?.date ?? "";
      const homeName = String(item?.homeTeam?.name ?? item?.homeTeamName ?? "").trim();
      const awayName = String(item?.awayTeam?.name ?? item?.awayTeamName ?? "").trim();
      const homeApiId = numericFixtureId(item?.homeTeam?.id ?? item?.homeTeamId ?? homeName);
      const awayApiId = numericFixtureId(item?.awayTeam?.id ?? item?.awayTeamId ?? awayName);

      if (!fixtureId || seen.has(fixtureId) || !Number.isFinite(Date.parse(kickoff)) ||
          !homeName || !awayName || homeName === awayName) {
        throw Error("Invalid fixture response");
      }
      if (dayKey(Date.parse(kickoff)) !== date) continue;
      seen.add(fixtureId);

      const status = mapStatus(item?.matchStatus ?? item?.status, item?.matchPeriod);
      const homeScore = parseScore(item?.homeScore ?? item?.homeTeamScore);
      const awayScore = parseScore(item?.awayScore ?? item?.awayTeamScore);

      matches.push(decorate({
        fixtureId, sourceFixtureId, source: "goal-api",
        homeApiId, awayApiId, homeName, awayName,
        leagueId, leagueName: league[0], leagueCountry: league[1],
        kickoff, status, homeScore, awayScore,
      }));
    }

    const pag = body.pagination;
    if (!pag || pag.hasMore !== true || body.data.length === 0) break;
    offset += body.data.length;
  }

  return matches.sort((x, y) => y.importance - x.importance || x.fixtureId - y.fixtureId);
}

/** Takes one request from the shared daily budget; false when the day's budget is spent. */
async function spend(db, now) {
  const day = dayKey(now);
  const tx = await db.ref(CONTROL).transaction((s) => {
    const state = s?.day === day ? s : {...s, day, used: 0};
    if (state.used >= DAILY_LIMIT) return;
    return {...state, used: state.used + 1};
  });
  return tx.committed;
}
async function lease(db, now) {
  const token = randomUUID();
  const tx = await db.ref(CONTROL).transaction((s) => {
    if (s?.lock?.until > now) return;
    return {...s, lock: {token, until: now + LEASE_MS}};
  });
  return tx.committed ? token : null;
}
async function release(db, token) {
  await db.ref(CONTROL).transaction((s) => {
    if (!s) return s;
    if (s.lock?.token !== token) return;
    return {...s, lock: null};
  });
}

function sourceMeta(state, now, count, previous) {
  const meta = {state, attemptedAt: now, updatedAt: state === "ok" ? now : previous?.updatedAt || 0,
    count, provider: "goal-api", competitions: Object.values(LEAGUES).map((l) => l[0])};
  return meta;
}
async function writeDay(db, date, matches, now) {
  await db.ref("daily_fixtures/" + date).transaction(() => {
    const meta = sourceMeta("ok", now, matches.length);
    // `supplemental` and `turkey` keep the source contract of installed apps.
    return {updatedAt: now, matches, topMatch: matches[0] || null,
      sources: {api: meta, supplemental: meta,
        turkey: {...meta, count: matches.filter((m) => m.leagueId === 203).length}}};
  });
}
async function markError(db, date, now) {
  await db.ref("daily_fixtures/" + date).transaction((previous) => {
    // A cold first run sees null: hand it back so the stored day comes in.
    if (previous === null) return null;
    if (!previous) return; // never invent an empty day
    const meta = sourceMeta("error", now, rows(previous.matches).length, previous.sources?.api);
    return {...previous, sources: {...previous.sources, api: meta, supplemental: meta}};
  });
}
async function reportUnmapped(db, matches, now) {
  const missing = {};
  for (const m of matches) {
    for (const side of ["home", "away"]) {
      if (!fixtureClub(m, side)) {
        missing[m[side + "ApiId"]] = {name: m[side + "Name"], leagueId: m.leagueId, lastSeen: now};
      }
    }
  }
  for (const [id, info] of Object.entries(missing)) await db.ref("daily_fixture_control/unmapped/" + id).set(info);
}

/**
 * Only today is ever requested. mode "day": always (start of the day). mode "live":
 * nothing when every match of today is already final.
 */
async function runSync({db, apiKey, mode = "live", now = Date.now(), request = fetch}) {
  if (!["day", "live"].includes(mode)) throw Error("Invalid sync mode");
  if (!apiKey) return {state: "unconfigured", results: []};
  const today = dayKey(now);
  if (mode === "live") {
    const raw = (await db.ref("daily_fixtures/" + today).get()).val();
    const open = rows(raw?.matches).some((m) => !FINAL.has(m.status));
    if (raw?.sources?.api?.state === "ok" && !open) return {state: "ok", results: []};
  }
  const token = await lease(db, now);
  if (!token) return {state: "busy", results: []};
  try {
    if (!await spend(db, now)) return {state: "budget", results: [{date: today, state: "budget"}]};
    try {
      const matches = await fetchDay(today, apiKey, request);
      await writeDay(db, today, matches, now);
      await reportUnmapped(db, matches, now);
      return {state: "ok", results: [{date: today, state: "ok", matches: matches.length}]};
    } catch (error) {
      await markError(db, today, now);
      return {state: "error", results: [{date: today, state: "error", error: String(error.message).slice(0, 240)}]};
    }
  } finally {
    await release(db, token);
  }
}
/** The scheduled job should show as failed: today's fixtures were not refreshed. */
const failed = (result) => ["error", "budget", "unconfigured"].includes(result.state);

/** Today's calendar for getDailyMatches, with the field names installed apps read. */
function readDay(raw, date, now) {
  const sources = raw?.sources || {api: {state: "pending", updatedAt: 0}, supplemental: {state: "pending"}};
  const updated = sources.api?.updatedAt || raw?.updatedAt || 0;
  const stale = !updated || now - updated > STALE_MS || updated > now + 300000;
  const unique = new Map();
  for (const m of rows(raw?.matches)) {
    if (!m || !Number.isSafeInteger(m.fixtureId) || m.fixtureId <= 0 ||
        !Number.isFinite(Date.parse(m.kickoff)) || dayKey(Date.parse(m.kickoff)) !== date) continue;
    unique.set(m.fixtureId, {...m, stale});
  }
  const calendar = [...unique.values()].sort((a, b) => Date.parse(a.kickoff) - Date.parse(b.kickoff));
  return {calendar, sources, updatedAt: raw?.updatedAt || null, snapshotUsed: false, snapshotUpdatedAt: null,
    coverageStart: null, coverageEnd: null, competitions: Object.values(LEAGUES).map((l) => l[0])};
}

module.exports = {LEAGUES, DAILY_LIMIT, matchLeagueId, mapStatus, numericFixtureId,
  fetchDay, runSync, readDay, rows, failed};
