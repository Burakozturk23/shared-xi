"use strict";
// Teknik direktör criterion (docs/superpowers/specs/2026-11-08-grid-teknik-direktor-design.md).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const E = require("../pvp_engine");
const {harness} = require("./support/economy_harness");
const c = E.catalog;
const isCoach = (k) => k.startsWith("coach:");
const base = (mode) => ({mode, schemaVersion: 1, ruleVersion: E.RULE, dataRevision: c.version});
let serial = 0;
const id = () => (++serial).toString(16).padStart(32, "0");
const auth = (uid) => ({uid, token: {firebase: {identities: {"google.com": [uid]}}}});
const boot = () => harness({runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true,
  rewardsEnabled: true, eloEnabled: true}}}, {omitEmptyObjects: true});
const enter = async (h, uid, mode, action, extra = {}) => (await h.call("enterPvp", {...base(mode),
  action, actionId: id(), playKind: "friend", ...extra}, auth(uid))).room;
const act = async (h, uid, r, action = "poll", extra = {}) => (await h.call("actPvp", {...base(r.mode),
  roomId: r.id, action, revision: r.revision, ...(action === "poll" ? {} : {actionId: id()}), ...extra},
auth(uid))).room;

test("coach criterion matches its members only", () => {
  const k = "coach:coach_269"; // Şenol Güneş
  const members = Object.values(c.players).filter((p) => p.coaches.includes("coach_269"));
  const other = Object.values(c.players).find((p) => !p.coaches.includes("coach_269"));
  assert(members.length >= 15);
  assert(members.every((p) => E.matches(c, p, k)));
  assert.equal(E.matches(c, other, k), false);
  // Catalogs from before coaches (no p.coaches) still answer false instead of throwing.
  const old = {criteria: {[k]: c.criteria[k]}};
  assert.equal(E.matches(old, {clubs: [], countryKeys: [], leagues: []}, k), false);
});

test("online grid_classic board with a coach validates a correct coach-cell answer", async () => {
  let seed = 0;
  while (!(() => {
    const g = E.puzzle(c, "grid_classic", "s" + seed); return [...g.rows, ...g.cols].some(isCoach);
  })()) seed++;
  const h = boot();
  let r = await enter(h, "alice", "grid_classic", "create");
  h.seed(`pvpV1/grid_classic/rooms/${r.id}/seed`, "s" + seed);
  r = await enter(h, "bob", "grid_classic", "join", {code: r.id});
  r = await act(h, "alice", r, "ready"); r = await act(h, "bob", r, "ready");
  h.setTime(new Date(r.startsAt + 100).toISOString());
  await act(h, "alice", r); r = await act(h, "bob", r);
  const g = h.read(`pvpV1/grid_classic/rooms/${r.id}`).puzzle;
  const cell = [...Array(9).keys()].find((i) => isCoach(g.rows[Math.floor(i / 3)]) || isCoach(g.cols[i % 3]));
  r = await act(h, r.turnUid, r, "answer", {targetId: cell, playerId: g.witness[cell]});
  assert(r.owners[cell], "coach cell owned after a correct answer");
});

test("club_club and club_country never draw coach pairs; friend options never offer a coach", () => {
  for (let s = 0; s < 150; s++) {
    for (const mode of ["club_club", "club_country"]) {
      assert(!E.puzzle(c, mode, "p" + s).rounds[0].criteria.some(isCoach));
    }
  }
  assert(!E.pairOptions(c, "club_club", "left", null).some(isCoach));
});

test("grid_random rounds carry at most 2 coach pairs and some boards have one", () => {
  const counts = [];
  for (let s = 0; s < 200; s++) {
    const q = E.puzzle(c, "grid_random", "r" + s);
    assert.equal(q.rounds.length, 5);
    counts.push(q.rounds.filter((p) => p.criteria.some(isCoach)).length);
  }
  assert(Math.max(...counts) <= 2);
  const share = counts.filter(Boolean).length / counts.length;
  assert(share > 0.6 && share < 0.9, String(share));
  // Catalogs without coach pairs still give five rounds.
  const old = {...c, pairs: c.pairs.filter((p) => !p.criteria.some(isCoach))};
  assert.equal(E.puzzle(old, "grid_random", "r1").rounds.length, 5);
});

test("grid_reverse accepted answers list a shared coach", () => {
  const g = c.grids.find((x) => x.rows.some(isCoach));
  const r = g.rows.findIndex(isCoach);
  const ids = g.witness.filter((_, i) => Math.floor(i / 3) === r);
  assert(E.acceptedFor(c, ids).includes(c.criteria[g.rows[r]].label));
});

// Bot Grid (grid_support.js).
const G = require("../grid_support");
const HG = require("../hints/grid");
const coachCount = (p) => [...p.rows, ...p.cols].filter(isCoach).length;

