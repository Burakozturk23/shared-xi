"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const MB = require("../meta_boosts");
const FR = require("../free_rewards");
const SP = require("../season_pass");
const squad = require("../squad_challenge");
const coinPurchases = require("../coin_purchases");
const {dayKey} = require("../rewarded_ads");
const {harness} = require("./support/economy_harness");

const DAY_MS = 24 * 60 * 60 * 1000;

test("catalog defines all 9 server-authoritative meta boosts with exact caps and overflow values", () => {
  assert.equal(MB.CATALOG.length, 9);
  const expected = {
    meta_extra_spin: {rarity: "common", kind: "instant", maxStock: 5, overflowCoins: 25},
    meta_pass_step: {rarity: "common", kind: "instant", maxStock: 5, overflowCoins: 35},
    meta_double_coin: {rarity: "rare", kind: "timed", maxStock: 3, overflowCoins: 60},
    meta_double_wheel: {rarity: "rare", kind: "timed", maxStock: 3, overflowCoins: 50},
    meta_streak_shield: {rarity: "rare", kind: "auto", maxStock: 3, overflowCoins: 50},
    meta_double_season_xp: {rarity: "epic", kind: "timed", maxStock: 3, overflowCoins: 80},
    meta_ad_free_day: {rarity: "legendary", kind: "timed", maxStock: 2, overflowCoins: 120},
    meta_crate_speedup: {rarity: "common", kind: "instant", maxStock: 5, overflowCoins: 25},
    meta_crate_upgrade: {rarity: "epic", kind: "instant", maxStock: 3, overflowCoins: 80},
  };
  for (const [id, spec] of Object.entries(expected)) {
    const def = MB.BY_ID[id];
    assert.ok(def, "missing " + id);
    assert.equal(def.rarity, spec.rarity, id);
    assert.equal(def.kind, spec.kind, id);
    assert.equal(def.maxStock, spec.maxStock, id);
    assert.equal(def.overflowCoins, spec.overflowCoins, id);
    if (spec.kind === "timed") assert.equal(def.durationMs, DAY_MS, id);
  }
});

test("stock cap converts overflow into Link Coin (1x even with meta_double_coin active) and is idempotent", () => {
  const now = Date.parse("2026-11-15T10:00:00Z");
  const wallet = {
    balances: {coins: 100},
    lifetimeEarned: 100,
    claims: {},
    metaBoosts: {
      inventory: {meta_ad_free_day: 1},
      active: {meta_double_coin: {activatedAt: now - 1000, expiresAt: now + DAY_MS}},
    },
  };

  // Fill up to maxStock (2).
  const g1 = MB.grantMetaBoost(wallet, "grant_1", "meta_ad_free_day", "test", "s1", now);
  assert.equal(g1.granted, true);
  assert.equal(g1.overflow, false);
  assert.equal(g1.convertedCoins, 0);
  assert.equal(wallet.metaBoosts.inventory.meta_ad_free_day, 2);
  assert.equal(wallet.balances.coins, 100);

  // Replay same claimKey does nothing.
  const replay1 = MB.grantMetaBoost(wallet, "grant_1", "meta_ad_free_day", "test", "s1", now + 10);
  assert.equal(replay1.granted, false);
  assert.equal(replay1.replayed, true);
  assert.equal(wallet.metaBoosts.inventory.meta_ad_free_day, 2);
  assert.equal(wallet.balances.coins, 100);

  // Overflow converts to exact 120 Link Coin (NOT 240 despite active meta_double_coin!).
  const g2 = MB.grantMetaBoost(wallet, "grant_2", "meta_ad_free_day", "test", "s2", now + 20);
  assert.equal(g2.granted, true);
  assert.equal(g2.overflow, true);
  assert.equal(g2.convertedCoins, 120);
  assert.equal(wallet.metaBoosts.inventory.meta_ad_free_day, 2);
  assert.equal(wallet.balances.coins, 220);
  assert.equal(wallet.claims.meta_boost_overflow__grant_2.sourceType, "meta_boost_overflow");
  assert.equal(wallet.claims.meta_boost_overflow__grant_2.amount, 120);

  // Replaying overflow claimKey does not credit coins again.
  const replay2 = MB.grantMetaBoost(wallet, "grant_2", "meta_ad_free_day", "test", "s2", now + 30);
  assert.equal(replay2.replayed, true);
  assert.equal(replay2.convertedCoins, 120);
  assert.equal(wallet.balances.coins, 220);
});

