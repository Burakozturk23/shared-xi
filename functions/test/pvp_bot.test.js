"use strict";
// Ranked fallback bot: a ranked search that finds nobody within 20 s gets a bot that
// plays every online mode by the engine's own rules, as a beatable opponent.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const E = require("../pvp_engine");
const BOT = require("../pvp_bot");
const {harness} = require("./support/economy_harness");
const c = E.catalog;
let _seq = 0;
const _id = () => (++_seq).toString(16).padStart(32, "0");
const _auth = (uid) => ({uid, token: {firebase: {identities: {"google.com": [uid]}}}});
const _base = (mode) => ({mode, schemaVersion: 1, ruleVersion: E.RULE, dataRevision: c.version});

function botRoom(mode, seed) {
  const r = E.hydrate({id: "B0T" + seed.slice(0, 5).toUpperCase().padEnd(5, "0"), mode, host: "a", guest: null,
    playKind: "ranked", seed, dataRevision: c.version, names: {a: "Ayşe"}, status: "waiting", createdAt: 0,
    revision: 0});
  const uid = BOT.join(r, BOT.BOT_AFTER_MS);
  r.ready.a = true; E.start(r, c, BOT.BOT_AFTER_MS);
  return {r, uid};
}
// The person only polls (keeps presence); the bot plays on every poll.
function play(r, uid) {
  let moves = 0;
  for (let t = BOT.BOT_AFTER_MS; t < r.endsAt + 120000 && !E.terminal(r); t += 1000) {
    r.presence.a = t; E.advance(r, t);
    if (BOT.step(c, r, t)) moves++;
  }
  return moves;
}

for (const mode of E.MODES) {
  test(`bot plays ${mode} to the end by the rules`, () => {
    for (const seed of ["s1", "s2"]) {
      const {r, uid} = botRoom(mode, mode + seed);
      assert.equal(r.names[uid], "Linkball Botu"); assert.ok(BOT.isBot(uid));
      const moves = play(r, uid);
      assert.ok(E.terminal(r), mode + " ends");
      assert.notEqual(r.status, "forfeit", mode + ": the bot is never absent");
      assert.ok(moves > 0, mode + ": the bot moves");
      assert.equal(E.view(c, r, "a", r.finishedAt).bot.name, "Linkball Botu");
    }
  });
}

test("the bot is beatable: about six in ten answers right, never all", () => {
  let right = 0; let total = 0;
  for (let i = 0; i < 12; i++) {
    const {r, uid} = botRoom("random_five", "acc" + i); play(r, uid);
    for (const a of E.list(r.answers)) {
      if (!a?.[uid]) continue;
      total++; if (a[uid].points > 0) right++;
    }
  }
  assert.ok(total >= 30 && right / total > 0.4 && right / total < 0.95, `${right}/${total}`);
});

test("a replayed poll makes the same bot move", () => {
  const a = botRoom("grid_classic", "same").r; const b = botRoom("grid_classic", "same").r;
  for (let t = BOT.BOT_AFTER_MS; t < a.startsAt + 60000; t += 1000) {
    for (const r of [a, b]) {
      r.presence.a = t; E.advance(r, t); BOT.step(c, r, t);
    }
  }
  assert.deepEqual(a.owners, b.owners); assert.deepEqual(a.scores, b.scores);
});

