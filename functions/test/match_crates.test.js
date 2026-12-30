"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const MC = require("../match_crates");
const {harness} = require("./support/economy_harness");

const MIN = 60 * 1000;
const HOUR = 60 * MIN;

test("match_crates catalog defines 5 Linkball crates, upgrade ladder and dynamic instant-open pricing", () => {
  assert.equal(MC.CATALOG.length, 5);
  assert.equal(MC.SLOT_COUNT, 4);
  assert.equal(MC.MAX_AD_SPEEDUPS, 2);

  const expected = {
    match_training: {rarity: "standard", durationMs: 30 * MIN, nextUpgradeId: "match_stadium"},
    match_stadium: {rarity: "rare", durationMs: 2 * HOUR, nextUpgradeId: "match_derby"},
    match_tactics: {rarity: "rare", durationMs: 3 * HOUR, nextUpgradeId: "match_derby", guaranteedMetaBoost: true},
    match_derby: {rarity: "epic", durationMs: 4 * HOUR, nextUpgradeId: "match_champions"},
    match_champions: {rarity: "legendary", durationMs: 8 * HOUR, nextUpgradeId: null},
  };

  for (const [id, spec] of Object.entries(expected)) {
    const def = MC.BY_ID[id];
    assert.ok(def, "missing " + id);
    assert.equal(def.rarity, spec.rarity, id);
    assert.equal(def.durationMs, spec.durationMs, id);
    assert.equal(def.nextUpgradeId, spec.nextUpgradeId, id);
    if (spec.guaranteedMetaBoost) assert.equal(def.guaranteedMetaBoost, true, id);
  }

  // Dynamic Link Coin instant-open pricing: ~15 coins per 30m step, min 10, 0 when ready.
  assert.equal(MC.calcInstantOpenCoins(0), 0);
  assert.equal(MC.calcInstantOpenCoins(-5000), 0);
  assert.equal(MC.calcInstantOpenCoins(5 * MIN), 15);
  assert.equal(MC.calcInstantOpenCoins(30 * MIN), 15);
  assert.equal(MC.calcInstantOpenCoins(31 * MIN), 30);
  assert.equal(MC.calcInstantOpenCoins(2 * HOUR), 60);
  assert.equal(MC.calcInstantOpenCoins(4 * HOUR), 120);
  assert.equal(MC.calcInstantOpenCoins(8 * HOUR), 240);
});

test("4-slot shelf cap, single concurrent unlocking, premature rejection and idempotent free open", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 100}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  // Fill all 4 slots via grantMatchCrate.
  const d0 = await svc.grantMatchCrate("alice", "win_1", "pvp_win", "m1", {preferredCrateId: "match_training"});
  const d1 = await svc.grantMatchCrate("alice", "win_2", "pvp_win", "m2", {preferredCrateId: "match_tactics"});
  const d2 = await svc.grantMatchCrate("alice", "win_3", "pvp_win", "m3", {preferredCrateId: "match_stadium"});
  const d3 = await svc.grantMatchCrate("alice", "win_4", "pvp_win", "m4", {preferredCrateId: "match_derby"});
  assert.equal(d0.granted, true);
  assert.equal(d0.slotIndex, 0);
  assert.equal(d1.slotIndex, 1);
  assert.equal(d2.slotIndex, 2);
  assert.equal(d3.slotIndex, 3);

  // 5th drop is rejected cleanly with full: true.
  const dFull = await svc.grantMatchCrate("alice", "win_5", "pvp_win", "m5");
  assert.equal(dFull.granted, false);
  assert.equal(dFull.full, true);
  assert.match(dFull.message, /dolu/i);

  // Replay of an already granted claimKey does not consume a slot or report full.
  const replay = await svc.grantMatchCrate("alice", "win_1", "pvp_win", "m1");
  assert.equal(replay.replayed, true);
  assert.equal(replay.slotIndex, 0);

  // Start unlocking slot 0.
  const started = await h.call("startMatchCrateUnlock", {slotIndex: 0});
  assert.equal(started.ok, true);
  assert.equal(started.slots[0].status, "unlocking");
  assert.equal(started.slots[0].unlockEndsAt, t0 + 30 * MIN);

  // Starting a second concurrent unlock is rejected.
  await assert.rejects(
      () => h.call("startMatchCrateUnlock", {slotIndex: 1}),
      {code: "failed-precondition"},
  );

  // Opening before timer expires is rejected.
  h.setTime(t0 + 15 * MIN);
  await assert.rejects(
      () => h.call("openMatchCrate", {slotIndex: 0, requestId: "open_req_early_01"}),
      {code: "failed-precondition"},
  );

  // Once timer expires, openMatchCrate succeeds, credits coins, clears slot 0 and is idempotent.
  h.setTime(t0 + 30 * MIN);
  const readyView = await h.call("getMatchCrates");
  assert.equal(readyView.slots[0].status, "ready");
  assert.equal(readyView.slots[0].instantOpenCoins, 0);

  const opened = await h.call("openMatchCrate", {slotIndex: 0, requestId: "open_req_ready_01"});
  assert.equal(opened.ok, true);
  assert.equal(opened.opened, true);
  assert.equal(opened.replayed, false);
  assert.equal(opened.slots[0].status, "empty");
  assert.ok(opened.reward.coins >= 20 && opened.reward.coins <= 35);
  const coinsAfter = h.read("economyState/alice/balances/coins");
  assert.equal(coinsAfter, 100 + opened.reward.totalCoinsAwarded);

  // Replay returns identical reward and does NOT double-credit.
  const reopened = await h.call("openMatchCrate", {slotIndex: 0, requestId: "open_req_ready_01"});
  assert.equal(reopened.ok, true);
  assert.equal(reopened.opened, false);
  assert.equal(reopened.replayed, true);
  assert.equal(reopened.reward.coins, opened.reward.coins);
  assert.equal(h.read("economyState/alice/balances/coins"), coinsAfter);
});

