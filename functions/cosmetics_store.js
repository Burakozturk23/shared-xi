"use strict";

const crypto = require("node:crypto");
const config = require("./config/cosmetics_v1.json");
const storeCatalog = require("./config/store_collection.json");

const IST_OFFSET_MS = 3 * 3600000;
const DAY_MS = 86400000;

const FRAMES = Object.freeze(config.frames.map((f) => Object.freeze(f)));
const VS_CARDS = Object.freeze(config.vsCards.map((c) => Object.freeze(c)));
const STAGES = Object.freeze((config.stages || []).map((s) => Object.freeze(s)));
const VICTORIES = Object.freeze((config.victories || []).map((v) => Object.freeze(v)));
const EMOTES = Object.freeze((config.emotes || []).map((e) => Object.freeze(e)));
const BUNDLES = Object.freeze(config.bundles.map((b) => Object.freeze(b)));
const CRATES = Object.freeze(config.crates.map((c) => Object.freeze(c)));

const FRAME_BY_ID = Object.fromEntries(FRAMES.map((f) => [f.itemId, f]));
const VS_BY_ID = Object.fromEntries(VS_CARDS.map((c) => [c.itemId, c]));
const STAGE_BY_ID = Object.fromEntries(STAGES.map((s) => [s.itemId, s]));
const VICTORY_BY_ID = Object.fromEntries(VICTORIES.map((v) => [v.itemId, v]));
const EMOTE_BY_ID = Object.fromEntries(EMOTES.map((e) => [e.itemId, e]));
const BUNDLE_BY_ID = Object.fromEntries(BUNDLES.map((b) => [b.bundleId, b]));
const CRATE_BY_ID = Object.fromEntries(CRATES.map((c) => [c.crateId, c]));

const ENABLED_OFFERS = storeCatalog.offers.filter((o) => o.enabled === true);
const AVATAR_LIST = Object.freeze(
    ENABLED_OFFERS.filter((o) => o.itemType === "avatar").map((o) => Object.freeze({
      itemId: o.itemId,
      offerId: o.offerId,
      itemType: "avatar",
      title: o.title,
      subtitle: o.subtitle || "",
      priceCoins: o.priceCoins,
      rarity: avatarRarity(o.priceCoins),
    })),
);
const KIT_LIST = Object.freeze(
    ENABLED_OFFERS.filter((o) => o.itemType === "kit").map((o) => Object.freeze({
      itemId: o.itemId,
      offerId: o.offerId,
      itemType: "kit",
      title: o.title,
      subtitle: o.subtitle || "",
      priceCoins: o.priceCoins,
      rarity: kitRarity(o.priceCoins),
    })),
);

const AVATAR_BY_ID = Object.fromEntries(AVATAR_LIST.map((a) => [a.itemId, a]));
const KIT_BY_ID = Object.fromEntries(KIT_LIST.map((k) => [k.itemId, k]));
const SHOP_FRAMES = Object.freeze(
    FRAMES.filter((f) => !f.starter && f.priceCoins > 0 && f.unlockSource !== "season_pass"),
);
const SHOP_VS_CARDS = Object.freeze(
    VS_CARDS.filter((c) => !c.starter && c.priceCoins > 0 && c.unlockSource !== "season_pass"),
);

const ALL_CONFIG_COSMETICS = [
  ...FRAMES,
  ...VS_CARDS,
  ...STAGES,
  ...VICTORIES,
  ...EMOTES,
];
const SEASON_COSMETIC_ITEMS = Object.freeze(
    ALL_CONFIG_COSMETICS
        .filter((item) => item.unlockSource === "season_pass")
        .map((item) => Object.freeze({
          itemId: item.itemId,
          itemType: item.itemType,
          title: item.title,
          subtitle: item.subtitle || "",
          rarity: item.rarity,
          seasonStep: item.seasonStep,
          seasonLane: item.seasonLane,
        })),
);
const SEASON_COSMETIC_BY_SLOT = Object.fromEntries(
    SEASON_COSMETIC_ITEMS.map((item) => [`${item.seasonStep}__${item.seasonLane}`, item]),
);
function seasonCosmeticFor(step, lane) {
  return SEASON_COSMETIC_BY_SLOT[`${step}__${lane}`] || null;
}

