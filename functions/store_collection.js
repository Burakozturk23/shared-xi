"use strict";
const crypto = require("node:crypto");
const catalog = require("./config/store_collection.json");
const B = require("./boosts");
const cosmeticsStore = require("./cosmetics_store");
const offers = Object.fromEntries([...catalog.offers, ...B.offers].map((o) => [o.offerId, Object.freeze(o)]));
const avatarIds = catalog.offers.filter((o) => o.itemType === "avatar").map((o) => o.itemId);
const modes = new Set(["futbol_lingo", "mystery_player", "transfer_detective"]);
const boosts = new Set(["boost_first_letter", "boost_last_letter", "boost_anagram"]);
const MAX_STOCK = 99;
// İlk Harf stays on sale with typed supports, but only for the games that take it
// there (Transfer Dedektifi, the anagrams); the classic mode list would point the
// player at games where it cannot be used. No open game: not on sale.
function typedModes(itemId, policy) {
  const id = itemId.replace(/^boost_/, "");
  return Object.entries(B.modes).filter(([m, ids]) => ids.includes(id) && policy?.readyModes?.[m] === true)
      .map(([m]) => m);
}
function typedOffer(offer, policy) {
  if (offer.itemId !== "boost_first_letter") return offer;
  const modes = typedModes(offer.itemId, policy);
  return modes.length ? {...offer, modes,
    subtitle: "Transfer Dedektifi'nde üçüncü ipucu, anagramlarda adın ilk harfi."} : null;
}
function validKey(key) {
  return typeof key === "string" && /^[a-zA-Z0-9_-]{16,80}$/.test(key);
}
function createStore({db, normalize, project, HttpsError, now = Date.now, getPrices = async () => null}) {
  function error(code, message) {
    throw new HttpsError(code, message);
  }
  async function purchase(uid, data) {
    const hintOffer = String(data.offerId || "").startsWith("hint_") ? require("./hints/index").offerOf(data.offerId) :
      null;
    const offer = hintOffer || offers[data.offerId];
    if (!offer || !offer.enabled) error("not-found", "Offer unavailable.");
    const live = await B.policyFor(db, uid, true);
    // İpucu v2: hint packs only on v2 wallets; the old supports are not sold there any more.
    if (hintOffer && (live?.version !== 2 || !hintOffer.modes.some((m) => live.readyModes?.[m] === true))) {
      error("failed-precondition", "Bu ipucu henüz açılmadı; Coin harcanmadı.");
    }
    if (!hintOffer && offer.itemType === "boost" && live?.version === 2) {
      error("failed-precondition", "Destekler yeni ipuçlarına çevrildi; Coin harcanmadı.");
    }
    // Letter packs (legacyOnly) are for accounts still on the classic letter supports.
    if (offer.legacyOnly && await B.policyFor(db, uid, true)) {
      error("failed-precondition", "Bu destek yeni destek sistemine çevrildi; Coin harcanmadı.");
    }
    if (offer.itemId === "boost_first_letter") {
      const p = await B.policyFor(db, uid, true);
      if (p && !typedModes(offer.itemId, p).length) {
        error("failed-precondition", "Bu destek henüz açılmadı; Coin harcanmadı.");
      }
    }
    if (B.offers.some((o) => o.offerId === offer.offerId)) {
      const p = await B.policyFor(db, uid, true);
      if (!p || !offer.modes.some((m) => p.readyModes?.[m] === true)) {
        error("failed-precondition", "Bu destek henüz açılmadı; Coin harcanmadı.");
      }
    }
    if (!validKey(data.requestId)) error("invalid-argument", "A stable request ID is required.");
    if (!Number.isSafeInteger(data.expectedPriceCoins)) error("invalid-argument", "A price quote is required.");
    // Support prices may come from linkball_prices_v1 (flag off: the catalog price).
    let price = offer.priceCoins;
    if (hintOffer) {
      try {
        const tier = require("./hints").priceOf(offer.itemId.slice(5), require("./price_config").hintPrices(
            await getPrices()));
        price = offer.units > 1 ? tier.pack : tier.single;
      } catch (_) {
        price = offer.priceCoins;
      }
    } else if (offer.itemType === "boost") {
      try {
        price = require("./price_config").offerPrice(offer, await getPrices());
      } catch (_) {
        price = offer.priceCoins;
      }
    }
    const key = "store__" + data.requestId;
    const nonce = crypto.randomUUID();
    const stamp = now();
    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalize(raw);
      if (state.purchases[key]) return state;
      if (offer.oneTime && state.inventory[offer.itemId]) return state;
      if (price !== data.expectedPriceCoins || state.balances.coins < price) return state;
      const old = state.inventory[offer.itemId];
      const quantity = offer.itemType === "boost" ? (old?.quantity || 0) + offer.units : 1;
      if (quantity > MAX_STOCK) return state;
      const balanceBefore = state.balances.coins;
      state.balances.coins -= price;
      state.lifetimeSpent += price;
      state.purchases[key] = {
        txId: key, offerId: offer.offerId, itemId: offer.itemId, itemType: offer.itemType,
        priceCoins: price, balanceBefore, balanceAfter: state.balances.coins,
        purchasedAt: stamp, nonce, economyConfigId: "store-collection-" + catalog.version,
      };
      state.inventory[offer.itemId] = {
        itemId: offer.itemId, itemType: offer.itemType, quantity,
        sourceType: "purchase", sourceId: offer.offerId, acquiredAt: old?.acquiredAt || stamp,
      };
      state.createdAt ||= stamp;
      state.updatedAt = stamp;
      return state;
    });
    const state = normalize(tx.snapshot.val());
    const receipt = state.purchases[key];
    const item = state.inventory[offer.itemId];
    if (receipt && receipt.offerId !== offer.offerId) error("invalid-argument", "Request ID already used.");
    if (!receipt && !(offer.oneTime && item)) {
      if (price !== data.expectedPriceCoins) error("failed-precondition", "Fiyat güncellendi.");
      if ((item?.quantity || 0) + offer.units > MAX_STOCK) error("resource-exhausted", "Stock limit reached.");
      error("failed-precondition", "Insufficient coin balance.");
    }
    await project(db, uid, state, {purchaseIds: [key], itemIds: [offer.itemId]});
    return {ok: true, purchased: receipt?.nonce === nonce, alreadyOwned: !receipt && !!item,
      replayed: !!receipt && receipt.nonce !== nonce, coins: state.balances.coins,
      priceCoins: receipt?.priceCoins || 0, item};
  }
  // Retired letter supports become the typed ones of the same price, one to one:
  // Son harf (25) -> Temel bilgi (25), Harf karışımı (60) -> Güçlü bilgi (60).
  // What does not fit under the 99 cap stays in the old stock.
  async function convertLegacy(uid) {
    const stamp = now(); const key = "legacy_convert__" + crypto.randomUUID();
    const pairs = [["boost_last_letter", "boost_basic"], ["boost_anagram", "boost_strong"]];
    let result = {added: 0, converted: {}, gained: {}};
    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      result = {added: 0, converted: {}, gained: {}};
      const state = normalize(raw);
      for (const [from, to] of pairs) {
        const item = state.inventory[from]; const target = state.inventory[to];
        const take = Math.max(0, Math.min(item?.quantity || 0, MAX_STOCK - (target?.quantity || 0)));
        if (!take) continue;
        state.inventory[from] = {...item, quantity: item.quantity - take};
        state.inventory[to] = {...target, itemId: to, itemType: "boost", quantity: (target?.quantity || 0) + take,
          sourceType: "legacy_conversion", sourceId: "legacy_letters", acquiredAt: target?.acquiredAt || stamp};
        result.converted[from] = take; result.gained[to] = take; result.added += take;
      }
      if (!result.added) return state;
      state.storeUses[key] = {converted: result.converted, gained: result.gained, added: result.added,
        source: "legacy_letter_conversion", usedAt: stamp};
      state.updatedAt = stamp;
      return state;
    });
    const state = normalize(tx.snapshot.val());
    await project(db, uid, state, {itemIds: ["boost_last_letter", "boost_anagram", "boost_basic", "boost_strong"]});
    return {ok: true, added: result.added, converted: result.converted, gained: result.gained,
      inventory: Object.fromEntries(["boost_basic", "boost_strong", "boost_last_letter", "boost_anagram"]
          .map((id) => [id, state.inventory[id]?.quantity || 0]))};
  }
  async function consume(uid, data) {
    if (!boosts.has(data.itemId) || !modes.has(data.modeId) || !validKey(data.roundId)) {
      error("invalid-argument", "Unsupported boost or mode.");
    }
    const key = data.modeId + "__" + data.roundId + "__" + data.itemId;
    const stamp = now();
    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalize(raw);
      if (state.storeUses[key]) return state;
      const item = state.inventory[data.itemId];
      if (!item || item.itemType !== "boost" || !(item.quantity > 0)) return state;
      state.inventory[data.itemId] = {...item, quantity: item.quantity - 1};
      state.storeUses[key] = {itemId: data.itemId, modeId: data.modeId, usedAt: stamp};
      state.updatedAt = stamp;
      return state;
    });
    const state = normalize(tx.snapshot.val());
    if (!state.storeUses[key]) error("failed-precondition", "No boost stock.");
    await project(db, uid, state, {itemIds: [data.itemId]});
    return {ok: true, consumed: true, quantity: state.inventory[data.itemId].quantity};
  }
  async function equip(uid, data) {
    if (Array.isArray(data.itemIds)) {
      if (data.itemIds.length < 1 || data.itemIds.length > 12) {
        error("invalid-argument", "En az 1 kozmetik öğesi gerekli.");
      }
      const state = normalize((await db.ref("economyState/" + uid).get()).val());
      const fieldByType = {
        avatar: "avatarId",
        kit: "kitId",
        frame: "frameId",
        vs_card: "vsCardId",
        stage: "stageId",
        victory: "victoryId",
      };
      const defaultMap = {
        kit_none: {kitId: ""},
        frame_none: {frameId: ""},
        frame_stadium_ring: {frameId: "frame_stadium_ring"},
        vs_none: {vsCardId: ""},
        vs_pitch_default: {vsCardId: "vs_pitch_default"},
        stage_none: {stageId: ""},
        stage_pitch_default: {stageId: "stage_pitch_default"},
        victory_none: {victoryId: ""},
        victory_pitch_default: {victoryId: "victory_pitch_default"},
      };
      const updates = {};
      const cleanIds = [];
      const emotesToAdd = [];
      let needsProject = false;
      for (const rawId of data.itemIds) {
        const cleanId = typeof rawId === "string" ? rawId.trim() : "";
        if (!cleanId) {
          error("invalid-argument", "Geçersiz öğe.");
        }
        if (Object.hasOwn(defaultMap, cleanId)) {
          Object.assign(updates, defaultMap[cleanId]);
        } else if (cosmeticsStore.isValidEmoteId(cleanId)) {
          if (!cosmeticsStore.isOwned(state, cleanId)) {
            error("permission-denied", "Item not owned.");
          }
          if (!emotesToAdd.includes(cleanId)) emotesToAdd.push(cleanId);
        } else {
          const item = state.inventory[cleanId];
          if (!item || !(item.quantity > 0) || !fieldByType[item.itemType]) {
            error("permission-denied", "Item not owned.");
          }
          updates[fieldByType[item.itemType]] = cleanId;
          needsProject = true;
        }
        cleanIds.push(cleanId);
      }
      if (emotesToAdd.length) {
        const rawLoadout = (await db.ref("users/" + uid + "/emoteLoadout").get()).val();
        const next = cosmeticsStore.normalizeEmoteLoadout(rawLoadout, state);
        for (const emoteId of emotesToAdd) {
          if (!next.includes(emoteId)) {
            if (next.length < cosmeticsStore.MAX_EMOTE_LOADOUT) {
              next.push(emoteId);
            } else {
              next[cosmeticsStore.MAX_EMOTE_LOADOUT - 1] = emoteId;
            }
          }
        }
        updates.emoteLoadout = next.join(",");
      }
      if (needsProject) {
        await project(db, uid, state, {itemIds: cleanIds});
      }
      await db.ref("users/" + uid).update({...updates, updatedAt: now()});
      return {ok: true, equipped: updates, equippedItemIds: cleanIds};
    }
    const itemId = data.itemId;
    if (itemId === "kit_none") {
      await db.ref("users/" + uid).update({kitId: "", updatedAt: now()});
      return {ok: true};
    }
    if (itemId === "frame_none" || itemId === "frame_stadium_ring") {
      await db.ref("users/" + uid).update({
        frameId: itemId === "frame_none" ? "" : "frame_stadium_ring",
        updatedAt: now(),
      });
      return {ok: true};
    }
    if (itemId === "vs_none" || itemId === "vs_pitch_default") {
      await db.ref("users/" + uid).update({
        vsCardId: itemId === "vs_none" ? "" : "vs_pitch_default",
        updatedAt: now(),
      });
      return {ok: true};
    }
    if (itemId === "stage_none" || itemId === "stage_pitch_default") {
      await db.ref("users/" + uid).update({
        stageId: itemId === "stage_none" ? "" : "stage_pitch_default",
        updatedAt: now(),
      });
      return {ok: true};
    }
    if (itemId === "victory_none" || itemId === "victory_pitch_default") {
      await db.ref("users/" + uid).update({
        victoryId: itemId === "victory_none" ? "" : "victory_pitch_default",
        updatedAt: now(),
      });
      return {ok: true};
    }
    if (Array.isArray(data.emoteLoadout)) {
      if (data.emoteLoadout.length < 1 || data.emoteLoadout.length > cosmeticsStore.MAX_EMOTE_LOADOUT) {
        error("invalid-argument", "En az 1, en fazla 6 tepki seçilebilir.");
      }
      const state = normalize((await db.ref("economyState/" + uid).get()).val());
      const clean = [];
      const seen = new Set();
      for (const rawId of data.emoteLoadout) {
        const cleanId = typeof rawId === "string" ? rawId.trim() : "";
        if (!cleanId || !cosmeticsStore.isValidEmoteId(cleanId)) {
          error("invalid-argument", "Geçersiz tepki.");
        }
        if (!cosmeticsStore.isOwned(state, cleanId)) {
          error("permission-denied", "Item not owned.");
        }
        if (!seen.has(cleanId)) {
          seen.add(cleanId);
          clean.push(cleanId);
        }
      }
      if (!clean.length) {
        error("invalid-argument", "En az 1 tepki seçilebilir.");
      }
      await db.ref("users/" + uid).update({emoteLoadout: clean.join(","), updatedAt: now()});
      return {ok: true, selectedEmotes: clean, emoteLoadout: clean};
    }
    if (typeof itemId === "string" && cosmeticsStore.isValidEmoteId(itemId)) {
      const state = normalize((await db.ref("economyState/" + uid).get()).val());
      if (!cosmeticsStore.isOwned(state, itemId)) {
        error("permission-denied", "Item not owned.");
      }
      const rawLoadout = (await db.ref("users/" + uid + "/emoteLoadout").get()).val();
      const next = cosmeticsStore.normalizeEmoteLoadout(rawLoadout, state);
      if (!next.includes(itemId)) {
        if (next.length < cosmeticsStore.MAX_EMOTE_LOADOUT) {
          next.push(itemId);
        } else {
          next[cosmeticsStore.MAX_EMOTE_LOADOUT - 1] = itemId;
        }
      }
      await db.ref("users/" + uid).update({emoteLoadout: next.join(","), updatedAt: now()});
      return {ok: true, selectedEmotes: next, emoteLoadout: next};
    }
    const state = normalize((await db.ref("economyState/" + uid).get()).val());
    const item = state.inventory[itemId];
    const equipTypes = ["avatar", "kit", "frame", "vs_card", "stage", "victory"];
    if (!item || !(item.quantity > 0) || !equipTypes.includes(item.itemType)) {
      error("permission-denied", "Item not owned.");
    }
    const field = {
      avatar: "avatarId",
      kit: "kitId",
      frame: "frameId",
      vs_card: "vsCardId",
      stage: "stageId",
      victory: "victoryId",
    }[item.itemType];
    // Repair ownership projections before selecting; inventory is canonical and server-only.
    await project(db, uid, state, {itemIds: [itemId]});
    await db.ref("users/" + uid).update({[field]: itemId, updatedAt: now()});
    return {ok: true};
  }
  return {purchase, consume, equip, convertLegacy};
}
module.exports = {catalog, offers, avatarIds, createStore, typedOffer, MAX_STOCK};
