"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const {harness} = require("./support/economy_harness");
const FR = require("../free_rewards");
const squad = require("../squad_challenge");
const {createService, dayKey} = require("../rewarded_ads");
const {defaults, validateConfig} = require("../economy_config");

const unit = "ca-app-pub-1234567890123456/1234567890";
const copy = (v) => JSON.parse(JSON.stringify(v));

function buildWiredService(extra = {}) {
  const h = harness();
  let linked = true;
  let pro = false;
  let liveHints = false;
  const config = copy(defaults);
  config.sources.rewarded_coin.enabled = true;
  let seq = 0;

  let freeSvc = null;
  const rewardedSvc = createService({
    db: h.db,
    now: () => h.now,
    getConfig: async () => validateConfig(config),
    units: {android: unit, ios: unit},
    isLinked: async () => linked,
    isPro: async () => pro,
    grantCoins: (...args) => h.context.lbProgressionGrantCoins(h.db, ...args),
    randomId: () => (++seq).toString(16).padStart(48, "0"),
    prepareFreeReward: (uid, placement) => freeSvc.prepareReward(uid, placement),
    settleFreeReward: (uid, receipt) => freeSvc.settleReward(uid, receipt),
    ...extra,
  });

  freeSvc = FR.createService({
    db: h.db,
    normalize: (raw) => h.context.lbEconomyState(raw),
    project: (db, uid, st) => h.context.lbEconomyProject(db, uid, st),
    grantCoins: (...args) => h.context.lbProgressionGrantCoins(h.db, ...args),
    isLinked: async () => linked,
    isPro: async () => pro,
    hintsLive: async () => liveHints,
    rewardedStatus: (uid, platform) => rewardedSvc.status(uid, platform),
    hasPendingTicket: (uid, placement) => rewardedSvc.hasPending(uid, placement),
    now: () => h.now,
  });

  let req = 0;
  const reqId = () => (++req).toString(16).padStart(32, "0");
  const prepare = (placement, uid = "alice") => rewardedSvc.prepare(uid, "android", placement, reqId());
  const event = (ticket, uid = "alice") => ({
    user_id: uid,
    custom_data: ticket.id,
    ad_unit: unit,
    transaction_id: crypto.randomBytes(12).toString("hex"),
    timestamp: h.now,
    reward_amount: "999999",
    reward_item: "untrusted",
  });
  return {
    h,
    freeSvc,
    rewardedSvc,
    prepare,
    event,
    reqId,
    setLinked: (v) => {
      linked = v;
    },
    setPro: (v) => {
      pro = v;
    },
    setHintsLive: (v) => {
      liveHints = v;
    },
    coins: (uid = "alice") => h.read("economyState/" + uid + "/balances/coins") || 0,
    inv: (itemId, uid = "alice") => h.read("economyState/" + uid + "/inventory/" + itemId + "/quantity") || 0,
  };
}

test("reward tables sum cleanly to 100 and deterministic roll stays in [0, 1)", () => {
  const giftSum = FR.FREE_GIFT_TIERS.reduce((sum, item) => sum + item.weight, 0);
  const wheelSum = FR.WHEEL_SLICES.reduce((sum, item) => sum + item.weight, 0);
  assert.equal(giftSum, 100);
  assert.equal(wheelSum, 100);
  assert.equal(FR.WHEEL_SLICES.length, 8);
  const r1 = FR.roll("alice", "daily_wheel|2026-09-20");
  const r2 = FR.roll("alice", "daily_wheel|2026-09-20");
  assert.equal(r1, r2);
  assert.ok(r1 >= 0 && r1 < 1);
});