test("speedupMatchCrateWithAd enforces verified SSV receipt, -60m reduction and max 2 ads per crate", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 50}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();
  const rewarded = h.context.lbRewardedService();

  await svc.grantMatchCrate("alice", "ad_drop_1", "pvp_win", "m_ad", {preferredCrateId: "match_derby"});
  await h.call("startMatchCrateUnlock", {slotIndex: 0}); // 4h unlock

  const req1 = "11111111111111111111111111111111";
  const prep1 = await rewarded.prepare("alice", "android", "match_crate_speedup", req1, {slotIndex: 0});
  assert.equal(prep1.ticket.status, "pending");

  // Unverified ticket MUST be rejected.
  await assert.rejects(
      () => h.call("speedupMatchCrateWithAd", {ticketId: prep1.ticket.id, slotIndex: 0}),
      {code: "failed-precondition"},
  );

  // Verify via AdMob SSV accept() -> automatically settles -1h!
  await rewarded.accept({
    user_id: "alice",
    custom_data: prep1.ticket.id,
    ad_unit: prep1.ticket.unitId,
    timestamp: t0 + 1000,
    transaction_id: "ssv_tx_01",
  });

  // Calling speedupMatchCrateWithAd with verified ticket is idempotent (does not subtract a 2nd hour).
  const ad1 = await h.call("speedupMatchCrateWithAd", {ticketId: prep1.ticket.id, slotIndex: 0});
  assert.equal(ad1.ok, true);
  assert.equal(ad1.replayed, true);
  assert.equal(ad1.slots[0].adSpeedupsUsed, 1);
  assert.equal(ad1.slots[0].unlockEndsAt, t0 + 3 * HOUR);

  // 2nd verified ad reduces another 1 hour (4h -> 2h).
  h.setTime(t0 + 60 * 1000);
  const req2 = "22222222222222222222222222222222";
  const prep2 = await rewarded.prepare("alice", "android", "match_crate_speedup", req2, {slotIndex: 0});
  await rewarded.accept({
    user_id: "alice",
    custom_data: prep2.ticket.id,
    ad_unit: prep2.ticket.unitId,
    timestamp: t0 + 61000,
    transaction_id: "ssv_tx_02",
  });
  const ad2 = await h.call("speedupMatchCrateWithAd", {ticketId: prep2.ticket.id, slotIndex: 0});
  assert.equal(ad2.slots[0].adSpeedupsUsed, 2);
  assert.equal(ad2.slots[0].unlockEndsAt, t0 + 2 * HOUR);
  assert.equal(ad2.slots[0].canAdSpeedup, false);

  // 3rd ad attempt on the same crate is blocked by max 2 ads cap.
  h.setTime(t0 + 120 * 1000);
  const req3 = "33333333333333333333333333333333";
  await assert.rejects(
      () => rewarded.prepare("alice", "android", "match_crate_speedup", req3, {slotIndex: 0}),
      {code: "failed-precondition"},
  );
});

