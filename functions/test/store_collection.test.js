"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {harness} = require("./support/economy_harness");
const {catalog} = require("../store_collection");
const funded = (coins = 1000) => harness({economyState: {alice: {balances: {coins}}}});
const buy = (h, id = "boost_first_letter_3", requestId = "request_1234567890", price = 65) =>
  h.call("purchaseEconomyOffer", {offerId: id, requestId, expectedPriceCoins: price});
const use = (h, roundId = "round_1234567890_ab", modeId = "futbol_lingo") =>
  h.call("consumeStoreBoost", {itemId: "boost_first_letter", roundId, modeId});

test("catalog exposes server prices, solo modes and unique stable item definitions", async () => {
  const c = await funded().call("getStoreCatalog");
  // The four early avatars now live in the store catalog (no second copy from the economy config).
  assert.equal(c.offers.length, catalog.offers.filter((o) => o.enabled).length);
  assert.equal(new Set(c.offers.map((o) => o.offerId)).size, c.offers.length);
  assert.equal(catalog.offers.filter((o) => o.itemType === "kit").length, 24);
  assert.equal(catalog.offers.filter((o) => o.itemType === "avatar").length, 166);
  assert.equal(catalog.offers.filter((o) => o.itemType === "avatar" && o.enabled).length, 164);
  assert.deepEqual(["avatar_speedster_bolt", "avatar_tactician_board", "avatar_night_owl", "avatar_champion_cup"]
      .map((id) => c.offers.find((o) => o.offerId === id).priceCoins), [300, 300, 450, 450]);
  // Two tiers only: every sold avatar is 300 or 450.
  assert.ok(catalog.offers.filter((o) => o.itemType === "avatar" && o.enabled)
      .every((o) => [300, 450].includes(o.priceCoins)));
  for (const o of catalog.offers) {
    assert.ok(Number.isSafeInteger(o.priceCoins) && o.priceCoins > 0);
    if (o.itemType === "boost") assert.deepEqual(o.modes, ["futbol_lingo", "mystery_player", "transfer_detective"]);
  }
});
test("duplicate concurrent purchase charges and grants exactly once, independent orders add stock", async () => {
  const h = funded();
  await Promise.all([buy(h), buy(h)]);
  assert.equal(h.read("economyState/alice/balances/coins"), 935);
  assert.equal(h.read("economyState/alice/inventory/boost_first_letter/quantity"), 3);
  await buy(h, undefined, "another_request_123456");
  assert.equal(h.read("economyState/alice/balances/coins"), 870);
  assert.equal(h.read("economyState/alice/inventory/boost_first_letter/quantity"), 6);
});
test("projection failure retries repair receipt without a second debit", async () => {
  const h = funded();
  h.failNext("");
  await assert.rejects(buy(h));
  const result = await buy(h);
  assert.equal(result.replayed, true);
  assert.equal(h.read("walletBalances/alice/coins"), 935);
  assert.equal(h.read("inventory/alice/boost_first_letter/quantity"), 3);
});
test("quotes, insufficient balances, stock limits and reused keys cannot overcharge", async () => {
  const poor = funded(24);
  await assert.rejects(buy(poor), {code: "failed-precondition"});
  assert.equal(poor.read("economyState/alice/balances/coins"), 24);
  const h = funded();
  await assert.rejects(buy(h, undefined, undefined, 1), {code: "failed-precondition"});
  await buy(h);
  // The same request id cannot buy a different offer.
  await assert.rejects(buy(h, "boost_first_letter_1", undefined, 25), {code: "invalid-argument"});
  assert.equal(h.read("economyState/alice/balances/coins"), 935);
  h.seed("economyState/alice/inventory/boost_first_letter/quantity", 99);
  await assert.rejects(buy(h, undefined, "new_request_123456789"), {code: "resource-exhausted"});
});
test("one-time cosmetics cannot be double charged and equip requires canonical ownership", async () => {
  const h = funded();
  await assert.rejects(h.call("equipStoreItem", {itemId: "kit_midnight"}), {code: "permission-denied"});
  await Promise.all([
    buy(h, "kit_midnight", "kit_request_123456", 250),
    buy(h, "kit_midnight", "kit_request_987654", 250),
  ]);
  assert.equal(h.read("economyState/alice/balances/coins"), 750);
  await h.call("equipStoreItem", {itemId: "kit_midnight"});
  assert.equal(h.read("users/alice/kitId"), "kit_midnight");
  await h.call("equipStoreItem", {itemId: "kit_none"});
  assert.equal(h.read("users/alice/kitId"), "");
  const avatar = catalog.offers.find((o) => o.itemType === "avatar");
  await buy(h, avatar.offerId, "avatar_request_123456", avatar.priceCoins);
  await h.call("equipStoreItem", {itemId: avatar.itemId});
  assert.equal(h.read("users/alice/avatarId"), avatar.itemId);
  assert.equal(h.read("users/alice/ownedAvatars/" + avatar.itemId), true);
});
test("consumption is idempotent per round, cannot go negative or target ranked modes", async () => {
  const h = funded();
  await buy(h);
  await Promise.all([use(h), use(h)]);
  assert.equal(h.read("economyState/alice/inventory/boost_first_letter/quantity"), 2);
  await assert.rejects(use(h, undefined, "ranked"), {code: "invalid-argument"});
  await use(h, "round_222222222222");
  await use(h, "round_333333333333");
  await assert.rejects(use(h, "round_444444444444"), {code: "failed-precondition"});
  await use(h);
  assert.equal(h.read("economyState/alice/inventory/boost_first_letter/quantity"), 0);
});
test("failed consume projection can replay safely after other economy transactions", async () => {
  const h = funded();
  await buy(h);
  h.failNext("");
  await assert.rejects(use(h));
  await buy(h, "kit_midnight", "kit_request_123456", 250);
  await use(h);
  assert.equal(h.read("inventory/alice/boost_first_letter/quantity"), 2);
});
test("all store mutations require an authenticated linked account", async () => {
  const h = funded();
  for (const name of ["consumeStoreBoost", "equipStoreItem", "purchaseEconomyOffer"]) {
    await assert.rejects(h.call(name, {}, null), {code: "unauthenticated"});
    await assert.rejects(h.call(name, {}, {uid: "alice", token: {firebase: {sign_in_provider: "anonymous"}}}));
  }
});