test("free_gift_ad settles via SSV once, grants coins/hint, and enforces 1/day limit", async () => {
  const s = buildWiredService();
  // Find a deterministic day whose free gift includes a support item, and verify general day works too.
  let pickedDay = null;
  for (let i = 1; i <= 40; i++) {
    const candidate = `2026-09-${String(i % 28 + 1).padStart(2, "0")}`;
    if (FR.pickFreeGift("alice", candidate).supportItemId) {
      pickedDay = candidate;
      break;
    }
  }
  assert.ok(pickedDay, "Expected at least one deterministic day with hint_plus_10");
  s.h.setTime(pickedDay + "T10:00:00Z");

  const prepared = await s.prepare("free_gift_ad");
  assert.equal(s.coins(), 0);
  const ev = s.event(prepared.ticket);
  await Promise.all([s.rewardedSvc.accept(ev), s.rewardedSvc.accept(ev)]);

  const expectedTier = FR.pickFreeGift("alice", dayKey(s.h.now));
  assert.equal(s.coins(), expectedTier.coins);
  assert.equal(s.inv(expectedTier.supportItemId), 1);

  const st = await s.freeSvc.status("alice");
  assert.equal(st.freeGift.ready, false);
  assert.equal(st.freeGift.claimed, true);
  assert.equal(st.freeGift.reward.id, expectedTier.id);

  s.h.setTime(s.h.now + 31000);
  await assert.rejects(s.prepare("free_gift_ad"), {code: "failed-precondition"});
});

test("Pro receives Free Gift immediately and guest is rejected", async () => {
  const s = buildWiredService();
  s.setLinked(false);
  await assert.rejects(s.prepare("free_gift_ad"), {code: "permission-denied"});

  s.setLinked(true);
  s.setPro(true);
  const prep = await s.prepare("free_gift_ad");
  assert.equal(prep.pro, true);
  assert.equal(prep.ticket.status, "verified");
  const after = await s.rewardedSvc.status("alice", "android", prep.ticket.id);
  assert.equal(after.ticket.status, "credited");
  assert.ok(s.coins() >= 10);
});

test("Piggy Bank accumulates from match grants & squad_challenge up to cap, ignoring loop sources", () => {
  const state = {freeRewards: {}};
  const now = Date.parse("2026-09-20T12:00:00Z");

  // Non-match sources must never increment piggy bank.
  for (const ignored of ["free_gift", "piggy_bank", "daily_wheel", "daily_reward", "mission_reward", "rewarded_coin"]) {
    assert.equal(FR.recordMatchPiggy(state, ignored, 50, now), 0);
  }
  assert.equal(state.freeRewards.piggyBank?.accumulated || 0, 0);

  // Match grant adds 50% rounded up, min 2, capped at PIGGY_DAILY_CAP (50).
  assert.equal(FR.recordMatchPiggy(state, "ranked_match", 3, now), 2);
  assert.equal(FR.recordMatchPiggy(state, "daily_match", 60, now), 30);
  assert.equal(FR.recordMatchPiggy(state, "ranked_match", 60, now), 18); // capped to 50 total
  assert.equal(state.freeRewards.piggyBank.accumulated, FR.PIGGY_DAILY_CAP);
  assert.equal(state.freeRewards.piggyBank.matches, 3);
  assert.equal(FR.recordMatchPiggy(state, "squad_challenge", 40, now), 0);

  // Verify squad_challenge.finish hook accumulates into wallet.freeRewards too.
  const sqWallet = {balances: {coins: 0}, lifetimeEarned: 0, claims: {}, purchases: {}, inventory: {}, storeUses: {}};
  const daily = squad.missions(squad.dayKey(now));
  const {solve} = require("./squad_fixture");
  const started = squad.apply(sqWallet, "start", {
    missionId: daily[0].id,
    requestId: daily[0].day + "__" + "a".repeat(32),
    payment: "free",
  }, now, false);
  squad.apply(sqWallet, "finish", {runId: started.run.id, playerIds: solve(daily[0])}, now, false);
  assert.ok(sqWallet.freeRewards.piggyBank.accumulated > 0);
});