const STARTER_FRAME = FRAMES.find((f) => f.starter) || FRAMES[0];
const STARTER_VS = VS_CARDS.find((c) => c.starter) || VS_CARDS[0];
const STARTER_STAGE = STAGES.find((s) => s.starter) || STAGES[0];
const STARTER_VICTORY = VICTORIES.find((v) => v.starter) || VICTORIES[0];
const MAX_EMOTE_LOADOUT = 6;
const STARTER_EMOTE_IDS = Object.freeze(EMOTES.filter((e) => e.starter).map((e) => e.itemId));
const STARTER_EMOTE_SET = new Set(STARTER_EMOTE_IDS);
const starterFrameId = STARTER_FRAME ? STARTER_FRAME.itemId : "frame_stadium_ring";
const starterVsCardId = STARTER_VS ? STARTER_VS.itemId : "vs_pitch_default";
const starterStageId = STARTER_STAGE ? STARTER_STAGE.itemId : "stage_pitch_default";
const starterVictoryId = STARTER_VICTORY ? STARTER_VICTORY.itemId : "victory_pitch_default";

function avatarRarity(priceCoins) {
  if (priceCoins >= 450) return "legendary";
  if (priceCoins >= 250) return "epic";
  if (priceCoins >= 150) return "rare";
  return "standard";
}

function kitRarity(priceCoins) {
  if (priceCoins >= 350) return "legendary";
  if (priceCoins >= 200) return "epic";
  if (priceCoins >= 100) return "rare";
  return "standard";
}

function isValidFrameId(id) {
  return typeof id === "string" && Object.prototype.hasOwnProperty.call(FRAME_BY_ID, id);
}

function isValidVsCardId(id) {
  return typeof id === "string" && Object.prototype.hasOwnProperty.call(VS_BY_ID, id);
}

function isValidStageId(id) {
  return typeof id === "string" && Object.prototype.hasOwnProperty.call(STAGE_BY_ID, id);
}

function isValidVictoryId(id) {
  return typeof id === "string" && Object.prototype.hasOwnProperty.call(VICTORY_BY_ID, id);
}

function isValidEmoteId(id) {
  return typeof id === "string" && Object.prototype.hasOwnProperty.call(EMOTE_BY_ID, id);
}

function isStarterEmoteId(id) {
  return typeof id === "string" && STARTER_EMOTE_SET.has(id);
}

function resolveAnyItem(itemId) {
  return (
    FRAME_BY_ID[itemId] ||
    VS_BY_ID[itemId] ||
    STAGE_BY_ID[itemId] ||
    VICTORY_BY_ID[itemId] ||
    EMOTE_BY_ID[itemId] ||
    KIT_BY_ID[itemId] ||
    AVATAR_BY_ID[itemId] ||
    null
  );
}

function resolveTypedItem(itemType, itemId) {
  if (itemType === "frame") return FRAME_BY_ID[itemId] || null;
  if (itemType === "vs_card") return VS_BY_ID[itemId] || null;
  if (itemType === "stage") return STAGE_BY_ID[itemId] || null;
  if (itemType === "victory") return VICTORY_BY_ID[itemId] || null;
  if (itemType === "emote") return EMOTE_BY_ID[itemId] || null;
  if (itemType === "kit") return KIT_BY_ID[itemId] || null;
  if (itemType === "avatar") return AVATAR_BY_ID[itemId] || null;
  return null;
}

function normalizeEmoteLoadout(raw, state = null) {
  if (raw === undefined || raw === null) {
    return [...STARTER_EMOTE_IDS];
  }
  const source = Array.isArray(raw)
    ? raw
    : typeof raw === "string"
    ? (raw.trim() === "" ? [] : raw.split(","))
    : null;
  if (!source) return [...STARTER_EMOTE_IDS];
  const out = [];
  const seen = new Set();
  for (const entry of source) {
    const id = typeof entry === "string" ? entry.trim() : "";
    if (!id || seen.has(id) || !isValidEmoteId(id)) continue;
    if (state && !isOwned(state, id)) continue;
    seen.add(id);
    out.push(id);
    if (out.length >= MAX_EMOTE_LOADOUT) break;
  }
  return out;
}

