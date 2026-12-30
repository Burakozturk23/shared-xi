"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const E = require("../choice_engine");
const {finalize, state, dayFor} = require("../choice");
const {harness} = require("./support/economy_harness");
let seq = 0; const id = () => (++seq).toString(16).padStart(32, "0");
const setup = () => harness({runtimeConfig: {choice: {enabled: true, rewardsEnabled: true}, energy: {
  enabled: true, percent: 100, sessionModes: E.modes}}}, {omitEmptyObjects: true});
const prepare = async (h, mode, extra = {}) => (await h.call("prepareChoice", {mode, version: E.catalog.version,
  requestId: id(), clientVersion: 1, ...extra})).session;
const act = async (h, r, extra) => (await h.call("actChoice", {mode: r.mode, sessionId: r.id,
  revision: r.revision, requestId: id(), ...extra})).session;
const start = async (h, mode, extra) => act(h, await prepare(h, mode, extra), {action: "confirm"});
function fixture() {
  const c = structuredClone(E.catalog); const rows = [];
  for (let i = 1; i <= 240; i++) {
    const player = "test" + i; c.players[player] = {id: player, name: player}; rows.push({id: player, value: i});
  }
  c.metrics.fixture = {id: "fixture", gatePassed: true, groups: {test_scope: rows}}; return c;
}
const c = fixture();
const engine = (mode, extra = {}) => E.create(c, {mode, requestId: id(), metricId: "fixture", ...extra}, 1);
function win(r) {
  while (!r.finished) {
    const b = E.bracket(r.orderedCandidateIds, r.history); E.act(c, r, {action: "choose", candidateId: b.leftId});
  }
}
test("choice catalog: eight distinct themes, exact formats, no 128-club option", () => {
  assert.equal(Object.keys(E.catalog.themes).length, 8);
  for (const theme of Object.values(E.catalog.themes)) {
    assert.equal(theme.candidateCount, theme.type === "club" ? 64 : 128);
    if (theme.type === "club") assert.equal(theme.formats[128], undefined);
    for (const [size, f] of Object.entries(theme.formats)) {
      assert.equal(f.candidateIds.length, +size); assert.equal(new Set(f.candidateIds).size, +size);
      assert.ok(f.candidateIds.every((id) => E.catalog.candidates[id].legacyId));
    }
  }
});
test("only reviewed statistics are playable; tournament cards stay unverified", () => {
  const metrics = Object.values(E.catalog.metrics);
  assert.deepEqual(metrics.map((m) => m.id).sort(), ["birth_year", "bundesliga_goals", "height_cm",
    "international_caps", "international_goals", "laliga_goals", "ligue1_goals", "peak_market_value", "pl_goals",
    "seriea_goals", "super_lig_goals", "ucl_appearances", "ucl_goals"]);
  for (const m of metrics) {
    assert.equal(m.gatePassed, true, m.id); assert.ok(m.scopeLabel, m.id); assert.ok(m.sources.length, m.id);
  }
  assert.ok(Object.values(E.catalog.candidates).every((p) => p.contentStatus === "needs_review"));
});
test("tournament all sizes require N-1 decisions, undo crosses a round and corrupt history fails", () => {
  for (const size of [16, 32, 64, 128]) {
    const r = engine("this_or_that", {bracketId: "prime_battles_32", size});
    for (let i = 0; i < size / 2; i++) {
      E.act(c, r, {action: "choose",
        candidateId: E.bracket(r.orderedCandidateIds, r.history).leftId});
    }
    assert.equal(E.bracket(r.orderedCandidateIds, r.history).roundSize, size / 2);
    E.act(c, r, {action: "undo"}); assert.equal(E.bracket(r.orderedCandidateIds, r.history).roundSize, size);
    win(r); assert.equal(r.history.length, size - 1); assert.equal(r.championId, r.orderedCandidateIds[0]);
    const bad = structuredClone(r.history); bad[2].winnerId = "forged";
    assert.throws(() => E.bracket(r.orderedCandidateIds, bad));
  }
});
test("tournament projection strips private seeds and old claim strings; seasons are labels only", () => {
  const r = engine("this_or_that", {bracketId: "prime_battles_32"}); const pub = E.publicRun(c, r);
  assert.equal(pub.privateSeed, undefined);
  for (const p of Object.values(pub.candidates)) {
    assert.equal(p.legacyHighlight, undefined); assert.deepEqual(p.verifiedFacts, []);
    // Unverified seasons appear only as an identifying label, never as a sourced fact.
    assert.ok(p.seasonKey); assert.equal(p.seasonLabelOnly, true);
  }
});
test("tournament draws differ per game; duplicate names stay apart by label; today's bracket is shared", () => {
  const draws = new Set();
  for (let i = 0; i < 10; i++) {
    draws.add(engine("this_or_that", {bracketId: "prime_battles_32"}).orderedCandidateIds.join());
  }
  assert.ok(draws.size >= 9);
  const r = engine("this_or_that", {bracketId: "turkish_peak_squads_64", size: 64});
  const shown = Object.values(E.publicRun(c, r).candidates).map((p) => p.name + " " + p.seasonKey);
  assert.equal(new Set(shown).size, shown.length);
  const a = E.create(c, {mode: "this_or_that", daily: true, requestId: "a".repeat(32)}, 1700000000000);
  const b = E.create(c, {mode: "this_or_that", daily: true, requestId: "b".repeat(32)}, 1700000000000);
  assert.equal(a.bracketId, b.bracketId); assert.deepEqual(a.orderedCandidateIds, b.orderedCandidateIds);
  assert.equal(a.size, 16); assert.ok(a.daily);
  E.act(c, a, {action: "choose", candidateId: a.orderedCandidateIds[0]}); E.act(c, a, {action: "undo"});
  assert.equal(a.undos, 1);
});
test("ranking pair score excludes ties and counts tie-group exact positions", () => {
  assert.deepEqual(E.score([5, 4, 3, 2, 1]), {score: 100, exactMatches: 5, comparable: 10, correct: 10});
  assert.equal(E.score([1, 2, 3, 4, 5]).score, 0);
  assert.deepEqual(E.score([5, 5, 3, 2, 1]), {score: 100, exactMatches: 5, comparable: 9, correct: 9});
  assert.throws(() => E.score([0, 0, 0, 0, 0]));
});
test("objective ranking exact 5/10 unique diverse players and no future or value leak", () => {
  for (const size of [5, 10]) {
    for (let i = 0; i < 30; i++) {
      const r = engine("blind_ranking", {size}); assert.equal(new Set(r.orderedCandidateIds).size, size);
      assert.ok(new Set(Object.values(r.values)).size >= (size === 5 ? 4 : 7));
      const correctOrder = [...r.orderedCandidateIds].sort((a, b) => r.values[b] - r.values[a]);
      for (const player of r.orderedCandidateIds) {
        const pub = E.publicRun(c, r); assert.equal(pub.values, undefined);
        assert.equal(pub.orderedCandidateIds, undefined); assert.equal(pub.privateSeed, undefined);
        assert.equal(pub.current.id, player);
        const slot = correctOrder.indexOf(player);
        E.act(c, r, {action: "place", slot, candidateId: player});
        assert.throws(() => E.act(c, r, {action: "place", slot, candidateId: player}));
      }
      const pub = E.publicRun(c, r); assert.equal(pub.score, 100); assert.equal(pub.exactMatches, size);
      assert.equal(pub.current, undefined);
    }
  }
});
test("personal ranking four themes use unique real identities and never produce objective fields", () => {
  for (const themeId of Object.keys(c.personal)) {
    for (const size of [5, 10]) {
      const r = engine("blind_ranking", {type: "personal", themeId, size});
      for (let slot = 0; slot < size; slot++) {
        assert.ok(c.players[r.orderedCandidateIds[slot]]);
        E.act(c, r, {action: "place", slot, candidateId: r.orderedCandidateIds[slot]});
      }
      const pub = E.publicRun(c, r);
      for (const key of ["score", "exactMatches", "values", "comparable"]) assert.equal(pub[key], undefined);
    }
  }
});
test("higher/lower fresh identities, exact values, difficulty bands, answer lock and hidden projection", () => {
  let higher = 0; let total = 0;
  for (let n = 0; n < 70; n++) {
    const r = engine("higher_lower"); const used = new Set();
    for (let i = 0; i < 23; i++) {
      const q = r.question; assert.ok(q); assert.notEqual(q.leftValue, q.rightValue);
      assert.equal(q.difficulty, i < 3 ? "easy" : i < 9 ? "normal" : i < 19 ? "hard" : "master");
      for (const player of [q.leftId, q.rightId]) {
        assert.equal(used.has(player), false); used.add(player);
      }
      const pub = E.publicRun(c, r); assert.equal(pub.question[q.knownSide ? "leftValue" : "rightValue"], undefined);
      const up = q.knownSide ? q.leftValue > q.rightValue : q.rightValue > q.leftValue;
      higher += Number(up); total++;
      const event = {action: "guess", questionId: q.id, direction: up ? "higher" : "lower"};
      E.act(c, r, event); assert.equal(r.streak, i + 1); assert.throws(() => E.act(c, r, event));
      assert.equal(E.publicRun(c, r).question.leftValue, q.leftValue);
      E.act(c, r, {action: "next"});
    }
  }
  assert.ok(higher / total > .43 && higher / total < .57);
});
test("higher/lower: the first miss spends the joker, the second ends; exhausted identities end safely", () => {
  const r = engine("higher_lower");
  const miss = () => {
    const q = r.question; const up = q.knownSide ? q.leftValue > q.rightValue : q.rightValue > q.leftValue;
    E.act(c, r, {action: "guess", questionId: q.id, direction: up ? "lower" : "higher"});
  };
  assert.throws(() => E.act(c, r, {action: "next"}), /Önce soruyu cevapla/);
  miss(); assert.equal(r.finished, false); assert.equal(r.jokerUsed, true); assert.equal(r.streak, 0);
  E.act(c, r, {action: "next"}); miss();
  assert.equal(r.finished, true); assert.equal(r.streak, 0); assert.ok(E.publicRun(c, r).question.rightValue);
  r.usedIds = c.metrics.fixture.groups.test_scope.map((p) => p.id); assert.equal(E.higherPair(c, r), null);
});
test("ranking uses UTC day while tournament and streak use Istanbul day", () => {
  const t = Date.parse("2026-09-20T22:00:00Z");
  assert.equal(dayFor("blind_ranking", t), "2026-09-20"); assert.equal(dayFor("this_or_that", t), "2026-09-21");
  assert.equal(dayFor("higher_lower", t), "2026-09-21");
});
const total = (s, prefix = "") => Object.entries(s.claims).filter(([k]) => k.startsWith(prefix))
    .reduce((a, [, v]) => a + v.coins, 0);
