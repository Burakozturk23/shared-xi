"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const E = require("../pvp_engine");
const BOT = require("../pvp_bot");
const career = require("../career_transfer");

const auth = (uid) => ({
  uid,
  token: {firebase: {identities: {"google.com": [uid]}}},
});

let seq = 1000;
const reqId = () => (++seq).toString(16).padStart(32, "0");

test("equipStoreItem immediately syncs publicProfiles and existing globalLeaderboard row", async () => {
  const h = harness({
    users: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "starter_ball",
        elo: 1320,
      },
    },
    usernames: {kaptanalice: "alice"},
    rankedState: {profiles: {alice: {elo: 1320, wins: 5, losses: 1, draws: 0}}},
    globalLeaderboard: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "starter_ball",
        elo: 1320,
        wins: 5,
        losses: 1,
        draws: 0,
        played: 6,
        serverValidated: true,
        validationVersion: 1,
      },
    },
    economyState: {
      alice: {
        balances: {coins: 2000},
        inventory: {
          frame_gs_tribun: {itemId: "frame_gs_tribun", itemType: "frame", quantity: 1},
          vs_gs_tribun: {itemId: "vs_gs_tribun", itemType: "vs_card", quantity: 1},
          stage_gs_tribun: {itemId: "stage_gs_tribun", itemType: "stage", quantity: 1},
          victory_gs_tribun: {itemId: "victory_gs_tribun", itemType: "victory", quantity: 1},
          kit_galatasaray: {itemId: "kit_galatasaray", itemType: "kit", quantity: 1},
        },
      },
    },
  });

  await h.call("equipStoreItem", {itemId: "frame_gs_tribun"}, auth("alice"));
  await h.call("equipStoreItem", {itemId: "vs_gs_tribun"}, auth("alice"));
  await h.call("equipStoreItem", {itemId: "stage_gs_tribun"}, auth("alice"));
  await h.call("equipStoreItem", {itemId: "victory_gs_tribun"}, auth("alice"));
  await h.call("equipStoreItem", {itemId: "kit_galatasaray"}, auth("alice"));

  const pub = h.read("publicProfiles/alice");
  assert.equal(pub.frameId, "frame_gs_tribun");
  assert.equal(pub.vsCardId, "vs_gs_tribun");
  assert.equal(pub.stageId, "stage_gs_tribun");
  assert.equal(pub.victoryId, "victory_gs_tribun");
  assert.equal(pub.kitId, "kit_galatasaray");
  assert.equal(pub.elo, 1320);

  const lb = h.read("globalLeaderboard/alice");
  assert.equal(lb.frameId, "frame_gs_tribun");
  assert.equal(lb.kitId, "kit_galatasaray");
  assert.equal(lb.elo, 1320);
  assert.equal(lb.wins, 5);
});

test("submitDailyScore records frameId and kitId in dailyLeaderboard and weeklyLeaderboard", async () => {
  const h = harness({
    users: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "speedster_bolt",
        frameId: "frame_bjk_tribun",
        kitId: "kit_besiktas",
      },
    },
  });

  const dateKey = "2026-09-20";
  await h.call("startDailyScoreSession", {dateKey}, auth("alice"));
  h.setTime(h.now + 5000);
  await h.call("submitDailyScore", {
    dateKey,
    foundCount: 8,
    targetCount: 10,
    wrongCount: 1,
  }, auth("alice"));

  const dailyRow = h.read(`dailyLeaderboard/${dateKey}/alice`);
  assert.equal(dailyRow.avatarId, "speedster_bolt");
  assert.equal(dailyRow.frameId, "frame_bjk_tribun");
  assert.equal(dailyRow.kitId, "kit_besiktas");

  const weeklyWeeks = h.read("weeklyLeaderboard");
  const firstWeek = Object.keys(weeklyWeeks)[0];
  const weeklyRow = weeklyWeeks[firstWeek].alice;
  assert.equal(weeklyRow.frameId, "frame_bjk_tribun");
  assert.equal(weeklyRow.kitId, "kit_besiktas");
});