test("letter_duel bot picks in 1.5-4.5 s, guesses valid unused player in 4-12 s, and replays deterministically", () => {
  const {r, uid} = botRoom("letter_duel", "ld-bot-check");
  const {r: replay, uid: uid2} = botRoom("letter_duel", "ld-bot-check");
  const t0 = r.startsAt;
  // Advance to start of playing phase.
  r.presence.a = t0; E.advance(r, t0);
  // Before 1.5 s: bot has not locked a letter yet.
  r.presence.a = t0 + 1400; E.advance(r, t0 + 1400);
  assert.equal(BOT.step(c, r, t0 + 1400), null);
  // By 4.5 s: bot locks one of its 6 tiles.
  let pickedAt = null;
  for (let t = t0 + 1500; t <= t0 + 4500; t += 100) {
    r.presence.a = t; E.advance(r, t);
    const res = BOT.step(c, r, t);
    if (res?.picked) {
      pickedAt = t - t0; break;
    }
  }
  assert.ok(pickedAt !== null && pickedAt >= 1500 && pickedAt <= 4500, `pickedAt=${pickedAt}`);
  assert.ok(r.puzzle.boards[0].guest.includes(r.letterRounds[0].picks[uid].letter));
  // Run both rooms to completion on identical 1 s clock ticks and confirm determinism.
  play(r, uid);
  play(replay, uid2);
  assert.equal(r.status, "finished");
  assert.deepEqual(r.scores, replay.scores);
  assert.equal(r.winnerUid, replay.winnerUid);
  // Every winning answer submitted by the bot must be valid and unique.
  const usedIds = r.letterRounds.map((x) => x.playerId).filter(Boolean);
  assert.equal(new Set(usedIds).size, usedIds.length);
  for (const x of r.letterRounds) {
    if (!x.playerId) continue;
    const init = E.letterInitials(c.players[x.playerId].name);
    assert.ok(init);
    assert.equal(E.letterPairKey(init[0], init[1]), E.letterPairKey(x.picks.a.letter, x.picks[uid].letter));
  }
});

test("player_auction bot respects maxBid reserve, early budget discipline, completes 5/5, and replays cleanly", () => {
  const {r, uid} = botRoom("player_auction", "pa-bot-check");
  let moves = 0;
  for (let t = BOT.BOT_AFTER_MS; t < r.endsAt + 120000 && !E.terminal(r); t += 500) {
    r.presence.a = t;
    E.advance(r, t);
    const maxBefore = E.auctionMaxBid(r, uid);
    const lotBefore = r.auction.index;
    const budgetBefore = r.auction.budgets[uid];
    const res = BOT.step(c, r, t);
    if (res) {
      moves++;
      if (res.bid !== undefined) {
        assert.ok(res.bid <= maxBefore, `bot bid ${res.bid} exceeded maxBid ${maxBefore}`);
        if (lotBefore < 4) {
          assert.ok(res.bid <= Math.max(2, Math.floor(budgetBefore * 0.38)),
              `early lot ${lotBefore} bid ${res.bid} blew budget ${budgetBefore}`);
        }
      }
    }
    // Simulate human also placing modest opening bids on odd lots so bidding wars occur.
    if (!E.terminal(r) && r.auction.phase === "bid" && r.auction.index % 2 === 1 &&
        !r.auction.passed.a && r.auction.highBidder !== "a" && r.auction.squads.a.length < 5 &&
        t >= r.auction.openedAt + 1200) {
      const minA = Math.max(1, (r.auction.highBid || 0) + 1);
      const maxA = E.auctionMaxBid(r, "a");
      if (minA <= Math.min(3, maxA)) {
        E.move(c, r, "a", {action: "bid", amount: minA, round: r.auction.index}, t);
      } else if (E.auctionCanPass(r, "a")) {
        E.move(c, r, "a", {action: "pass", round: r.auction.index}, t);
      }
    }
  }
  assert.equal(r.status, "finished");
  assert.ok(moves > 0);
  assert.equal(r.auction.squads[uid].length, 5, "bot filled all 5 slots");
  assert.equal(r.auction.squads.a.length, 5, "human filled all 5 slots");
  assert.ok(r.auction.budgets[uid] >= 0);

  // Confirm identical deterministic replay when both run play().
  const a1 = botRoom("player_auction", "pa-det").r;
  const a2 = botRoom("player_auction", "pa-det").r;
  play(a1, a1.bot.uid);
  play(a2, a2.bot.uid);
  assert.equal(a1.status, "finished");
  assert.deepEqual(a1.scores, a2.scores);
  assert.deepEqual(a1.auction.budgets, a2.auction.budgets);
  assert.equal(a1.winnerUid, a2.winnerUid);
});