test("Piggy Bank claimPiggy vs 2x SSV double, pending block & double-claim prevention", async () => {
  const s = buildWiredService();
  // Seed match rewards via lbProgressionGrantCoins.
  await s.h.context.lbProgressionGrantCoins(s.h.db, "alice", "m1", "ranked_match", "room1", 20, "pvp-v1");
  await s.h.context.lbProgressionGrantCoins(s.h.db, "alice", "m2", "daily_match", "dm1", 60, "dm-v1");
  // Balances: 80 coins; Piggy: 10 + 30 = 40 coins -> doubled 80 coins.
  let st = await s.freeSvc.status("alice");
  assert.equal(st.piggyBank.accumulated, 40);
  assert.equal(st.piggyBank.doubledAmount, 80);

  // Start a 2x ad ticket; normal claim must block while ad is pending.
  const prep = await s.prepare("piggy_bank_double");
  assert.equal(prep.ticket.amount, 80);
  await assert.rejects(s.freeSvc.claimPiggy("alice"), {code: "failed-precondition"});

  // Cancel ad ticket, then allow 1x claim OR verify 2x flow in a separate run.
  await s.rewardedSvc.cancel("alice", prep.ticket.id);
  const claimed = await s.freeSvc.claimPiggy("alice");
  assert.equal(claimed.granted, true);
  assert.equal(claimed.coins, 40);
  assert.equal(s.coins(), 120);

  // Re-claiming returns alreadyClaimed cleanly with no extra coins.
  const again = await s.freeSvc.claimPiggy("alice");
  assert.equal(again.alreadyClaimed, true);
  assert.equal(s.coins(), 120);

  // Next day resets and lets 2x SSV double up to 100 coins!
  s.h.setTime("2026-09-21T12:00:00Z");
  await s.h.context.lbProgressionGrantCoins(s.h.db, "alice", "m3", "ranked_match", "room2", 100, "pvp-v1");
  st = await s.freeSvc.status("alice");
  assert.equal(st.piggyBank.accumulated, 50);
  assert.equal(st.piggyBank.doubledAmount, 100);
  const prep2x = await s.prepare("piggy_bank_double");
  await s.rewardedSvc.accept(s.event(prep2x.ticket));
  assert.equal(s.coins(), 320); // 120 + 100 match + 100 doubled piggy
});

test("free_rewards_daily_bonus shares the 2/day 20-coin rewarded_coin cap cleanly", async () => {
  const s = buildWiredService();
  const one = await s.prepare("free_rewards_daily_bonus");
  await s.rewardedSvc.accept(s.event(one.ticket));
  s.h.setTime(s.h.now + 31000);
  const two = await s.prepare("loto_result");
  await s.rewardedSvc.accept(s.event(two.ticket));
  assert.equal(s.coins(), 40);

  const st = await s.freeSvc.status("alice");
  assert.equal(st.dailyBonus.remaining, 0);
  s.h.setTime(s.h.now + 31000);
  await assert.rejects(s.prepare("free_rewards_daily_bonus"), {code: "resource-exhausted"});
});

test("spinDailyWheel grants coins or v2 hints, handles bag-full 99 overflow, and is idempotent", async () => {
  const s = buildWiredService();
  s.setHintsLive(true);

  // Find a day where alice lands on a support slice and a day where she lands on coins.
  let supportDay = null;
  let coinDay = null;
  for (let i = 1; i <= 60; i++) {
    const candidate = new Date(Date.parse("2026-10-01T12:00:00Z") + i * 86400000).toISOString().slice(0, 10);
    const slice = FR.pickWheelSlice("alice", candidate);
    if (!supportDay && slice.supportItemId === "boost_basic") supportDay = candidate;
    if (!coinDay && slice.coins > 0) coinDay = candidate;
    if (supportDay && coinDay) break;
  }
  assert.ok(supportDay && coinDay);

  // Coin day test + idempotent replay
  s.h.setTime(coinDay + "T12:00:00Z");
  const expectedCoinSlice = FR.pickWheelSlice("alice", dayKey(s.h.now));
  const spin1 = await s.freeSvc.spinWheel("alice");
  assert.equal(spin1.granted, true);
  assert.equal(spin1.sliceIndex, expectedCoinSlice.index);
  assert.equal(s.coins(), expectedCoinSlice.coins);

  const replay = await s.freeSvc.spinWheel("alice");
  assert.equal(replay.alreadySpun, true);
  assert.equal(replay.sliceIndex, expectedCoinSlice.index);
  assert.equal(s.coins(), expectedCoinSlice.coins);

  // Support day with v2 live hints (boost_basic -> hint_milliyet) and bag full overflow test
  const prevCoins = s.coins();
  s.h.seed("economyState/alice/inventory/hint_milliyet", {
    itemId: "hint_milliyet",
    itemType: "boost",
    quantity: 99,
    sourceType: "purchase",
    sourceId: "seed",
    acquiredAt: s.h.now,
  });
  s.h.setTime(supportDay + "T12:00:00Z");
  const spin2 = await s.freeSvc.spinWheel("alice");
  assert.equal(spin2.granted, true);
  assert.ok(spin2.reward.overflowCoins > 0);
  assert.equal(s.coins(), prevCoins + spin2.reward.overflowCoins);
});

