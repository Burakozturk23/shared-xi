"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const {catalog, players, clubs} = require("../career_transfer");
const {questions, timing, outcome, roundToken, transferTier} = require("../career_transfer_online");
const version = catalog.version;
let n = 5000;
const id = () => (++n).toString(16).padStart(32, "0");
const auth = (uid) => ({uid, token: {firebase: {identities: {"google.com": [uid]}}}});
const enter = async (h, uid, mode, action, code) => (await h.call("enterCareerTransferOnline",
    {version, mode, action, code, requestId: id()}, auth(uid))).room;
const read = (h, r) => h.read(`careerTransferOnline/${r.mode}/rooms/${r.id}`);
// Career Race and Transfer Duel answers carry the round token like the other duels.
const token = (h, room, kind, extra) => kind === "answer" && ["career_race", "transfer_duel"].includes(room.mode) &&
  !("roundToken" in extra) ? {roundToken: roundToken(read(h, room), extra.round)} : {};
const act = async (h, uid, room, kind = "poll", extra = {}) => (await h.call("actCareerTransferOnline",
    {version, mode: room.mode, roomId: room.id, action: kind, ...(kind === "poll" ? {} : {requestId: id()}),
      ...token(h, room, kind, extra), ...extra}, auth(uid))).room;
async function pair(h, mode, ranked = false, names = ["alice", "bob"]) {
  const [hostUid, guestUid] = names;
  const a = await enter(h, hostUid, mode, ranked ? "ranked" : "create");
  const b = await enter(h, guestUid, mode, ranked ? "ranked" : "join", a.code);
  assert.equal(a.id, b.id); return b;
}
// A wrong but valid answer: another option, the reversed order, or another player.
function wrong(q) {
  if (q.kind === "order") return [...q.answer].reverse();
  if (q.kind === "transfer") return [...players.keys()].find((id) => id !== q.answer);
  return q.public.options.find((o) => o.id !== q.answer).id;
}
// bobAnswers: "right", "wrong" (a valid wrong answer) or "none".
async function play(h, r, aliceCorrect = true, bobAnswers = "wrong", names = ["alice", "bob"]) {
  const [hostUid, guestUid] = names;
  const raw = read(h, r);
  for (let i = 0; i < raw.questions.length; i++) {
    const clock = timing(read(h, r), i);
    h.setTime(new Date(clock.start + 1000).toISOString());
    await act(h, hostUid, r); await act(h, guestUid, r);
    if (aliceCorrect) await act(h, hostUid, r, "answer", {round: i, answer: raw.questions[i].answer});
    if (bobAnswers !== "none") {
      await act(h, guestUid, r, "answer", {round: i, answer: bobAnswers === "right" ? raw.questions[i].answer :
        wrong(raw.questions[i])});
    }
    h.setTime(new Date(Math.max(timing(read(h, r), i).end, clock.start + 1000) + 1).toISOString());
    await act(h, hostUid, r); r = await act(h, guestUid, r);
  }
  return r;
}
test("online banks have exact round mix, durations and unique server-only keys", () => {
  const q = questions("career_race", "test");
  assert.deepEqual(q.map((x) => x.kind), ["missing", "missing", "missing", "order", "order", "mystery"]);
  assert.equal(q.reduce((s, x) => s + x.duration, 0), 130000);
  assert.equal(new Set(q.map((x) => x.id.split("_")[0])).size, 6);
  const t = questions("transfer_duel", "test");
  assert.equal(t.length, 6); assert.equal(t.at(-1).multiplier, 2); assert.equal(t.at(-1).public.multiplier, 2);
  assert.ok(t.slice(0, -1).every((x) => x.multiplier === undefined));
  for (const x of q) assert.equal(x.public.answer, undefined);
});
test("Career Race: hidden club never shows in the route, real distractors, 2 careers per difficulty", () => {
  const played = new Set(catalog.careers.flatMap((p) => p.stops.map((s) => s.clubId)));
  const byId = new Map(catalog.careers.map((p) => [p.id, p]));
  for (let i = 0; i < 60; i++) {
    const q = questions("career_race", "quality" + i);
    assert.deepEqual(q.map((x) => x.public.difficulty).sort(),
        ["beginner", "beginner", "legend", "legend", "normal", "normal"]);
    for (const x of q) {
      const p = byId.get(x.id.split("_")[0]);
      if (x.kind === "missing") {
        const hidden = x.public.route.indexOf("?");
        assert.equal(p.stops.filter((s) => s.clubId === x.answer).length, 1);
        assert.equal(p.stops[hidden].clubId, x.answer);
        assert.equal(new Set(x.public.options.map((o) => o.name)).size, 4);
        for (const o of x.public.options) {
          assert.ok(played.has(o.id));
          if (o.id !== x.answer) assert.ok(!p.stops.some((s) => s.clubId === o.id));
        }
      }
      if (x.kind === "order") {
        // Three consecutive stops of the career, in order.
        const at = p.stops.findIndex((s) => s.id === x.answer[0]);
        assert.deepEqual(x.answer, p.stops.slice(at, at + 3).map((s) => s.id));
      }
    }
  }
});
test("Career Race: well-known careers, a well-known hidden club, order periods without dönem labels", () => {
  const pv = require("../pvp_engine").catalog;
  const grid = new Set(pv.gridClubs); const known = new Set(pv.clubOptions);
  const byId = new Map(catalog.careers.map((p) => [p.id, p]));
  for (let i = 0; i < 60; i++) {
    for (const x of questions("career_race", "known" + i)) {
      const p = byId.get(x.id.split("_")[0]);
      assert.ok(pv.players[String(p.playerId)].rating >= 75 || p.stops.some((s) => grid.has("club:" + s.clubId)));
      if (x.kind === "missing" && p.stops.some((s) => known.has("club:" + s.clubId) &&
        p.stops.filter((y) => y.clubId === s.clubId).length === 1)) assert.ok(known.has("club:" + x.answer));
      if (x.kind === "order") {
        assert.ok(x.public.options.every((o) => !o.name.includes("dönem")));
        assert.equal(new Set(x.public.options.map((o) => o.name)).size, 3);
      }
      if (x.kind === "mystery") assert.equal(new Set(x.public.options.map((o) => o.name)).size, 4);
    }
  }
});
test("Transfer Duel: 2 easy, 2 medium, 2 hard, no loans, known players, no player or club pair twice", () => {
  const byId = new Map(catalog.transfers.map((p) => [p.id, p]));
  let multi = 0;
  for (let i = 0; i < 80; i++) {
    const q = questions("transfer_duel", "duel" + i); const moves = q.map((x) => byId.get(x.id));
    assert.deepEqual(q.map((x) => x.difficulty), ["easy", "easy", "medium", "medium", "hard", "hard"]);
    assert.equal(new Set(moves.map((p) => p.playerId)).size, 6);
    assert.equal(new Set(moves.map((p) => [p.fromClubId, p.toClubId].sort().join())).size, 6);
    assert.ok(moves.every((p) => !p.loan));
    assert.ok(moves.some((p) => p.year < 2015));
    for (const [j, p] of moves.entries()) {
      assert.ok(players.get(p.playerId).rank <= 3000);
      assert.equal(q[j].timedHints.length, 4); assert.equal(q[j].duration, 45000);
      assert.deepEqual(q[j].public.hintAt, [8000, 16000, 24000, 34000]);
      if (p.alsoPlayerIds) {
        multi++; assert.deepEqual(q[j].accepted, [p.playerId, ...p.alsoPlayerIds]);
      }
      assert.equal(q[j].public.answer, undefined); assert.equal(q[j].public.hints, undefined);
    }
  }
  assert.ok(multi > 0);
});
test("catalog marks loans and their returns, not the buy after a loan", () => {
  const move = (name, from, to, year) => catalog.transfers.find((t) => players.get(t.playerId).name === name &&
    clubs.get(t.fromClubId).name === from && clubs.get(t.toClubId).name === to && t.year === year);
  assert.equal(move("Kevin De Bruyne", "Chelsea FC", "SV Werder Bremen", 2012)?.loan, true);
  assert.equal(move("Kevin De Bruyne", "SV Werder Bremen", "Chelsea FC", 2013)?.loan, true);
  assert.equal(move("Thibaut Courtois", "Chelsea FC", "Atlético de Madrid", 2011)?.loan, true);
  // A buy after a loan, and a big move later loaned back, stay transfers.
  for (const kept of [move("Mohamed Salah", "Chelsea FC", "AS Roma", 2016),
    move("Romelu Lukaku", "Inter Milan", "Chelsea FC", 2021)]) {
    assert.ok(kept); assert.equal(kept.loan, undefined);
  }
});
test("Transfer Duel levels follow how known the player and the move are: easy to hard", () => {
  const pv = require("../pvp_engine").catalog;
  const best = new Set(pv.gridClubs.map((k) => Number(k.slice(5))));
  const known = new Set(pv.clubOptions.map((k) => Number(k.slice(5))));
  const byId = new Map(catalog.transfers.map((t) => [t.id, t]));
  const ranks = {easy: [], medium: [], hard: []};
  for (let i = 0; i < 60; i++) {
    for (const q of questions("transfer_duel", "known" + i)) {
      const t = byId.get(q.id); const rank = pv.players[String(t.playerId)].rank;
      const name = players.get(t.playerId).name;
      assert.equal(q.public.difficulty, q.difficulty); ranks[q.difficulty].push(rank);
      if (q.difficulty === "easy") {
        assert.ok(rank <= 400 && best.has(t.fromClubId) && best.has(t.toClubId) && t.year >= 2010, name);
      } else if (q.difficulty === "medium") {
        assert.ok(rank <= 1200 && t.year >= 2005 && (best.has(t.fromClubId) || best.has(t.toClubId)), name);
      } else {
        assert.ok(rank <= 2000 && known.has(t.fromClubId) && known.has(t.toClubId), name);
      }
    }
  }
  // On average the names get less known round by round.
  const mean = (a) => a.reduce((x, y) => x + y, 0) / a.length;
  assert.ok(mean(ranks.easy) < mean(ranks.medium) && mean(ranks.medium) < mean(ranks.hard));
  // Granada -> Al-Duhail (El-Arabi) is too obscure even for the last round.
  const elArabi = catalog.transfers.find((t) => clubs.get(t.fromClubId).name === "Granada CF" &&
    clubs.get(t.toClubId).name === "Al-Duhail SC");
  assert.ok(elArabi); assert.equal(transferTier(elArabi), null);
});
test("Transfer Duel: four clues at 8, 16, 24 and 34 s, each -12; shared moves accept all", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let r = await pair(h, "transfer_duel"); const raw = read(h, r);
  const at = async (i, ms) => {
    h.setTime(new Date(timing(raw, i).start + ms).toISOString());
    await act(h, "alice", r); return act(h, "bob", r);
  };
  r = await at(0, 1000); assert.deepEqual(r.question.hints, []);
  assert.deepEqual(r.question.hintAt, [8000, 16000, 24000, 34000]); assert.equal(r.question.hintCost, 12);
  r = await at(0, 9000); assert.equal(r.question.hints.length, 1); assert.match(r.question.hints[0], /^Milliyet: /);
  await act(h, "alice", r, "answer", {round: 0, answer: raw.questions[0].answer});
  r = await at(0, 17000); assert.equal(r.question.hints.length, 2); assert.match(r.question.hints[1], /^Mevki: /);
  r = await at(0, 25000); assert.match(r.question.hints[2], /^(Kariyerinde|Transfer yılı): /);
  r = await at(0, 35000); assert.match(r.question.hints[3], /^Baş harfler: (\S+\. ?)+$/u);
  await act(h, "bob", r, "answer", {round: 0, answer: raw.questions[0].answer});
  const room = read(h, r);
  // A speed bonus from the first second (unlike Mystery Duel), over the 45 s round.
  assert.equal(room.answers.alice[0].score, 100 - 12 + Math.floor(50 * 36000 / 45000));
  assert.equal(room.answers.bob[0].score, 100 - 48 + Math.floor(50 * 10000 / 45000));
  r = await at(0, 35500); assert.match(r.explanation, /\d{4}-\d{2}-\d{2}/);
  // A move several players made the same day accepts every one of them.
  const shared = catalog.transfers.find((p) => p.alsoPlayerIds);
  const key = `careerTransferOnline/transfer_duel/rooms/${r.id}`; const stored = read(h, r);
  stored.questions[1] = {...stored.questions[1], answer: shared.playerId,
    accepted: [shared.playerId, ...shared.alsoPlayerIds]};
  h.seed(key, stored);
  h.setTime(new Date(timing(read(h, r), 1).start + 1000).toISOString());
  await act(h, "alice", r); r = await act(h, "bob", r);
  await act(h, "alice", r, "answer", {round: 1, answer: shared.alsoPlayerIds[0]});
  assert.equal(read(h, r).answers.alice[1].correct, true);
});
test("Transfer Duel closes a round once both answered; the next starts 2 s later", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let r = await pair(h, "transfer_duel"); const raw = read(h, r);
  const start = timing(raw, 0).start; const at = async (ms) => {
    h.setTime(new Date(start + ms).toISOString()); await act(h, "alice", r); return act(h, "bob", r);
  };
  r = await at(1000); assert.equal(r.question.month, raw.questions[0].public.month);
  assert.match(String(r.question.month), /^(0[1-9]|1[0-2])$/);
  await act(h, "alice", r, "answer", {round: 0, answer: raw.questions[0].answer});
  r = await at(4000); assert.equal(r.reveal, undefined); assert.equal(r.deadline, start + 45000);
  await act(h, "bob", r, "answer", {round: 0, answer: wrong(raw.questions[0])});
  r = await at(5500); assert.equal(r.round, 0); assert.equal(r.reveal, raw.questions[0].answer);
  r = await at(7100); assert.equal(r.round, 1); assert.equal(r.startsAt, start + 6000);
  assert.equal(r.deadline, start + 51000); assert.ok(r.question.from);
  // Career Race moves on the same way.
  const g = harness({}, {omitEmptyObjects: true}); let c = await pair(g, "career_race"); const cr = read(g, c);
  g.setTime(new Date(timing(cr, 0).start + 1000).toISOString());
  await act(g, "alice", c); c = await act(g, "bob", c);
  await act(g, "alice", c, "answer", {round: 0, answer: cr.questions[0].answer});
  await act(g, "bob", c, "answer", {round: 0, answer: wrong(cr.questions[0])});
  g.setTime(new Date(timing(cr, 0).start + 1500).toISOString());
  c = await act(g, "bob", c); assert.equal(c.reveal, cr.questions[0].answer);
  g.setTime(new Date(timing(cr, 0).start + 3100).toISOString());
  c = await act(g, "bob", c); assert.equal(c.round, 1);
});
test("friend match: same questions, no early keys/opponent answers and no rewards or energy", async () => {
  const h = harness({}, {omitEmptyObjects: true}); let r = await pair(h, "career_race");
  const raw = read(h, r); h.setTime(new Date(raw.startedAt + 1000).toISOString());
  const a = await act(h, "alice", r); const b = await act(h, "bob", r);
  assert.deepEqual(a.question, b.question); assert.equal(a.question.answer, undefined);
  assert.equal(a.reveal, undefined);
  await act(h, "alice", r, "answer", {round: 0, answer: raw.questions[0].answer});
  assert.equal((await act(h, "bob", r)).opponentAnswer, undefined);
  for (let i = 0; i < raw.questions.length; i++) {
    const clock = timing(raw, i); h.setTime(new Date(clock.start + 1000).toISOString());
    await act(h, "alice", r); await act(h, "bob", r);
    if (i) await act(h, "alice", r, "answer", {round: i, answer: raw.questions[i].answer});
    h.setTime(new Date(clock.end + 1).toISOString());
    await act(h, "alice", r); r = await act(h, "bob", r);
  }
  assert.equal(r.status, "finished"); assert.equal(r.rewardEligible, false);
  assert.equal(h.read("rankedState"), null); assert.equal(h.read("economyState/alice/energy"), null);
});
test("one final answer, retry fingerprint, late submissions and unauthorized players", async () => {
  const h = harness(); const r = await pair(h, "transfer_duel"); const raw = read(h, r);
  await assert.rejects(act(h, "mallory", r), {code: "permission-denied"});
  await assert.rejects(act(h, "alice", r, "answer", {round: 0, answer: raw.questions[0].answer}),
      {code: "failed-precondition"});
  h.setTime(new Date(raw.startedAt + 1000).toISOString());
  const req = {version, mode: r.mode, roomId: r.id, action: "answer", round: 0,
    answer: raw.questions[0].answer, requestId: id(), roundToken: roundToken(raw, 0)};
  await Promise.all([h.call("actCareerTransferOnline", req, auth("alice")),
    h.call("actCareerTransferOnline", req, auth("alice"))]);
  await assert.rejects(act(h, "alice", r, "answer", {round: 0, answer: req.answer}), {code: "already-exists"});
  await assert.rejects(h.call("actCareerTransferOnline", {...req, answer: 1}, auth("alice")),
      {code: "invalid-argument"});
  h.setTime(new Date(raw.startedAt + 45000).toISOString());
  await assert.rejects(act(h, "bob", r, "answer", {round: 0, answer: req.answer}), {code: "failed-precondition"});
});
test("ranked completion settles ELO and once-only Coin/XP, both modes share first five", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  for (let i = 0; i < 6; i++) {
    const names = ["alice", i < 4 ? "bob" : "bob2"];
    let r = await pair(h, i % 2 ? "career_race" : "transfer_duel", true, names);
    r = await play(h, r, true, "wrong", names);
    assert.equal(r.status, "finished");
    await Promise.all([act(h, names[0], r), act(h, names[1], r)]);
  }
  assert.equal(h.read("economyState/alice/balances/coins"), 15);
  assert.equal(h.read("progressionState/alice/lifetimeXp"), 40);
  assert.equal(h.read("economyState/bob/balances/coins"), 4);
  assert.equal(h.read("progressionState/bob/lifetimeXp"), 16);
  assert.equal(h.read("rankedState/profiles/alice/wins"), 6);
  assert.equal(h.read("rankedState/profiles/alice/modeStats/career_race/wins"), 3);
});
test("legacy ranked settlements consume the same first-five allowance", async () => {
  const rows = Object.fromEntries(Array.from({length: 5}, (_, i) => [String(i), {serverValidated: true,
    player1Uid: "alice", player2Uid: "old", settledAt: Date.parse("2026-09-20T09:00:00Z")}]));
  const userRows = Object.fromEntries(Array.from({length: 5}, (_, i) => [String(i), {
    mode: "grid", result: "win", eloAfter: 1000, settledAt: Date.parse("2026-09-20T09:00:00Z"),
    participated: true, forfeit: false, coins: 3, xp: 8,
  }]));
  const h = harness({rankedState: {settlements: {grid: rows}, userSettlements: {alice: userRows}}});
  const r = await play(h, await pair(h, "transfer_duel", true));
  assert.equal(r.status, "finished");
  assert.equal(h.read("economyState/alice/balances/coins"), null);
  assert.equal(h.read("economyState/bob/balances/coins"), 1);
});
test("a ranked player who answered nothing gets no reward, whatever the mode", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  for (const mode of ["career_race", "transfer_duel"]) {
    let r = await pair(h, mode, true);
    r = await play(h, r, true, "none");
    assert.equal(r.status, "finished"); assert.equal(r.rewardEligible, false);
  }
  assert.equal(h.read("economyState/bob/balances/coins"), null);
  assert.ok(h.read("economyState/alice/balances/coins") > 0);
});
test("short disconnect resumes same clock; 60s absence forfeits without economic reward", async () => {
  const h = harness(); const r = await pair(h, "transfer_duel", true); const raw = read(h, r);
  h.setTime(new Date(raw.startedAt + 10000).toISOString());
  assert.equal((await act(h, "alice", r)).startedAt, raw.startedAt);
  h.setTime(new Date(raw.startedAt + 61000).toISOString());
  const end = await act(h, "alice", r);
  assert.equal(end.status, "forfeit"); assert.equal(end.rewardEligible, false);
  assert.equal(h.read(`rankedState/settlements/transfer_duel/${r.id}/forfeit`), true);
  assert.equal(h.read("rankedState/profiles/alice/modeStats/transfer_duel/wins"), 1);
  assert.equal(h.read("rankedState/profiles/bob/modeStats/transfer_duel/losses"), 1);
  assert.equal(h.read("economyState/alice/balances/coins"), null);
});
test("all score/time ties draw; explicit leave and blocked pairing never reward", async () => {
  const raw = {host: "a", guest: "b", answers: {}, questions: questions("transfer_duel", "tie"), startedAt: 1};
  assert.equal(outcome(raw), null);
  const h = harness({blocks: {alice: {bob: true}, bob: {alice: true}}});
  const a = await enter(h, "alice", "career_race", "create");
  await assert.rejects(enter(h, "bob", "career_race", "join", a.code), {code: "permission-denied"});
  assert.equal((await act(h, "alice", a, "leave")).status, "cancelled");
});
test("scheduled reconcile closes silent matches and does not repeat settled projections", async () => {
  const h = harness(); let r = await pair(h, "transfer_duel", true);
  r = await play(h, r);
  assert.equal(read(h, r).settled, true);
  const profile = h.read("users/alice"); const coins = h.read("economyState/alice/balances/coins");
  h.setTime(h.now + 60000);
  await h.call("reconcileOnlineMatches");
  assert.deepEqual(h.read("users/alice"), profile);
  assert.equal(h.read("economyState/alice/balances/coins"), coins);
  r = await pair(h, "career_race", true);
  h.setTime(h.now + 65000);
  await h.call("reconcileOnlineMatches");
  assert.equal(read(h, r).status, "forfeit");
});

