"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const cosmetics = require("../cosmetics_store");
const storeCatalog = require("../config/store_collection.json");
const databaseRules = require("../../database.rules.json");

const funded = (coins = 5000, extra = {}) =>
  harness({economyState: {alice: {balances: {coins}, ...extra}}});

test("cosmetics_v1 config integrity and all references resolve cleanly", () => {
  const {frames, vsCards, stages, victories, emotes, bundles, crates} = cosmetics.config;
  assert.equal(frames.length, 15);
  assert.equal(vsCards.length, 13);
  assert.equal(stages.length, 10);
  assert.equal(victories.length, 8);
  assert.equal(emotes.length, 19);
  assert.equal(bundles.length, 8);
  assert.equal(crates.length, 4);

  const enabledOfferIds = new Set(
      storeCatalog.offers.filter((o) => o.enabled === true).map((o) => o.itemId),
  );
  const frameIds = new Set(frames.map((f) => f.itemId));
  const vsIds = new Set(vsCards.map((c) => c.itemId));
  const stageIds = new Set(stages.map((s) => s.itemId));
  const victoryIds = new Set(victories.map((v) => v.itemId));
  const emoteIds = new Set(emotes.map((e) => e.itemId));

  assert.equal(frameIds.size, 15);
  assert.equal(vsIds.size, 13);
  assert.equal(stageIds.size, 10);
  assert.equal(victoryIds.size, 8);
  assert.equal(emoteIds.size, 19);

  for (const bundle of bundles) {
    assert.ok(bundle.items.length >= 2, bundle.bundleId + " has items");
    for (const ref of bundle.items) {
      if (ref.itemType === "frame") {
        assert.ok(frameIds.has(ref.itemId), "missing frame " + ref.itemId);
      } else if (ref.itemType === "vs_card") {
        assert.ok(vsIds.has(ref.itemId), "missing vs_card " + ref.itemId);
      } else if (ref.itemType === "stage") {
        assert.ok(stageIds.has(ref.itemId), "missing stage " + ref.itemId);
      } else if (ref.itemType === "victory") {
        assert.ok(victoryIds.has(ref.itemId), "missing victory " + ref.itemId);
      } else if (ref.itemType === "emote") {
        assert.ok(emoteIds.has(ref.itemId), "missing emote " + ref.itemId);
      } else {
        assert.ok(enabledOfferIds.has(ref.itemId), "missing legacy item " + ref.itemId);
      }
    }
  }

  const allResolvableIds = new Set([
    ...frameIds,
    ...vsIds,
    ...stageIds,
    ...victoryIds,
    ...emoteIds,
    ...enabledOfferIds,
  ]);
  assert.equal(crates[0].pool.length, 17);
  assert.equal(crates[1].pool.length, 36);
  assert.equal(crates[2].pool.length, 35);
  const seasonOnlyIds = new Set([
    "frame_sezon_elit",
    "vs_sezon_arena",
    "stage_sezon_kupa",
    "emote_sezon_atesi",
  ]);
  for (const crate of crates) {
    for (const id of crate.pool) {
      assert.ok(allResolvableIds.has(id), crate.crateId + " unresolved pool item " + id);
      assert.ok(!seasonOnlyIds.has(id), crate.crateId + " must exclude season pass item " + id);
    }
  }
});