test("sendFriendMatchInvite includes senderFrameId, senderKitId, and senderVsCardId", async () => {
  const h = harness({
    runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true}},
    users: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "champion_cup",
        frameId: "frame_champion_gold",
        vsCardId: "vs_champion_gold",
        kitId: "kit_retro",
      },
      bob: {
        displayName: "SahaBob",
        normalizedName: "sahabob",
        avatarId: "starter_ball",
      },
    },
    usernames: {kaptanalice: "alice", sahabob: "bob"},
    rankedState: {profiles: {alice: {elo: 1410}, bob: {elo: 1120}}},
  });

  await h.call("sendFriendRequest", {targetUid: "bob"}, auth("alice"));
  const incoming = h.read("friendRequestsIncoming/bob");
  const senderUid = Object.keys(incoming)[0];
  assert.equal(senderUid, "alice");
  await h.call("respondFriendRequest", {senderUid: "alice", accept: true}, auth("bob"));

  const roomRes = await h.call("enterPvp", {
    mode: "grid_classic",
    schemaVersion: 1,
    ruleVersion: E.RULE,
    dataRevision: E.catalog.version,
    action: "create",
    actionId: reqId(),
    playKind: "friend",
  }, auth("alice"));

  const inviteRes = await h.call("sendFriendMatchInvite", {
    targetUid: "bob",
    mode: "grid_classic",
    roomCode: roomRes.room.id,
  }, auth("alice"));

  const invite = h.read(`matchInvites/bob/${inviteRes.inviteId}`);
  assert.equal(invite.senderAvatarId, "champion_cup");
  assert.equal(invite.senderFrameId, "frame_champion_gold");
  assert.equal(invite.senderKitId, "kit_retro");
  assert.equal(invite.senderVsCardId, "vs_champion_gold");
});

test("enterPvp and actPvp expose host, guest, and bot cosmetics in room view", async () => {
  const h = harness({
    runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true, botEnabled: true}},
    users: {
      alice: {
        displayName: "KaptanAlice",
        avatarId: "champion_cup",
        frameId: "frame_gs_tribun",
        vsCardId: "vs_gs_tribun",
        stageId: "stage_gs_tribun",
        victoryId: "victory_gs_tribun",
        kitId: "kit_galatasaray",
        elo: 1380,
      },
      bob: {
        displayName: "SahaBob",
        avatarId: "speedster_bolt",
        frameId: "frame_fb_tribun",
        vsCardId: "vs_fb_tribun",
        stageId: "stage_fb_tribun",
        victoryId: "victory_fb_tribun",
        kitId: "kit_fenerbahce",
        elo: 1290,
      },
    },
  });

  const base = {
    mode: "grid_classic",
    schemaVersion: 1,
    ruleVersion: E.RULE,
    dataRevision: E.catalog.version,
  };
  const created = await h.call("enterPvp", {
    ...base,
    action: "create",
    actionId: reqId(),
    playKind: "friend",
  }, auth("alice"));
  assert.equal(created.room.cosmetics.alice.frameId, "frame_gs_tribun");
  assert.equal(created.room.cosmetics.alice.vsCardId, "vs_gs_tribun");
  assert.equal(created.room.cosmetics.alice.stageId, "stage_gs_tribun");
  assert.equal(created.room.cosmetics.alice.victoryId, "victory_gs_tribun");
  assert.equal(created.room.cosmetics.alice.kitId, "kit_galatasaray");

  const joined = await h.call("enterPvp", {
    ...base,
    action: "join",
    code: created.room.id,
    actionId: reqId(),
    playKind: "friend",
  }, auth("bob"));
  assert.equal(joined.room.cosmetics.alice.frameId, "frame_gs_tribun");
  assert.equal(joined.room.cosmetics.bob.frameId, "frame_fb_tribun");
  assert.equal(joined.room.cosmetics.bob.vsCardId, "vs_fb_tribun");
  assert.equal(joined.room.cosmetics.bob.stageId, "stage_fb_tribun");
  assert.equal(joined.room.cosmetics.bob.victoryId, "victory_fb_tribun");
  assert.equal(joined.room.cosmetics.bob.kitId, "kit_fenerbahce");

  // Ranked fallback bot also brings server cosmetics
  const rankedCreate = await h.call("enterPvp", {
    ...base,
    action: "search",
    actionId: reqId(),
    playKind: "ranked",
  }, auth("charlie"));
  h.setTime(h.now + BOT.BOT_AFTER_MS + 500);
  const botMatched = await h.call("actPvp", {
    ...base,
    roomId: rankedCreate.room.id,
    action: "poll",
    revision: rankedCreate.room.revision,
  }, auth("charlie"));
  const botUid = botMatched.room.bot.uid;
  assert.equal(botMatched.room.cosmetics[botUid].frameId, "frame_tactic_grid");
  assert.equal(botMatched.room.cosmetics[botUid].vsCardId, "vs_tactic_board");
  assert.equal(botMatched.room.cosmetics[botUid].stageId, "stage_emerald_night");
  assert.equal(botMatched.room.cosmetics[botUid].victoryId, "victory_pitch_default");
});

