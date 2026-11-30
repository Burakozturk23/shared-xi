"use strict";
// Günün maçları: tek kaynak GOAL API (goal-api.com), tek anahtar (GOAL_API_KEY), ortak günlük bütçe.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const F = require("../daily_fixture_api");

// Minimal RTDB: get / set / transaction on slash paths.
function fakeDb(seed = {}) {
  const data = structuredClone(seed);
  const at = (path) => path.split("/").reduce((o, k) => o?.[k], data);
  const put = (path, value) => {
    const keys = path.split("/"); let o = data;
    for (const k of keys.slice(0, -1)) o = o[k] ||= {};
    if (value === undefined || value === null) delete o[keys.at(-1)]; else o[keys.at(-1)] = value;
  };
  return {data, ref: (path) => ({
    get: async () => ({val: () => structuredClone(at(path) ?? null), exists: () => at(path) != null}),
    set: async (v) => put(path, structuredClone(v)),
    transaction: async (fn) => {
      const next = fn(structuredClone(at(path) ?? null));
      if (next === undefined) return {committed: false, snapshot: {val: () => structuredClone(at(path) ?? null)}};
      put(path, structuredClone(next));
      return {committed: true, snapshot: {val: () => structuredClone(at(path) ?? null)}};
    },
  })};
}

const goalFixture = (
    id, leagueName, countryName, date, status = "NOT_STARTED",
    home = [40, "Liverpool"], away = [33, "Manchester United"],
) => ({
  id: String(id),
  kickoffUtc: date + "T16:00:00.000Z",
  matchStatus: status,
  homeTeam: {id: String(home[0]), name: home[1]},
  awayTeam: {id: String(away[0]), name: away[1]},
  homeScore: status === "FINISHED" ? 2 : null,
  awayScore: status === "FINISHED" ? 1 : null,
  league: {name: leagueName, country: countryName},
});

function api(byDate, pageSize = 100) {
  const calls = [];
  const request = async (url, init) => {
    calls.push({url, auth: init.headers.Authorization});
    const parsed = new URL(url);
    const date = parsed.pathname.split("/").pop();
    const offset = Number(parsed.searchParams.get("offset") || 0);
    const all = byDate[date] || [];
    const slice = all.slice(offset, offset + pageSize);
    return {
      ok: true,
      json: async () => ({
        success: true,
        data: slice,
        pagination: {total: all.length, limit: pageSize, offset, hasMore: offset + slice.length < all.length},
      }),
    };
  };
  return {request, calls};
}

const NOW = Date.parse("2026-11-08T03:00:00Z"); // 06:00 İstanbul
const TODAY = "2026-11-08";

test("only the agreed leagues are kept (no Brazil, Scotland, Women or 2. Bundesliga)", async () => {
  const {request} = api({[TODAY]: [
    goalFixture(1, "Premier League", "England", TODAY),
    goalFixture(2, "Serie A", "Brazil", TODAY),
    goalFixture(3, "Premiership", "Scotland", TODAY),
    goalFixture(4, "Süper Lig", "Turkey", TODAY, "NOT_STARTED", [611, "Fenerbahce"], [645, "Galatasaray"]),
    goalFixture(5, "UEFA Women's Champions League", "World", TODAY),
    goalFixture(6, "2. Bundesliga", "Germany", TODAY),
    goalFixture("cmt71pvtxsiy6t107s1ju9c92", "UEFA Champions League", "Europe", TODAY),
  ]});
  const matches = await F.fetchDay(TODAY, "k", request);
  assert.deepEqual(matches.map((m) => m.leagueId).sort((a, b) => a - b), [2, 39, 203]);
  assert.ok(matches.every((m) => Number.isSafeInteger(m.fixtureId) && m.fixtureId > 0));
  assert.equal(F.LEAGUES[71], undefined);
  assert.equal(F.LEAGUES[179], undefined);
});

test("fetchDay paginates across multiple pages when hasMore is true", async () => {
  const {request, calls} = api({[TODAY]: [
    goalFixture(10, "Premier League", "England", TODAY),
    goalFixture(11, "La Liga", "Spain", TODAY, "NOT_STARTED", [529, "Barcelona"], [541, "Real Madrid"]),
    goalFixture(12, "Serie A", "Italy", TODAY, "FINISHED", [505, "Inter"], [489, "AC Milan"]),
  ]}, 2);
  const matches = await F.fetchDay(TODAY, "k", request);
  assert.equal(calls.length, 2);
  assert.equal(matches.length, 3);
  assert.equal(matches.find((m) => m.fixtureId === 12).status, "FT");
});

test("day run fetches only today with Bearer auth", async () => {
  const db = fakeDb();
  const {request, calls} = api({[TODAY]: [goalFixture(1, "Premier League", "England", TODAY)]});
  const r = await F.runSync({db, apiKey: "k", mode: "day", now: NOW, request});
  assert.equal(r.state, "ok");
  assert.equal(calls.length, 1);
  assert.ok(calls[0].url.includes(`/fixtures/date/${TODAY}`));
  assert.equal(calls[0].auth, "Bearer k");
  assert.equal(db.data.daily_fixture_control.api.used, 1);
  const day = db.data.daily_fixtures[TODAY];
  assert.equal(day.matches.length, 1);
  assert.equal(day.topMatch.fixtureId, 1);
  assert.equal(day.sources.api.state, "ok");
  assert.equal(day.sources.api.provider, "goal-api");
  assert.equal(day.sources.supplemental.state, "ok"); // installed apps read this field
  assert.equal(db.data.daily_fixtures["2026-11-09"], undefined);
});