test("activateMetaBoost stacks timed 24h duration, enforces idempotency, rejects manual streak shield", async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 50},
        metaBoosts: {
          inventory: {
            meta_double_coin: 2,
            meta_streak_shield: 2,
            meta_ad_free_day: 1,
          },
        },
      },
    },
    premiumState: {
      alice: {
        plan: "monthly",
        verified: true,
        entitled: true,
        startedAt: 1,
        expiresAt: Date.parse("2027-01-01T00:00:00Z"),
      },
    },
  });
  const t0 = Date.parse("2026-11-15T10:00:00Z");
  h.setTime(t0);

  const initial = await h.call("getMetaBoosts");
  assert.equal(initial.ok, true);
  assert.equal(initial.proActive, true);
  assert.equal(initial.inventory.meta_double_coin, 2);
  assert.equal(initial.multipliers.coinMultiplier, 1);

  // Manual activation of meta_streak_shield is rejected.
  await assert.rejects(
      () => h.call("activateMetaBoost", {boostId: "meta_streak_shield", requestId: "req_shield_manual_01"}),
      {code: "failed-precondition"},
  );

  // First activation sets expiresAt = t0 + 24h.
  const a1 = await h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_dc_001"});
  assert.equal(a1.activated, true);
  assert.equal(a1.replayed, false);
  assert.equal(a1.inventory.meta_double_coin, 1);
  assert.equal(a1.active.meta_double_coin.expiresAt, t0 + DAY_MS);
  assert.equal(a1.multipliers.coinMultiplier, 2);
  assert.equal(h.read("metaBoosts/alice/multipliers/coinMultiplier"), 2);

  // Idempotent replay with same requestId does not consume another boost or extend time.
  const replay = await h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_dc_001"});
  assert.equal(replay.activated, false);
  assert.equal(replay.replayed, true);
  assert.equal(replay.inventory.meta_double_coin, 1);
  assert.equal(replay.active.meta_double_coin.expiresAt, t0 + DAY_MS);

  // Reusing requestId for a different boost is rejected.
  await assert.rejects(
      () => h.call("activateMetaBoost", {boostId: "meta_ad_free_day", requestId: "req_dc_001"}),
      {code: "already-exists"},
  );

  // Second activation 2 hours later stacks +24h onto remaining time -> t0 + 48h!
  h.setTime(t0 + 2 * 3600000);
  const a2 = await h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_dc_002"});
  assert.equal(a2.activated, true);
  assert.equal(a2.inventory.meta_double_coin, 0);
  assert.equal(a2.active.meta_double_coin.expiresAt, t0 + 2 * DAY_MS);

  // Out of stock fails cleanly.
  await assert.rejects(
      () => h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_dc_003"}),
      {code: "failed-precondition"},
  );

  // Pro subscriber activating meta_ad_free_day receives proWarning while still working.
  const adFree = await h.call("activateMetaBoost", {boostId: "meta_ad_free_day", requestId: "req_adfree_01"});
  assert.equal(adFree.activated, true);
  assert.equal(adFree.multipliers.adFreeActive, true);
  assert.ok(adFree.proWarning && adFree.proWarning.includes("Pro"));
});

test(
    "meta_streak_shield auto-consumes on 1 missed day and preserves streak, does not save 2+ missed days",
    async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 0},
        metaBoosts: {inventory: {meta_streak_shield: 2}},
      },
    },
    dailyStreakState: {
      alice: {
        seeded: true,
        streak: 6,
        best: 6,
        lastDay: "2026-11-10",
        days: {"2026-11-10": {games: {daily_lingo: true}}},
      },
    },
  });

  // Skip 2026-11-11 (1 missed day), return on 2026-11-12.
  h.setTime("2026-11-12T10:00:00Z");
  const status1 = await h.call("getDailyStreak");
  assert.equal(status1.streak, 6);
  assert.equal(status1.shieldConsumed, true);
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_streak_shield"), 1);

  // Calling getDailyStreak again on same day does not consume a second shield.
  const statusAgain = await h.call("getDailyStreak");
  assert.equal(statusAgain.streak, 6);
  assert.equal(statusAgain.shieldConsumed, true);
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_streak_shield"), 1);

  // Playing a daily game on 2026-11-12 advances the preserved streak to 7!
  const svc = h.context.lbDailyStreakService();
  const marked = await svc.mark("alice", "2026-11-12", "daily_lingo");
  assert.equal(marked.streak, 7);
  assert.equal(marked.shieldConsumed, true);

  // Miss 2 days (skip 2026-11-13 and 2026-11-14), return on 2026-11-15: shield stays untouched, streak resets.
  h.setTime("2026-11-15T10:00:00Z");
  const broken = await h.call("getDailyStreak");
  assert.equal(broken.streak, 0);
  assert.equal(broken.shieldConsumed, false);
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_streak_shield"), 1);
  const resetMark = await svc.mark("alice", "2026-11-15", "daily_lingo");
  assert.equal(resetMark.streak, 1);
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_streak_shield"), 1);
});