test("new portrait avatars can be bought and equipped exactly once", async () => {
  const added = catalog.offers.filter((o) => o.itemType === "avatar" && o.sortOrder >= 140 && o.enabled);
  assert.equal(added.length, 130);
  for (const offer of added) {
    const h = funded(1000);
    await assert.rejects(h.call("equipStoreItem", {itemId: offer.itemId}), {code: "permission-denied"});
    await buy(h, offer.offerId, "new_avatar_request_1", offer.priceCoins);
    await buy(h, offer.offerId, "new_avatar_request_2", offer.priceCoins);
    await h.call("equipStoreItem", {itemId: offer.itemId});
    assert.equal(h.read("economyState/alice/balances/coins"), 1000 - offer.priceCoins);
    assert.equal(h.read("users/alice/avatarId"), offer.itemId);
  }
});


test("retired portrait offers disappear and cannot debit the wallet", async () => {
  const h = funded();
  const c = await h.call("getStoreCatalog");
  assert.equal(c.catalogVersion, 10);
  for (const id of ["anthony_nwakaeme", "marek_hamsik"]) {
    assert.ok(!c.offers.some((o) => o.offerId === "avatar_" + id));
    await assert.rejects(buy(h, "avatar_" + id, "retired_request_123", 300), {code: "not-found"});
  }
  assert.equal(h.read("economyState/alice/balances/coins"), 1000);
});
test("letter packs: sold only outside typed supports; typed accounts get stock converted on open", async () => {
  // Classic account (no typed supports): letter packs are on sale and work in the classic modes.
  const classic = funded();
  const c = await classic.call("getStoreCatalog");
  const items = new Set(c.offers.map((o) => o.itemId));
  for (const id of ["boost_first_letter", "boost_last_letter", "boost_anagram"]) assert.ok(items.has(id), id);
  await buy(classic, "boost_anagram_1", "anagram_request_12345", 60);
  assert.equal(classic.read("economyState/alice/inventory/boost_anagram/quantity"), 1);
  assert.equal(c.legacyConverted, null);
  // Typed account: no letter packs, purchase refused, leftover stock converted once on store open.
  const typed = harness({runtimeConfig: {boosts: {enabled: true, betaUids: {alice: true}, readyModes: {career: true}}},
    economyState: {alice: {balances: {coins: 1000}, inventory: {
      boost_last_letter: {itemId: "boost_last_letter", itemType: "boost", quantity: 2},
      boost_anagram: {itemId: "boost_anagram", itemType: "boost", quantity: 1}}}}});
  const open = await typed.call("getStoreCatalog");
  assert.ok(!open.offers.some((o) => ["boost_last_letter", "boost_anagram"].includes(o.itemId)));
  assert.deepEqual({...open.legacyConverted}, {boost_basic: 2, boost_strong: 1});
  assert.equal(open.inventory.boost_strong.quantity, 1);
  assert.equal((await typed.call("getStoreCatalog")).legacyConverted, null);
  await assert.rejects(buy(typed, "boost_anagram_1", "anagram_request_67890", 60), {code: "failed-precondition"});
  assert.equal(typed.read("economyState/alice/balances/coins"), 1000);
});
test("legacy letter stock converts by price: Son harf to Temel, Harf karışımı to Güçlü, once", async () => {
  const h = funded();
  h.seed("economyState/alice/inventory/boost_last_letter", {itemId: "boost_last_letter", itemType: "boost",
    quantity: 2});
  h.seed("economyState/alice/inventory/boost_anagram", {itemId: "boost_anagram", itemType: "boost", quantity: 3});
  h.seed("economyState/alice/inventory/boost_basic", {itemId: "boost_basic", itemType: "boost", quantity: 4});
  const r = await h.call("convertLegacyBoosts", {});
  assert.equal(r.added, 5);
  assert.deepEqual({...r.gained}, {boost_basic: 2, boost_strong: 3});
  assert.deepEqual({...r.inventory}, {boost_basic: 6, boost_strong: 3, boost_last_letter: 0, boost_anagram: 0});
  const again = await h.call("convertLegacyBoosts", {});
  assert.equal(again.added, 0); assert.equal(h.read("economyState/alice/inventory/boost_strong/quantity"), 3);
  assert.equal(h.read("economyState/alice/balances/coins"), 1000);
  // Near the 99 cap only what fits converts; the rest stays as it was.
  const full = funded();
  full.seed("economyState/alice/inventory/boost_basic", {itemId: "boost_basic", itemType: "boost", quantity: 98});
  full.seed("economyState/alice/inventory/boost_strong", {itemId: "boost_strong", itemType: "boost", quantity: 99});
  full.seed("economyState/alice/inventory/boost_anagram", {itemId: "boost_anagram", itemType: "boost", quantity: 2});
  full.seed("economyState/alice/inventory/boost_last_letter", {itemId: "boost_last_letter", itemType: "boost",
    quantity: 3});
  const capped = await full.call("convertLegacyBoosts", {});
  assert.deepEqual({...capped.inventory},
      {boost_basic: 99, boost_strong: 99, boost_last_letter: 2, boost_anagram: 2});
});
test("İlk Harf with typed supports: listed only for the games that take it, refused when none is open", async () => {
  const typed = (readyModes) => harness({runtimeConfig: {boosts: {enabled: true, betaUids: {alice: true}, readyModes}},
    economyState: {alice: {balances: {coins: 1000}}}});
  const none = typed({mystery: true, mastermind: true});
  assert.ok(!(await none.call("getStoreCatalog")).offers.some((o) => o.itemId === "boost_first_letter"));
  await assert.rejects(buy(none, "boost_first_letter_1", "first_request_1234567", 25), {code: "failed-precondition"});
  assert.equal(none.read("economyState/alice/balances/coins"), 1000);
  const open = typed({mystery: true, transfer: true, daily_anagram: true});
  const offer = (await open.call("getStoreCatalog")).offers.find((o) => o.offerId === "boost_first_letter_1");
  assert.deepEqual([...offer.modes], ["transfer", "daily_anagram"]);
  await buy(open, "boost_first_letter_1", "first_request_7654321", 25);
  assert.equal(open.read("economyState/alice/inventory/boost_first_letter/quantity"), 1);
});