test("career_transfer_online exposes names, myUid, and host/guest cosmetics", async () => {
  const h = harness({
    users: {
      alice: {
        displayName: "KaptanAlice",
        avatarId: "night_owl",
        frameId: "frame_emerald_night",
        vsCardId: "vs_emerald_night",
        stageId: "stage_emerald_night",
        victoryId: "victory_emerald_night",
        kitId: "kit_midnight",
        elo: 1210,
      },
      bob: {
        displayName: "SahaBob",
        avatarId: "tactician_board",
        frameId: "frame_ts_tribun",
        vsCardId: "vs_ts_tribun",
        stageId: "stage_ts_tribun",
        victoryId: "victory_ts_tribun",
        kitId: "kit_trabzonspor",
        elo: 1185,
      },
      charlie: {
        displayName: "ForvetCharlie",
        avatarId: "starter_ball",
        elo: 1100,
      },
    },
  });

  const version = career.catalog.version;
  const hostRoom = (await h.call("enterCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    action: "create",
    requestId: reqId(),
  }, auth("alice"))).room;

  assert.equal(hostRoom.myUid, "alice");
  assert.equal(hostRoom.names.alice, "KaptanAlice");
  assert.equal(hostRoom.cosmetics.alice.frameId, "frame_emerald_night");
  assert.equal(hostRoom.cosmetics.alice.stageId, "stage_emerald_night");
  assert.equal(hostRoom.cosmetics.alice.victoryId, "victory_emerald_night");

  const joinedRoom = (await h.call("enterCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    action: "join",
    code: hostRoom.code,
    requestId: reqId(),
  }, auth("bob"))).room;

  assert.equal(joinedRoom.names.bob, "SahaBob");
  assert.equal(joinedRoom.cosmetics.alice.vsCardId, "vs_emerald_night");
  assert.equal(joinedRoom.cosmetics.bob.vsCardId, "vs_ts_tribun");
  assert.equal(joinedRoom.cosmetics.bob.stageId, "stage_ts_tribun");
  assert.equal(joinedRoom.cosmetics.bob.victoryId, "victory_ts_tribun");
  assert.equal(joinedRoom.cosmetics.bob.kitId, "kit_trabzonspor");

  // Ranked fallback bot in career_transfer_online also receives bot cosmetics
  const rankedRoom = (await h.call("enterCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    action: "ranked",
    requestId: reqId(),
  }, auth("charlie"))).room;

  h.setTime(h.now + BOT.BOT_AFTER_MS + 500);
  const botMatched = (await h.call("actCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    roomId: rankedRoom.id,
    action: "poll",
  }, auth("charlie"))).room;

  const botUid = botMatched.opponent;
  assert.ok(BOT.isBot(botUid));
  assert.equal(botMatched.cosmetics[botUid].frameId, "frame_tactic_grid");
  assert.equal(botMatched.cosmetics[botUid].vsCardId, "vs_tactic_board");
  assert.equal(botMatched.cosmetics[botUid].stageId, "stage_emerald_night");
  assert.equal(botMatched.cosmetics[botUid].victoryId, "victory_pitch_default");
  assert.equal(BOT.BOT_NAME, "Linkball Botu");
});