test("bot classic boards carry at most 2 coaches and never coach x coach", () => {
  const counts = [];
  for (let n = 0; n < 200; n++) {
    const p = G.makePuzzle({pool: [], seed: "coach" + n, minimumAnswers: 1, rules: 2});
    assert(!(p.rows.some(isCoach) && p.cols.some(isCoach)), "coach on both axes");
    counts.push(coachCount(p));
    for (const a of p.answers) assert(a.length >= 3);
  }
  assert(Math.max(...counts) <= 2);
  const share = counts.filter(Boolean).length / counts.length;
  assert(share > 0.6 && share < 0.9, String(share));
  assert(counts.includes(2));
});

test("restricted club pool keeps the coach rules and fairness", () => {
  const pool = [141, 36, 114, 449].map((x) => "club:" + x).filter((x) => G.catalog.criteria[x]);
  for (let n = 0; n < 40; n++) {
    const p = G.makePuzzle({pool, seed: "tr" + n, minimumAnswers: 2, rules: 2});
    assert(p.rows.every((x) => pool.includes(x)));
    assert(coachCount(p) <= 2 && !p.rows.some(isCoach));
    for (let i = 0; i < 9; i++) assert(p.answers[i].includes(p.witness[i]));
  }
});

test("bot reverse accepts a shared coach by full name or surname", () => {
  let p; let n = 0;
  do p = G.makePuzzle({pool: [], seed: "rev" + n++, minimumAnswers: 1, rules: 2});
  while (!p.cols.some(isCoach) && n < 300);
  assert(p.cols.some(isCoach), "no bot board with a coach column");
  const r = {puzzle: p, rules: 2};
  const axis = 3 + p.cols.findIndex(isCoach);
  const coach = G.common(r, axis).find((k) => k.type === "coach");
  assert(coach, "common() lists the coach");
  assert.equal(G.answerCriterion(G.common(r, axis), coach.label, 2)?.id, coach.id);
  assert.equal(G.answerCriterion(G.common(r, axis), coach.label.split(" ").at(-1), 2)?.id, coach.id);
});

test("bot random can draw a coach pair, at most one per board", () => {
  let withCoach = 0;
  for (let n = 0; n < 60; n++) {
    const r = {seed: "rnd" + n, revision: 0, pairNumber: 0, roundsUsed: 0, pending: null, rows: {}, cols: {},
      pool: [], used: {}, rules: 2, minimumAnswers: 1};
    let coaches = 0;
    for (let k = 0; k < 3; k++) {
      G.makePair(r);
      if (r.pending.criteria.some(isCoach)) coaches++;
      r.rows[k] = r.pending.criteria[0]; r.cols[k] = r.pending.criteria[1]; r.pending = null; r.roundsUsed++;
    }
    assert(coaches <= 1);
    if (coaches) withCoach++;
  }
  assert(withCoach > 20 && withCoach < 55, String(withCoach));
});

test("Kriter türü hint can say Teknik direktör", () => {
  assert.equal(HG.TYPE.coach, "Teknik direktör");
});

test("online grid_reverse only draws boards without coaches (the app's picker lists clubs and countries)", () => {
  for (let s = 0; s < 150; s++) {
    const g = E.puzzle(c, "grid_reverse", "rv" + s);
    assert(![...g.rows, ...g.cols].some(isCoach), g.id);
  }
  assert(E.puzzle(c, "grid_classic", "s1").rows.length === 3);
});

test("backfilled iconic coach x club combinations validate in both online and bot Grid", () => {
  const cases = [
    ["56386", "coach:coach_783", "club:36"],        // Volkan Sen: Ertuğrul Sağlam x Fenerbahçe
    ["4673", "coach:wd_Q738962", "club:418"],       // Wesley Sneijder: Mustafa Denizli x Real Madrid
    ["4673", "coach:coach_27", "club:141"],         // Wesley Sneijder: José Mourinho x Galatasaray
    ["4000000002", "coach:coach_171", "club:131"],  // Gheorghe Hagi: Fatih Terim x Barcelona
    ["4380", "coach:coach_117", "club:11"],         // Robin van Persie: Vítor Pereira x Arsenal
    ["4000000029", "coach:wd_Q76651", "club:418"],  // Roberto Carlos: Christoph Daum x Real Madrid
  ];
  for (const [pid, coachKey, clubKey] of cases) {
    const p = c.players[pid];
    assert.ok(p, `player ${pid} exists`);
    assert.equal(E.matches(c, p, coachKey), true, `${p.name} matches ${coachKey}`);
    assert.equal(E.matches(c, p, clubKey), true, `${p.name} matches ${clubKey}`);
  }
});