test("instantOpenMatchCrate validates dynamic price, wallet balance, ready state and idempotency", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 40}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  // Stadyum Kasası = 2 hours -> 60 Link Coin.
  await svc.grantMatchCrate("alice", "inst_1", "pvp_win", "m_i1", {preferredCrateId: "match_stadium"});

  // Wrong price quote rejected without spending coins.
  await assert.rejects(
      () => h.call("instantOpenMatchCrate", {
        slotIndex: 0,
        expectedPriceCoins: 30,
        requestId: "inst_req_wrong_price",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), 40);

  // Insufficient balance rejected cleanly.
  await assert.rejects(
      () => h.call("instantOpenMatchCrate", {
        slotIndex: 0,
        expectedPriceCoins: 60,
        requestId: "inst_req_low_balance",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), 40);

  // Start unlock, advance 1 hour -> remaining 1h -> dynamic price drops to 30 Link Coin!
  await h.call("startMatchCrateUnlock", {slotIndex: 0});
  h.setTime(t0 + 1 * HOUR);
  const midView = await h.call("getMatchCrates");
  assert.equal(midView.slots[0].instantOpenCoins, 30);

  const opened = await h.call("instantOpenMatchCrate", {
    slotIndex: 0,
    expectedPriceCoins: 30,
    requestId: "inst_req_ok_01",
  });
  assert.equal(opened.ok, true);
  assert.equal(opened.opened, true);
  assert.equal(opened.priceCoins, 30);
  assert.equal(opened.slots[0].status, "empty");
  const expectedBal = 40 - 30 + opened.reward.totalCoinsAwarded;
  assert.equal(h.read("economyState/alice/balances/coins"), expectedBal);

  // Replay is idempotent and does not charge or credit twice.
  const replay = await h.call("instantOpenMatchCrate", {
    slotIndex: 0,
    expectedPriceCoins: 30,
    requestId: "inst_req_ok_01",
  });
  assert.equal(replay.replayed, true);
  assert.equal(h.read("economyState/alice/balances/coins"), expectedBal);
});

test("meta_crate_speedup (-2h) and meta_crate_upgrade preserve elapsed time and reject match_champions", async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 100},
        metaBoosts: {
          inventory: {
            meta_crate_speedup: 2,
            meta_crate_upgrade: 3,
          },
        },
      },
    },
  });
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  // No unlocking crate -> meta_crate_speedup fails WITHOUT consuming inventory.
  await assert.rejects(
      () => h.call("activateMetaBoost", {boostId: "meta_crate_speedup", requestId: "mb_spd_none_01"}),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_crate_speedup"), 2);

  // Put match_tactics (3h) in slot 0 and match_champions (8h) in slot 1.
  await svc.grantMatchCrate("alice", "up_1", "pvp_win", "mu1", {preferredCrateId: "match_tactics"});
  await svc.grantMatchCrate("alice", "up_2", "pvp_win", "mu2", {preferredCrateId: "match_champions"});

  // Cannot upgrade match_champions -> rejected without consuming stock.
  await assert.rejects(
      () => h.call("activateMetaBoost", {
        boostId: "meta_crate_upgrade",
        slotIndex: 1,
        requestId: "mb_up_champ_01",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_crate_upgrade"), 3);

  // Start unlocking match_tactics (3h), let 1h pass, then upgrade match_tactics -> match_derby (4h).
  await h.call("startMatchCrateUnlock", {slotIndex: 0});
  h.setTime(t0 + 1 * HOUR);
  const upRes = await h.call("activateMetaBoost", {
    boostId: "meta_crate_upgrade",
    slotIndex: 0,
    requestId: "mb_up_tactics_01",
  });
  assert.equal(upRes.ok, true);
  assert.equal(upRes.activated, true);
  assert.equal(upRes.inventory.meta_crate_upgrade, 2);
  assert.equal(upRes.crateResult.fromCrateId, "match_tactics");
  assert.equal(upRes.crateResult.toCrateId, "match_derby");
  // Elapsed 1h preserved: 4h - 1h = 3h remaining from (t0 + 1h) -> unlockEndsAt = t0 + 4h!
  assert.equal(upRes.crateResult.unlockEndsAt, t0 + 4 * HOUR);

  // Apply meta_crate_speedup (-2h): remaining 3h -> 1h (unlockEndsAt = t0 + 2h).
  const spdRes = await h.call("activateMetaBoost", {
    boostId: "meta_crate_speedup",
    requestId: "mb_spd_ok_01",
  });
  assert.equal(spdRes.ok, true);
  assert.equal(spdRes.inventory.meta_crate_speedup, 1);
  assert.equal(spdRes.crateResult.reducedMs, 2 * HOUR);
  assert.equal(spdRes.crateResult.unlockEndsAt, t0 + 2 * HOUR);

  // Replay speedup is idempotent.
  const spdReplay = await h.call("activateMetaBoost", {
    boostId: "meta_crate_speedup",
    requestId: "mb_spd_ok_01",
  });
  assert.equal(spdReplay.replayed, true);
  assert.equal(spdReplay.inventory.meta_crate_speedup, 1);
  const cratesAfter = await h.call("getMatchCrates");
  assert.equal(cratesAfter.slots[0].unlockEndsAt, t0 + 2 * HOUR);
});

test("match_tactics guarantees a Meta Boost and an in-match support on open", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 200}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  await svc.grantMatchCrate("alice", "tac_1", "pvp_win", "mt1", {preferredCrateId: "match_tactics"});
  const res = await h.call("instantOpenMatchCrate", {
    slotIndex: 0,
    expectedPriceCoins: MC.calcInstantOpenCoins(3 * HOUR),
    requestId: "tac_instant_01",
  });
  assert.equal(res.ok, true);
  assert.ok(res.reward.coins >= 45 && res.reward.coins <= 75);
  assert.ok(res.reward.metaBoost && res.reward.metaBoost.granted === true);
  assert.ok(res.reward.support && res.reward.support.itemId);
});