for (const mode of ["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"]) {
  test(`${mode}: ranked polling cannot prolong the queue; expiry permits a fresh search`, async () => {
    // With the fallback bot switched off, an empty ranked search still ends at 30 s.
    const h = harness({runtimeConfig: {fakeClub: {dataEnabled: true, friendsEnabled: true, rankedEnabled: true},
      careerTransferOnline: {botEnabled: false}}});
    const v = mode === "fake_club_duel" ? require("../fake_club").catalog.version :
      mode === "mystery_duel" ? require("../config/mystery_chain_catalog.json").version : version;
    const search = async () => (await h.call("enterCareerTransferOnline",
        {mode, version: v, action: "ranked", requestId: id()}, auth("alice"))).room;
    const first = await search(); const began = h.now; assert.equal(first.botAt, undefined);
    for (const offset of [10000, 20000, 29999, 30000]) {
      h.setTime(began + offset);
      const r = (await h.call("actCareerTransferOnline",
          {mode, version: v, roomId: first.id, action: "poll"}, auth("alice"))).room;
      assert.equal(r.status, offset < 30000 ? "waiting" : "cancelled");
      assert.equal(r.expiresAt, began + 30000);
    }
    assert.equal(h.read(`careerTransferOnline/${mode}/queue/alice`), null);
    const next = await search(); assert.notEqual(next.id, first.id); assert.equal(next.status, "waiting");
  });
  test(`${mode}: fresh host block and play-kind boundary are enforced`, async () => {
    const h = harness({runtimeConfig: {fakeClub: {dataEnabled: true, friendsEnabled: true, rankedEnabled: true}}});
    const v = mode === "fake_club_duel" ? require("../fake_club").catalog.version :
      mode === "mystery_duel" ? require("../config/mystery_chain_catalog.json").version : version;
    const call = (uid, action, code) => h.call("enterCareerTransferOnline",
        {mode, version: v, action, code, requestId: id()}, auth(uid));
    const {room} = await call("alice", "create");
    h.seed("blocks/alice/bob", true);
    await assert.rejects(call("bob", "join", room.code), {code: "permission-denied"});
    await assert.rejects(call("alice", "ranked"), {code: "already-exists"});
    assert.equal((await call("alice", "resume")).room.id, room.id);
    h.setTime(h.now + 300000);
    await h.context.exports.reconcileOnlineMatches();
    assert.equal(h.read(`careerTransferOnline/${mode}/rooms/${room.id}/status`), "cancelled");
  });
}
test("Transfer Duel: a summer-2026 move known to the season shows the window, never a month", () => {
  const season = catalog.transfers.filter((t) => t.precision === "season");
  assert.ok(season.length >= 50);
  assert.ok(season.some((t) => players.get(t.playerId).name === "Denzel Dumfries"));
  let shown = null;
  for (let i = 0; i < 400 && !shown; i++) {
    shown = questions("transfer_duel", "season" + i).find((q) => q.public.season);
  }
  assert.ok(shown, "a season move reaches a duel");
  assert.equal(shown.public.season, "summer"); assert.equal(shown.public.month, undefined);
  assert.equal(shown.public.year, 2026); assert.match(shown.explanation, /2026 yaz dönemi/);
});
// Ranked fallback bot in the duels: nobody in 20 s, the bot plays every round,
// Elo never moves and the reward is half the ranked one.
for (const mode of ["transfer_duel", "mystery_duel", "fake_club_duel"]) {
  test(`${mode}: ranked search alone gets the bot at 20 s; no Elo, half reward`, async () => {
    const h = harness({runtimeConfig: {fakeClub: {dataEnabled: true, friendsEnabled: true, rankedEnabled: true}}});
    const v = mode === "fake_club_duel" ? require("../fake_club").catalog.version :
      mode === "mystery_duel" ? require("../config/mystery_chain_catalog.json").version : version;
    let r = (await h.call("enterCareerTransferOnline", {mode, version: v, action: "ranked", requestId: id()},
        auth("alice"))).room;
    const began = h.now; const poll = async () => (await h.call("actCareerTransferOnline",
        {mode, version: v, roomId: r.id, action: "poll"}, auth("alice"))).room;
    assert.equal(r.botAt, began + 20000);
    h.setTime(began + 19000); r = await poll(); assert.equal(r.status, "waiting");
    h.setTime(began + 20000); r = await poll();
    assert.equal(r.status, "playing"); assert.equal(r.opponentBot, "Linkball Botu");
    const room = read(h, r);
    for (let i = 0; i < room.questions.length; i++) {
      const clock = timing(read(h, r), i);
      h.setTime(clock.start + 500); await poll();
      await h.call("actCareerTransferOnline", {mode, version: v, roomId: r.id, action: "answer", requestId: id(),
        round: i, answer: room.questions[i].answer, roundToken: roundToken(read(h, r), i)}, auth("alice"));
      for (let t = clock.start + 1000; t < timing(read(h, r), i).end + 2000; t += 1000) {
        h.setTime(t); await poll();
      }
    }
    h.setTime(timing(read(h, r), room.questions.length - 1).end + 3000); r = await poll();
    assert.equal(r.status, "finished");
    const bot = read(h, r).bot.uid;
    assert.equal(Object.keys(read(h, r).answers[bot] || {}).length, room.questions.length,
        "the bot answers every round");
    const s = h.read(`rankedState/botSettlements/${mode}/${r.id}`);
    assert.equal(s.bot, true); assert.equal(h.read("rankedState/profiles/alice"), null);
    const reward = s.rewards.alice;
    assert.deepEqual([reward.coins, reward.xp], {win: [2, 4], draw: [1, 3], loss: [0, 2]}[reward.result]);
  });
}

