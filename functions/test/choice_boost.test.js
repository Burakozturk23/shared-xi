"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const E = require("../choice_engine");
const {clue} = require("../choice");
let seq = 99000; const id = () => (++seq).toString(16).padStart(32, "0");
const root = "economyState/alice";
const metricId = Object.values(E.catalog.metrics).find((m) => m.gatePassed).id;
function setup() {
  return harness({runtimeConfig: {choice: {enabled: true, rewardsEnabled: true}, boosts: {
    enabled: true, betaUids: {alice: true}, readyModes: {higher_lower_training: true, blind_ranking_training: true}}},
  economyState: {alice: {balances: {coins: 1000}}}}, {omitEmptyObjects: true});
}
const prepare = async (h, mode, extra = {}) => (await h.call("prepareChoice", {mode, metricId,
  version: E.catalog.version, training: true, size: 5, requestId: id(), ...extra})).session;
const request = (r, extra) => ({mode: r.mode, sessionId: r.id, revision: r.revision, requestId: id(), ...extra});
const act = async (h, r, extra) => (await h.call("actChoice", request(r, extra))).session;
const start = async (h, mode, extra) => act(h, await prepare(h, mode, extra), {action: "confirm"});
const raw = (h, r) => E.hydrate(h.read(root + "/choice/sessions/" + r.id));
const help = (r, extra = {}) => ({action: "hint", questionId: r.question?.id || r.current?.id,
  paymentSource: "coins", boostId: "boost_basic", expectedPriceCoins: 25, ...extra});