test("exported callables work through economy_harness including guest status vs linked actions", async () => {
  const h = harness();
  h.setLinked("guest_u", false);
  const guestAuth = {uid: "guest_u", token: {firebase: {identities: {}}}};

  const guestStatus = await h.call("getFreeRewardsStatus", {platform: "android"}, guestAuth);
  assert.equal(guestStatus.ok, true);
  assert.equal(guestStatus.linked, false);
  assert.equal(guestStatus.readyCount, 3);

  await assert.rejects(
      h.call("spinDailyWheel", {platform: "android"}, guestAuth),
      {code: "failed-precondition"},
  );

  const spin = await h.call("spinDailyWheel", {platform: "android"});
  assert.equal(spin.ok, true);
  assert.equal(spin.granted, true);
  const status = await h.call("getFreeRewardsStatus", {platform: "android"});
  assert.equal(status.dailyWheel.spun, true);
  assert.equal(status.linked, true);
});

test("Piggy Bank accumulates fake_club, arcade and story match sources while excluding non-match sources", async () => {
  const now = Date.parse("2026-09-20T12:00:00Z");
  const excluded = [
    "daily_reward",
    "daily_streak_reward",
    "mission_reward",
    "season_pass",
    "rewarded_coin",
    "store_refund",
    "coin_purchase",
    "free_gift",
    "piggy_bank",
    "daily_wheel",
  ];
  for (const src of excluded) {
    assert.equal(FR.recordMatchPiggy({freeRewards: {}}, src, 40, now), 0, src);
  }
  const included = [
    "fake_club_achievement",
    "arcade_achievement",
    "player_journey",
    "what_if",
    "ucl_moments",
    "turkish_nostalgia",
    "international_glory",
    "dynasties",
    "football_docu",
    "derby_day",
  ];
  for (const src of included) {
    assert.equal(FR.recordMatchPiggy({freeRewards: {}}, src, 20, now), 10, src);
  }

  // Verify end-to-end via lbProgressionGrantCoins.
  const s = buildWiredService();
  await s.h.context.lbProgressionGrantCoins(s.h.db, "alice", "fc1", "fake_club_achievement", "t1", 20, "fc-v1");
  await s.h.context.lbProgressionGrantCoins(s.h.db, "alice", "arc1", "arcade_achievement", "burst", 30, "arcade-v1");
  const st = await s.freeSvc.status("alice");
  assert.equal(st.piggyBank.accumulated, 25); // 10 + 15
  assert.equal(st.piggyBank.matches, 2);
});

