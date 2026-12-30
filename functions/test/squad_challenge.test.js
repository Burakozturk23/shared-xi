"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const engine = require("../squad_challenge");
const {wallet, solve} = require("./squad_fixture");
const now = Date.parse("2026-09-17T12:00:00Z");
const daily = engine.missions(engine.dayKey(now));
const ids = solve(daily[0]);
const request = (n, day = daily[0].day) => day + "__" + n.toString(16).padStart(32, "0");
const start = (state, n, premium = false, m = daily[0], time = now, payment = "free") =>
  engine.apply(state, "start", {missionId: m.id, requestId: request(n, m.day), payment}, time, premium);
const finish = (state, run, players = ids, time = now) =>
  engine.apply(state, "finish", {runId: run.id, playerIds: players}, time, false);
const abandon = (state, run) => engine.apply(state, "abandon", {runId: run.id}, now, false);

test("Canonical catalogs match byte-for-byte; every daily theme wins a hard XI in every formation", () => {
  assert.equal(fs.readFileSync(path.join(__dirname, "../data/squad_challenge_catalog.json"), "utf8"),
      fs.readFileSync(path.join(__dirname, "../../assets/data/squad_challenge_catalog.json"), "utf8"));
  for (const theme of engine.catalog.themes.filter((t) => t.dailyEligible)) {
    for (const formation of engine.catalog.formations) {
      const edges = formation.adjacency.reduce((n, row) => n + row.length, 0) / 2;
      const goal = {themeId: theme.id, formationId: formation.id, budget: 105,
        links: Math.ceil(edges * .7), countries: 5};
      const score = engine.evaluate(theme.id, formation.id, solve(goal), goal.budget);
      assert.ok(score.links >= goal.links && score.countries >= 5, theme.id + " " + formation.id);
    }
  }
});

test("The without-club placeholder is gone and no club dominates the catalog", () => {
  const counts = new Map();
  for (const p of engine.catalog.players) for (const c of p.clubIds) counts.set(c, (counts.get(c) || 0) + 1);
  assert.equal(counts.get(515), undefined);
  assert.ok(Math.max(...counts.values()) < engine.catalog.players.length * .1);
});

test("Squad pools hold known players, priced by how known; links count senior clubs under one id", () => {
  const pv = require("../pvp_engine").catalog;
  const rating = (id) => pv.players[String(id)]?.rating || 0;
  const names = new Set();
  // Offset ids that name a different club than the plain id (reviewed list).
  const distinct = new Set(JSON.parse(fs.readFileSync(
      path.join(__dirname, "../../tools/data_platform_v4/club_offset_mismatch.json"), "utf8")).ids.map((x) => x.id));
  for (const p of engine.catalog.players) {
    assert.ok(rating(p.id) >= 65, p.name);
    assert.ok(!names.has(p.name.toLowerCase()), p.name); names.add(p.name.toLowerCase());
    for (const club of p.clubIds) {
      // No offset duplicate (PSG as 583 and 1000000583) and no youth or reserve side.
      assert.ok(!(club >= 1e9 && !distinct.has(club) && p.clubIds.includes(club - 1e9)), p.name);
      assert.doesNotMatch(engine.catalog.clubNames[club] || "", /\b(U1[5-9]|U2[0-3]|Yth\.?|Youth|Academy)$|\sII$|\sB$/,
          p.name);
    }
  }
  const byName = (n) => engine.catalog.players.find((p) => p.name === n);
  const premier = engine.catalog.themes.find((t) => t.id === "premier_league");
  // Stars are the dearest picks; the old rank list made Son one of the cheapest.
  assert.equal(premier.costs[byName("Heung-min Son").id], 18);
  for (const t of engine.catalog.themes) {
    const known = t.players.filter((id) => rating(id) >= 72).length;
    assert.ok(known / t.players.length >= .85, t.id);
  }
});