function istanbulDayInfo(ms) {
  const shifted = new Date(ms + IST_OFFSET_MS);
  const dayKey = shifted.toISOString().slice(0, 10);
  const nextMidnightShifted = Date.UTC(
      shifted.getUTCFullYear(),
      shifted.getUTCMonth(),
      shifted.getUTCDate() + 1,
  );
  return {dayKey, resetsAtMs: nextMidnightShifted - IST_OFFSET_MS};
}

function istanbulWeekInfo(ms) {
  const shifted = new Date(ms + IST_OFFSET_MS);
  const utcDay = shifted.getUTCDay();
  const diffToMon = (utcDay + 6) % 7;
  const mondayShifted = Date.UTC(
      shifted.getUTCFullYear(),
      shifted.getUTCMonth(),
      shifted.getUTCDate() - diffToMon,
  );
  const weekKey = new Date(mondayShifted).toISOString().slice(0, 10);
  return {weekKey, resetsAtMs: mondayShifted + 7 * DAY_MS - IST_OFFSET_MS};
}

function deterministicInt(seed) {
  const hex = crypto.createHash("sha256").update(seed).digest("hex").slice(0, 12);
  return parseInt(hex, 16);
}

function rollFloat(uid, seed) {
  const hex = crypto.createHash("sha256").update(uid + "|" + seed).digest("hex").slice(0, 13);
  return parseInt(hex, 16) / 2 ** 52;
}

function featuredBundleFor(ms) {
  const {weekKey, resetsAtMs} = istanbulWeekInfo(ms);
  const idx = deterministicInt("weekly_bundle|" + weekKey) % BUNDLES.length;
  return {bundleId: BUNDLES[idx].bundleId, weekKey, resetsAtMs};
}

function dailyDealsFor(ms) {
  const {dayKey, resetsAtMs} = istanbulDayInfo(ms);
  const pickAv = AVATAR_LIST[deterministicInt("daily_av|" + dayKey) % AVATAR_LIST.length];
  const pickFrame = SHOP_FRAMES[deterministicInt("daily_fr|" + dayKey) % SHOP_FRAMES.length];
  const pickVs = SHOP_VS_CARDS[deterministicInt("daily_vs|" + dayKey) % SHOP_VS_CARDS.length];
  const pickKit = KIT_LIST[deterministicInt("daily_kit|" + dayKey) % KIT_LIST.length];
  const discountSlot = deterministicInt("daily_disc|" + dayKey) % 4;
  const rows = [pickAv, pickFrame, pickVs, pickKit].map((item, slot) => {
    const discountPct = slot === discountSlot ? 25 : 0;
    const priceCoins = discountPct > 0
      ? Math.round((item.priceCoins * (100 - discountPct)) / 100)
      : item.priceCoins;
    return {
      slot,
      itemType: item.itemType,
      itemId: item.itemId,
      offerId: item.offerId || item.itemId,
      title: item.title,
      subtitle: item.subtitle || "",
      rarity: item.rarity,
      originalPriceCoins: item.priceCoins,
      priceCoins,
      discountPct,
    };
  });
  return {dayKey, resetsAtMs, items: rows};
}

function isOwned(state, itemId) {
  if (
    itemId === starterFrameId ||
    itemId === starterVsCardId ||
    itemId === starterStageId ||
    itemId === starterVictoryId ||
    isStarterEmoteId(itemId)
  ) {
    return true;
  }
  return (state?.inventory?.[itemId]?.quantity || 0) > 0;
}

function bundleQuote(state, bundleId) {
  const bundle = BUNDLE_BY_ID[bundleId];
  if (!bundle) return null;
  let totalPriceCoins = 0;
  let remainingPriceCoins = 0;
  const ownedItemIds = [];
  const missingItems = [];
  const resolvedItems = [];
  for (const ref of bundle.items) {
    const item = resolveTypedItem(ref.itemType, ref.itemId);
    if (!item) continue;
    const owned = isOwned(state, item.itemId);
    totalPriceCoins += item.priceCoins;
    if (owned) {
      ownedItemIds.push(item.itemId);
    } else {
      remainingPriceCoins += item.priceCoins;
      missingItems.push(item);
    }
    resolvedItems.push({
      itemType: item.itemType,
      itemId: item.itemId,
      title: item.title,
      rarity: item.rarity,
      priceCoins: item.priceCoins,
      owned,
    });
  }
  const finalPriceCoins = Math.round((remainingPriceCoins * (100 - bundle.discountPct)) / 100);
  return {
    bundleId: bundle.bundleId,
    title: bundle.title,
    subtitle: bundle.subtitle,
    category: bundle.category,
    categoryLabel: bundle.categoryLabel,
    rarity: bundle.rarity,
    discountPct: bundle.discountPct,
    items: resolvedItems,
    ownedItemIds,
    missingItems,
    totalPriceCoins,
    remainingPriceCoins,
    finalPriceCoins,
    allOwned: missingItems.length === 0,
  };
}

