"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const {definitions} = require("../mission_story_events");
const {content, help} = require("../story_support");
const B = require("../boosts");
let seq = 98000;
const id = () => (++seq).toString(16).padStart(32, "0");
const root = "economyState/alice";
function setup() {
  return harness({runtimeConfig: {boosts: {enabled: true, betaUids: {alice: true},
    readyModes: Object.fromEntries(definitions.map((d) => [d[1], true]))}},
  economyState: {alice: {balances: {coins: 1000}, inventory: {boost_strong: {itemType: "boost", quantity: 2}}}}},
  {omitEmptyObjects: true});
}
const first = (mode) => Object.values(content(mode).targets)[0];
const load = (h, mode, target = first(mode).task.id) => h.call("getStorySupport", {mode, targetId: target});
const request = (mode, view, extra = {}) => ({mode, targetId: first(mode).task.id,
  contentVersion: view.contentVersion, sessionId: view.session.id, revision: view.session.revision,
  requestId: id(), boostId: "boost_basic", paymentSource: "coins", expectedPriceCoins: 25, ...extra});
for (const [collection, mode] of definitions) {
  test(`${mode}: authoritative paid clue, exact retry, mirror and preserved progress`, async () => {
    const h = setup(); h.seed(collection + "/alice", {favorites: ["saved"], oldReceipt: {settled: true}});
    let v = await load(h, mode); assert.equal(v.legacy, false);
    assert.equal(v.session.support.products[0].priceCoins, 25);
    const input = request(mode, v);
    const [a, b] = await Promise.all([h.call("useStorySupport", input), h.call("useStorySupport", input)]);
    assert.deepEqual(a, b); v = a;
    assert.equal(v.hints.boost_basic, first(mode).task.hint);
    assert.equal(v.session.support.assisted, true);
    assert.equal(h.read(root + "/balances/coins"), 975);
    assert.equal(h.read(collection + "/alice/oldReceipt/settled"), true);
    const section = first(mode).section;
    assert.equal(h.read(root + "/storyStates/" + collection + "/supportAssisted/" + section), true);
    await assert.rejects(h.call("useStorySupport", {...input, expectedPriceCoins: 24}), {code: "invalid-argument"});
    await assert.rejects(h.call("useStorySupport", request(mode, v)), {code: "already-exists"});
    const strong = request(mode, v, {boostId: "boost_strong", paymentSource: "stock", expectedPriceCoins: undefined});
    v = await h.call("useStorySupport", strong);
    assert.equal(v.hints.boost_strong, help(first(mode).task, "boost_strong"));
    assert.equal(h.read(root + "/inventory/boost_strong/quantity"), 1);
    assert.equal(h.read(root + "/balances/coins"), 975);
    await h.call("getEnergyStatus");
    assert.equal(h.read(root + "/storyStates/" + collection + "/supportAssisted/" + section), true);
  });
}
test("story completion, stale revision/content, wrong SKU, account and stock cannot debit", async () => {
  const h = setup(); const mode = "derby_day"; const v = await load(h, mode); const input = request(mode, v);
  for (const patch of [{revision: 99}, {contentVersion: "old"}, {boostId: "boost_connection"},
    {paymentSource: "stock"}, {expectedPriceCoins: 0}]) {
    await assert.rejects(h.call("useStorySupport", {...input, ...patch}));
    assert.equal(h.read(root + "/balances/coins"), 1000);
  }
  h.setLinked("alice", false);
  await assert.rejects(h.call("useStorySupport", input), {code: "permission-denied"});
  h.setLinked("alice", true);
  const p = root + "/storyStates/derbyDayState";
  h.seed(p + "/completed/" + input.targetId, h.now);
  await assert.rejects(h.call("useStorySupport", input), {code: "failed-precondition"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
  const other = {uid: "bob", token: {firebase: {identities: {"google.com": ["bob"]}}}};
  await assert.rejects(h.call("useStorySupport", input, other));
});
test("prior task locks and unavailable strong clue never charge", async () => {
  for (const mode of ["player_journey", "nostalgia", "dynasties", "football_docu"]) {
    const h = setup(); const second = Object.values(content(mode).targets)[1];
    await assert.rejects(load(h, mode, second.task.id), {code: "failed-precondition"});
    assert.equal(h.read(root + "/balances/coins"), 1000);
  }
  const mode = "football_docu"; const h = setup();
  const t = Object.values(content(mode).targets).find((t) => t.task.interaction === "boolean" && t.task.stage === 1);
  assert.ok(t); const v = await load(h, mode, t.task.id);
  assert.equal(v.session.support.products.some((p) => p.id === "boost_strong"), false);
  await assert.rejects(h.call("useStorySupport", request(mode, v, {targetId: t.task.id,
    boostId: "boost_strong", expectedPriceCoins: 60})), {code: "failed-precondition"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
});
test("canonical commit survives interrupted compatibility mirror without a second debit", async () => {
  const h = setup(); const mode = "nostalgia"; const v = await load(h, mode); const input = request(mode, v);
  h.failNext("nostalgiaState/alice");
  await assert.rejects(h.call("useStorySupport", input));
  assert.equal(h.read(root + "/balances/coins"), 975);
  const result = await h.call("useStorySupport", input);
  assert.ok(result.hints.boost_basic); assert.equal(h.read(root + "/balances/coins"), 975);
  assert.ok(h.read("nostalgiaState/alice/supportAssisted/" + first(mode).section));
});
test("grandfathered Pro and off-pilot retain old policy; dated new offer requires paid hints", async () => {
  const h = setup(); const pro = {verified: true, plan: "yearly", startedAt: h.now - 1000, expiresAt: h.now + 999999};
  h.seed("premiumState/alice", pro);
  assert.deepEqual(await load(h, "what_if"), {legacy: true});
  h.seed("runtimeConfig/boosts/proOfferCutoverAt", h.now);
  assert.deepEqual(await load(h, "what_if"), {legacy: true});
  h.seed("premiumState/alice/startedAt", h.now);
  assert.equal((await load(h, "what_if")).legacy, false);
  const off = setup(); off.seed("runtimeConfig/boosts/enabled", false);
  assert.deepEqual(await load(off, "what_if"), {legacy: true});
  assert.equal(off.read(root + "/storyStates"), null);
});
test("old unlocked hint and interrupted old purchase remain owned, legacy price cannot bypass new policy", async () => {
  const h = setup(); const mode = "what_if"; const task = first(mode).task;
  h.seed(root + "/purchases/what_if_hint__" + task.id, {priceCoins: 10});
  const v = await load(h, mode);
  assert.equal(v.hints.boost_basic, task.hint); assert.equal(v.hints.boost_strong, task.strongHint);
  assert.equal(h.read(root + "/balances/coins"), 1000);
  const clean = setup();
  const scenario = require("../what_if").catalog.scenarios[0]; const route = scenario.routes[0];
  await assert.rejects(clean.call("buyWhatIfHint", {scenarioId: scenario.id, routeId: route.id}),
      {code: "failed-precondition"});
  assert.equal(clean.read(root + "/balances/coins"), 1000);
});
test("story ad verifies SKU/run, prohibits strong ad and recovers late SSV once", async () => {
  const h = setup(); const mode = "derby_day"; const v = await load(h, mode);
  const input = request(mode, v); const service = h.context.lbStorySupportService();
  const benefit = await service.prepareHint("alice", "story_support_hint", input);
  assert.equal(benefit.requireVerifiedAd, true); assert.equal(benefit.context.boostId, "boost_basic");
  await assert.rejects(service.prepareHint("alice", "story_support_hint", {...input, sessionId: "foreign"}));
  await assert.rejects(service.prepareHint("alice", "story_support_hint", {...input, boostId: "boost_strong"}));
  const receipt = {id: "c".repeat(48), context: benefit.context};
  h.seed(root + "/storyStates/derbyDayState/completed/" + input.targetId, h.now);
  await service.settleHint("alice", receipt); await service.settleHint("alice", receipt);
  assert.equal(h.read(root + "/inventory/boost_basic/quantity"), 1);
  const run = h.read(root + "/storyStates/derbyDayState/supportRuns/" + v.session.id);
  assert.equal(run.adGranted, 1); assert.equal((B.view(run).adCreditsByProduct.boost_basic || 0), 0);
});
test("story credited hint recovers on authoritative completion and survives a full bag", async () => {
  const h = setup(); const mode = "derby_day"; const v = await load(h, mode);
  const input = request(mode, v); const service = h.context.lbStorySupportService();
  const benefit = await service.prepareHint("alice", "story_support_hint", input);
  const receipt = {id: "b5".repeat(24), context: benefit.context};
  await service.settleHint("alice", receipt);
  const stock = root + "/inventory/boost_basic"; h.seed(stock, {quantity: 99, itemType: "boost"});
  await h.call("submitDerbyDay", {version: require("../derby_day").catalog.version,
    taskId: input.targetId, answers: first(mode).task.answerKeys});
  assert.equal(h.read(root + "/storyStates/derbyDayState/supportRuns/" + v.session.id + "/adCredits"), 1);
  h.seed(stock + "/quantity", 98); await load(h, mode); await load(h, mode);
  assert.equal(h.read(stock + "/quantity"), 99);
  assert.equal(h.read(root + "/storyStates/derbyDayState/supportRuns/" + v.session.id + "/adCredits"), 0);
});
function setupV2(inventory = {}) {
  return harness({runtimeConfig: {boosts: {enabled: true, version: 2, betaUids: {alice: true},
    readyModes: Object.fromEntries(definitions.map((d) => [d[1], true]))}},
  economyState: {alice: {balances: {coins: 1000}, inventory: Object.fromEntries(
      Object.entries(inventory).map(([k, q]) => [k, {itemId: k, itemType: "boost", quantity: q}]))}}},
  {omitEmptyObjects: true});
}
test("v2 migrates legacy owned hint free without double charge or blocking re-reads", async () => {
  const h = setupV2({hint_ele: 1, hint_baglanti: 1});
  const mode = "what_if"; const task = first(mode).task;
  h.seed(root + "/purchases/what_if_hint__" + task.id, {priceCoins: 10});
  const v = await load(h, mode);
  assert.equal(v.legacy, false);
  assert.equal(v.hints.ilk_baglanti, task.strongHint);
  assert.equal(v.session.hintMenu.items.find((i) => i.id === "ilk_baglanti").used, true);
  assert.equal(v.session.hintMenu.items.find((i) => i.id === "bir_yanlis").used, true);
  assert.equal(h.read(root + "/balances/coins"), 1000);
  await assert.rejects(h.call("useStorySupport", {mode, targetId: task.id, contentVersion: v.contentVersion,
    sessionId: v.session.id, revision: v.session.revision, requestId: id(), itemId: "ilk_baglanti",
    paymentSource: "coins", expectedPriceCoins: 50}), {code: "already-exists"});
  await assert.rejects(h.context.lbStorySupportService().prepareHint("alice", "story_support_hint",
      {mode, targetId: task.id, contentVersion: v.contentVersion, sessionId: v.session.id,
        itemId: "ilk_baglanti"}), {code: "already-exists"});
  assert.equal(h.read(root + "/balances/coins"), 1000);
});
test("v2 solving a task recovers unused light ad credit even mid-section and respects 99 cap", async () => {
  const h = setupV2();
  const mode = "dynasties";
  const stage1 = Object.values(content(mode).targets)[0];
  const v = await load(h, mode, stage1.task.id);
  const service = h.context.lbStorySupportService();
  const benefit = await service.prepareHint("alice", "story_support_hint", {mode, targetId: stage1.task.id,
    contentVersion: v.contentVersion, sessionId: v.session.id, itemId: "bir_yanlis"});
  await service.settleHint("alice", {id: "d1".repeat(24), context: benefit.context});
  const stock = root + "/inventory/hint_ele"; h.seed(stock, {quantity: 99, itemType: "boost"});
  await h.call("submitDynasties", {version: require("../dynasties").catalog.version,
    taskId: stage1.task.id, answers: stage1.task.answerKeys});
  const runPath = root + "/storyStates/dynastiesState/supportRuns/" + v.session.id;
  assert.equal(h.read(runPath + "/finished"), false);
  assert.equal(h.read(runPath + "/hintAdCredits/bir_yanlis/n"), 1);
  // Stage 2 unlocks once stage 1 is complete.
  const stage2 = Object.values(content(mode).targets).find(
      (x) => x.section === stage1.section && x.task.stage === 2);
  assert.ok(stage2);
  h.seed(stock + "/quantity", 98);
  await load(h, mode, stage2.task.id);
  assert.equal(h.read(stock + "/quantity"), 99);
  assert.equal(h.read(runPath + "/hintAdCredits/bir_yanlis"), null);
});
test("v2 half strong ad credits bank on solved task and combine into one strong unit", async () => {
  const h = setupV2();
  const mode = "what_if";
  const [t1, t2] = Object.values(content(mode).targets);
  const service = h.context.lbStorySupportService();
  // First task: 1 of 2 ads for ilk_baglanti (strong baglanti).
  const v1 = await load(h, mode, t1.task.id);
  const b1 = await service.prepareHint("alice", "story_support_hint", {mode, targetId: t1.task.id,
    contentVersion: v1.contentVersion, sessionId: v1.session.id, itemId: "ilk_baglanti"});
  await service.settleHint("alice", {id: "e1".repeat(24), context: b1.context});
  const [sc1, rt1] = t1.section.split("__");
  await h.call("submitWhatIf", {version: require("../what_if").catalog.version,
    scenarioId: sc1, routeId: rt1, answers: t1.task.answerKeys});
  assert.equal(h.read(root + "/storeUses/hint_half__baglanti/n"), 1);
  assert.equal(h.read(root + "/inventory/hint_baglanti"), null);
  assert.equal(h.read(root + "/storyStates/whatIfState/supportRuns/" + v1.session.id + "/hintAdCredits"), null);
  // Second task: another 1-ad half credit combines into 1 whole hint_baglanti unit.
  const v2 = await load(h, mode, t2.task.id);
  const b2 = await service.prepareHint("alice", "story_support_hint", {mode, targetId: t2.task.id,
    contentVersion: v2.contentVersion, sessionId: v2.session.id, itemId: "ilk_baglanti"});
  await service.settleHint("alice", {id: "e2".repeat(24), context: b2.context});
  const [sc2, rt2] = t2.section.split("__");
  await h.call("submitWhatIf", {version: require("../what_if").catalog.version,
    scenarioId: sc2, routeId: rt2, answers: t2.task.answerKeys});
  assert.equal(h.read(root + "/storeUses/hint_half__baglanti/n"), 0);
  assert.equal(h.read(root + "/inventory/hint_baglanti/quantity"), 1);
  assert.equal(h.read(root + "/storyStates/whatIfState/supportRuns/" + v2.session.id + "/hintAdCredits"), null);
});