test("day run refreshes even when today's stored matches are all final", async () => {
  const db = fakeDb({daily_fixtures: {[TODAY]: {sources: {api: {state: "ok"}},
    matches: [{fixtureId: 1, status: "FT", kickoff: TODAY + "T16:00:00Z", leagueId: 39}]}}});
  const {calls, request} = api({});
  await F.runSync({db, apiKey: "k", mode: "day", now: NOW, request});
  assert.equal(calls.length, 1);
});

test("the shared daily budget stops every caller at the limit", async () => {
  const db = fakeDb({daily_fixture_control: {api: {day: TODAY, used: F.DAILY_LIMIT}}});
  const {request, calls} = api({});
  const r = await F.runSync({db, apiKey: "k", mode: "day", now: NOW, request});
  assert.equal(calls.length, 0);
  assert.equal(r.state, "budget");
  assert.equal(db.data.daily_fixture_control.api.used, F.DAILY_LIMIT);
});

test("a new day resets the budget", async () => {
  const db = fakeDb({daily_fixture_control: {api: {day: "2026-11-07", used: F.DAILY_LIMIT}}});
  const {calls, request} = api({});
  await F.runSync({db, apiKey: "k", mode: "live", now: NOW, request});
  assert.equal(calls.length, 1);
  assert.equal(db.data.daily_fixture_control.api.day, TODAY);
});

test("live run skips the request when every match of today is finished", async () => {
  const db = fakeDb({daily_fixtures: {[TODAY]: {updatedAt: NOW, sources: {api: {state: "ok"}},
    matches: [{fixtureId: 1, status: "FT", kickoff: TODAY + "T16:00:00Z", leagueId: 39}]}}});
  const {calls, request} = api({});
  const r = await F.runSync({db, apiKey: "k", mode: "live", now: NOW, request});
  assert.equal(calls.length, 0);
  assert.equal(r.state, "ok");
});

test("a failed request keeps the last good matches and marks the source", async () => {
  const db = fakeDb({daily_fixtures: {[TODAY]: {updatedAt: NOW - 1000, sources: {api: {state: "ok"}},
    matches: [{fixtureId: 1, status: "NS", kickoff: TODAY + "T16:00:00Z", leagueId: 39}]}}});
  const request = async () => ({ok: false, status: 429, json: async () => ({})});
  const r = await F.runSync({db, apiKey: "k", mode: "live", now: NOW, request});
  assert.equal(r.state, "error");
  assert.equal(db.data.daily_fixtures[TODAY].matches.length, 1);
  assert.equal(db.data.daily_fixtures[TODAY].sources.api.state, "error");
});

test("an API error body (suspended key, plan limit) is an error, never an empty day", async () => {
  const db = fakeDb();
  const request = async () => ({ok: true, json: async () => ({success: false,
    error: {code: "QUOTA_EXCEEDED", message: "Daily quota exceeded"}})});
  const r = await F.runSync({db, apiKey: "k", mode: "live", now: NOW, request});
  assert.equal(r.state, "error");
  assert.equal(db.data.daily_fixtures?.[TODAY]?.matches, undefined);
});

test("no key: nothing is requested", async () => {
  const {calls, request} = api({});
  const r = await F.runSync({db: fakeDb(), apiKey: "", mode: "day", now: NOW, request});
  assert.equal(r.state, "unconfigured");
  assert.equal(calls.length, 0);
});

test("two runs never overlap (job lease)", async () => {
  const db = fakeDb({daily_fixture_control: {api: {day: TODAY, used: 0, lock: {token: "x", until: NOW + 60000}}}});
  const {calls, request} = api({});
  const r = await F.runSync({db, apiKey: "k", mode: "day", now: NOW, request});
  assert.equal(r.state, "busy");
  assert.equal(calls.length, 0);
});

test("the API's own error message reaches the result, and failures are detectable", async () => {
  const request = async () => ({ok: true, json: async () => ({success: false,
    error: {message: "Invalid API key"}})});
  const r = await F.runSync({db: fakeDb(), apiKey: "secret-key", mode: "day", now: NOW, request});
  assert.match(r.results[0].error, /Invalid API key/);
  assert.ok(!JSON.stringify(r).includes("secret-key"));
  for (const state of ["error", "budget", "unconfigured"]) assert.equal(F.failed({state}), true);
  for (const state of ["ok", "busy"]) assert.equal(F.failed({state}), false);
});

test("readDay keeps the app contract and marks old data stale", () => {
  const raw = {updatedAt: NOW, sources: {api: {state: "ok", updatedAt: NOW}},
    matches: [{fixtureId: 1, status: "NS", kickoff: TODAY + "T16:00:00Z", leagueId: 39, homeName: "A",
      awayName: "B"}, {fixtureId: 2, status: "NS", kickoff: "2026-11-09T16:00:00Z", leagueId: 39}]};
  const feed = F.readDay(raw, TODAY, NOW + 3600000);
  assert.equal(feed.calendar.length, 1);
  assert.equal(feed.calendar[0].stale, false);
  assert.equal(feed.snapshotUsed, false);
  assert.ok(feed.competitions.includes("Premier League"));
  assert.equal(F.readDay(raw, TODAY, NOW + 31 * 3600000).calendar[0].stale, true);
  assert.deepEqual(F.readDay(null, TODAY, NOW).calendar, []);
});

test("goal-api teams map by normalized name without colliding with API-Football IDs; unknown teams are reported", async () => {
  const db = fakeDb();
  const {request} = api({[TODAY]: [
    goalFixture(9, "Premier League", "England", TODAY, "NOT_STARTED",
        [33, "Totally Unknown FC"], [999002, "Manchester United"]),
  ]});
  await F.runSync({db, apiKey: "k", mode: "live", now: NOW, request});
  assert.equal(db.data.daily_fixture_control.unmapped["33"].name, "Totally Unknown FC");
  assert.equal(db.data.daily_fixture_control.unmapped["999002"], undefined);
});