test("Weekends from 14 November bring a Turkish derby as the big mission; weekdays rotate as before", () => {
  const derbies = ["gs_fb", "bjk_gs", "bjk_fb", "ts_gs", "ts_fb", "ts_bjk"];
  const day = (d) => new Date(Date.parse("2026-11-14T00:00:00Z") + d * 86400000).toISOString().slice(0, 10);
  const seen = new Set();
  for (let d = 0; d < 364; d++) {
    const ms = engine.missions(day(d)); const weekend = d % 7 === 0 || d % 7 === 1;
    assert.equal(new Set(ms.map((m) => m.themeId)).size, 3, day(d));
    assert.equal(derbies.includes(ms[2].themeId) && ms[2].label === "Derbi günü", weekend, day(d));
    if (weekend) seen.add(ms[2].themeId);
    if (!weekend) assert.equal(ms[2].label, "Büyük görev");
  }
  // Three weekends play all six derbies.
  assert.equal(new Set([0, 1, 7, 8, 14, 15].map((d) => engine.missions(day(d))[2].themeId)).size, 6);
  assert.equal(seen.size, 6);
  // Days before the start keep their missions (ids already started or rewarded).
  const pool = engine.catalog.themes.filter((t) => t.dailyEligible);
  for (const old of ["2026-11-07", "2026-11-08", "2026-11-13"]) {
    const n = Math.floor(Date.parse(old + "T00:00:00Z") / 86400000);
    assert.deepEqual(engine.missions(old).map((m) => m.themeId),
        [0, 1, 2].map((i) => pool[(n + i * 11) % pool.length].id));
    assert.equal(engine.missions(old)[2].label, "Büyük görev");
  }
});

test("Detailed positions fit their slots; bare and prefixed names agree", () => {
  const slot = engine.catalog.formations[0].slots[1]; // LB: "Defender - Left-Back"
  assert.ok(engine.positionFits({position: "Defender", detailedPosition: "Left-Back"}, slot));
  assert.ok(!engine.positionFits({position: "Defender", detailedPosition: "Centre-Back"}, slot));
  assert.ok(engine.positionFits({position: "Defender", detailedPosition: ""}, slot));
});

test("One club credits at most three links; dual nationals count once", () => {
  const formation = engine.catalog.formations.find((f) => f.id === "4-3-3");
  const same = Array.from({length: 11}, (_, i) => ({id: i, clubIds: [7]}));
  assert.deepEqual(engine.creditedLinks(same, formation), {links: 3, raw: 14});
  // Two shared clubs per pair: the matching spreads them to credit six.
  const two = Array.from({length: 11}, (_, i) => ({id: i, clubIds: [7, 8]}));
  assert.equal(engine.creditedLinks(two, formation).links, 6);
  const mission = {links: 6, twoStar: 9, threeStar: 12, countries: 3};
  assert.equal(engine.starsFor(mission, {links: 5, countries: 9}), 0);
  assert.equal(engine.starsFor(mission, {links: 6, countries: 2}), 0);
  assert.equal(engine.starsFor(mission, {links: 8, countries: 3}), 1);
  assert.equal(engine.starsFor(mission, {links: 9, countries: 3}), 2);
  assert.equal(engine.starsFor(mission, {links: 12, countries: 3}), 3);
});

test("Three distinct daily missions rotate; reset is at midnight in Türkiye", () => {
  for (let i = 0; i < 62; i++) {
    const ms = engine.missions(engine.dayKey(now + i * 86400000));
    assert.equal(new Set(ms.map((m) => m.themeId)).size, 3);
    assert.equal(new Set(ms.map((m) => m.formationId)).size, 3);
    assert.equal(ms.reduce((n, m) => n + m.reward, 0), 90);
    for (const m of ms) {
      const f = engine.catalog.formations.find((x) => x.id === m.formationId);
      assert.equal(m.maxLinks, f.adjacency.reduce((n, row) => n + row.length, 0) / 2);
      assert.ok(m.links < m.twoStar && m.twoStar < m.threeStar && m.threeStar <= m.maxLinks);
      assert.equal(m.extraPrice, m.reward / 2);
    }
  }
  assert.equal(engine.dayKey(Date.parse("2026-09-17T20:59:59Z")), "2026-09-17");
  assert.equal(engine.dayKey(Date.parse("2026-09-17T21:00:00Z")), "2026-09-18");
  assert.throws(() => engine.missions("2026-99-88"), /geçersiz/);
});