const complete = (mode, extra) => ({id: id(), mode, dataVersion: "test", phase: "active", finished: true,
  completed: mode !== "higher_lower", practice: false, ...extra});
test("streak thresholds pay only difference, shared six coin cap, eight lifetime achievement coins", () => {
  const s = state();
  for (const [metricId, streak] of [["a", 5], ["a", 10], ["a", 20], ["a", 20], ["b", 20], ["c", 20]]) {
    const r = complete("higher_lower", {metricId, streak}); finalize(s, r, 1, true); finalize(s, r, 1, true);
  }
  assert.equal(total(s, "streak__"), 6); assert.equal(total(s, "hl__"), 8); assert.equal(total(s), 14);
});
test("tournament quotas include theme-size uniqueness, lifetime caps and central daily mission", () => {
  const s = state(); const candidate = Object.keys(c.candidates)[0];
  for (const [i, type] of ["player", "player", "club", "club", "player"].entries()) {
    const r = complete("this_or_that", {bracketId: "theme" + (i === 1 ? 0 : i), size: 128, type,
      contentVerified: true, orderedCandidateIds: [candidate], history: []}); finalize(s, r, 1, true, c);
  }
  assert.equal(total(s, "complete__"), 10); assert.equal(total(s, "tot__"), 8);
  assert.equal(s.daily["mission__1970-01-01"].status, "pending");
});
test("ranking shared first-two quota and all eleven lifetime achievement coins", () => {
  const s = state();
  for (const [i, type] of ["objective", "objective", "objective", "personal"].entries()) {
    const r = complete("blind_ranking", {type, size: 10, metricId: "metric" + i,
      score: 100, exactMatches: 10, comparable: 45, values: {}, placements: []}); finalize(s, r, 1, true, c);
  }
  assert.equal(total(s, "rank__"), 6); assert.equal(total(s, "br__"), 11);
});
test("real callables validate gates before energy and unreviewed tournament is free practice", async () => {
  await assert.rejects(prepare(harness(), "blind_ranking", {type: "personal", themeId: "favorites"}),
      {code: "failed-precondition"});
  const h = setup();
  await assert.rejects(prepare(h, "higher_lower", {metricId: "not_a_metric"}));
  assert.equal(h.read("economyState/alice/energy"), null);
  const r = await start(h, "this_or_that", {bracketId: "prime_battles_32"});
  assert.equal(r.practice, true); assert.equal(h.read("economyState/alice/energy/balance"), 6);
});
test("energy reserve cancel and concurrent confirm retry debit once; account and revision isolation", async () => {
  const h = setup(); const extra = {type: "personal", themeId: "favorites", size: 5};
  let r = await prepare(h, "blind_ranking", extra); await act(h, r, {action: "cancel"});
  assert.equal(h.read("economyState/alice/energy/balance"), 6);
  r = await prepare(h, "blind_ranking", extra); const event = {action: "confirm", requestId: id()};
  const [a, b] = await Promise.all([act(h, r, event), act(h, r, event)]);
  assert.equal(a.revision, b.revision); assert.equal(h.read("economyState/alice/energy/balance"), 5);
  await h.call("getChoice", {mode: r.mode}); assert.equal(h.read("economyState/alice/energy/balance"), 5);
  await assert.rejects(h.call("actChoice", {mode: r.mode, sessionId: r.id, revision: a.revision,
    requestId: id(), action: "finish"}, {uid: "bob"}), {code: "not-found"});
  await assert.rejects(act(h, r, {action: "place", slot: 0, candidateId: a.current.id}), {code: "aborted"});
});
test("personal completion is archived/awarded once and guest practice cannot earn after linking", async () => {
  for (const guest of [false, true]) {
    const h = setup(); h.setLinked("alice", !guest);
    let r = await start(h, "blind_ranking", {type: "personal", themeId: "favorites", size: 5});
    h.setLinked("alice", true);
    for (let slot = 0; slot < 4; slot++) r = await act(h, r, {action: "place", slot, candidateId: r.current.id});
    const event = {action: "place", slot: 4, candidateId: r.current.id, requestId: id()};
    const [a, b] = await Promise.all([act(h, r, event), act(h, r, event)]);
    assert.equal(a.earnedCoins, guest ? 0 : 4); assert.equal(a.earnedCoins, b.earnedCoins);
    const s = h.read("economyState/alice/choice"); assert.equal(Object.keys(s.archive).length, 1);
    assert.equal(Object.keys(s.records || {}).length, 0); assert.equal(Object.keys(s.pending || {}).length, 0);
    assert.equal(total(state(s)), guest ? 0 : 4);
  }
});
test("offline tournament replay is atomic, tolerates accepted prefix and rejects post-final undo", async () => {
  const h = setup(); const s = await start(h, "this_or_that", {bracketId: "prime_battles_32"});
  const r = E.hydrate(h.read(`economyState/alice/choice/sessions/${s.id}`)); const events = [];
  while (!r.finished) {
    const event = {mode: r.mode, sessionId: r.id, revision: r.revision++, requestId: id(), action: "choose",
      candidateId: E.bracket(r.orderedCandidateIds, r.history).leftId};
    E.act(c, r, event); events.push(event);
  }
  const bad = structuredClone(events); bad[7].candidateId = "invalid";
  await assert.rejects(h.call("replayChoice", {mode: r.mode, events: bad}));
  assert.equal(h.read(`economyState/alice/choice/sessions/${r.id}/revision`), s.revision);
  await h.call("actChoice", events[0]);
  const final = await h.call("replayChoice", {mode: r.mode, events});
  const again = await h.call("replayChoice", {mode: r.mode, events});
  assert.equal(final.session.completed, true); assert.equal(again.session.revision, 16);
  assert.equal(final.archive.length, 1); assert.equal(final.session.history.length, 15);
  await assert.rejects(act(h, final.session, {action: "undo"}), {code: "failed-precondition"});
});
test("interrupted XP projection repairs outbox, duplicate payload binding rejects altered event", async () => {
  const h = setup(); let r = await start(h, "blind_ranking", {type: "personal", themeId: "favorites", size: 5});
  for (let slot = 0; slot < 4; slot++) r = await act(h, r, {action: "place", slot, candidateId: r.current.id});
  const event = {mode: r.mode, sessionId: r.id, revision: r.revision, requestId: id(), action: "place", slot: 4,
    candidateId: r.current.id};
  h.failNext("progressionProfiles/alice");
  await assert.rejects(h.call("actChoice", event), /Simulated interrupted write/);
  await h.call("actChoice", event); await h.call("getChoice", {mode: r.mode});
  assert.equal(h.read("economyState/alice/balances/coins"), 4);
  assert.equal(h.read("progressionState/alice/lifetimeXp"), 8);
  assert.equal(h.read("economyState/alice/choice/pending"), null);
  await assert.rejects(h.call("actChoice", {...event, slot: 3}), {code: "invalid-argument"});
});