test("scheduled reconcile skips idle transactions and room reads, yet closes open rooms between prunes", async () => {
  const h = harness();
  let r = await pair(h, "transfer_duel", true);
  r = await play(h, r);
  assert.equal(read(h, r).settled, true);
  assert.equal(h.read(`careerTransferOnline/transfer_duel/open/${r.id}`), null);

  let txCalls = 0;
  let roomReads = 0;
  const realRef = h.db.ref;
  h.db.ref = (key = "") => {
    const ref = realRef(key);
    return {
      ...ref,
      get: () => {
        if (/^careerTransferOnline\/[^/]+(\/rooms(\/.*)?)?$/.test(key)) roomReads++;
        return ref.get();
      },
      transaction: (fn) => {
        txCalls++;
        return ref.transaction(fn);
      },
    };
  };

  // First housekeeping pass sets lastPruneAt without rewriting the node.
  h.setTime(h.now + 60000);
  await h.call("reconcileOnlineMatches");
  assert.equal(txCalls, 0);

  // Normal minute between housekeeping passes skips both transactions and room downloads.
  txCalls = 0;
  roomReads = 0;
  h.setTime(h.now + 60000);
  await h.call("reconcileOnlineMatches");
  assert.equal(txCalls, 0);
  assert.equal(roomReads, 0);

  // An open waiting room created after lastPruneAt still closes on a non-housekeeping minute.
  const waiting = await enter(h, "alice", "career_race", "create");
  assert.equal(h.read(`careerTransferOnline/career_race/open/${waiting.id}`), true);
  h.setTime(h.now + 300000);
  await h.call("reconcileOnlineMatches");
  assert.equal(read(h, waiting).status, "cancelled");
  assert.equal(h.read(`careerTransferOnline/career_race/open/${waiting.id}`), null);
});

