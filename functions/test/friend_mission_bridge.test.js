"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const E = require("../mission_events");
const M = require("../missions_v3");
const {RULE, MODES: PVP_MODES} = require("../pvp_engine");
const {harness} = require("./support/economy_harness");
function room(mode, time) {
  return {id: "match", mode, status: "finished", host: "alice", guest: "bob", finishedAt: time,
    playKind: "friend", ranked: false, ruleVersion: RULE, resultHash: "server-result",
    winnerUid: "alice", winner: "alice", audit: {a: {uid: "alice", input: {action: "answer"}},
      b: {uid: "bob", input: {action: "squad"}}},
    answers: {alice: {0: {value: 1}}, bob: {0: {value: 2}}}};
}
test("all online friend modes count participation once without ranked counters or rewards", async () => {
  const h = harness({users: {alice: {displayName: "Alice"}, bob: {displayName: "Bob"}}},
      {omitEmptyObjects: true});
  assert.equal(h.context.exports.syncPvpFriendMissions, undefined);
  assert.equal(h.context.exports.syncDuelFriendMissions, undefined);
  const record = vm.runInContext("lbRecordFriendMatchMissions", h.context);
  for (const mode of M.onlineModes) {
    const r = room(mode, h.now);
    const family = PVP_MODES.includes(mode) ? "pvpV1" : "careerTransferOnline";
    await record(h.db, family, r.mode, r.id, r);
    await record(h.db, family, r.mode, r.id, r);
  }
  for (const uid of ["alice", "bob"]) {
    assert.equal(h.read(`missionState/${uid}/daily/counters/friendPlayed`), M.onlineModes.length);
    assert.equal(h.read(`missionState/${uid}/daily/counters/rankedPlayed`), 0);
    assert.equal(h.read(`missionState/${uid}/daily/counters/rankedWins`), 0);
    assert.equal(h.read(`economyState/${uid}/balances/coins`), null);
  }
});
test("friend bridge rejects incomplete, forfeit, ranked, self-play and unknown mode results", () => {
  const r = room("club_club", Date.now());
  for (const patch of [{status: "playing"}, {status: "forfeit"}, {cancelled: true}, {guest: "alice"},
    {playKind: "ranked"}, {ruleVersion: "unknown"}, {resultHash: null}, {assisted: true},
    {winnerUid: "outsider"}, {finishedAt: 0}]) {
    assert.deepEqual(E.friendResult("pvpV1", r.mode, r.id, {...r, ...patch}), []);
  }
  assert.deepEqual(E.friendResult("pvpV1", "unknown", r.id, {...r, mode: "unknown"}), []);
  const duel = room("career_race", Date.now());
  assert.deepEqual(E.friendResult("careerTransferOnline", duel.mode, duel.id, {...duel, ranked: true}), []);
  assert.deepEqual(E.friendResult("pvpV1", r.mode, r.id, {...r, audit: {}}), []);
});
test("late friend result only updates its week and career; idle and guest accounts cannot count", async () => {
  const h = harness({users: {alice: {displayName: "Alice"}, bob: {displayName: "Bob"}}});
  h.setLinked("bob", false);
  const r = room("club_club", h.now - 8 * 86400000);
  const record = vm.runInContext("lbRecordFriendMatchMissions", h.context);
  await record(h.db, "pvpV1", r.mode, r.id, r);
  assert.equal(h.read("missionState/alice/general/counters/friendPlayed"), 1);
  assert.equal(h.read("missionState/alice/daily/counters/friendPlayed"), null);
  assert.equal(h.read("missionState/alice/weekly/counters/friendPlayed"), null);
  assert.equal(h.read("missionState/bob"), null);
  assert.equal(E.friendResult("pvpV1", r.mode, r.id, {...r,
    audit: {a: {uid: "alice", input: {action: "poll"}}, b: r.audit.b}}).length, 1);
});
test("finished PvP friend room records friendPlayed directly without wildcard trigger", async () => {
  const h = harness({
    users: {alice: {displayName: "Alice"}, bob: {displayName: "Bob"}},
    runtimeConfig: {pvp: {friendEnabled: true}},
  });
  const E2 = require("../pvp_engine");
  const auth = (uid) => ({uid, token: {firebase: {identities: {"google.com": [uid + "-g"]}}}});
  let seq = 1;
  const reqId = () => "f" + String(++seq).padStart(31, "0");
  const base = {schemaVersion: 1, ruleVersion: E2.RULE, dataRevision: E2.catalog.version, mode: "club_club"};
  let room = (await h.call("enterPvp", {...base, action: "create", playKind: "friend", actionId: reqId()},
      auth("alice"))).room;
  room = (await h.call("enterPvp", {...base, action: "join", playKind: "friend", code: room.id, actionId: reqId()},
      auth("bob"))).room;
  const chosen = E2.catalog.pairs.find((p) => p.answers.length >= 8 && p.criteria[1].startsWith("club:"));
  await h.call("actPvp", {...base, roomId: room.id, action: "choose", choice: chosen.criteria[0], actionId: reqId()},
      auth("alice"));
  await h.call("actPvp", {...base, roomId: room.id, action: "choose", choice: chosen.criteria[1], actionId: reqId()},
      auth("bob"));
  const readyA = (await h.call("actPvp", {...base, roomId: room.id, action: "ready", actionId: reqId()},
      auth("alice"))).room;
  const started = (await h.call("actPvp", {...base, roomId: room.id, action: "ready", actionId: reqId()},
      auth("bob"))).room;
  const pick = String(chosen.answers[0]);
  const baseTime = started.startsAt || readyA.startsAt || h.now;
  h.setTime(baseTime + 100);
  await h.call("actPvp", {...base, roomId: room.id, action: "poll"}, auth("alice"));
  await h.call("actPvp", {...base, roomId: room.id, action: "poll"}, auth("bob"));
  await h.call("actPvp", {...base, roomId: room.id, action: "answer", playerId: pick, actionId: reqId()},
      auth("alice"));
  await h.call("actPvp", {...base, roomId: room.id, action: "answer", playerId: String(chosen.answers[1]),
    actionId: reqId()}, auth("bob"));
  for (const offset of [25000, 50000, 75000]) {
    h.setTime(baseTime + offset);
    await h.call("actPvp", {...base, roomId: room.id, action: "poll"}, auth("alice"));
    await h.call("actPvp", {...base, roomId: room.id, action: "poll"}, auth("bob"));
  }
  const rawAfter = h.read(`pvpV1/club_club/rooms/${room.id}`);
  h.setTime(rawAfter.endsAt + 100);
  const done = (await h.call("actPvp", {...base, roomId: room.id, action: "poll"}, auth("alice"))).room;
  assert.equal(done.status, "finished");
  assert.equal(h.read("missionState/alice/daily/counters/friendPlayed"), 1);
  assert.equal(h.read("missionState/bob/daily/counters/friendPlayed"), 1);
});