function unownedCrateItems(state, crate) {
  const rows = [];
  for (const id of crate.pool) {
    if (isOwned(state, id)) continue;
    const item = resolveAnyItem(id);
    if (!item) continue;
    rows.push(item);
  }
  return rows;
}

function resolveSupportTitle(itemId, boostsCfg) {
  if (typeof itemId === "string" && itemId.startsWith("hint_")) {
    const hintType = require("./hints").TYPES[itemId.slice(5)];
    if (hintType?.title) return hintType.title;
  }
  return boostsCfg.products?.[itemId]?.title || itemId;
}

function crateOdds(state, crateId) {
  const crate = CRATE_BY_ID[crateId];
  if (!crate) return null;
  if (crate.kind === "tactics") {
    const MB = require("./meta_boosts");
    const byRarity = {};
    let weightSum = 0;
    for (const entry of MB.TACTICS_CRATE_POOL_WEIGHTS || []) {
      const weight = Number(entry?.weight);
      if (!(weight > 0)) continue;
      const def = MB.BY_ID[entry.id];
      const rarity = def?.rarity;
      if (!rarity) continue;
      if (!byRarity[rarity]) byRarity[rarity] = {count: 0, weight: 0};
      byRarity[rarity].count += 1;
      byRarity[rarity].weight += weight;
      weightSum += weight;
    }
    const order = ["common", "rare", "epic", "legendary"];
    const orderedRarities = [
      ...order.filter((tier) => byRarity[tier]),
      ...Object.keys(byRarity).filter((tier) => !order.includes(tier)),
    ];
    const tiers = orderedRarities.map((tier) => ({
      rarity: tier,
      count: byRarity[tier].count,
      chance: weightSum > 0 ? Math.round((byRarity[tier].weight / weightSum) * 10000) / 10000 : 0,
    }));
    return {
      crateId: crate.crateId,
      title: crate.title,
      subtitle: crate.subtitle,
      rarity: crate.rarity,
      priceCoins: crate.priceCoins,
      kind: "tactics",
      alwaysAvailable: true,
      unownedCount: 1,
      tiers,
    };
  }
  const unowned = unownedCrateItems(state, crate);
  const byTier = {};
  for (const item of unowned) {
    if (!byTier[item.rarity]) byTier[item.rarity] = [];
    byTier[item.rarity].push(item);
  }
  let weightSum = 0;
  const activeTiers = [];
  for (const [tier, weight] of Object.entries(crate.tierWeights || {})) {
    if (byTier[tier]?.length && weight > 0) {
      weightSum += weight;
      activeTiers.push({tier, weight, count: byTier[tier].length});
    }
  }
  const tiers = activeTiers.map((t) => ({
    rarity: t.tier,
    count: t.count,
    chance: weightSum > 0 ? Math.round((t.weight / weightSum) * 10000) / 10000 : 0,
  }));
  return {
    crateId: crate.crateId,
    title: crate.title,
    subtitle: crate.subtitle,
    rarity: crate.rarity,
    priceCoins: crate.priceCoins,
    kind: "cosmetic",
    alwaysAvailable: false,
    unownedCount: unowned.length,
    tiers,
  };
}

function catalogFor(state, ms = Date.now()) {
  const featuredBundle = featuredBundleFor(ms);
  const dailyDeals = dailyDealsFor(ms);
  const bundles = BUNDLES.map((b) => {
    const q = bundleQuote(state, b.bundleId);
    return {
      bundleId: q.bundleId,
      title: q.title,
      subtitle: q.subtitle,
      category: q.category,
      categoryLabel: q.categoryLabel,
      rarity: q.rarity,
      discountPct: q.discountPct,
      items: q.items,
      ownedItemIds: q.ownedItemIds,
      totalPriceCoins: q.totalPriceCoins,
      remainingPriceCoins: q.remainingPriceCoins,
      finalPriceCoins: q.finalPriceCoins,
      allOwned: q.allOwned,
    };
  });
  const crates = CRATES.map((c) => crateOdds(state, c.crateId));
  return {
    version: config.version,
    serverNowMs: ms,
    frames: FRAMES,
    vsCards: VS_CARDS,
    stages: STAGES,
    victories: VICTORIES,
    emotes: EMOTES,
    featuredBundle,
    dailyDeals,
    bundles,
    crates,
  };
}