test("a bracket rushed under 0.6 s per decision earns nothing; a paced one is paid", () => {
  const s = state(); const candidate = Object.keys(c.candidates)[0];
  const run = (startedAt) => complete("this_or_that", {bracketId: "theme", size: 16, type: "player",
    contentVerified: true, orderedCandidateIds: [candidate], history: [], startedAt});
  const rushed = run(1000); finalize(s, rushed, 1000 + 15 * 500, true, c);
  assert.equal(rushed.earnedCoins, 0); assert.match(rushed.rewardReason, /çok hızlı/);
  const paced = run(1000); paced.bracketId = "other"; finalize(s, paced, 1000 + 15 * 700, true, c);
  assert.ok(paced.earnedCoins > 0);
});
test("completed brackets feed a shared champion count shown on the result", async () => {
  const h = setup(); let s = await start(h, "this_or_that", {bracketId: "prime_battles_32"});
  while (!s.finished) s = await act(h, s, {action: "choose", candidateId: s.leftId});
  await h.call("getChoice", {mode: "this_or_that"});
  const res = await h.call("getChoice", {mode: "this_or_that"});
  // Counted once per bracket, however often the result is reloaded.
  assert.equal(res.community.total, 1); assert.equal(res.community.championShare, 100);
  assert.equal(res.community.top[0].id, s.championId);
  assert.equal(res.community.top[0].seasonKey, E.catalog.candidates[s.championId].seasonKey);
  assert.ok(res.community.top[0].seasonKey);
});
test("higher/lower counts need an absolute gap per band; known side is not a fixed rhythm", () => {
  const counts = structuredClone(c);
  counts.metrics.fixture.unit = "gol";
  const rows = [];
  for (let i = 0; i < 240; i++) rows.push({id: "test" + (i + 1), value: Math.floor(i / 2)});
  counts.metrics.fixture.groups.test_scope = rows;
  const sides = new Set(); let close = 0; let total = 0;
  for (let n = 0; n < 40; n++) {
    const r = E.create(counts, {mode: "higher_lower", requestId: id(), metricId: "fixture"}, 1);
    for (let k = 0; k < 6 && r.question; k++) {
      const q = r.question; total++; sides.add(r.history.length % 2 === q.knownSide ? "a" : "b");
      const floor = {easy: 8, normal: 5, hard: 4, master: 3}[q.difficulty];
      if (Math.abs(q.leftValue - q.rightValue) < floor) close++;
      const up = q.knownSide ? q.leftValue > q.rightValue : q.rightValue > q.leftValue;
      E.act(counts, r, {action: "guess", questionId: q.id, direction: up ? "higher" : "lower"});
      E.act(counts, r, {action: "next"});
    }
  }
  assert.equal(close, 0); assert.ok(total > 100); assert.equal(sides.size, 2);
});
test("finished sessions are pruned to the newest 15 when a new game is prepared", async () => {
  const h = setup(); const sessions = {};
  for (let i = 0; i < 40; i++) {
    const sid = (1000 + i).toString(16).padStart(32, "0");
    sessions[sid] = {id: sid, mode: "this_or_that", finished: true, createdAt: i, completedAt: i};
  }
  h.seed("economyState/alice/choice/sessions", sessions);
  await prepare(h, "this_or_that", {bracketId: "prime_battles_32"});
  const kept = Object.values(h.read("economyState/alice/choice/sessions"));
  assert.equal(kept.length, 16); assert.ok(kept.every((x) => !x.finished || x.completedAt >= 25));
});
test("ranking: a perfect five or 80+ on ten earns the 80 badge; only a perfect ten earns perfection", () => {
  const run = (size, score) => complete("blind_ranking", {type: "objective", size, metricId: "fixture",
    score, exactMatches: 0, comparable: 1, values: {}, placements: []});
  const s = state();
  finalize(s, run(5, 90), 1, true, c); assert.equal(s.claims.br__stat_80, undefined);
  finalize(s, run(5, 100), 1, true, c); assert.ok(s.claims.br__stat_80);
  assert.equal(s.claims.br__stat_perfect, undefined);
  finalize(s, run(10, 100), 1, true, c); assert.ok(s.claims.br__stat_perfect);
});
test("ranking: only one personal list a day is paid; objective lists still are", () => {
  const s = state();
  const personal = () => complete("blind_ranking", {type: "personal", size: 5, themeId: "favorites", placements: []});
  const a = personal(); finalize(s, a, 1, true, c); assert.equal(a.earnedCoins, 2 + 1 + 1);
  const b = personal(); finalize(s, b, 1, true, c);
  assert.equal(b.earnedCoins, 0); assert.match(b.rewardReason, /kişisel/);
  const o = complete("blind_ranking", {type: "objective", size: 5, metricId: "fixture", score: 50, exactMatches: 0,
    comparable: 1, values: {}, placements: []});
  finalize(s, o, 1, true, c); assert.ok(o.earnedCoins >= 2);
});
test("ranking lists hold one close call and never sort the shared catalog", () => {
  const before = c.metrics.fixture.groups.test_scope.map((x) => x.id).join();
  let close = 0;
  for (let i = 0; i < 40; i++) {
    const r = engine("blind_ranking", {size: 10});
    const v = Object.values(r.values).sort((a, b) => a - b);
    if (v.some((x, k) => k && x - v[k - 1] <= Math.max(3, v[k - 1] * 0.1))) close++;
  }
  assert.ok(close >= 36); assert.equal(c.metrics.fixture.groups.test_scope.map((x) => x.id).join(), before);
});

