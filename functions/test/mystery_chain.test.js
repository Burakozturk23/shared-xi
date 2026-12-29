"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const {catalog} = require("../mystery_chain");
const {graphOf, shortest, validMove, remaining, countShortest, bannedOf} = require("../mystery_chain_graph");
const {players} = require("../career_transfer");
const version = catalog.version;
const graph = graphOf(catalog);
let seq = 0;
const id = () => (++seq).toString(16).padStart(32, "0");
const start = async (h, mode, extra = {}) => (await h.call("startMysteryChain",
    {mode, version, requestId: id(), ...extra})).session;
const act = async (h, s, extra) => (await h.call("actMysteryChain", {mode: s.mode, version, requestId: id(),
  sessionId: s.id, revision: s.revision, ...extra})).session;
const raw = (h, s) => h.read(`economyState/alice/mysteryChain/sessions/${s.id}`);
async function solve(h, s) {
  const r = raw(h, s);
  if (s.mode === "mystery") return act(h, s, {action: "guess", playerId: r.puzzle.playerId});
  const route = remaining(graph, {...r, path: r.path || []});
  assert.ok(route?.length);
  for (const step of route) s = await act(h, s, {action: "move", ...step});
  return s;
}
test("M01-M03: complete unique clues, plausible options and exact dated teammate overlap", () => {
  const ct = require("../config/career_transfer_catalog.json");
  for (const p of catalog.mystery) {
    assert.ok(p.country && p.position && p.options.length >= 4);
    assert.equal(new Set(p.hints.map((h) => h.id)).size, p.hints.length);
    assert.ok(p.hints.length >= 5 && p.layout === 2 && p.countryLabel);
    assert.deepEqual(p.optional, Array.from({length: p.hints.length - 3}, (_, i) => i + 3));
    // The period clue names its club; mastery-level clues read in Turkish.
    assert.match(p.hints[1].text, /^Bir dönemi: .+, \d{4} – (\d{4}|devam)$/);
    assert.ok(p.hints.every((h) => h.text && !/Bilinmiyor|Piyasa değeri|veri dönemi sınırlı/.test(h.text)));
    for (const id of p.options) {
      assert.equal(players.get(id).country, p.country);
      if (id !== p.playerId) assert.ok(!players.get(id).clubs.includes(p.onlineClubId));
      assert.equal(players.get(id).position, players.get(p.playerId).position);
    }
    const mate = p.hints[3]; if (mate.id !== "teammate") continue;
    const a = ct.careers.find((x) => x.playerId === p.playerId);
    const b = ct.careers.find((x) => x.playerId === mate.playerId);
    assert.ok(a.stops.some((x) => x.clubId === mate.clubId && x.precision === "date" &&
      b.stops.some((y) => y.clubId === mate.clubId && y.precision === "date" && x.end && y.end &&
        x.start <= mate.start && y.start <= mate.start && x.end >= mate.end && y.end >= mate.end)));
    assert.ok(mate.start < mate.end);
  }
});
test("C01-C03: every catalog PAR is exact; every supplied route obeys unique players and clubs", () => {
  for (const p of [...catalog.mastery, ...catalog.sprint]) {
    assert.equal(shortest(graph, p.start, p.target, bannedOf(catalog, p)).length, p.par);
    const r = {puzzle: p, path: []};
    for (const step of p.solution) {
      assert.ok(validMove(graph, r, step.playerId, step.clubId)); r.path.push(step);
    }
    assert.equal(r.path.at(-1).clubId, p.target);
  }
  const tiny = graphOf({graph: [{id: 1, clubs: [1, 2, 3]}, {id: 2, clubs: [3, 4]}]});
  assert.equal(shortest(tiny, 1, 999), null);
  assert.equal(shortest(tiny, 1, 4, [], [1]), null);
  assert.equal(shortest(tiny, 1, 4).length, 2);
});
test("M04-M06: automatic facts are distinct; invalid and repeated guesses do not consume attempts", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let s = await start(h, "mystery");
  assert.equal(s.initial.length, 3); assert.equal(s.player, undefined);
  assert.match(s.initial[2].text, /^Oynadığı kulüp: /);
  assert.equal((await h.call("getMysteryChain", {mode: "mystery"})).collection.length, 0);
  await assert.rejects(act(h, s, {action: "guess", answer: "unrecognized"}), {code: "invalid-argument"});
  const p = raw(h, s).puzzle;
  const wrong = [...players.keys()].filter((x) => x !== p.playerId).slice(0, 2);
  s = await act(h, s, {action: "guess", playerId: wrong[0]});
  assert.equal(s.wrong, 1); assert.equal(s.hints[0].id, "period");
  await assert.rejects(act(h, s, {action: "guess", playerId: wrong[0]}), {code: "already-exists"});
  s = await act(h, s, {action: "hint"}); s = await act(h, s, {action: "guess", playerId: wrong[1]});
  assert.equal(new Set(s.hints.map((x) => x.id)).size, 3); assert.equal(s.optionalHints, 1);
  s = await solve(h, s); assert.equal(s.result.coins, 2); assert.equal(s.result.medal, 1);
});
const seedFile = (h, p) => h.seed(`economyState/alice/mysteryChain/collection/mystery__${p.playerId}`,
    {id: p.id, mode: "mystery", firstAt: 1, last: {medal: 0}});