test("actPvp: player_auction human bid:1 beats due bot step without ghost minimum-bid rollback", async () => {
  const h = harness({runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true,
    rewardsEnabled: true, eloEnabled: true, botEnabled: true}}}, {omitEmptyObjects: true});
  const enter = await h.call("enterPvp", {..._base("player_auction"), action: "search",
    actionId: _id(), playKind: "ranked"}, _auth("alice"));
  let r = enter.room;
  // Wait until bot joins (20 s), then alice readies and match enters countdown -> playing.
  h.setTime(h.now + BOT.BOT_AFTER_MS + 100);
  r = (await h.call("actPvp", {..._base("player_auction"), roomId: r.id, action: "poll",
    revision: r.revision}, _auth("alice"))).room;
  assert.ok(r.bot && BOT.isBot(r.bot.uid));
  r = (await h.call("actPvp", {..._base("player_auction"), roomId: r.id, action: "ready",
    actionId: _id(), revision: r.revision}, _auth("alice"))).room;
  h.setTime(r.startsAt + 3500); // Past bot's 1.0–2.6s opening delay, still inside 7s lot window.
  const bidRes = await h.call("actPvp", {..._base("player_auction"), roomId: r.id, action: "bid",
    actionId: _id(), revision: r.revision, amount: 1, round: 0}, _auth("alice"));
  assert.equal(bidRes.receipt.accepted, true);
  assert.equal(bidRes.receipt.bid, 1);
  // Bot may respond right after human's bid, so highBid is >= 1 and alice's bid was recorded.
  assert.ok(bidRes.room.highBid >= 1);
  assert.equal(bidRes.room.myBid, 1);
  // Subsequent rejected stale move (amount 0) must still persist clock advance cleanly.
  const afterExpired = bidRes.room.phaseDeadline + 50;
  h.setTime(afterExpired);
  await assert.rejects(
      h.call("actPvp", {..._base("player_auction"), roomId: r.id, action: "bid",
        actionId: _id(), revision: bidRes.room.revision, amount: 99, round: 0}, _auth("alice")),
      {code: "failed-precondition"},
  );
  const synced = (await h.call("actPvp", {..._base("player_auction"), roomId: r.id, action: "poll",
    revision: bidRes.room.revision}, _auth("alice"))).room;
  assert.notEqual(synced.phase, "bid", "deadline advance persisted despite rejected human action");
});

test("actPvp: letter_duel human answer beats due bot guess without ghost round-closed error", async () => {
  const h = harness({runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true,
    rewardsEnabled: true, eloEnabled: true, botEnabled: true}}}, {omitEmptyObjects: true});
  let r = (await h.call("enterPvp", {..._base("letter_duel"), action: "search",
    actionId: _id(), playKind: "ranked"}, _auth("alice"))).room;
  h.setTime(h.now + BOT.BOT_AFTER_MS + 100);
  r = (await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "poll",
    revision: r.revision}, _auth("alice"))).room;
  r = (await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "ready",
    actionId: _id(), revision: r.revision}, _auth("alice"))).room;
  h.setTime(r.startsAt + 100);
  r = (await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "poll",
    revision: r.revision}, _auth("alice"))).room;
  const board = h.read(`pvpV1/letter_duel/rooms/${r.id}`).puzzle.boards[0];
  // Alice locks first; advance past bot pick window so guess phase opens.
  r = (await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "pick",
    actionId: _id(), revision: r.revision, choice: board.host[0], round: 0}, _auth("alice"))).room;
  h.setTime(r.phaseDeadline - 500);
  r = (await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "poll",
    revision: r.revision}, _auth("alice"))).room;
  assert.equal(r.phase, "guess");
  const [hL, gL] = r.pair;
  const hit = E.letterCandidates(c, hL, gL, {}).popular[0];
  assert.ok(hit);
  // Jump to 12.5s into the 15s guess phase (after bot's 4-12s guess delay, before timeout).
  h.setTime(r.phaseStartsAt + 12500);
  const ansRes = await h.call("actPvp", {..._base("letter_duel"), roomId: r.id, action: "answer",
    actionId: _id(), revision: r.revision, playerId: hit, round: 0}, _auth("alice"));
  assert.equal(ansRes.receipt.accepted, true);
  assert.equal(ansRes.receipt.correct, true);
  assert.equal(ansRes.room.scores.alice, 1);
  assert.equal(ansRes.room.currentReveal.winnerUid, "alice");
});