function drawUnownedCrateCosmetic(state, poolCrateId, uid, seedKey) {
  const crate = CRATE_BY_ID[poolCrateId];
  if (!crate || crate.kind === "tactics") return null;
  const unowned = unownedCrateItems(state, crate);
  if (!unowned.length) return null;
  const byTier = {};
  for (const it of unowned) {
    if (!byTier[it.rarity]) byTier[it.rarity] = [];
    byTier[it.rarity].push(it);
  }
  const activeTiers = [];
  let totalWeight = 0;
  for (const [tier, weight] of Object.entries(crate.tierWeights || {})) {
    if (byTier[tier]?.length && weight > 0) {
      totalWeight += weight;
      activeTiers.push({tier, weight});
    }
  }
  let chosenTier = unowned[0].rarity;
  if (activeTiers.length && totalWeight > 0) {
    let cursor = rollFloat(uid, seedKey + "|tier") * totalWeight;
    chosenTier = activeTiers[activeTiers.length - 1].tier;
    for (const t of activeTiers) {
      if ((cursor -= t.weight) < 0) {
        chosenTier = t.tier;
        break;
      }
    }
  }
  const tierPool = byTier[chosenTier]?.length ? byTier[chosenTier] : unowned;
  const pickIdx = Math.floor(rollFloat(uid, seedKey + "|item") * tierPool.length);
  return tierPool[Math.min(pickIdx, tierPool.length - 1)];
}

function validKey(key) {
  return typeof key === "string" && /^[a-zA-Z0-9_-]{16,80}$/.test(key);
}