test("mystery: archive replays leave the streak alone; five first finds pay the streak reward once", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let s;
  for (let i = 0; i < 5; i++) s = await solve(h, await start(h, "mystery"));
  assert.equal(s.streak, 5); assert.equal(s.result.badge, "streak_5");
  assert.equal(s.result.coins, 6 + 10);
  let st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.longestStreak, 5); assert.equal(st.streakRewards[0].earned, true);
  const p = raw(h, s).puzzle;
  for (let i = 0; i < 3; i++) {
    s = await start(h, "mystery", {target: p.id}); s = await act(h, s, {action: "skip"});
  }
  s = await start(h, "mystery", {target: p.id}); s = await solve(h, s);
  assert.equal(s.streak, 0); assert.equal(s.result.badge, undefined);
  st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.streak, 5); assert.equal(st.longestStreak, 5);
});
test("mystery: a player matching all shown clues is accepted and the reveal names the others", async () => {
  const p = catalog.mystery.find((x) => x.alsoPlayerIds);
  assert.ok(catalog.mystery.filter((x) => x.alsoPlayerIds).length >= 5);
  const h = harness(); seedFile(h, p);
  let s = await start(h, "mystery", {target: p.id});
  s = await act(h, s, {action: "guess", playerId: p.alsoPlayerIds[0]});
  assert.equal(s.found, true); assert.equal(s.answer.id, p.alsoPlayerIds[0]);
  assert.ok(!s.alsoBy.includes(players.get(p.alsoPlayerIds[0]).name));
});
test("mystery: one optional clue keeps mastery; profile clue comes second; levels and daily", async () => {
  const p = catalog.mystery.find((x) => x.hints[4]?.id === "profile");
  const h = harness(); seedFile(h, p);
  let s = await start(h, "mystery", {target: p.id});
  h.seed(`economyState/alice/mysteryChain/sessions/${s.id}/adCredits`, 2);
  s = await act(h, s, {action: "hint"}); assert.equal(s.optionalLeft, 2);
  s = await act(h, s, {action: "hint"}); assert.match(s.hints.at(-1).text, /^Profil: /);
  const h2 = harness(); let s2 = await start(h2, "mystery");
  h2.seed(`economyState/alice/mysteryChain/sessions/${s2.id}/adCredits`, 1);
  s2 = await act(h2, s2, {action: "hint"}); s2 = await solve(h2, s2);
  assert.equal(s2.result.medal, 4);
  for (const level of ["easy", "medium", "hard"]) {
    const x = harness(); const r = await start(x, "mystery", {difficulty: level});
    assert.equal(r.difficulty, level);
  }
  const a = harness(); const b = harness();
  const d1 = await start(a, "mystery", {daily: true}); const d2 = await start(b, "mystery", {daily: true});
  assert.equal(raw(a, d1).puzzle.id, raw(b, d2).puzzle.id); assert.ok(d1.daily);
  assert.equal(raw(a, d1).puzzle.alsoPlayerIds, undefined);
});
test("mystery: a file that runs out of time says so and does not break the streak", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  await solve(h, await start(h, "mystery"));
  await start(h, "mystery");
  h.setTime(h.now + 86400001);
  const st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.session.expired, true); assert.match(st.session.feedback, /24 saat/);
  assert.equal(st.session.result.expired, true); assert.equal(st.streak, 1);
});
test("M07-M09: atomic energy, persisted account ownership, first failure freezes economy", async () => {
  const h = harness({runtimeConfig: {energy: {enabled: true, percent: 100, sessionModes: ["mystery", "chain"]}}},
      {omitEmptyObjects: true});
  const req = {mode: "mystery", version, requestId: id()};
  const [a, b] = await Promise.all([h.call("startMysteryChain", req), h.call("startMysteryChain", req)]);
  assert.equal(a.session.id, b.session.id); assert.equal(h.read("economyState/alice/energy/balance"), 5);
  await h.call("getEnergyStatus"); let s = (await h.call("getMysteryChain", {mode: "mystery"})).session;
  const target = raw(h, s).puzzle.id;
  await assert.rejects(h.call("actMysteryChain", {mode: "mystery", version, requestId: id(), sessionId: s.id,
    revision: 0, action: "skip"}, {uid: "bob"}), {code: "not-found"});
  await act(h, s, {action: "skip"});
  s = await solve(h, await start(h, "mystery", {target}));
  assert.equal(s.result.coins, 0); assert.equal(s.result.medal, 4);
  assert.equal((await h.call("getMysteryChain", {mode: "mystery"})).collection[0].firstResult.medal, 0);
});
test("M08: first answer without optional clues earns 6/12 once, expired attempt cannot regain reward", async () => {
  const h = harness(); let s = await solve(h, await start(h, "mystery"));
  assert.equal(s.result.coins, 6); assert.equal(h.read("progressionState/alice/lifetimeXp"), 12);
  s = await start(h, "mystery"); const target = raw(h, s).puzzle.id;
  h.setTime(h.now + 86400001); await h.call("getMysteryChain", {mode: "mystery"});
  s = await solve(h, await start(h, "mystery", {target})); assert.equal(s.result.coins, 0);
});
test("C04-C06: exact PAR earns mastery; undo keeps gold but removes mastery; hints are usable paths", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let s = await start(h, "mastermind");
  assert.equal(s.maxMoves, Math.min(s.par + 3, 8));
  const target = raw(h, s).puzzle.id;
  s = await solve(h, s); assert.equal(s.result.coins, 12); assert.equal(s.result.medal, 4);
  s = await solve(h, await start(h, "mastermind", {target})); assert.equal(s.result.coins, 0);
  s = await start(h, "mastermind"); const first = raw(h, s).puzzle.solution[0];
  s = await act(h, s, {action: "move", ...first});
  await assert.rejects(act(h, s, {action: "move", ...first}), {code: "invalid-argument"});
  s = await act(h, s, {action: "undo"}); s = await solve(h, s);
  assert.equal(s.result.medal, 3); assert.equal(s.result.coins, 8);
  s = await start(h, "mastermind"); s = await act(h, s, {action: "hint"});
  // The hint names the next bridge player only, never the club.
  const hint = s.bridgeHint; const step = remaining(graph, raw(h, s))[0];
  assert.equal(hint.playerId, step.playerId); assert.equal(hint.clubId, undefined);
  assert.match(hint.text, /^Sıradaki köprü futbolcusu: /); assert.ok(hint.id.endsWith(`__${step.playerId}`));
  await assert.rejects(act(h, s, {action: "hint"}), {code: "failed-precondition"});
  s = await act(h, s, {action: "move", ...step}); assert.equal(s.bridgeHint, null);
  s = await act(h, s, {action: "undo"}); assert.equal(s.bridgeHint, null);
});
test("chain pairs: both ends well connected, PAR-1 and PAR-2 pairs have more than one answer", () => {
  const deg = (id) => graph.byClub.get(id)?.length || 0;
  for (const p of [...catalog.mastery, ...catalog.sprint]) {
    assert.ok(Math.min(deg(p.start), deg(p.target)) >= 2, p.id);
    if (p.par <= 2) assert.ok(countShortest(graph, p.start, p.target) >= 2, p.id);
  }
  assert.ok(catalog.mastery.length >= 900 && catalog.sprint.length >= 600);
  const names = catalog.clubs.map((c) => c.name);
  assert.equal(new Set(names).size, names.length);
  assert.equal(countShortest(graphOf({graph: [{id: 1, clubs: [1, 2]}, {id: 2, clubs: [1, 2]},
    {id: 3, clubs: [2, 3]}]}), 1, 3), 2);
});
test("sprint pass never lands on one fixed pair", async () => {
  const after = new Set();
  for (let i = 0; i < 6; i++) {
    const h = harness(); let s = await start(h, "blitz"); const before = raw(h, s).puzzle.id;
    s = await act(h, s, {action: "skip"}); const next = raw(h, s).puzzle.id;
    assert.notEqual(next, before); after.add(next);
  }
  assert.ok(after.size >= 4);
});
test("chain: giving up shows the shortest route; it stays hidden while playing; daily chain is shared", async () => {
  const h = harness(); let s = await start(h, "mastermind");
  assert.equal(s.solution, undefined); assert.equal(s.routeCount, undefined);
  const p = raw(h, s).puzzle;
  s = await act(h, s, {action: "skip"});
  assert.equal(s.gaveUp, true); assert.equal(s.solution.length, p.par);
  assert.ok(s.solution.every((x) => x.player.name && x.club.name));
  assert.equal(s.routeCount, countShortest(graph, p.start, p.target, bannedOf(catalog, p)));
  const a = harness(); const b = harness();
  const d1 = await start(a, "mastermind", {daily: true}); const d2 = await start(b, "mastermind", {daily: true});
  assert.equal(raw(a, d1).puzzle.id, raw(b, d2).puzzle.id); assert.ok(d1.daily); assert.ok(d1.par <= 3);
});
test("chain: two hints on a PAR route drop gold to silver", async () => {
  const p = catalog.mastery.find((x) => x.par >= 2);
  const h = harness({}, {omitEmptyObjects: true});
  h.seed(`economyState/alice/mysteryChain/collection/chain__${p.id}`, {id: p.id, mode: "mastermind", last: {medal: 0}});
  let s = await start(h, "mastermind", {target: p.id});
  h.seed(`economyState/alice/mysteryChain/sessions/${s.id}/adCredits`, 2);
  s = await act(h, s, {action: "hint"}); s = await act(h, s, {action: "move", ...remaining(graph, raw(h, s))[0]});
  s = await act(h, s, {action: "hint"}); s = await solve(h, s);
  assert.equal(s.result.medal, 2);
});
test("C05: every offered first bridge reaches the target within remaining legal moves", () => {
  for (const p of catalog.mastery) {
    const r = {puzzle: p, path: [], maxMoves: Math.min(p.par + 3, 8)};
    const steps = remaining(graph, r); assert.ok(steps?.length);
    for (const step of steps) {
      assert.ok(validMove(graph, r, step.playerId, step.clubId)); r.path.push(step);
    }
    assert.equal(r.path.at(-1).clubId, p.target);
  }
});
test("C07-C09: one sprint energy, continuous clock, 75s cap, one -10 skip and hard 180s expiry", async () => {
  const h = harness({runtimeConfig: {energy: {enabled: true, percent: 100, sessionModes: ["chain"]}}});
  let s = await start(h, "blitz"); const began = h.now;
  assert.equal(s.endAt, began + 60000);
  for (let i = 0; i < 4; i++) s = await solve(h, s);
  assert.equal(s.endAt, began + 75000); assert.equal(s.chains, 4); assert.equal(s.score, 500);
  assert.equal(h.read("economyState/alice/energy/balance"), 5);
  await assert.rejects(act(h, s, {action: "hint"}), {code: "failed-precondition"});
  s = await act(h, s, {action: "skip"}); assert.equal(s.endAt, began + 65000); assert.equal(s.streak, 0);
  await assert.rejects(act(h, s, {action: "skip"}), {code: "resource-exhausted"});
  for (let i = 0; i < 25; i++) {
    h.setTime(began + i * 4500); s = await solve(h, s);
  }
  assert.ok(s.endAt <= began + 180000);
  h.setTime(began + 180000);
  s = (await h.call("getMysteryChain", {mode: "blitz"})).session;
  assert.equal(s.finished, true); assert.equal(s.result.medal, 3);
  assert.equal(h.read("economyState/alice/energy/balance"), 5);
});
test("C10: daily sprint thresholds pay only delta, Istanbul midnight opens next day", async () => {
  const h = harness(); h.setTime("2026-10-17T20:50:00Z");
  let s = await start(h, "blitz"); for (let i = 0; i < 2; i++) s = await solve(h, s);
  s = await act(h, s, {action: "finish"}); assert.equal(s.result.coins, 4);
  s = await start(h, "blitz"); for (let i = 0; i < 3; i++) s = await solve(h, s);
  s = await act(h, s, {action: "finish"}); assert.equal(s.result.coins, 2);
  s = await start(h, "blitz"); for (let i = 0; i < 3; i++) s = await solve(h, s);
  s = await act(h, s, {action: "finish"}); assert.equal(s.result.coins, 0);
  h.setTime("2026-10-17T21:00:01Z"); s = await solve(h, await start(h, "blitz"));
  s = await act(h, s, {action: "finish"}); assert.equal(s.result.coins, 2);
});
test("shared 24/48 FIFO budget and interrupted XP outbox repair never duplicate coins", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  await solve(h, await start(h, "mastermind")); await solve(h, await start(h, "mastermind"));
  const s = await start(h, "mystery"); await solve(h, s);
  assert.equal(h.read("economyState/alice/balances/coins"), 24);
  assert.equal((await h.call("getMysteryChain", {mode: "mystery"})).pendingCoins, 6);
  h.setTime(h.now + 86400000); h.failNext("progressionProfiles/alice");
  await assert.rejects(h.call("getMysteryChain", {mode: "mystery"}), /Simulated interrupted write/);
  await h.call("getMysteryChain", {mode: "mastermind"});
  assert.equal(h.read("economyState/alice/balances/coins"), 30);
  assert.equal(h.read("progressionState/alice/lifetimeXp"), 60);
});
test("C13: archived graph version preserves active PAR, edges and reward identity", async () => {
  const h = harness(); let s = await start(h, "mastermind"); const before = raw(h, s);
  const old = {...catalog, version: "mc-old"};
  await h.db.ref("mysteryChainCatalogs/mc-old").set(old);
  await h.db.ref(`economyState/alice/mysteryChain/sessions/${s.id}/graphVersion`).set("mc-old");
  s = await solve(h, s); assert.equal(s.graphVersion, "mc-old"); assert.equal(s.par, before.puzzle.par);
  assert.equal(s.result.coins, 12);
  s = await solve(h, await start(h, "mastermind", {target: before.puzzle.id})); assert.equal(s.result.coins, 0);
});
test("invalidated data is removed and charged energy is compensated exactly once", async () => {
  const h = harness({runtimeConfig: {energy: {enabled: true, percent: 100, sessionModes: ["mystery"]}}});
  const s = await start(h, "mystery"); const p = raw(h, s).puzzle;
  await h.db.ref("runtimeConfig/mysteryChain/disabledFiles").set([`mystery__${p.playerId}`]);
  await h.call("getMysteryChain", {mode: "mystery"}); await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(h.read("economyState/alice/energy/balance"), 6); assert.equal(raw(h, s).voided, true);
  assert.notEqual(raw(h, await start(h, "mystery")).puzzle.playerId, p.playerId);
});
test("M05: verified SSV grants at most two credits; replay, cancellation and Sprint cannot mint hints", async () => {
  const h = harness({}, {omitEmptyObjects: true}); const service = h.context.lbMysteryChainService();
  const unit = "ca-app-pub-1234567890123456/1234567890";
  const ads = require("../rewarded_ads").createService({db: h.db, now: () => h.now,
    getConfig: async () => require("../economy_config").defaults, units: {android: unit},
    isLinked: async () => false, isPro: async () => false,
    prepareThreeReward: service.prepareHint, settleThreeReward: service.settleHint,
    grantCoins: async () => assert.fail("Hint cannot mint coins"),
  });
  let s = await start(h, "mystery");
  const prepare = () => ads.prepare("alice", "android", "mystery_hint", id(), {sessionId: s.id});
  const event = (t) => ({user_id: "alice", custom_data: t.id, ad_unit: unit, timestamp: h.now,
    transaction_id: id(), reward_amount: "999999"});
  let {ticket} = await prepare(); await ads.cancel("alice", ticket.id);
  await assert.rejects(ads.accept(event(ticket)), {code: "permission-denied"});
  assert.equal(raw(h, s).adCredits, 0);
  for (let i = 0; i < 2; i++) {
    h.setTime(h.now + 31000); ({ticket} = await prepare()); const e = event(ticket);
    await ads.accept(e); await ads.accept(e);
  }
  s = await act(h, s, {action: "hint"}); s = await act(h, s, {action: "hint"});
  s = await act(h, s, {action: "hint"}); assert.equal(s.optionalHints, 3); assert.equal(s.adCredits, 0);
  await assert.rejects(prepare(), {code: "failed-precondition"});
  await assert.rejects(act(h, s, {action: "hint"}), {code: "failed-precondition"});
  const sprint = await start(h, "blitz");
  await assert.rejects(service.prepareHint("alice", "chain_hint", {sessionId: sprint.id}),
      {code: "failed-precondition"});
});
test("M08: concurrent answer retries pay once and reject changed payloads or stale revision", async () => {
  const h = harness(); let s = await start(h, "mystery");
  const req = {mode: s.mode, version, requestId: id(), sessionId: s.id, revision: s.revision,
    action: "guess", playerId: raw(h, s).puzzle.playerId};
  await Promise.all([h.call("actMysteryChain", req), h.call("actMysteryChain", req)]);
  assert.equal(h.read("economyState/alice/balances/coins"), 6);
  await assert.rejects(h.call("actMysteryChain", {...req, action: "skip"}), {code: "invalid-argument"});
  s = await start(h, "mastermind"); await act(h, s, {action: "hint"});
  await assert.rejects(act(h, s, {action: "skip"}), {code: "aborted"});
});