test("all four duel modes settle forfeits in rankedState without economic rewards", async () => {
  const h = harness({runtimeConfig: {fakeClub: {dataEnabled: true, friendsEnabled: true, rankedEnabled: true}}});
  const modeVer = (m) => m === "fake_club_duel" ? require("../fake_club").catalog.version :
    m === "mystery_duel" ? require("../config/mystery_chain_catalog.json").version : version;
  for (const mode of ["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"]) {
    const v = modeVer(mode);
    const a = (await h.call("enterCareerTransferOnline", {version: v, mode, action: "ranked", requestId: id()},
        auth("alice"))).room;
    const b = (await h.call("enterCareerTransferOnline", {version: v, mode, action: "ranked", requestId: id()},
        auth("bob"))).room;
    assert.equal(a.id, b.id);
    const left = (await h.call("actCareerTransferOnline",
        {version: v, mode, roomId: b.id, action: "leave", requestId: id()}, auth("bob"))).room;
    assert.equal(left.status, "forfeit");
    const settlement = h.read(`rankedState/settlements/${mode}/${b.id}`);
    assert.ok(settlement, `${mode} forfeit settled`);
    assert.equal(settlement.forfeit, true);
    assert.equal(settlement.player1Result, "win");
    assert.equal(settlement.player2Result, "loss");
    assert.ok(settlement.player1EloDelta > 0);
    assert.ok(settlement.player2EloDelta < 0);
    assert.equal(settlement.rewardEligible.alice, false);
    assert.equal(settlement.rewardEligible.bob, false);
    assert.equal(h.read("economyState/alice/balances/coins"), null);
  }
});