test("free_gift_ad and piggy_bank_double work when rewarded_coin is disabled and expose pending tickets", async () => {
  const h = harness();
  const config = copy(defaults);
  config.sources.rewarded_coin.enabled = false;
  let seq = 0;
  let freeSvc = null;
  const rewardedSvc = createService({
    db: h.db,
    now: () => h.now,
    getConfig: async () => validateConfig(config),
    units: {android: unit, ios: unit},
    isLinked: async () => true,
    isPro: async () => false,
    grantCoins: (...args) => h.context.lbProgressionGrantCoins(h.db, ...args),
    randomId: () => (++seq).toString(16).padStart(48, "0"),
    prepareFreeReward: (uid, placement) => freeSvc.prepareReward(uid, placement),
    settleFreeReward: (uid, receipt) => freeSvc.settleReward(uid, receipt),
  });
  freeSvc = FR.createService({
    db: h.db,
    normalize: (raw) => h.context.lbEconomyState(raw),
    project: (db, uid, st) => h.context.lbEconomyProject(db, uid, st),
    grantCoins: (...args) => h.context.lbProgressionGrantCoins(h.db, ...args),
    isLinked: async () => true,
    isPro: async () => false,
    hintsLive: async () => false,
    rewardedStatus: (uid, platform) => rewardedSvc.status(uid, platform),
    hasPendingTicket: (uid, placement) => rewardedSvc.hasPending(uid, placement),
    now: () => h.now,
  });

  const makeEvent = (ticket) => ({
    user_id: "alice",
    custom_data: ticket.id,
    ad_unit: unit,
    transaction_id: crypto.randomBytes(12).toString("hex"),
    timestamp: h.now,
    reward_amount: "999999",
    reward_item: "untrusted",
  });

  // Generic daily bonus ad is disabled.
  await assert.rejects(
      rewardedSvc.prepare("alice", "android", "free_rewards_daily_bonus", "a".repeat(32)),
      {code: "failed-precondition"},
  );
  const initialStatus = await freeSvc.status("alice");
  assert.equal(initialStatus.dailyBonus.enabled, false);
  assert.equal(initialStatus.pendingTicket, null);

  // free_gift_ad still prepares, exposes pendingTicket, and settles via SSV.
  const giftPrep = await rewardedSvc.prepare("alice", "android", "free_gift_ad", "b".repeat(32));
  const adStGift = await rewardedSvc.status("alice", "android");
  const freeStGift = await freeSvc.status("alice");
  assert.equal(adStGift.freeRewardsPendingTicket.id, giftPrep.ticket.id);
  assert.equal(adStGift.freeRewardsPendingTicket.placement, "free_gift_ad");
  assert.equal(adStGift.freeRewardsPendingTicket.status, "pending");
  assert.equal(freeStGift.pendingTicket.id, giftPrep.ticket.id);
  assert.equal(freeStGift.pendingTicket.placement, "free_gift_ad");
  assert.equal(adStGift.ticket, null);

  await rewardedSvc.accept(makeEvent(giftPrep.ticket));
  assert.equal((await rewardedSvc.status("alice", "android")).freeRewardsPendingTicket, null);
  assert.equal((await freeSvc.status("alice")).pendingTicket, null);

  // piggy_bank_double still prepares, exposes pendingTicket, clears on cancel, and settles cleanly.
  await h.context.lbProgressionGrantCoins(h.db, "alice", "m_pig", "arcade_achievement", "burst", 40, "arcade-v1");
  h.setTime(h.now + 31000);
  const pigPrep = await rewardedSvc.prepare("alice", "android", "piggy_bank_double", "c".repeat(32));
  assert.equal((await rewardedSvc.status("alice", "android")).freeRewardsPendingTicket.id, pigPrep.ticket.id);
  assert.equal((await freeSvc.status("alice")).pendingTicket.placement, "piggy_bank_double");

  await rewardedSvc.cancel("alice", pigPrep.ticket.id);
  assert.equal((await rewardedSvc.status("alice", "android")).freeRewardsPendingTicket, null);
  assert.equal((await freeSvc.status("alice")).pendingTicket, null);

  h.setTime(h.now + 31000);
  const pigPrep2 = await rewardedSvc.prepare("alice", "android", "piggy_bank_double", "d".repeat(32));
  const coinsBefore = h.read("economyState/alice/balances/coins") || 0;
  await rewardedSvc.accept(makeEvent(pigPrep2.ticket));
  assert.equal(h.read("economyState/alice/balances/coins"), coinsBefore + 40); // 20 piggy * 2
  assert.equal((await freeSvc.status("alice")).pendingTicket, null);
});