test("Flutter scoring fixtures stay in agreement with the canonical server scorer", () => {
  const cases = JSON.parse(fs.readFileSync(
      path.join(__dirname, "../../test/support/squad_scoring_cases.json"), "utf8"));
  assert.equal(cases.length, 31);
  for (const row of cases) {
    const m = row.mission;
    assert.deepEqual(engine.evaluate(m.themeId, m.formationId, row.ids, m.budget), row.score);
  }
});

test("Free attempts exhaust at three; paid entry is explicit, atomic in state and capped", () => {
  const state = wallet(30);
  for (let i = 1; i <= 3; i++) abandon(state, start(state, i).run);
  assert.equal(state.balances.coins, 30);
  assert.throws(() => start(state, 4), /ücretsiz/);
  for (let i = 4; i <= 6; i++) {
    const run = start(state, i, false, daily[0], now, "coins").run;
    assert.equal(run.payment, "coins");
    abandon(state, run);
  }
  // An extra attempt costs half the mission reward (10 for Isınma).
  assert.equal(state.balances.coins, 0);
  assert.equal(state.lifetimeSpent, 30);
  assert.equal(Object.keys(state.purchases).length, 3);
  assert.throws(() => start(state, 7, false, daily[0], now, "coins"), /ek deneme limiti/);
});

test("Repeated starts resume one active run and never double-charge", () => {
  const state = wallet(10);
  for (let i = 1; i <= 3; i++) abandon(state, start(state, i).run);
  const first = start(state, 4, false, daily[0], now, "coins").run;
  assert.equal(start(state, 4, false, daily[0], now, "coins").run.id, first.id);
  assert.equal(start(state, 5, false, daily[0], now, "coins").run.id, first.id);
  assert.equal(state.balances.coins, 0);
  assert.equal(state.squadChallenge.paidUsed, 1);
  assert.throws(() => start(state, 6, false, daily[1], now, "coins"), /açık görevine/);
});

test("A stored run's star bonus comes back as an object after RTDB turns it into an array", () => {
  // RTDB reads {2: 5, 3: 10} back as [null, null, 5, 10] (integer keys, max < 2 x count);
  // the app reads it as a map, so the hub broke for anyone with an open mission.
  const state = wallet(0); const run = start(state, 1).run;
  const stored = JSON.parse(JSON.stringify(state));
  stored.squadChallenge.active.mission.starBonus = [null, null, 5, 10];
  stored.squadChallenge.runs[run.id].mission.starBonus = [null, null, 5, 10];
  const hub = engine.apply(stored, "status", {}, now, false).hub;
  assert.deepEqual(hub.active.mission.starBonus, engine.STAR_BONUS);
  assert.deepEqual(start(stored, 1).run.mission.starBonus, engine.STAR_BONUS);
  assert.deepEqual(JSON.parse(JSON.stringify(stored.squadChallenge.active.mission.starBonus)), [null, null, 5, 10]);
});

test("Win reward is server-computed once; retry returns the same result", () => {
  const state = wallet(0);
  const run = start(state, 1).run;
  const response = finish(state, run);
  const paid = 20 + (engine.STAR_BONUS[response.run.result.stars] || 0);
  assert.ok(response.run.result.stars >= 1);
  assert.equal(response.run.result.reward, paid);
  assert.equal(state.balances.coins, paid);
  assert.equal(finish(state, run).run.result.reward, paid);
  assert.equal(state.balances.coins, paid);
  assert.equal(state.squadChallenge.completedTotal, 1);
  assert.equal(Object.keys(state.claims).length, 1);
  assert.throws(() => start(state, 2), /zaten aldın/);
  assert.equal(state.squadChallenge.freeUsed, 1);
  assert.throws(() => finish(state, run, [...ids].reverse()), /başka bir kadro/);
});