// Reviewed statistics (docs/choice/metric-review.md).
const inPool = (metricId, name) => E.list(E.catalog.metrics[metricId].groups.all)
    .some((x) => E.catalog.players[x.id]?.name === name);
const value = (metricId, name) => E.list(E.catalog.metrics[metricId].groups.all)
    .find((x) => E.catalog.players[x.id]?.name === name)?.value;
test("statistic pools hold real values only: wrong zeros and thin careers stay out", () => {
  assert.equal(inPool("international_caps", "Zlatan Ibrahimović"), false); // the database says 0
  assert.equal(value("international_caps", "Luka Modrić"), 202);
  assert.equal(value("peak_market_value", "Kylian Mbappé"), 200000000);
  assert.equal(inPool("peak_market_value", "Hakan Şükür"), false); // pre-2004 values are understated
  assert.equal(value("ucl_goals", "Lionel Messi"), 78); // with the since-2012 label
  assert.equal(value("pl_goals", "Harry Kane"), 213);
  for (const m of Object.values(E.catalog.metrics)) {
    assert.ok(E.list(m.groups.all).length >= 120, m.id);
    assert.ok(E.list(m.groups.all).every((x) => x.value > 0), m.id);
  }
});
test("close statistics are never asked: every pair keeps the metric's minimum gap at every streak", () => {
  for (const m of Object.values(E.catalog.metrics)) {
    for (const streak of [0, 5, 12, 25]) {
      for (let n = 0; n < 15; n++) {
        const r = E.create(E.catalog, {mode: "higher_lower", metricId: m.id, requestId: id()}, 1);
        r.streak = streak; r.usedIds = [];
        const q = E.higherPair(E.catalog, r);
        assert.ok(q, m.id + " " + streak);
        assert.ok(Math.abs(q.leftValue - q.rightValue) >= (m.minGap || 1), `${m.id} ${q.leftValue} ${q.rightValue}`);
      }
    }
  }
  assert.equal(E.catalog.metrics.birth_year.higherLabel, "Daha genç");
  assert.equal(E.catalog.metrics.height_cm.higherLabel, "Daha uzun");
});
test("ranking lists keep the minimum gap in their close call and work for every metric", () => {
  for (const m of Object.values(E.catalog.metrics)) {
    for (const size of [5, 10]) {
      const r = E.create(E.catalog, {mode: "blind_ranking", type: "objective", size, metricId: m.id,
        requestId: id()}, 1);
      const values = Object.values(r.values).sort((a, b) => a - b);
      assert.equal(values.length, size, m.id);
      const gaps = values.slice(1).map((v, i) => v - values[i]).filter(Boolean);
      assert.ok(gaps.every((g) => g >= (m.minGap || 1)), `${m.id} ${values}`);
    }
  }
});