test("meta_extra_spin and meta_double_wheel integrate cleanly with Daily Wheel", async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 0},
        metaBoosts: {
          inventory: {
            meta_extra_spin: 1,
            meta_double_wheel: 1,
            meta_double_coin: 1,
          },
        },
      },
    },
  });

  // Find a deterministic day where first spin lands on coins.
  let coinDay = null;
  for (let i = 1; i <= 60; i++) {
    const candidate = new Date(Date.parse("2026-11-01T12:00:00Z") + i * DAY_MS).toISOString().slice(0, 10);
    const slice = FR.pickWheelSlice("alice", candidate);
    if (slice.coins > 0) {
      coinDay = candidate;
      break;
    }
  }
  assert.ok(coinDay);
  h.setTime(coinDay + "T12:00:00Z");

  // Activate both meta_double_wheel and meta_double_coin to verify wheel gives exact 2x (NOT 4x!).
  await h.call("activateMetaBoost", {boostId: "meta_double_wheel", requestId: "req_dw_01"});
  await h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_dc_wheel_01"});

  const baseSlice = FR.pickWheelSlice("alice", dayKey(h.now));
  const spin1 = await h.call("spinDailyWheel", {platform: "android"});
  assert.equal(spin1.granted, true);
  assert.equal(spin1.doubled, true);
  assert.equal(spin1.reward.coins, baseSlice.coins * 2);
  assert.equal(h.read("economyState/alice/balances/coins"), baseSlice.coins * 2);

  // Without extra spin, a second spin returns alreadySpun.
  const blocked = await h.call("spinDailyWheel", {platform: "android"});
  assert.equal(blocked.granted, false);
  assert.equal(blocked.alreadySpun, true);

  // Activate meta_extra_spin -> dailyWheel becomes ready again and grants a fresh extra spin!
  const actExtra = await h.call("activateMetaBoost", {boostId: "meta_extra_spin", requestId: "req_spin_01"});
  assert.equal(actExtra.extraSpins, 1);

  const stBefore = await h.call("getFreeRewardsStatus", {platform: "android"});
  assert.equal(stBefore.dailyWheel.ready, true);
  assert.equal(stBefore.dailyWheel.extraSpins, 1);
  assert.equal(stBefore.dailyWheel.doubleActive, true);

  const spin2 = await h.call("spinDailyWheel", {platform: "android"});
  assert.equal(spin2.granted, true);
  assert.equal(spin2.extraSpinUsed, true);
  assert.equal(spin2.doubled, true);
  assert.equal(spin2.status.dailyWheel.extraSpins, 0);
  assert.equal(spin2.status.dailyWheel.ready, false);

  // Third spin without credits is blocked again.
  const blocked2 = await h.call("spinDailyWheel", {platform: "android"});
  assert.equal(blocked2.granted, false);
  assert.equal(blocked2.alreadySpun, true);
});