// Solo levels follow how known the player and the hinted clubs are, as in the
// online duel (the database rank put lesser names among the easy ones), and the
// clue clubs go from less to better known: the first card is not a youth side,
// the third is his best-known club.
test("mystery: levels by how known the player and hinted clubs are; clues climb to the best-known club", async () => {
  const pv = require("../pvp_engine").catalog;
  const best = new Set(pv.gridClubs.map((k) => k.slice(5)));
  const known = new Set([...pv.gridClubs, ...pv.clubOptions].map((k) => k.slice(5)));
  const rating = (p) => pv.players[String(p.playerId)]?.rating || 0;
  const hinted = (p) => p.hints.slice(0, 3).map((h) => h.id.match(/^club_(\d+)/)?.[1] ||
    catalog.clubs.find((c) => h.text.includes(c.name + ","))?.id).filter(Boolean).map(String);
  const asked = catalog.mystery.filter((p) => !p.obscure);
  for (const p of asked) {
    const clubs = hinted(p); const name = players.get(p.playerId).name;
    if (p.difficulty === "easy") assert.ok(rating(p) >= 82 && clubs.some((c) => best.has(c)), name);
    else if (p.difficulty === "medium") assert.ok(rating(p) >= 78 && clubs.some((c) => best.has(c)), name);
    else assert.ok(rating(p) >= 75 && clubs.some((c) => known.has(c)), name);
  }
  for (const d of ["easy", "medium", "hard"]) assert.ok(asked.filter((p) => p.difficulty === d).length >= 40, d);
  // The third clue club is at least as well known as the first.
  const fame = (id) => best.has(id) ? 2 : known.has(id) ? 1 : 0;
  for (const p of asked) {
    const first = p.hints[0].id.slice(5); const third = p.hints[2].id.slice(5);
    assert.ok(fame(third) >= fame(first), players.get(p.playerId).name);
  }
  for (let i = 0; i < 15; i++) {
    const h = harness(); const r = await start(h, "mystery");
    assert.notEqual(raw(h, r).puzzle.obscure, true);
  }
});