test("human ranked duel win grants match crate and surfaces awardedCrate; bot duel rewardEligible is false",
    async () => {
      const h = harness({}, {omitEmptyObjects: true});
      let r = await pair(h, "transfer_duel", true);
      r = await play(h, r, true, "wrong");
      const aliceView = await act(h, "alice", r);
      assert.equal(aliceView.status, "finished");
      assert.equal(aliceView.result, "win");
      assert.equal(aliceView.rewardEligible, true);
      assert.equal(aliceView.awardedCrate?.granted, true);
      assert.equal(h.read(`rankedState/settlements/transfer_duel/${r.id}/awardedCrates/alice/granted`), true);
      assert.ok(h.read("matchCrateState/alice/slots/0"));

      const hb = harness();
      let br = await enter(hb, "alice", "transfer_duel", "ranked");
      const began = hb.now;
      hb.setTime(began + 20000);
      br = await act(hb, "alice", br);
      assert.ok(br.opponentBot);
      const room = read(hb, br);
      for (let i = 0; i < room.questions.length; i++) {
        const clock = timing(read(hb, br), i);
        hb.setTime(clock.start + 500);
        await act(hb, "alice", br, "answer", {round: i, answer: room.questions[i].answer});
        hb.setTime(timing(read(hb, br), i).end + 1);
        await act(hb, "alice", br);
      }
      hb.setTime(timing(read(hb, br), room.questions.length - 1).end + 3000);
      const done = await act(hb, "alice", br);
      assert.equal(done.status, "finished");
      assert.equal(done.rewardEligible, false);
    });