test("match_tactics returns v2 hint itemId and Turkish title on hintsVersion 2 wallets", async () => {
  const hints = require("../hints");
  const h = harness({economyState: {alice: {balances: {coins: 200}, hintsVersion: 2}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  await svc.grantMatchCrate("alice", "tac_v2_1", "pvp_win", "mtv2", {preferredCrateId: "match_tactics"});
  const res = await h.call("instantOpenMatchCrate", {
    slotIndex: 0,
    expectedPriceCoins: MC.calcInstantOpenCoins(3 * HOUR),
    requestId: "tac_v2_instant_01",
  });
  assert.equal(res.ok, true);
  assert.ok(res.reward.support.itemId.startsWith("hint_"), res.reward.support.itemId);
  const typeId = res.reward.support.itemId.slice(5);
  assert.equal(res.reward.support.title, hints.TYPES[typeId].title);
});

test("instantOpenMatchCrate accepts cheaper price across 30m boundary and charges actual lower price", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 100}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  // match_stadium = 2h (60 coins). Start unlock, pass 61 min -> 59 min left (30 coins).
  await svc.grantMatchCrate("alice", "drop_price_1", "pvp_win", "mdp1", {preferredCrateId: "match_stadium"});
  await h.call("startMatchCrateUnlock", {slotIndex: 0});
  h.setTime(t0 + 61 * 60 * 1000);

  // Lower quote than actual (15 < 30) still rejects without spending.
  await assert.rejects(
      () => h.call("instantOpenMatchCrate", {
        slotIndex: 0,
        expectedPriceCoins: 15,
        requestId: "drop_price_too_low",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), 100);

  // Higher stale quote (60 > 30) succeeds and charges only 30 coins.
  const opened = await h.call("instantOpenMatchCrate", {
    slotIndex: 0,
    expectedPriceCoins: 60,
    requestId: "drop_price_ok_01",
  });
  assert.equal(opened.ok, true);
  assert.equal(opened.priceCoins, 30);
  const expectedBal = 100 - 30 + opened.reward.totalCoinsAwarded;
  assert.equal(h.read("economyState/alice/balances/coins"), expectedBal);
});

test("startMatchCrateUnlock reports ready crate message when another slot is ready to open", async () => {
  const h = harness({economyState: {alice: {balances: {coins: 0}}}});
  const t0 = Date.parse("2026-12-10T10:00:00Z");
  h.setTime(t0);
  const svc = h.context.lbMatchCratesService();

  await svc.grantMatchCrate("alice", "ready_msg_1", "pvp_win", "rm1", {preferredCrateId: "match_training"});
  await svc.grantMatchCrate("alice", "ready_msg_2", "pvp_win", "rm2", {preferredCrateId: "match_stadium"});

  await h.call("startMatchCrateUnlock", {slotIndex: 0});
  // While slot 0 is still counting down, generic busy message applies.
  await assert.rejects(
      () => h.call("startMatchCrateUnlock", {slotIndex: 1}),
      (err) => err.code === "failed-precondition" && err.message === "Aynı anda yalnızca 1 kasa açılabilir.",
  );

  // After slot 0 becomes ready, message directs player to open the ready crate first.
  h.setTime(t0 + 2 * HOUR);
  await assert.rejects(
      () => h.call("startMatchCrateUnlock", {slotIndex: 1}),
      (err) => err.code === "failed-precondition" && err.message === "Önce açılmaya hazır olan kasayı aç.",
  );
});