// Every known player (rating 72+) is in the chain graph, not only the ~700 career
// puzzles, so a real link a fan knows is a legal move; pair ends are clubs a fan knows.
test("chain: known players are legal links and every pair joins two known clubs", () => {
  const pv = require("../pvp_engine").catalog;
  const known = new Set([...pv.gridClubs, ...pv.clubOptions].map((k) => Number(k.slice(5))));
  for (const p of [...catalog.mastery, ...catalog.sprint]) {
    assert.ok(known.has(p.start) && known.has(p.target), p.id);
  }
  const careers = new Set(require("../config/career_transfer_catalog.json").careers.map((c) => c.playerId));
  const extra = catalog.graph.filter((g) => !careers.has(g.id));
  assert.ok(extra.length > 1000);
  const g = extra.find((x) => x.clubs.length >= 2 && (pv.players[String(x.id)]?.rating || 0) >= 72);
  const run = {puzzle: {start: g.clubs[0], target: -1}, path: []};
  assert.ok(validMove(graph, run, g.id, g.clubs[1]));
});
test("restricted chain: no step on a club a fan knows; PAR and route count under the rule", async () => {
  const pv = require("../pvp_engine").catalog;
  const known = new Set([...pv.gridClubs, ...pv.clubOptions].map((k) => Number(k.slice(5))));
  const files = catalog.mastery.filter((p) => p.restricted);
  assert.ok(files.length >= 50, String(files.length));
  for (const p of files) {
    // Every known club but the two ends is off limits; few shortest routes are left.
    const banned = bannedOf(catalog, p);
    for (const k of known) if (k !== p.start && k !== p.target) assert.ok(banned.includes(k), p.id);
    const n = countShortest(graph, p.start, p.target, banned);
    assert.ok(n >= 1 && n <= 10, p.id + ": " + n);
    assert.ok(p.solution.every((x) => x.clubId === p.target || !banned.includes(x.clubId)), p.id);
  }
  assert.deepEqual(bannedOf(catalog, catalog.mastery.find((p) => !p.restricted)), []);
  const p = {...files[0], banned: bannedOf(catalog, files[0])};
  const h = harness({}, {omitEmptyObjects: true});
  h.seed(`economyState/alice/mysteryChain/collection/chain__${p.id}`, {id: p.id, mode: "mastermind", last: {medal: 0}});
  let s = await start(h, "mastermind", {target: p.id});
  assert.match(s.rule.text, /Kısıtlı zincir/);
  // A banned club is a legal link in the plain graph, yet the move is refused and never offered.
  const pid = graph.byClub.get(p.start).find((x) => graph.players.get(x).some((c) => p.banned.includes(c)));
  const club = graph.players.get(pid).find((c) => p.banned.includes(c));
  assert.ok(validMove(graph, {puzzle: {start: p.start, target: p.target}, path: []}, pid, club));
  await assert.rejects(act(h, s, {action: "move", playerId: pid, clubId: club}));
  const offered = (await h.call("searchMysteryChain", {mode: "mastermind", version, sessionId: s.id,
    playerId: pid, query: ""})).clubs.map((x) => x.id);
  assert.ok(!offered.includes(club));
  s = await act(h, s, {action: "skip"});
  assert.equal(s.routeCount, countShortest(graph, p.start, p.target, p.banned));
  s = await solve(h, await start(h, "mastermind", {target: p.id}));
  assert.ok(s.finished);
  // Today's chain is never a restricted file.
  for (let d = 0; d < 20; d++) {
    const x = harness(); x.setTime(x.now + d * 86400000);
    const daily = await start(x, "mastermind", {daily: true}); assert.equal(daily.rule, undefined);
  }
});