test("Forged player ids, duplicates, bad positions and over-budget XIs earn nothing", () => {
  const state = wallet();
  const run = start(state, 1).run;
  for (const players of [Array(11).fill(ids[0]), ids.slice(1), [-999, ...ids.slice(1)], [...ids].reverse()]) {
    assert.throws(() => finish(state, run, players));
    assert.equal(state.balances.coins, 200);
    assert.equal(state.squadChallenge.active.id, run.id);
  }
  assert.throws(() => engine.evaluate(daily[0].themeId, "4-3-3", ids, 1), /kredisi/);
  const other = wallet();
  assert.throws(() => finish(other, run), /bulunamadı/);
});

test("Premium gives attempts, not extra rewards or weaker goals; expiry restores limits", () => {
  const state = wallet(0);
  for (let i = 1; i <= 12; i++) abandon(state, start(state, i, true).run);
  assert.equal(state.squadChallenge.freeUsed, 0);
  assert.equal(state.balances.coins, 0);
  assert.equal(engine.status(state, now, true).dailyMaxCoins, 120);
  for (let i = 13; i <= 15; i++) abandon(state, start(state, i, false).run);
  assert.throws(() => start(state, 16), /ücretsiz/);
  assert.throws(() => start(state, 17, false, daily[0], now, "coins"), /Link Coin/);
});

test("Rollover restores free entries and preserves an unfinished paid-for draft", () => {
  const state = wallet();
  const run = start(state, 1).run;
  const tomorrow = now + 86400000;
  const hub = engine.apply(state, "status", {}, tomorrow, false).hub;
  assert.equal(hub.freeRemaining, 3);
  assert.equal(hub.active.id, run.id);
  const won = finish(state, run, ids, tomorrow).run.result;
  assert.equal(state.balances.coins, 200 + won.reward);
  assert.ok(won.reward >= 20);
  assert.equal(state.squadChallenge.freeUsed, 0);
  assert.throws(() => start(state, 2, false, daily[0], tomorrow), /yenilendi/);
  const mission = engine.missions(engine.dayKey(tomorrow))[0];
  const next = start(state, 3, false, mission, tomorrow).run;
  assert.equal(next.payment, "free");
});

test("Abandon is idempotent and does not refund or allow a late reward", () => {
  const state = wallet();
  const run = start(state, 1).run;
  abandon(state, run);
  abandon(state, run);
  assert.equal(state.squadChallenge.freeUsed, 1);
  assert.throws(() => finish(state, run), /kapatılmış/);
  assert.equal(state.squadChallenge.active, null);
});

test("Korean players carry single South Korea nationality and dual nationals stay consistent", () => {
  for (const p of engine.catalog.players) {
    assert.ok(!p.countries.includes("Korea") && !p.countries.includes("South"), p.name);
  }
  for (const name of ["Heung-min Son", "Min-jae Kim", "Jin-su Kim"]) {
    const p = engine.catalog.players.find((x) => x.name === name);
    assert.deepEqual(p.countries, ["South Korea"], name);
  }
  // Dual-national check: passportless rejects overlapping secondary nationality,
  // while countrySet counts each player's primary nationality once.
  const bjk = engine.catalog.themes.find((t) => t.id === "bjk_fb");
  const kim = engine.catalog.players.find((x) => x.name === "Min-jae Kim");
  assert.equal(engine.catalog.continents[kim.countries[0]], "asia");
  assert.equal(bjk.players.includes(kim.id), true);
  const passportless = engine.catalog.themes.find((t) => t.id === "passportless");
  const duoIds = solve({themeId: "passportless", formationId: "4-3-3", budget: 160, links: 0, countries: 11});
  assert.equal(engine.evaluate(passportless.id, "4-3-3", duoIds, 160).countries, 11);
});