for (const mode of ["higher_lower", "blind_ranking"]) {
  test(`${mode}: explicit training, truthful range and atomic purchase without extra secrets`, async () => {
    const h = setup(); let r = await start(h, mode);
    assert.equal(r.training, true); assert.equal(r.practice, true);
    assert.equal(r.support.products[0].priceCoins, 25);
    const info = clue(raw(h, r)); const state = raw(h, r);
    const value = mode === "higher_lower" ?
      state.question[state.question.knownSide === 0 ? "rightValue" : "leftValue"] :
      Object.values(state.values).filter((x) => x > state.values[info.target]).length + 1;
    assert.ok(info.low <= value && value <= info.high);
    // Ranking hints only name the half of the list, not the exact place.
    if (mode === "blind_ranking") assert.match(info.text, /^İstatistikte listenin (üst|alt) yarısında\.$/);
    const input = request(r, help(r));
    const [a, b] = await Promise.all([h.call("actChoice", input), h.call("actChoice", input)]);
    assert.deepEqual(a, b); r = a.session;
    assert.equal(r.trainingHint, info.text); assert.equal(h.read(root + "/balances/coins"), 975);
    assert.equal(r.values, undefined); assert.equal(r.orderedCandidateIds, undefined);
    assert.equal(r.support.assisted, true);
    await assert.rejects(h.call("actChoice", {...input, paymentSource: "stock"}), {code: "invalid-argument"});
    await assert.rejects(act(h, r, help(r)), {code: "failed-precondition"});
    assert.equal(h.read(root + "/balances/coins"), 975);
  });
}
test("normal games and personal preference cannot receive training support or forge a prepare retry", async () => {
  const h = setup(); const r = await start(h, "higher_lower", {training: false});
  assert.equal(r.support, undefined); await assert.rejects(act(h, r, help(r)), {code: "permission-denied"});
  const other = setup();
  await assert.rejects(prepare(other, "this_or_that", {bracketId: "prime_battles_32", size: 16}),
      {code: "permission-denied"});
  await assert.rejects(prepare(other, "blind_ranking", {type: "personal", themeId: "favorites"}),
      {code: "permission-denied"});
  const requestId = id(); await prepare(other, "higher_lower", {requestId, training: false});
  await assert.rejects(prepare(other, "higher_lower", {requestId}), {code: "invalid-argument"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
});
test("perfect assisted training cannot create normal records, rewards, daily claims or mastery", async () => {
  const h = setup(); let r = await start(h, "blind_ranking"); r = await act(h, r, help(r));
  const state = raw(h, r);
  const order = Object.keys(state.values).sort((a, b) => state.values[b] - state.values[a]);
  while (!r.finished) {
    r = await act(h, r, {action: "place", candidateId: r.current.id, slot: order.indexOf(r.current.id)});
  }
  assert.equal(r.score, 100); assert.equal(r.earnedCoins, 0);
  // Only a separate training record is kept; normal records, claims and mastery stay empty.
  const records = Object.values(h.read(root + "/choice/records"));
  assert.equal(records.length, 1); assert.equal(records[0].training, true); assert.equal(records[0].best, 100);
  assert.equal(h.read(root + "/choice/claims"), null);
  assert.equal(h.read(root + "/choice/daily"), null); assert.equal(h.read("progressionState/alice"), null);
  const archive = (await h.call("getChoice", {mode: "blind_ranking"})).archive;
  assert.equal(archive[0].training, true); assert.equal(archive[0].support.assisted, true);
});
test("training verified ad recovers at next question and cannot be used offline or in a normal game", async () => {
  const h = setup(); let r = await start(h, "higher_lower"); const service = h.context.lbChoiceService();
  const benefit = await service.prepareHint("alice", "choice_training_hint", {sessionId: r.id, boostId: "boost_basic"});
  assert.equal(benefit.requireVerifiedAd, true);
  const receipt = {id: "c6".repeat(24), context: benefit.context}; await service.settleHint("alice", receipt);
  const q = raw(h, r).question;
  const direction = (q.knownSide === 0 ? q.rightValue > q.leftValue : q.leftValue > q.rightValue) ? "higher" : "lower";
  r = await act(h, r, {action: "guess", questionId: q.id, direction});
  await service.settleHint("alice", receipt);
  assert.equal(h.read(root + "/inventory/boost_basic/quantity"), 1);
  await assert.rejects(h.call("replayChoice", {mode: r.mode, events: [request(r, help(r))]}),
      {code: "invalid-argument"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
});
test("expired training, wrong price and foreign account preserve wallet", async () => {
  const h = setup(); const r = await start(h, "higher_lower");
  await assert.rejects(act(h, r, help(r, {expectedPriceCoins: 0})), {code: "failed-precondition"});
  await assert.rejects(h.call("actChoice", request(r, help(r)), {uid: "bob"}), {code: "not-found"});
  h.setTime(raw(h, r).expiresAt + 1);
  await assert.rejects(act(h, r, help(r)), {code: "failed-precondition"});
  assert.equal((await h.call("getChoice", {mode: r.mode})).session.finished, true);
  assert.equal(h.read(root + "/balances/coins"), 1000);
});

test("higher/lower clue uses quantile bands with proper EUR, unit, year and ratio formatting", () => {
  const mkRun = (idKey, value, scope = "all") => ({
    mode: "higher_lower",
    training: true,
    finished: false,
    phase: "active",
    metricId: idKey,
    scope,
    boostPolicy: {version: 1, products: ["boost_basic"]},
    question: {id: "q1", knownSide: 0, leftValue: 1, rightValue: value},
    placements: [],
    orderedCandidateIds: [],
    trainingHints: {},
  });
  // EUR: peak_market_value distribution must not collapse into a >30% mega-band.
  const mvRows = E.list(E.catalog.metrics.peak_market_value.groups.all);
  const mvBins = new Map();
  for (const row of mvRows) {
    const info = clue(mkRun("peak_market_value", row.value));
    assert.ok(info.low <= row.value && row.value <= info.high);
    assert.ok(info.low < info.high);
    assert.match(info.text, /^Gizli değer €\d+(,\d)?M–€\d+(,\d)?M aralığında\.$/);
    const k = `${info.low}-${info.high}`;
    mvBins.set(k, (mvBins.get(k) || 0) + 1);
  }
  assert.ok(Math.max(...mvBins.values()) / mvRows.length <= 0.30,
      `largest EUR band: ${Math.max(...mvBins.values()) / mvRows.length}`);
  // Skewed goals: laliga_goals and ucl_goals.
  for (const key of ["laliga_goals", "ucl_goals"]) {
    const rows = E.list(E.catalog.metrics[key].groups.all);
    const bins = new Map();
    for (const row of rows) {
      const info = clue(mkRun(key, row.value));
      assert.ok(info.low <= row.value && row.value <= info.high);
      assert.ok(info.low < info.high);
      assert.match(info.text, /^Gizli değer [\d.]+–[\d.]+ gol aralığında\.$/);
      const k = `${info.low}-${info.high}`;
      bins.set(k, (bins.get(k) || 0) + 1);
    }
    if (key === "laliga_goals") {
      assert.ok(Math.max(...bins.values()) / rows.length <= 0.35,
          `largest laliga band: ${Math.max(...bins.values()) / rows.length}`);
    }
  }
  // Height and birth_year.
  const hInfo = clue(mkRun("height_cm", 183));
  assert.match(hInfo.text, /^Gizli değer \d+–\d+ cm aralığında\.$/);
  const yInfo = clue(mkRun("birth_year", 1994));
  assert.match(yInfo.text, /^Gizli değer \d{4}–\d{4} aralığında\.$/);
  // Ratio metric (goals per match): comma two-decimal formatting.
  const ratioCat = structuredClone(E.catalog);
  ratioCat.metrics.gpg = {id: "gpg", unit: "gol/maç", gatePassed: true,
    groups: {all: Array.from({length: 120}, (_, i) => ({id: "p" + i, value: (i + 1) / 100}))}};
  const rInfo = clue(mkRun("gpg", 0.55), ratioCat);
  assert.match(rInfo.text, /^Gizli değer \d+,\d{2}–\d+,\d{2} gol\/maç aralığında\.$/);
});

test("blind ranking v1 blocks hint on the last forced empty slot", async () => {
  const h = setup();
  let r = await start(h, "blind_ranking");
  for (let slot = 0; slot < 4; slot++) {
    r = await act(h, r, {action: "place", candidateId: r.current.id, slot});
  }
  assert.throws(() => clue(raw(h, r)), {code: "failed-precondition"});
  await assert.rejects(act(h, r, help(r)), {code: "failed-precondition"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
});