test("getStoreCatalog exposes cosmetics showcase while preserving legacy contract", async () => {
  const h = funded(1200);
  const res = await h.call("getStoreCatalog");

  assert.equal(res.catalogVersion, storeCatalog.version);
  assert.equal(res.catalogVersion, 10);
  const enabledLegacyCount = storeCatalog.offers.filter((o) => o.enabled === true).length;
  assert.equal(res.offers.length, enabledLegacyCount);
  assert.equal(res.selectedFrameId, cosmetics.starterFrameId);
  assert.equal(res.selectedVsCardId, cosmetics.starterVsCardId);
  assert.equal(res.selectedStageId, cosmetics.starterStageId);
  assert.equal(res.selectedVictoryId, cosmetics.starterVictoryId);
  assert.deepEqual(res.selectedEmotes, cosmetics.defaultEmoteLoadout);

  assert.ok(res.cosmetics);
  assert.equal(res.cosmetics.frames.length, 15);
  assert.equal(res.cosmetics.vsCards.length, 13);
  assert.equal(res.cosmetics.stages.length, 10);
  assert.equal(res.cosmetics.victories.length, 8);
  assert.equal(res.cosmetics.emotes.length, 19);
  assert.equal(res.cosmetics.bundles.length, 8);
  assert.equal(res.cosmetics.crates.length, 4);
  assert.ok(res.cosmetics.featuredBundle.bundleId);

  const deals = res.cosmetics.dailyDeals.items;
  assert.equal(deals.length, 4);
  assert.deepEqual(deals.map((d) => d.itemType), ["avatar", "frame", "vs_card", "kit"]);
  const seasonOnlyIds = new Set([
    "frame_sezon_elit",
    "vs_sezon_arena",
    "stage_sezon_kupa",
    "emote_sezon_atesi",
  ]);
  for (const d of deals) {
    assert.ok(!seasonOnlyIds.has(d.itemId), "daily deals must exclude " + d.itemId);
  }
  const discounted = deals.filter((d) => d.discountPct === 25);
  assert.equal(discounted.length, 1);
  assert.equal(
      discounted[0].priceCoins,
      Math.round((discounted[0].originalPriceCoins * 75) / 100),
  );
});