test(
    "actPvp and actCareerTransferOnline handle live emotes, ownership and cooldown without revision bump",
    async () => {
  const h = harness({
    runtimeConfig: {pvp: {friendEnabled: true, rankedEnabled: true, botEnabled: true}},
    users: {
      alice: {displayName: "KaptanAlice", emoteLoadout: "emote_gg,emote_var_inceleme"},
      bob: {displayName: "SahaBob"},
    },
    economyState: {
      alice: {
        balances: {coins: 500},
        inventory: {emote_var_inceleme: {itemId: "emote_var_inceleme", itemType: "emote", quantity: 1}},
      },
    },
  });

  // PvP live match emote
  const basePvp = {
    mode: "grid_classic",
    schemaVersion: 1,
    ruleVersion: E.RULE,
    dataRevision: E.catalog.version,
  };
  const createdPvp = await h.call("enterPvp", {
    ...basePvp,
    action: "create",
    actionId: reqId(),
    playKind: "friend",
  }, auth("alice"));
  assert.deepEqual(createdPvp.room.cosmetics.alice.emoteLoadout, ["emote_gg", "emote_var_inceleme"]);

  const joinedPvp = await h.call("enterPvp", {
    ...basePvp,
    action: "join",
    code: createdPvp.room.id,
    actionId: reqId(),
    playKind: "friend",
  }, auth("bob"));
  const revBeforeEmote = joinedPvp.room.revision;

  // Unowned emote rejected
  await assert.rejects(
      () => h.call("actPvp", {
        ...basePvp,
        roomId: createdPvp.room.id,
        revision: revBeforeEmote,
        action: "emote",
        emoteId: "emote_aslan_kukrer",
      }, auth("bob")),
      {code: "permission-denied"},
  );

  // Owned non-starter emote succeeds without revision increment and emits pvpSignals emote
  const emoteRes = await h.call("actPvp", {
    ...basePvp,
    roomId: createdPvp.room.id,
    revision: revBeforeEmote,
    action: "emote",
    emoteId: "emote_var_inceleme",
  }, auth("alice"));
  assert.equal(emoteRes.ok, true);
  assert.equal(emoteRes.receipt.accepted, true);
  assert.equal(emoteRes.room.revision, revBeforeEmote);
  assert.equal(emoteRes.room.lastEmote.uid, "alice");
  assert.equal(emoteRes.room.lastEmote.emoteId, "emote_var_inceleme");
  assert.equal(emoteRes.room.lastEmote.seq, 1);

  const signal = h.read(`pvpSignals/grid_classic/${createdPvp.room.id}`);
  assert.equal(signal.emote.emoteId, "emote_var_inceleme");
  assert.equal(signal.emote.uid, "alice");

  // Spam inside 3500ms cooldown rejected
  await assert.rejects(
      () => h.call("actPvp", {
        ...basePvp,
        roomId: createdPvp.room.id,
        revision: revBeforeEmote,
        action: "emote",
        emoteId: "emote_gg",
      }, auth("alice")),
      {code: "resource-exhausted"},
  );

  // After cooldown passes, starter emote succeeds
  h.setTime(h.now + 3600);
  const emoteRes2 = await h.call("actPvp", {
    ...basePvp,
    roomId: createdPvp.room.id,
    revision: revBeforeEmote,
    action: "emote",
    emoteId: "emote_gg",
  }, auth("alice"));
  assert.equal(emoteRes2.room.lastEmote.seq, 2);
  assert.equal(emoteRes2.room.lastEmote.emoteId, "emote_gg");

  // Career transfer online live emote
  const version = career.catalog.version;
  const hostCt = (await h.call("enterCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    action: "create",
    requestId: reqId(),
  }, auth("alice"))).room;
  await h.call("enterCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    action: "join",
    code: hostCt.code,
    requestId: reqId(),
  }, auth("bob"));

  await assert.rejects(
      () => h.call("actCareerTransferOnline", {
        mode: "transfer_duel",
        version,
        roomId: hostCt.id,
        action: "emote",
        emoteId: "emote_fener_alevi",
      }, auth("bob")),
      {code: "permission-denied"},
  );

  const ctEmote1 = await h.call("actCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    roomId: hostCt.id,
    action: "emote",
    emoteId: "emote_var_inceleme",
  }, auth("alice"));
  assert.equal(ctEmote1.room.lastEmote.uid, "alice");
  assert.equal(ctEmote1.room.lastEmote.emoteId, "emote_var_inceleme");
  assert.equal(ctEmote1.room.lastEmote.seq, 1);

  await assert.rejects(
      () => h.call("actCareerTransferOnline", {
        mode: "transfer_duel",
        version,
        roomId: hostCt.id,
        action: "emote",
        emoteId: "emote_gg",
      }, auth("alice")),
      {code: "resource-exhausted"},
  );

  h.setTime(h.now + 3600);
  const ctEmote2 = await h.call("actCareerTransferOnline", {
    mode: "transfer_duel",
    version,
    roomId: hostCt.id,
    action: "emote",
    emoteId: "emote_helal",
  }, auth("bob"));
  assert.equal(ctEmote2.room.lastEmote.uid, "bob");
  assert.equal(ctEmote2.room.lastEmote.emoteId, "emote_helal");
  assert.equal(ctEmote2.room.lastEmote.seq, 2);
});
