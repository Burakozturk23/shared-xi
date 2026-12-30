"use strict";
// Friend requests end to end. The harness, like the RTDB SDK, first runs a
// transaction with a cold (null) value: handlers must not abort on it.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");

const auth = (uid) => ({uid, token: {firebase: {identities: {"google.com": [uid]}}}});
// Two Google-linked players with a claimed nickname (what the public profile needs).
const boot = () => harness({
  users: {
    alice: {displayName: "Alice", normalizedName: "alice", createdAt: 1},
    bob: {displayName: "Bob", normalizedName: "bob", createdAt: 1},
  },
  usernames: {alice: "alice", bob: "bob"},
});
const relation = (h, a, b) => {
  const pairs = h.read("socialState/pairs") || {};
  return Object.values(pairs).find((p) => [p.uidA, p.uidB].sort().join() === [a, b].sort().join()) || null;
};

test("a friend request can be accepted", async () => {
  const h = boot();
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  assert.equal(relation(h, "alice", "bob").status, "pending");
  const r = await h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob"));
  assert.equal(r.ok, true); assert.equal(r.relationship, "friends");
  assert.equal(relation(h, "alice", "bob").status, "friends");
});

test("a friend request can be declined or cancelled", async () => {
  const h = boot();
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  const r = await h.call("respondFriendRequest", {senderUid: "alice", accept: false}, auth("bob"));
  assert.equal(r.ok, true); assert.equal(r.relationship, "none");
  assert.equal(relation(h, "alice", "bob"), null);
  h.setTime(h.now + 120000); // past the repeat-action cooldown
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  await h.call("cancelFriendRequest", {targetUid: "bob"}, auth("alice"));
  assert.equal(relation(h, "alice", "bob"), null);
});

test("a friend can be removed; a block can be lifted", async () => {
  const h = boot();
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  await h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob"));
  await h.call("removeFriend", {friendUid: "bob"}, auth("alice"));
  assert.notEqual(relation(h, "alice", "bob")?.status, "friends");
  await h.call("blockUser", {targetUid: "bob"}, auth("alice"));
  assert.equal(relation(h, "alice", "bob").blocks.alice, true);
  await h.call("unblockUser", {targetUid: "bob"}, auth("alice"));
  assert.notEqual(relation(h, "alice", "bob")?.blocks?.alice, true);
});

test("answering a request that is gone still fails clearly", async () => {
  const h = boot();
  await assert.rejects(h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob")),
      {code: "failed-precondition"});
});

test("friends can invite each other to an open friend room, accept and decline", async () => {
  const E = require("../pvp_engine");
  const h = harness({
    users: {
      alice: {displayName: "Alice", normalizedName: "alice", createdAt: 1},
      bob: {displayName: "Bob", normalizedName: "bob", createdAt: 1},
    },
    usernames: {alice: "alice", bob: "bob"},
    runtimeConfig: {pvp: {friendEnabled: true}},
  });
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  await h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob"));
  const room = (await h.call("enterPvp", {mode: "club_club", schemaVersion: 1, ruleVersion: E.RULE,
    dataRevision: E.catalog.version, action: "create", playKind: "friend",
    actionId: "a".repeat(32)}, auth("alice"))).room;
  const sent = await h.call("sendFriendMatchInvite", {targetUid: "bob", mode: "club_club", roomCode: room.id},
      auth("alice"));
  assert.equal(sent.ok, true);
  assert.equal(h.read(`matchInvites/bob/${sent.inviteId}`).roomCode, room.id);
  const accepted = await h.call("acceptFriendMatchInvite", {inviteId: sent.inviteId}, auth("bob"));
  assert.equal(accepted.invite.roomCode, room.id); assert.equal(accepted.invite.mode, "club_club");
  assert.equal(h.read(`matchInvites/bob/${sent.inviteId}`), null);
  h.setTime(h.now + 120000); // past the invite cooldown for the pair
  const again = await h.call("sendFriendMatchInvite", {targetUid: "bob", mode: "club_club", roomCode: room.id},
      auth("alice"));
  await h.call("declineFriendMatchInvite", {inviteId: again.inviteId}, auth("bob"));
  assert.equal(h.read(`matchInvites/bob/${again.inviteId}`), null);
});