test("mystery: assisted win shows streak 0; assisted loss/skip resets clean streak", async () => {
  const h = harness({runtimeConfig: {boosts: {enabled: true, version: 2, betaUids: {alice: true},
    readyModes: {mystery: true}}}}, {omitEmptyObjects: true});
  await solve(h, await start(h, "mystery"));
  await solve(h, await start(h, "mystery"));
  let st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.streak, 2);

  // Assisted win does not show fake streak = s.streak + 1 and keeps clean streak at 2.
  let s = await start(h, "mystery");
  h.seed("economyState/alice/inventory/hint_isim", {itemId: "hint_isim", itemType: "boost", quantity: 1});
  s = await act(h, s, {action: "hint", itemId: "ilk_harf", paymentSource: "stock"});
  s = await solve(h, s);
  assert.equal(s.streak, 0);
  st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.streak, 2);

  // Assisted skip on first official file resets clean streak to 0.
  s = await start(h, "mystery");
  h.seed("economyState/alice/inventory/hint_isim", {itemId: "hint_isim", itemType: "boost", quantity: 1});
  s = await act(h, s, {action: "hint", itemId: "ilk_harf", paymentSource: "stock"});
  s = await act(h, s, {action: "skip"});
  assert.equal(s.streak, 0);
  st = await h.call("getMysteryChain", {mode: "mystery"});
  assert.equal(st.streak, 0);
});