test("equip rejects quantity 0 and supports atomic multi-item itemIds batch", async () => {
  const h = harness({
    users: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "starter_ball",
        elo: 1200,
      },
    },
    usernames: {kaptanalice: "alice"},
    globalLeaderboard: {
      alice: {
        displayName: "KaptanAlice",
        normalizedName: "kaptanalice",
        avatarId: "starter_ball",
        elo: 1200,
        wins: 1,
        losses: 0,
        draws: 0,
        played: 1,
        serverValidated: true,
        validationVersion: 1,
      },
    },
    economyState: {
      alice: {
        balances: {coins: 1000},
        inventory: {
          frame_gs_tribun: {itemId: "frame_gs_tribun", itemType: "frame", quantity: 1},
          kit_galatasaray: {itemId: "kit_galatasaray", itemType: "kit", quantity: 1},
          vs_gs_tribun: {itemId: "vs_gs_tribun", itemType: "vs_card", quantity: 1},
          stage_zero: {itemId: "stage_zero", itemType: "stage", quantity: 0},
        },
      },
    },
  });

  // Single-item equip rejects quantity: 0
  await assert.rejects(
      () => h.call("equipStoreItem", {itemId: "stage_zero"}),
      {code: "permission-denied"},
  );

  // Batch equip rejects atomically if any item is unowned or quantity: 0 (no partial writes)
  await assert.rejects(
      () => h.call("equipStoreItem", {itemIds: ["frame_gs_tribun", "stage_zero"]}),
      {code: "permission-denied"},
  );
  assert.equal(h.read("users/alice/frameId"), null);
  assert.equal(h.read("users/alice/kitId"), null);

  await assert.rejects(
      () => h.call("equipStoreItem", {itemIds: ["frame_gs_tribun", "kit_unowned"]}),
      {code: "permission-denied"},
  );
  assert.equal(h.read("users/alice/frameId"), null);

  // Valid atomic multi-item equip updates users, publicProfiles and globalLeaderboard in one call
  const eq = await h.call("equipStoreItem", {
    itemIds: ["frame_gs_tribun", "kit_galatasaray", "vs_gs_tribun"],
  });
  assert.equal(eq.ok, true);
  assert.equal(h.read("users/alice/frameId"), "frame_gs_tribun");
  assert.equal(h.read("users/alice/kitId"), "kit_galatasaray");
  assert.equal(h.read("users/alice/vsCardId"), "vs_gs_tribun");
  assert.equal(h.read("publicProfiles/alice/frameId"), "frame_gs_tribun");
  assert.equal(h.read("publicProfiles/alice/kitId"), "kit_galatasaray");
  assert.equal(h.read("globalLeaderboard/alice/frameId"), "frame_gs_tribun");
  assert.equal(h.read("globalLeaderboard/alice/kitId"), "kit_galatasaray");
});