test("invite TTL caps to room expiry and acceptFriendMatchInvite deletes dead invites", async () => {
  const E = require("../pvp_engine");
  const h = harness({
    users: {
      alice: {displayName: "Alice", normalizedName: "alice", createdAt: 1},
      bob: {displayName: "Bob", normalizedName: "bob", createdAt: 1},
    },
    usernames: {alice: "alice", bob: "bob"},
    runtimeConfig: {pvp: {friendEnabled: true}},
  });
  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  await h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob"));
  const room = (await h.call("enterPvp", {mode: "club_club", schemaVersion: 1, ruleVersion: E.RULE,
    dataRevision: E.catalog.version, action: "create", playKind: "friend",
    actionId: "b".repeat(32)}, auth("alice"))).room;
  const roomCreatedAt = h.now;
  h.setTime(roomCreatedAt + 120000);
  const sent = await h.call("sendFriendMatchInvite", {targetUid: "bob", mode: "club_club", roomCode: room.id},
      auth("alice"));
  assert.equal(sent.expiresAt, roomCreatedAt + 300000);
  assert.equal(h.read(`matchInvites/bob/${sent.inviteId}`).expiresAt, roomCreatedAt + 300000);

  // Host closes room before Bob accepts; invite must be deleted cleanly.
  await h.call("actPvp", {mode: "club_club", schemaVersion: 1, ruleVersion: E.RULE,
    dataRevision: E.catalog.version, roomId: room.id, action: "leave", revision: room.revision,
    actionId: "c".repeat(32)}, auth("alice"));
  await assert.rejects(h.call("acceptFriendMatchInvite", {inviteId: sent.inviteId}, auth("bob")),
      {code: "failed-precondition"});
  assert.equal(h.read(`matchInvites/bob/${sent.inviteId}`), null);
  assert.equal(h.read(`socialState/userInvites/alice/${sent.inviteId}`), null);
});

test("resolveFriendRoomCode resolves active PvP and duel friend rooms and rejects invalid/closed codes", async () => {
  const E = require("../pvp_engine");
  const CT = require("../career_transfer");
  const h = harness({
    users: {
      alice: {displayName: "Alice", normalizedName: "alice", createdAt: 1},
      bob: {displayName: "Bob", normalizedName: "bob", createdAt: 1},
    },
    usernames: {alice: "alice", bob: "bob"},
    runtimeConfig: {pvp: {friendEnabled: true}},
  });

  const pvpRoom = (await h.call("enterPvp", {mode: "player_auction", schemaVersion: 1, ruleVersion: E.RULE,
    dataRevision: E.catalog.version, action: "create", playKind: "friend",
    actionId: "d".repeat(32)}, auth("alice"))).room;
  const resolvedPvp = await h.call("resolveFriendRoomCode", {code: pvpRoom.id.toLowerCase()}, auth("bob"));
  assert.equal(resolvedPvp.ok, true);
  assert.equal(resolvedPvp.engine, "pvp");
  assert.equal(resolvedPvp.mode, "player_auction");
  assert.equal(resolvedPvp.roomId, pvpRoom.id);
  assert.equal(resolvedPvp.code, pvpRoom.id);

  const duelRoom = (await h.call("enterCareerTransferOnline", {mode: "transfer_duel", version: CT.catalog.version,
    action: "create", requestId: "e".repeat(32)}, auth("alice"))).room;
  const resolvedDuel = await h.call("resolveFriendRoomCode", {code: duelRoom.code}, auth("bob"));
  assert.equal(resolvedDuel.ok, true);
  assert.equal(resolvedDuel.engine, "career_transfer");
  assert.equal(resolvedDuel.mode, "transfer_duel");
  assert.equal(resolvedDuel.roomId, duelRoom.id);

  await assert.rejects(h.call("resolveFriendRoomCode", {code: "BAD"}, auth("bob")),
      {code: "invalid-argument"});
  await assert.rejects(h.call("resolveFriendRoomCode", {code: "DEADBEEF"}, auth("bob")),
      {code: "not-found"});

  await h.call("actCareerTransferOnline", {mode: "transfer_duel", version: CT.catalog.version,
    roomId: duelRoom.id, action: "leave", requestId: "f".repeat(32)}, auth("alice"));
  await assert.rejects(h.call("resolveFriendRoomCode", {code: duelRoom.code}, auth("bob")),
      {code: "failed-precondition"});
});