test("mystery and chain search prioritize exact and word-prefix matches", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  const m = (await h.call("searchMysteryChain", {mode: "mystery", version, query: "Son"})).results;
  assert.ok(m.length > 0);
  assert.ok(m[0].name.toLowerCase().split(" ").some((w) => w.startsWith("son")), m[0].name);
  const s = await start(h, "mastermind");
  const cur = raw(h, s).puzzle.start;
  const firstId = graph.byClub.get(cur)[0];
  const sample = catalog.graph.find((p) => p.id === firstId).player;
  const token = sample.name.split(" ")[0].slice(0, 3);
  if (token.length >= 2) {
    const c = (await h.call("searchMysteryChain", {mode: "mastermind", version, sessionId: s.id,
      query: token})).results;
    assert.ok(c.length > 0);
    assert.ok(c[0].name.toLowerCase().includes(token.toLowerCase()) ||
      sample.search.includes(token.toLowerCase()));
  }
});

test("sprint pool exhaustion records requestId and increments revision idempotently", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  let s = await start(h, "blitz");
  // Pin the active session to a catalog copy with an empty sprint pool so
  // completing the current chain hits the `!next` early-return branch cleanly.
  const tiny = {...catalog, version: "mc-empty-sprint", sprint: []};
  await h.db.ref("mysteryChainCatalogs/mc-empty-sprint").set(tiny);
  await h.db.ref(`economyState/alice/mysteryChain/sessions/${s.id}/graphVersion`).set("mc-empty-sprint");
  const route = remaining(graph, {...raw(h, s), path: []});
  for (let i = 0; i < route.length - 1; i++) {
    s = await act(h, s, {action: "move", ...route[i]});
  }
  const req = {mode: "blitz", version, requestId: id(), sessionId: s.id, revision: s.revision,
    action: "move", ...route.at(-1)};
  const res = await h.call("actMysteryChain", req);
  assert.equal(res.session.finished, true);
  assert.equal(res.session.revision, s.revision + 1);
  assert.ok(raw(h, res.session).actions[req.requestId]);
  // Replaying same requestId returns idempotent success without throwing.
  const retry = await h.call("actMysteryChain", req);
  assert.equal(retry.session.finished, true);
});