test("purchaseCosmeticItem handles normal purchase, daily deal discount, replay and errors", async () => {
  const h = funded(1500);
  const cat = await h.call("getStoreCatalog");
  const deals = cat.cosmetics.dailyDeals.items;
  const deal = deals.find((d) => d.discountPct === 25);
  const reqDaily = "req_cosmetic_daily_001";

  // Quote below actual price fails without debiting
  await assert.rejects(
      () => h.call("purchaseCosmeticItem", {
        itemId: deal.itemId,
        expectedPriceCoins: deal.priceCoins - 10,
        requestId: "req_cosmetic_bad_quote",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), 1500);

  // Higher quote (full catalog price during -25% daily deal) succeeds and charges discounted deal.priceCoins
  const buyHigherQuote = await h.call("purchaseCosmeticItem", {
    itemId: deal.itemId,
    expectedPriceCoins: deal.originalPriceCoins,
    requestId: "req_cosmetic_higher_quote",
  });
  assert.equal(buyHigherQuote.ok, true);
  assert.equal(buyHigherQuote.purchased, true);
  assert.equal(buyHigherQuote.priceCoins, deal.priceCoins);
  assert.equal(buyHigherQuote.coins, 1500 - deal.priceCoins);
  assert.equal(h.read("economyState/alice/balances/coins"), 1500 - deal.priceCoins);

  // Fresh user: exact daily deal -25% purchase succeeds and replays idempotently
  const hExact = funded(1500);
  const buyDeal = await hExact.call("purchaseCosmeticItem", {
    itemId: deal.itemId,
    expectedPriceCoins: deal.priceCoins,
    requestId: reqDaily,
  });
  assert.equal(buyDeal.ok, true);
  assert.equal(buyDeal.purchased, true);
  assert.equal(buyDeal.replayed, false);
  assert.equal(buyDeal.priceCoins, deal.priceCoins);
  assert.equal(buyDeal.coins, 1500 - deal.priceCoins);
  assert.ok(hExact.read("economyState/alice/inventory/" + deal.itemId));

  // Idempotent replay with same requestId
  const replay = await hExact.call("purchaseCosmeticItem", {
    itemId: deal.itemId,
    expectedPriceCoins: deal.priceCoins,
    requestId: reqDaily,
  });
  assert.equal(replay.ok, true);
  assert.equal(replay.purchased, false);
  assert.equal(replay.replayed, true);
  assert.equal(replay.coins, 1500 - deal.priceCoins);

  // Already owned with new requestId does not double debit
  const dup = await h.call("purchaseCosmeticItem", {
    itemId: deal.itemId,
    expectedPriceCoins: deal.priceCoins,
    requestId: "req_cosmetic_daily_002",
  });
  assert.equal(dup.ok, true);
  assert.equal(dup.purchased, false);
  assert.equal(dup.alreadyOwned, true);
  assert.equal(dup.priceCoins, 0);
  assert.equal(dup.coins, 1500 - deal.priceCoins);

  // Non-discounted frame purchase
  const normalFrame = cosmetics.config.frames.find(
      (f) => !f.starter && f.itemId !== deal.itemId,
  );
  const buyNormal = await h.call("purchaseCosmeticItem", {
    itemId: normalFrame.itemId,
    expectedPriceCoins: normalFrame.priceCoins,
    requestId: "req_cosmetic_normal_001",
  });
  assert.equal(buyNormal.purchased, true);
  assert.equal(buyNormal.priceCoins, normalFrame.priceCoins);

  // Insufficient balance fails cleanly without spending
  const poor = funded(50);
  const target = cosmetics.config.frames.find((f) => f.itemId === "frame_champion_gold");
  const poorCat = await poor.call("getStoreCatalog");
  const poorDeal = poorCat.cosmetics.dailyDeals.items.find((d) => d.itemId === target.itemId);
  const expectedQuote = poorDeal ? poorDeal.priceCoins : target.priceCoins;
  await assert.rejects(
      () => poor.call("purchaseCosmeticItem", {
        itemId: target.itemId,
        expectedPriceCoins: expectedQuote,
        requestId: "req_cosmetic_poor_001",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(poor.read("economyState/alice/balances/coins"), 50);
});

test("purchaseStoreBundle supports full purchase, dynamic kit deduction, replay and all-owned", async () => {
  // Full set_bjk purchase
  const hFull = funded(3000);
  const catFull = await hFull.call("getStoreCatalog");
  const bjkQuoteFull = catFull.cosmetics.bundles.find((b) => b.bundleId === "set_bjk");
  assert.equal(
      bjkQuoteFull.finalPriceCoins,
      Math.round((bjkQuoteFull.totalPriceCoins * 75) / 100),
  );

  const buyFull = await hFull.call("purchaseStoreBundle", {
    bundleId: "set_bjk",
    expectedPriceCoins: bjkQuoteFull.finalPriceCoins,
    requestId: "req_bundle_full_001",
  });
  assert.equal(buyFull.purchased, true);
  assert.equal(buyFull.grantedItemIds.length, 5);
  assert.equal(buyFull.coins, 3000 - bjkQuoteFull.finalPriceCoins);

  // Pre-owned kit_besiktas deducts kit cost before -25% discount
  const hPartial = funded(2000, {
    inventory: {
      kit_besiktas: {itemId: "kit_besiktas", itemType: "kit", quantity: 1},
    },
  });
  const catPartial = await hPartial.call("getStoreCatalog");
  const bjkPartial = catPartial.cosmetics.bundles.find((b) => b.bundleId === "set_bjk");
  assert.equal(bjkPartial.remainingPriceCoins, 1740);
  assert.equal(bjkPartial.finalPriceCoins, 1305);
  assert.deepEqual(bjkPartial.ownedItemIds, ["kit_besiktas"]);

  const reqPartial = "req_bundle_partial_001";
  const buyPartial = await hPartial.call("purchaseStoreBundle", {
    bundleId: "set_bjk",
    expectedPriceCoins: 1305,
    requestId: reqPartial,
  });
  assert.equal(buyPartial.ok, true);
  assert.equal(buyPartial.purchased, true);
  assert.equal(buyPartial.priceCoins, 1305);
  assert.equal(buyPartial.coins, 695);
  assert.deepEqual(
      buyPartial.grantedItemIds.sort(),
      ["frame_bjk_tribun", "stage_bjk_tribun", "victory_bjk_tribun", "vs_bjk_tribun"],
  );
  assert.ok(hPartial.read("economyState/alice/inventory/frame_bjk_tribun"));
  assert.ok(hPartial.read("economyState/alice/inventory/vs_bjk_tribun"));
  assert.ok(hPartial.read("economyState/alice/inventory/stage_bjk_tribun"));
  assert.ok(hPartial.read("economyState/alice/inventory/victory_bjk_tribun"));

  // Idempotent replay
  const replay = await hPartial.call("purchaseStoreBundle", {
    bundleId: "set_bjk",
    expectedPriceCoins: 1305,
    requestId: reqPartial,
  });
  assert.equal(replay.purchased, false);
  assert.equal(replay.replayed, true);
  assert.equal(replay.coins, 695);

  // All owned -> zero debit
  const allOwnedRes = await hPartial.call("purchaseStoreBundle", {
    bundleId: "set_bjk",
    expectedPriceCoins: 0,
    requestId: "req_bundle_owned_002",
  });
  assert.equal(allOwnedRes.purchased, false);
  assert.equal(allOwnedRes.alreadyOwned, true);
  assert.equal(allOwnedRes.priceCoins, 0);
  assert.equal(allOwnedRes.coins, 695);
});

test("openStoreCrate enforces odds sum, duplicate protection, deterministic replay and full pool guard", async () => {
  const h = funded(5000);
  const cat = await h.call("getStoreCatalog");
  const stadiumCrate = cat.cosmetics.crates.find((c) => c.crateId === "crate_stadium");
  const tierSum = stadiumCrate.tiers.reduce((acc, t) => acc + t.chance, 0);
  assert.ok(Math.abs(tierSum - 1.0) <= 0.01, "tier chance sum ~ 1.0, got " + tierSum);

  // Open crate deterministically and verify replay returns identical reward
  const req1 = "req_crate_stadium_001";
  const open1 = await h.call("openStoreCrate", {
    crateId: "crate_stadium",
    expectedPriceCoins: 250,
    requestId: req1,
  });
  assert.equal(open1.ok, true);
  assert.equal(open1.opened, true);
  assert.equal(open1.replayed, false);
  assert.equal(open1.coins, 4750);
  assert.ok(open1.reward.itemId);

  const replay1 = await h.call("openStoreCrate", {
    crateId: "crate_stadium",
    expectedPriceCoins: 250,
    requestId: req1,
  });
  assert.equal(replay1.opened, false);
  assert.equal(replay1.replayed, true);
  assert.equal(replay1.reward.itemId, open1.reward.itemId);
  assert.equal(replay1.coins, 4750);

  // Duplicate protection across full drain of stadium crate
  const stadiumCfg = cosmetics.config.crates.find((c) => c.crateId === "crate_stadium");
  const drawn = new Set([open1.reward.itemId]);
  for (let i = 2; i <= stadiumCfg.pool.length; i += 1) {
    const res = await h.call("openStoreCrate", {
      crateId: "crate_stadium",
      expectedPriceCoins: 250,
      requestId: "req_crate_drain_" + String(i).padStart(3, "0"),
    });
    assert.equal(res.opened, true);
    assert.equal(drawn.has(res.reward.itemId), false, "must never duplicate " + res.reward.itemId);
    drawn.add(res.reward.itemId);
  }
  assert.equal(drawn.size, stadiumCfg.pool.length);

  // Opening when 100% owned fails without debiting Coins
  const coinsBefore = h.read("economyState/alice/balances/coins");
  await assert.rejects(
      () => h.call("openStoreCrate", {
        crateId: "crate_stadium",
        expectedPriceCoins: 250,
        requestId: "req_crate_full_pool_err",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), coinsBefore);
});

test(
    "equipStoreItem equips owned and starter/none frames, vsCards, stages & victories and rejects unowned",
    async () => {
      const h = funded(500, {
        inventory: {
          frame_bjk_tribun: {itemId: "frame_bjk_tribun", itemType: "frame", quantity: 1},
          vs_bjk_tribun: {itemId: "vs_bjk_tribun", itemType: "vs_card", quantity: 1},
          stage_bjk_tribun: {itemId: "stage_bjk_tribun", itemType: "stage", quantity: 1},
          victory_bjk_tribun: {itemId: "victory_bjk_tribun", itemType: "victory", quantity: 1},
        },
      });

      // Unowned items are rejected with permission-denied
      await assert.rejects(
          () => h.call("equipStoreItem", {itemId: "frame_gs_tribun"}),
          {code: "permission-denied"},
      );
      await assert.rejects(
          () => h.call("equipStoreItem", {itemId: "vs_gs_tribun"}),
          {code: "permission-denied"},
      );
      await assert.rejects(
          () => h.call("equipStoreItem", {itemId: "stage_gs_tribun"}),
          {code: "permission-denied"},
      );
      await assert.rejects(
          () => h.call("equipStoreItem", {itemId: "victory_gs_tribun"}),
          {code: "permission-denied"},
      );

      // Owned frame, vsCard, stage & victory equip cleanly and project to users/
      const eqFrame = await h.call("equipStoreItem", {itemId: "frame_bjk_tribun"});
      assert.deepEqual(eqFrame, {ok: true});
      assert.equal(h.read("users/alice/frameId"), "frame_bjk_tribun");

      const eqVs = await h.call("equipStoreItem", {itemId: "vs_bjk_tribun"});
      assert.deepEqual(eqVs, {ok: true});
      assert.equal(h.read("users/alice/vsCardId"), "vs_bjk_tribun");

      const eqStage = await h.call("equipStoreItem", {itemId: "stage_bjk_tribun"});
      assert.deepEqual(eqStage, {ok: true});
      assert.equal(h.read("users/alice/stageId"), "stage_bjk_tribun");

      const eqVictory = await h.call("equipStoreItem", {itemId: "victory_bjk_tribun"});
      assert.deepEqual(eqVictory, {ok: true});
      assert.equal(h.read("users/alice/victoryId"), "victory_bjk_tribun");

      const eqCatalog = await h.call("getStoreCatalog");
      assert.equal(eqCatalog.selectedFrameId, "frame_bjk_tribun");
      assert.equal(eqCatalog.selectedVsCardId, "vs_bjk_tribun");
      assert.equal(eqCatalog.selectedStageId, "stage_bjk_tribun");
      assert.equal(eqCatalog.selectedVictoryId, "victory_bjk_tribun");

      // Starter and none equip cleanly; *_none clears users/$uid field while catalog resolves to starter
      await h.call("equipStoreItem", {itemId: "frame_none"});
      assert.equal(h.read("users/alice/frameId"), "");

      await h.call("equipStoreItem", {itemId: "vs_none"});
      assert.equal(h.read("users/alice/vsCardId"), "");

      await h.call("equipStoreItem", {itemId: "stage_none"});
      assert.equal(h.read("users/alice/stageId"), "");

      await h.call("equipStoreItem", {itemId: "victory_none"});
      assert.equal(h.read("users/alice/victoryId"), "");

      const noneCatalog = await h.call("getStoreCatalog");
      assert.equal(noneCatalog.selectedFrameId, "frame_stadium_ring");
      assert.equal(noneCatalog.selectedVsCardId, "vs_pitch_default");
      assert.equal(noneCatalog.selectedStageId, "stage_pitch_default");
      assert.equal(noneCatalog.selectedVictoryId, "victory_pitch_default");

      await h.call("equipStoreItem", {itemId: "frame_stadium_ring"});
      assert.equal(h.read("users/alice/frameId"), "frame_stadium_ring");

      await h.call("equipStoreItem", {itemId: "vs_pitch_default"});
      assert.equal(h.read("users/alice/vsCardId"), "vs_pitch_default");

      await h.call("equipStoreItem", {itemId: "stage_pitch_default"});
      assert.equal(h.read("users/alice/stageId"), "stage_pitch_default");

      await h.call("equipStoreItem", {itemId: "victory_pitch_default"});
      assert.equal(h.read("users/alice/victoryId"), "victory_pitch_default");
    },
);

test("equipStoreItem saves, reorders, quick-equips and validates emoteLoadout", async () => {
  const h = funded(5000, {
    inventory: {
      emote_eyvah: {itemId: "emote_eyvah", itemType: "emote", quantity: 1},
      emote_var_inceleme: {itemId: "emote_var_inceleme", itemType: "emote", quantity: 1},
      emote_rahat_ol: {itemId: "emote_rahat_ol", itemType: "emote", quantity: 1},
      emote_sure_bitiyor: {itemId: "emote_sure_bitiyor", itemType: "emote", quantity: 1},
    },
  });

  // Unowned emote loadout rejected
  await assert.rejects(
      () => h.call("equipStoreItem", {emoteLoadout: ["emote_gg", "emote_kartal_pencesi"]}),
      {code: "permission-denied"},
  );

  // Empty loadout rejected
  await assert.rejects(
      () => h.call("equipStoreItem", {emoteLoadout: []}),
      {code: "invalid-argument"},
  );

  // >6 loadout rejected
  await assert.rejects(
      () => h.call("equipStoreItem", {
        emoteLoadout: [
          "emote_gg",
          "emote_hadi",
          "emote_helal",
          "emote_yok_artik",
          "emote_eyvah",
          "emote_var_inceleme",
          "emote_rahat_ol",
        ],
      }),
      {code: "invalid-argument"},
  );

  // Save + reorder 6-slot loadout deduplicated
  const saveRes = await h.call("equipStoreItem", {
    emoteLoadout: [
      "emote_var_inceleme",
      "emote_gg",
      "emote_var_inceleme",
      "emote_helal",
      "emote_eyvah",
    ],
  });
  assert.deepEqual(saveRes.selectedEmotes, [
    "emote_var_inceleme",
    "emote_gg",
    "emote_helal",
    "emote_eyvah",
  ]);
  assert.equal(h.read("users/alice/emoteLoadout"), "emote_var_inceleme,emote_gg,emote_helal,emote_eyvah");

  // Single-item equip appends when <6 and replaces slot 5 when already 6
  const addAlk = await h.call("equipStoreItem", {itemId: "emote_rahat_ol"});
  assert.equal(addAlk.selectedEmotes.length, 5);
  assert.equal(addAlk.selectedEmotes[4], "emote_rahat_ol");

  await h.call("equipStoreItem", {itemId: "emote_yok_artik"});
  const replaceSlot5 = await h.call("equipStoreItem", {itemId: "emote_sure_bitiyor"});
  assert.equal(replaceSlot5.selectedEmotes.length, 6);
  assert.equal(replaceSlot5.selectedEmotes[5], "emote_sure_bitiyor");

  const catAfter = await h.call("getStoreCatalog");
  assert.deepEqual(catAfter.selectedEmotes, replaceSlot5.selectedEmotes);
});

test(
    "database.rules.json defines server-only validation for users/$uid cosmetic fields",
    () => {
      const userRules = databaseRules.rules.users["$uid"];
      assert.ok(userRules.frameId, "users/$uid/frameId rule missing");
      assert.ok(userRules.vsCardId, "users/$uid/vsCardId rule missing");
      assert.ok(userRules.stageId, "users/$uid/stageId rule missing");
      assert.ok(userRules.victoryId, "users/$uid/victoryId rule missing");
      assert.ok(userRules.emoteLoadout, "users/$uid/emoteLoadout rule missing");
      assert.equal(typeof userRules.frameId[".validate"], "string");
      assert.equal(typeof userRules.vsCardId[".validate"], "string");
      assert.equal(typeof userRules.stageId[".validate"], "string");
      assert.equal(typeof userRules.victoryId[".validate"], "string");
      assert.equal(typeof userRules.emoteLoadout[".validate"], "string");
      assert.match(userRules.frameId[".validate"], /newData\.isString\(\)/);
      assert.match(userRules.vsCardId[".validate"], /newData\.isString\(\)/);
      assert.match(userRules.stageId[".validate"], /newData\.isString\(\)/);
      assert.match(userRules.victoryId[".validate"], /newData\.isString\(\)/);
      assert.match(userRules.emoteLoadout[".validate"], /newData\.isString\(\)/);
    },
);

test("purchaseCosmeticItem rejects season_pass exclusives without debiting coins", async () => {
  const h = funded(2000);
  for (const id of ["frame_sezon_elit", "vs_sezon_arena", "stage_sezon_kupa", "emote_sezon_atesi"]) {
    await assert.rejects(
        () => h.call("purchaseCosmeticItem", {
          itemId: id,
          expectedPriceCoins: 0,
          requestId: "req_sp_block_" + id,
        }),
        {code: "failed-precondition"},
    );
  }
  assert.equal(h.read("economyState/alice/balances/coins"), 2000);
});

test("openStoreCrate crate_tactics opens immediately for 180 coins with Meta Boost + support + coins", async () => {
  const h = funded(400);
  const catalog = await h.call("getStoreCatalog");
  const tactics = catalog.cosmetics.crates.find((c) => c.crateId === "crate_tactics");
  assert.ok(tactics, "crate_tactics should exist in store catalog");
  assert.equal(tactics.priceCoins, 180);
  assert.equal(tactics.kind, "tactics");
  assert.equal(tactics.alwaysAvailable, true);

  // Price mismatch rejected without debiting coins.
  await assert.rejects(
      () => h.call("openStoreCrate", {
        crateId: "crate_tactics",
        expectedPriceCoins: 150,
        requestId: "req_tactics_wrong_price_01",
      }),
      {code: "failed-precondition"},
  );
  assert.equal(h.read("economyState/alice/balances/coins"), 400);

  // Valid instant open.
  const open1 = await h.call("openStoreCrate", {
    crateId: "crate_tactics",
    expectedPriceCoins: 180,
    requestId: "req_tactics_open_0001",
  });
  assert.equal(open1.ok, true);
  assert.equal(open1.opened, true);
  assert.equal(open1.replayed, false);
  assert.equal(open1.priceCoins, 180);
  assert.ok(open1.bonusMetaBoost && open1.bonusMetaBoost.granted === true);
  assert.ok(open1.supportReward && open1.supportReward.itemId);
  assert.ok(open1.bonusCoins >= 25 && open1.bonusCoins <= 50);
  const expectedBal = 400 - 180 + open1.bonusCoins + (open1.bonusMetaBoost.convertedCoins || 0) +
    (open1.supportReward.overflowCoins || 0);
  assert.equal(open1.coins, expectedBal);
  assert.equal(h.read("economyState/alice/balances/coins"), expectedBal);

  // Replay is idempotent.
  const replay = await h.call("openStoreCrate", {
    crateId: "crate_tactics",
    expectedPriceCoins: 180,
    requestId: "req_tactics_open_0001",
  });
  assert.equal(replay.replayed, true);
  assert.equal(replay.opened, false);
  assert.equal(h.read("economyState/alice/balances/coins"), expectedBal);
});

test("crate_tactics odds match TACTICS_CRATE_POOL_WEIGHTS and sum to 100%", () => {
  const MB = require("../meta_boosts");
  const odds = cosmetics.crateOdds({inventory: {}}, "crate_tactics");
  assert.ok(odds);
  assert.equal(odds.kind, "tactics");

  const expected = {};
  let totalWeight = 0;
  for (const entry of MB.TACTICS_CRATE_POOL_WEIGHTS) {
    const rarity = MB.BY_ID[entry.id].rarity;
    if (!expected[rarity]) expected[rarity] = {count: 0, weight: 0};
    expected[rarity].count += 1;
    expected[rarity].weight += entry.weight;
    totalWeight += entry.weight;
  }

  const chanceSum = odds.tiers.reduce((sum, t) => sum + t.chance, 0);
  assert.ok(Math.abs(chanceSum - 1) < 1e-6, `expected sum 1, got ${chanceSum}`);
  assert.equal(odds.tiers.length, Object.keys(expected).length);
  for (const tier of odds.tiers) {
    assert.equal(tier.count, expected[tier.rarity].count, tier.rarity);
    const expectedChance = Math.round((expected[tier.rarity].weight / totalWeight) * 10000) / 10000;
    assert.equal(tier.chance, expectedChance, tier.rarity);
  }
  assert.deepEqual(
      odds.tiers.map((t) => [t.rarity, t.chance]),
      [["common", 0.14], ["rare", 0.5], ["epic", 0.28], ["legendary", 0.08]],
  );
});

test("openStoreCrate crate_tactics returns v2 hint id and Turkish title on hintsVersion 2 wallets", async () => {
  const hints = require("../hints");
  const h = funded(400, {hintsVersion: 2});
  const res = await h.call("openStoreCrate", {
    crateId: "crate_tactics",
    expectedPriceCoins: 180,
    requestId: "req_tactics_v2_0001",
  });
  assert.equal(res.opened, true);
  assert.ok(res.supportReward.itemId.startsWith("hint_"), res.supportReward.itemId);
  const typeId = res.supportReward.itemId.slice(5);
  assert.equal(res.supportReward.title, hints.TYPES[typeId].title);
});