test("meta_double_coin doubles match and mission Link Coin earnings while keeping coin purchases at 1x", async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 0},
        metaBoosts: {inventory: {meta_double_coin: 1}},
      },
    },
  });
  const now = Date.parse("2026-11-18T12:00:00Z");
  h.setTime(now);

  await h.call("activateMetaBoost", {boostId: "meta_double_coin", requestId: "req_double_coin_01"});

  // Ranked match reward: base 10 -> 20 Link Coin.
  const matchGrant = await h.context.lbProgressionGrantCoins(
      h.db, "alice", "match_claim_1", "ranked_match", "room_1", 10, "pvp-v1",
  );
  assert.equal(matchGrant.claim.amount, 20);
  assert.equal(matchGrant.claim.coinMultiplier, 2);

  // Mission reward: base 15 -> 30 Link Coin.
  const missionGrant = await h.context.lbProgressionGrantCoins(
      h.db, "alice", "mission_claim_1", "mission_reward", "2026-11-18__daily_ranked_play", 15, "missions-v3",
  );
  assert.equal(missionGrant.claim.amount, 30);
  assert.equal(missionGrant.claim.coinMultiplier, 2);
  assert.equal(h.read("economyState/alice/balances/coins"), 50);

  // Squad challenge gameplay reward also doubles.
  const sqWallet = h.read("economyState/alice");
  const daily = squad.missions(squad.dayKey(now));
  const {solve} = require("./squad_fixture");
  const started = squad.apply(sqWallet, "start", {
    missionId: daily[0].id,
    requestId: daily[0].day + "__" + "b".repeat(32),
    payment: "free",
  }, now, false);
  const finished = squad.apply(sqWallet, "finish", {
    runId: started.run.id,
    playerIds: solve(daily[0]),
  }, now, false);
  assert.ok(finished.run.result.reward > 0);
  assert.equal(sqWallet.claims[Object.keys(sqWallet.claims).find((k) => k.startsWith("squad_"))].coinMultiplier, 2);

  // Coin pack purchase MUST remain 1x (never doubled by meta_double_coin!).
  const beforeBuy = h.read("economyState/alice/balances/coins");
  const coinSvc = coinPurchases.createService({
    db: h.db,
    play: {
      get: async () => ({
        purchaseState: 0,
        consumptionState: 0,
        quantity: 1,
        productId: "linkball_coins_500",
        obfuscatedExternalAccountId: coinPurchases.accountId("alice"),
      }),
      consume: async () => {},
    },
    normalize: h.context.lbEconomyState,
    project: h.context.lbEconomyProject,
    ErrorType: Error,
    now: () => h.now,
  });
  await coinSvc.verify("alice", "linkball_coins_500", "play_purchase_token_1234567890");
  assert.equal(h.read("economyState/alice/balances/coins"), beforeBuy + 500);
});