function createCosmeticsStore({db, normalize, project, HttpsError, hintsLive = null, now = Date.now}) {
  function error(code, message) {
    throw new HttpsError(code, message);
  }

  async function purchaseCosmetic(uid, data) {
    const itemId = String(data.itemId || "").trim();
    if (!validKey(data.requestId)) error("invalid-argument", "A stable request ID is required.");
    if (!Number.isSafeInteger(data.expectedPriceCoins)) error("invalid-argument", "A price quote is required.");

    const stamp = now();
    const deals = dailyDealsFor(stamp);
    const deal = deals.items.find((d) => d.itemId === itemId);
    const item = resolveAnyItem(itemId);
    if (!item || item.starter) error("not-found", "Öğe bulunamadı.");
    if (item.unlockSource === "season_pass") {
      error("failed-precondition", "Bu kozmetik yalnızca Sezon Rotası'ndan açılır.");
    }
    if (item.priceCoins <= 0) error("not-found", "Öğe bulunamadı.");

    const price = deal ? deal.priceCoins : item.priceCoins;
    const key = "cosmetic__" + data.requestId;
    const nonce = crypto.randomUUID();

    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalize(raw);
      if (state.purchases[key]) return state;
      if (isOwned(state, item.itemId)) return state;
      if (price > data.expectedPriceCoins || state.balances.coins < price) return state;
      const balanceBefore = state.balances.coins;
      state.balances.coins -= price;
      state.lifetimeSpent += price;
      state.purchases[key] = {
        txId: key,
        offerId: "cosmetic_" + item.itemId,
        itemId: item.itemId,
        itemType: item.itemType,
        priceCoins: price,
        balanceBefore,
        balanceAfter: state.balances.coins,
        purchasedAt: stamp,
        nonce,
        economyConfigId: "cosmetics-v" + config.version,
      };
      state.inventory[item.itemId] = {
        itemId: item.itemId,
        itemType: item.itemType,
        quantity: 1,
        sourceType: "purchase",
        sourceId: deal ? "daily_deal_" + deals.dayKey : "cosmetic_" + item.itemId,
        acquiredAt: stamp,
      };
      state.createdAt ||= stamp;
      state.updatedAt = stamp;
      return state;
    });

    const state = normalize(tx.snapshot.val());
    const receipt = state.purchases[key];
    const ownedItem = state.inventory[item.itemId];
    if (receipt && receipt.itemId !== item.itemId) error("invalid-argument", "Request ID already used.");
    if (!receipt && !isOwned(state, item.itemId)) {
      if (price > data.expectedPriceCoins) error("failed-precondition", "Fiyat güncellendi; Coin harcanmadı.");
      error("failed-precondition", "Yeterli Link Coin yok.");
    }
    await project(db, uid, state, {purchaseIds: [key], itemIds: [item.itemId]});
    return {
      ok: true,
      purchased: receipt?.nonce === nonce,
      alreadyOwned: !receipt && isOwned(state, item.itemId),
      replayed: !!receipt && receipt.nonce !== nonce,
      coins: state.balances.coins,
      priceCoins: receipt?.priceCoins || 0,
      item: ownedItem || {itemId: item.itemId, itemType: item.itemType, quantity: 1},
    };
  }

  async function purchaseBundle(uid, data) {
    const bundleId = String(data.bundleId || "").trim();
    if (!BUNDLE_BY_ID[bundleId]) error("not-found", "Set bulunamadı.");
    if (!validKey(data.requestId)) error("invalid-argument", "A stable request ID is required.");
    if (!Number.isSafeInteger(data.expectedPriceCoins)) error("invalid-argument", "A price quote is required.");

    const key = "bundle__" + data.requestId;
    const nonce = crypto.randomUUID();
    const stamp = now();

    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalize(raw);
      if (state.purchases[key]) return state;
      const quote = bundleQuote(state, bundleId);
      if (!quote || quote.allOwned) return state;
      if (quote.finalPriceCoins !== data.expectedPriceCoins) return state;
      if (state.balances.coins < quote.finalPriceCoins) return state;
      const balanceBefore = state.balances.coins;
      state.balances.coins -= quote.finalPriceCoins;
      state.lifetimeSpent += quote.finalPriceCoins;
      const grantedItemIds = [];
      for (const m of quote.missingItems) {
        state.inventory[m.itemId] = {
          itemId: m.itemId,
          itemType: m.itemType,
          quantity: 1,
          sourceType: "bundle",
          sourceId: bundleId,
          acquiredAt: stamp,
        };
        grantedItemIds.push(m.itemId);
      }
      state.purchases[key] = {
        txId: key,
        offerId: bundleId,
        bundleId,
        itemId: bundleId,
        itemType: "bundle",
        grantedItemIds,
        priceCoins: quote.finalPriceCoins,
        balanceBefore,
        balanceAfter: state.balances.coins,
        purchasedAt: stamp,
        nonce,
        economyConfigId: "cosmetics-v" + config.version,
      };
      state.createdAt ||= stamp;
      state.updatedAt = stamp;
      return state;
    });

    const state = normalize(tx.snapshot.val());
    const receipt = state.purchases[key];
    if (receipt && receipt.bundleId !== bundleId) error("invalid-argument", "Request ID already used.");
    const postQuote = bundleQuote(state, bundleId);
    if (!receipt && !postQuote.allOwned) {
      if (postQuote.finalPriceCoins !== data.expectedPriceCoins) {
        error("failed-precondition", "Set fiyatı güncellendi; Coin harcanmadı.");
      }
      error("failed-precondition", "Yeterli Link Coin yok.");
    }
    await project(db, uid, state, {purchaseIds: [key], itemIds: receipt?.grantedItemIds || []});
    return {
      ok: true,
      purchased: receipt?.nonce === nonce,
      alreadyOwned: !receipt && postQuote.allOwned,
      replayed: !!receipt && receipt.nonce !== nonce,
      coins: state.balances.coins,
      priceCoins: receipt?.priceCoins || 0,
      bundleId,
      grantedItemIds: receipt?.grantedItemIds || [],
      inventory: state.inventory,
    };
  }

  async function openCrate(uid, data) {
    const crateId = String(data.crateId || "").trim();
    const crate = CRATE_BY_ID[crateId];
    if (!crate) error("not-found", "Kasa bulunamadı.");
    if (!validKey(data.requestId)) error("invalid-argument", "A stable request ID is required.");
    if (!Number.isSafeInteger(data.expectedPriceCoins)) error("invalid-argument", "A price quote is required.");
    if (crate.priceCoins !== data.expectedPriceCoins) {
      error("failed-precondition", "Kasa fiyatı güncellendi; Coin harcanmadı.");
    }

    const key = "crate__" + data.requestId;
    const nonce = crypto.randomUUID();
    const stamp = now();
    const liveHints = crate.kind === "tactics" && hintsLive ? await hintsLive(uid) : false;

    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalize(raw);
      if (state.purchases[key]) return state;
      if (crate.kind === "tactics") {
        if (state.balances.coins < crate.priceCoins) return state;
        const MB = require("./meta_boosts");
        const {grantSupport} = require("./daily_return");
        const boostsCfg = require("./boosts");
        if (liveHints) require("./hints").markWallet(state, true);
        const balanceBefore = state.balances.coins;
        state.balances.coins -= crate.priceCoins;
        state.lifetimeSpent += crate.priceCoins;

        const pickedBoostId = MB.pickTacticsCrateMetaBoost(uid, key);
        const boostGrant = MB.grantMetaBoost(
            state,
            "tactics_crate_mb__" + data.requestId,
            pickedBoostId,
            "store_crate_tactics",
            crateId,
            stamp,
        );
        const bonusMetaBoost = {
          boostId: boostGrant.boostId,
          title: boostGrant.title,
          rarity: boostGrant.rarity,
          granted: true,
          overflow: boostGrant.overflow,
          convertedCoins: boostGrant.convertedCoins,
          stock: boostGrant.stock,
          maxStock: boostGrant.maxStock,
        };

        const supportPool = ["boost_strong", "boost_connection", "boost_eliminate"];
        const supportIdx = Math.floor(rollFloat(uid, key + "|support") * supportPool.length);
        const supportId = supportPool[Math.min(supportIdx, supportPool.length - 1)];
        const supportRes = grantSupport(
            state,
            "tactics_crate_sup__" + data.requestId,
            supportId,
            "store_crate_tactics",
            crateId,
            stamp,
        );
        const grantedSupportId = supportRes?.receipt?.itemId || supportId;
        const supportReward = {
          itemId: grantedSupportId,
          title: resolveSupportTitle(grantedSupportId, boostsCfg),
          overflowCoins: supportRes?.receipt?.coins || 0,
          full: supportRes?.receipt?.full === true,
        };

        const bonusCoins = 25 + Math.floor(rollFloat(uid, key + "|coins") * 26);
        const coinClaimId = "tactics_crate_coins__" + data.requestId;
        if (!state.claims[coinClaimId]) {
          const cbBefore = state.balances.coins;
          state.balances.coins = cbBefore + bonusCoins;
          state.lifetimeEarned = (state.lifetimeEarned || 0) + bonusCoins;
          state.claims[coinClaimId] = {
            txId: coinClaimId,
            sourceType: "store_crate_tactics",
            sourceId: crateId,
            amount: bonusCoins,
            balanceBefore: cbBefore,
            balanceAfter: state.balances.coins,
            claimedAt: stamp,
            economyConfigId: "cosmetics-v" + config.version,
          };
        }

        const reward = {
          itemId: bonusMetaBoost.boostId,
          itemType: "meta_boost",
          title: bonusMetaBoost.title,
          rarity: bonusMetaBoost.rarity,
        };
        state.purchases[key] = {
          txId: key,
          offerId: crateId,
          crateId,
          itemId: bonusMetaBoost.boostId,
          itemType: "crate",
          reward,
          bonusMetaBoost,
          supportReward,
          bonusCoins,
          priceCoins: crate.priceCoins,
          balanceBefore,
          balanceAfter: state.balances.coins,
          purchasedAt: stamp,
          nonce,
          economyConfigId: "cosmetics-v" + config.version,
        };
        state.createdAt ||= stamp;
        state.updatedAt = stamp;
        return state;
      }
      const unowned = unownedCrateItems(state, crate);
      if (!unowned.length) return state;
      if (state.balances.coins < crate.priceCoins) return state;

      const byTier = {};
      for (const it of unowned) {
        if (!byTier[it.rarity]) byTier[it.rarity] = [];
        byTier[it.rarity].push(it);
      }
      const activeTiers = [];
      let totalWeight = 0;
      for (const [tier, weight] of Object.entries(crate.tierWeights || {})) {
        if (byTier[tier]?.length && weight > 0) {
          totalWeight += weight;
          activeTiers.push({tier, weight});
        }
      }
      let chosenTier = unowned[0].rarity;
      if (activeTiers.length && totalWeight > 0) {
        let cursor = rollFloat(uid, key + "|tier|" + crateId) * totalWeight;
        chosenTier = activeTiers[activeTiers.length - 1].tier;
        for (const t of activeTiers) {
          if ((cursor -= t.weight) < 0) {
            chosenTier = t.tier;
            break;
          }
        }
      }
      const tierPool = byTier[chosenTier]?.length ? byTier[chosenTier] : unowned;
      const pickIdx = Math.floor(rollFloat(uid, key + "|item|" + crateId) * tierPool.length);
      const pick = tierPool[Math.min(pickIdx, tierPool.length - 1)];

      const balanceBefore = state.balances.coins;
      state.balances.coins -= crate.priceCoins;
      state.lifetimeSpent += crate.priceCoins;
      state.inventory[pick.itemId] = {
        itemId: pick.itemId,
        itemType: pick.itemType,
        quantity: 1,
        sourceType: "crate",
        sourceId: crateId,
        acquiredAt: stamp,
      };
      const reward = {
        itemId: pick.itemId,
        itemType: pick.itemType,
        title: pick.title,
        rarity: pick.rarity,
      };
      const bonusMetaBoost = require("./meta_boosts").rollCrateBonusBoost(
          state,
          uid,
          crateId,
          data.requestId,
          stamp,
      );
      state.purchases[key] = {
        txId: key,
        offerId: crateId,
        crateId,
        itemId: pick.itemId,
        itemType: "crate",
        reward,
        bonusMetaBoost,
        priceCoins: crate.priceCoins,
        balanceBefore,
        balanceAfter: state.balances.coins,
        purchasedAt: stamp,
        nonce,
        economyConfigId: "cosmetics-v" + config.version,
      };
      state.createdAt ||= stamp;
      state.updatedAt = stamp;
      return state;
    });

    const state = normalize(tx.snapshot.val());
    const receipt = state.purchases[key];
    if (receipt && receipt.crateId !== crateId) error("invalid-argument", "Request ID already used.");
    if (!receipt) {
      if (crate.kind !== "tactics" && !unownedCrateItems(state, crate).length) {
        error("failed-precondition", "Bu kasadaki tüm öğeler zaten dolabında; Coin harcanmadı.");
      }
      error("failed-precondition", "Yeterli Link Coin yok.");
    }
    await project(db, uid, state, {
      purchaseIds: [key],
      itemIds: receipt.reward?.itemId ? [receipt.reward.itemId] : [],
      claimIds: ["tactics_crate_fallback__" + key],
    });
    return {
      ok: true,
      opened: receipt.nonce === nonce,
      replayed: receipt.nonce !== nonce,
      coins: state.balances.coins,
      priceCoins: receipt.priceCoins,
      crateId,
      reward: receipt.reward,
      item: receipt.reward?.itemId ? (state.inventory[receipt.reward.itemId] || null) : null,
      bonusMetaBoost: receipt.bonusMetaBoost || null,
      ...(receipt.supportReward ? {supportReward: receipt.supportReward} : {}),
      ...(Number.isSafeInteger(receipt.bonusCoins) ? {bonusCoins: receipt.bonusCoins} : {}),
    };
  }

  return {purchaseCosmetic, purchaseBundle, openCrate};
}

module.exports = {
  config,
  isValidFrameId,
  isValidVsCardId,
  isValidStageId,
  isValidVictoryId,
  isValidEmoteId,
  isStarterEmoteId,
  isOwned,
  starterFrameId,
  starterVsCardId,
  starterStageId,
  starterVictoryId,
  defaultEmoteLoadout: STARTER_EMOTE_IDS,
  MAX_EMOTE_LOADOUT,
  normalizeEmoteLoadout,
  catalogFor,
  bundleQuote,
  crateOdds,
  drawUnownedCrateCosmetic,
  dailyDealsFor,
  featuredBundleFor,
  SEASON_COSMETIC_ITEMS,
  seasonCosmeticFor,
  createCosmeticsStore,
};