test("choice catalog resolves 52 V4 playerIds and approves non-season preference formats", async () => {
  const cands = E.catalog.candidates;
  assert.equal(cands.prime_battles_32__suarez_1314.playerId, "44352");
  assert.equal(cands.prime_battles_32__burak_1213.playerId, "4000000108");
  assert.equal(cands.prime_battles_32__gomez_1516.playerId, "6288");
  assert.equal(cands.prime_battles_32__son_2122.playerId, "91845");
  assert.equal(cands.prime_battles_32__nani_1011.playerId, "33706");
  assert.equal(cands.prime_battles_32__fernandinho_1718.playerId, "26267");
  assert.equal(cands.era_clash_64__adriano_legend.playerId, "5876");
  assert.equal(cands.super_lig_legends_64__adriano_correia_b48.playerId, "34495");
  assert.equal(cands.prime_battles_32__marcelo_1617.playerId, "44501");
  assert.equal(cands.super_lig_legends_64__marcelo_guedes_b52.playerId, "52920");
  for (const sz of ["16", "32", "64", "128"]) {
    assert.equal(E.catalog.themes.position_rivalry_64.formats[sz].approved, true);
  }
  assert.equal(E.catalog.themes.era_clash_64.formats["16"].approved, true);
  assert.equal(E.catalog.themes.era_clash_64.formats["32"].approved, true);
  assert.equal(E.catalog.themes.prime_battles_32.formats["16"].approved, false);
  const h = setup();
  let r = await start(h, "this_or_that", {bracketId: "position_rivalry_64", size: 16});
  assert.equal(r.practice, false);
  assert.equal(r.contentVerified, true);
  while (!r.finished) {
    h.setTime(h.now + 1000);
    r = await act(h, r, {action: "choose", candidateId: r.leftId});
  }
  assert.ok(r.earnedCoins > 0);
});