test(
    "meta_pass_step advances +1 tier (refused at 20/20) and meta_double_season_xp doubles Season Pass SP",
    async () => {
  const h = harness({
    economyState: {
      alice: {
        balances: {coins: 0},
        metaBoosts: {
          inventory: {
            meta_pass_step: 2,
            meta_double_season_xp: 1,
          },
        },
      },
    },
  });
  const now = Date.parse("2026-11-10T10:00:00Z");
  h.setTime(now);

  // Activate meta_double_season_xp and earn 1 daily mission (base 30 SP -> 60 SP) + daily_match (50 -> 100 SP).
  await h.call("activateMetaBoost", {boostId: "meta_double_season_xp", requestId: "req_sxp_01"});
  await h.context.lbProgressionGrantCoins(
      h.db, "alice", "m_daily_1", "mission_reward", "2026-11-10__daily_ranked_play", 5, "missions-v3",
  );
  await h.context.lbProgressionGrantCoins(
      h.db, "alice", "dm_1", "daily_match", "2026-11-10", 10, "daily-v1",
  );

  // Verify 2x SP = (30 + 50) * 2 = 160 SP -> level 1!
  const spStatus1 = await h.call("getSeasonPass");
  assert.equal(spStatus1.sp, 160);
  assert.equal(spStatus1.level, 1);

  // Even after the 24h boost expires, the 2x SP earned during the window remains permanently!
  h.setTime(now + DAY_MS + 60000);
  const spAfterExpiry = await h.call("getSeasonPass");
  assert.equal(spAfterExpiry.sp, 160);

  // Activate meta_pass_step -> jumps +1 tier immediately (+100 SP -> 260 SP, level 2).
  const stepRes = await h.call("activateMetaBoost", {boostId: "meta_pass_step", requestId: "req_step_01"});
  assert.equal(stepRes.activated, true);
  assert.equal(stepRes.inventory.meta_pass_step, 1);
  assert.equal(stepRes.receipt.levelBefore, 1);
  assert.equal(stepRes.receipt.levelAfter, 2);

  const spStatus2 = await h.call("getSeasonPass");
  assert.equal(spStatus2.sp, 260);
  assert.equal(spStatus2.level, 2);

  // At max level (20/20), meta_pass_step must be rejected without consuming stock.
  const season = SP.currentSeason(h.now);
  h.seed(`economyState/alice/metaBoosts/seasonBonusSteps/${season.id}`, 19);
  assert.equal((await h.call("getSeasonPass")).level, 20);
  await assert.rejects(
      () => h.call("activateMetaBoost", {boostId: "meta_pass_step", requestId: "req_step_max"}),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/metaBoosts/inventory/meta_pass_step"), 1);
});

test("openStoreCrate drops deterministic bonusMetaBoost, converts on full stock, and claimProCrate grants 2 boosts",
    async () => {
      const h = harness({
        runtimeConfig: {proCrate: {enabled: true, public: true}},
        premiumState: {alice: {plan: "lifetime", verified: true, entitled: true}},
        economyState: {alice: {balances: {coins: 5000}}},
      });
      h.setTime("2026-11-20T10:00:00Z");

      // Find a deterministic requestId on crate_champions (65% rate) that drops a bonus meta boost.
      let hitReqId = null;
      for (let i = 1; i <= 40; i++) {
        const probeReq = "req_crate_mb_probe_" + String(i).padStart(3, "0");
        const probeWallet = {balances: {coins: 0}, claims: {}, metaBoosts: {}};
        const rolled = MB.rollCrateBonusBoost(probeWallet, "alice", "crate_champions", probeReq, h.now);
        if (rolled) {
          hitReqId = probeReq;
          break;
        }
      }
      assert.ok(hitReqId, "expected a deterministic bonusMetaBoost drop");

      const open1 = await h.call("openStoreCrate", {
        crateId: "crate_champions",
        expectedPriceCoins: 900,
        requestId: hitReqId,
      });
      assert.equal(open1.opened, true);
      assert.ok(open1.bonusMetaBoost);
      assert.equal(open1.bonusMetaBoost.granted, true);
      assert.equal(open1.bonusMetaBoost.overflow, false);
      assert.equal(h.read("economyState/alice/metaBoosts/inventory/" + open1.bonusMetaBoost.boostId), 1);

      // Replay returns identical bonusMetaBoost without granting a second copy.
      const replay = await h.call("openStoreCrate", {
        crateId: "crate_champions",
        expectedPriceCoins: 900,
        requestId: hitReqId,
      });
      assert.equal(replay.replayed, true);
      assert.equal(replay.bonusMetaBoost.boostId, open1.bonusMetaBoost.boostId);
      assert.equal(h.read("economyState/alice/metaBoosts/inventory/" + open1.bonusMetaBoost.boostId), 1);

      // Overflow when stock is already full converts to Link Coin on crate open!
      const hFull = harness({
        economyState: {
          alice: {
            balances: {coins: 2000},
            metaBoosts: {
              inventory: Object.fromEntries(MB.CATALOG.map((b) => [b.id, b.maxStock])),
            },
          },
        },
      });
      hFull.setTime("2026-11-20T10:00:00Z");
      const openOverflow = await hFull.call("openStoreCrate", {
        crateId: "crate_champions",
        expectedPriceCoins: 900,
        requestId: hitReqId,
      });
      assert.ok(openOverflow.bonusMetaBoost);
      assert.equal(openOverflow.bonusMetaBoost.overflow, true);
      const expectedConv = MB.BY_ID[openOverflow.bonusMetaBoost.boostId].overflowCoins;
      assert.equal(openOverflow.bonusMetaBoost.convertedCoins, expectedConv);
      assert.equal(openOverflow.coins, 2000 - 900 + expectedConv);

      // Monthly Pro Crate grants meta_streak_shield + meta_double_coin.
      const proRes = await h.call("claimProCrate");
      assert.equal(proRes.granted, true);
      assert.equal(proRes.receipt.metaBoosts.items.meta_streak_shield, 1);
      assert.equal(proRes.receipt.metaBoosts.items.meta_double_coin, 1);
      assert.ok(h.read("economyState/alice/metaBoosts/inventory/meta_streak_shield") >= 1);
      assert.ok(h.read("economyState/alice/metaBoosts/inventory/meta_double_coin") >= 1);
    });