test("Transfer Duel round reveal exposes opponentCorrect for alsoPlayerIds answers", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  const r = await pair(h, "transfer_duel");
  const raw = read(h, r);
  const alt = 99999901;
  const primary = raw.questions[0].answer;
  h.seed(`careerTransferOnline/transfer_duel/rooms/${r.id}/questions/0/accepted`, [primary, alt]);
  const clock = timing(read(h, r), 0);
  h.setTime(clock.start + 1000);
  await act(h, "alice", r, "answer", {round: 0, answer: primary});
  // Bob picks the accepted alternate player id (different from reveal primary id).
  await h.db.ref(`careerTransferOnline/transfer_duel/rooms/${r.id}/answers/bob/0`).set({
    value: alt, correct: true, elapsed: 1000, score: 140,
  });
  h.setTime(clock.end + 1);
  const viewA = await act(h, "alice", r);
  assert.equal(viewA.reveal, primary);
  assert.equal(viewA.opponentAnswer, alt);
  assert.equal(viewA.opponentCorrect, true);

  // Wrong answer sets opponentCorrect to false.
  const clock1 = timing(read(h, r), 1);
  h.setTime(clock1.start + 1000);
  await act(h, "alice", r, "answer", {round: 1, answer: raw.questions[1].answer});
  await act(h, "bob", r, "answer", {round: 1, answer: wrong(raw.questions[1])});
  h.setTime(Math.max(timing(read(h, r), 1).end, clock1.start + 1000) + 1);
  const view1 = await act(h, "alice", r);
  assert.equal(view1.opponentCorrect, false);
});

test("ranked duel matchmaking enforces 24-hour pair limit (max 2 matches)", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  for (let i = 0; i < 2; i++) {
    const r = await pair(h, "transfer_duel", true);
    await act(h, "alice", r, "leave");
  }
  const waiting = await enter(h, "alice", "transfer_duel", "ranked");
  const bobRoom = await enter(h, "bob", "transfer_duel", "ranked");
  assert.notEqual(bobRoom.id, waiting.id, "3rd ranked match within 24h must not pair same duo");
  // After 24h, pairing is allowed again.
  h.setTime(h.now + 86400000 + 1000);
  const a2 = await enter(h, "alice", "transfer_duel", "ranked");
  const b2 = await enter(h, "bob", "transfer_duel", "ranked");
  assert.equal(b2.id, a2.id);
});

test("friend duel emits pvpSignals and supports two-consent rematch swapping roles", async () => {
  const h = harness({}, {omitEmptyObjects: true});
  let r = await pair(h, "transfer_duel", false);
  const sigStart = h.read(`pvpSignals/transfer_duel/${r.id}`);
  assert.ok(sigStart);
  assert.equal(sigStart.status, "playing");
  assert.equal(sigStart.host, "alice");
  assert.equal(sigStart.guest, "bob");

  await act(h, "alice", r, "emote", {emoteId: "emote_gg"});
  const sigEmote = h.read(`pvpSignals/transfer_duel/${r.id}`);
  assert.equal(sigEmote.emote?.emoteId, "emote_gg");
  assert.ok(sigEmote.rev > sigStart.rev);

  r = await act(h, "alice", r, "leave");
  assert.equal(r.status, "forfeit");
  r = await act(h, "alice", r, "rematch");
  assert.equal(r.nextRoom, null);
  r = await act(h, "bob", r, "rematch");
  assert.ok(r.nextRoom);
  const sigRematch = h.read(`pvpSignals/transfer_duel/${r.id}`);
  assert.equal(sigRematch.nextRoom, r.nextRoom);
  const next = await enter(h, "alice", "transfer_duel", "resume");
  assert.equal(next.id, r.nextRoom);
  assert.equal(next.host, false);
  assert.equal(next.opponent, "bob");
  assert.equal(read(h, next).host, "bob");
  assert.equal(read(h, next).guest, "alice");
  assert.equal(next.ranked, false);
  assert.equal(next.status, "playing");
  assert.ok(h.read(`pvpSignals/transfer_duel/${next.id}`));
});

