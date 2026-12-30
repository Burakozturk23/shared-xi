"use strict";
const {economySnapshot, economyDiff} = require("./economy_diff");

// Faz 5: Server-authoritative Timed Match Crates (4 slots) with AdMob SSV speedup,
// dynamic Link Coin instant-open, and Meta Takviyeler V2 speedup/upgrade integration.
// Canonical state lives at matchCrateState/{uid} (server-only in database.rules.json).

const crypto = require("node:crypto");
const CONFIG = require("./config/match_crates_v1.json");
const MB = require("./meta_boosts");
const cosmeticsStore = require("./cosmetics_store");
const dailyReturn = require("./daily_return");
const boostsCfg = require("./boosts");

const SLOT_COUNT = CONFIG.slotCount || 4;
const MAX_AD_SPEEDUPS = CONFIG.maxAdSpeedupsPerCrate || 2;
const AD_SPEEDUP_MS = CONFIG.adSpeedupMs || 60 * 60 * 1000;
const BOOST_SPEEDUP_MS = CONFIG.boostSpeedupMs || 2 * 60 * 60 * 1000;
const INSTANT_STEP_MIN = CONFIG.instantOpenStepMinutes || 30;
const INSTANT_COINS_PER_STEP = CONFIG.instantOpenCoinsPerStep || 15;
const INSTANT_MIN_COINS = CONFIG.instantOpenMinCoins || 10;
const DROP_CYCLE = Object.freeze([...CONFIG.dropCycle]);
const CATALOG = Object.freeze(CONFIG.crates.map((c) => Object.freeze({...c})));
const BY_ID = Object.freeze(Object.fromEntries(CATALOG.map((c) => [c.crateId, c])));
const REQUEST_ID_RE = /^[A-Za-z0-9_:-]{6,80}$/;
const TICKET_ID_RE = /^[a-f0-9]{48}$/;

function safeInt(value) {
  return Number.isSafeInteger(value) && value >= 0 ? value : 0;
}

function hashRoll(seed) {
  const digest = crypto.createHash("sha256").update(String(seed)).digest();
  return digest.readUInt32BE(0) / 0x100000000;
}

function uidOffset(uid) {
  const digest = crypto.createHash("sha256").update("mc_offset:" + String(uid)).digest();
  return digest.readUInt32BE(0) % DROP_CYCLE.length;
}

function resolveSupportTitle(itemId, boostsCfg) {
  if (typeof itemId === "string" && itemId.startsWith("hint_")) {
    const hintType = require("./hints").TYPES[itemId.slice(5)];
    if (hintType?.title) return hintType.title;
  }
  return boostsCfg.products?.[itemId]?.title || itemId;
}

function calcInstantOpenCoins(remainingMs) {
  if (!Number.isFinite(remainingMs) || remainingMs <= 0) return 0;
  const minutes = Math.ceil(remainingMs / 60000);
  const steps = Math.ceil(minutes / INSTANT_STEP_MIN);
  return Math.max(INSTANT_MIN_COINS, steps * INSTANT_COINS_PER_STEP);
}

function nextUpgradeFor(crateId) {
  const def = BY_ID[crateId];
  if (!def || !def.nextUpgradeId) return null;
  return BY_ID[def.nextUpgradeId] || null;
}

function normalizeSlot(raw, slotIndex) {
  if (!raw || typeof raw !== "object") return null;
  const def = BY_ID[raw.crateId];
  if (!def) return null;
  const status = raw.status === "unlocking" ? "unlocking" : "locked";
  return {
    slotIndex,
    instanceId: String(raw.instanceId || `mc_${slotIndex}_${safeInt(raw.obtainedAt)}`),
    crateId: def.crateId,
    status,
    obtainedAt: safeInt(raw.obtainedAt),
    sourceType: String(raw.sourceType || "pvp_win"),
    sourceId: String(raw.sourceId || ""),
    durationMs: safeInt(raw.durationMs) || def.durationMs,
    unlockStartedAt: status === "unlocking" ? safeInt(raw.unlockStartedAt) : 0,
    unlockEndsAt: status === "unlocking" ? safeInt(raw.unlockEndsAt) : 0,
    adSpeedupsUsed: Math.min(MAX_AD_SPEEDUPS, safeInt(raw.adSpeedupsUsed)),
    upgradedFrom: raw.upgradedFrom && BY_ID[raw.upgradedFrom] ? String(raw.upgradedFrom) : null,
  };
}

function normalizeState(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  const rawSlots = data.slots && typeof data.slots === "object" ? data.slots : {};
  const slots = {};
  for (let i = 0; i < SLOT_COUNT; i++) {
    const key = String(i);
    const slot = normalizeSlot(rawSlots[key] ?? (Array.isArray(rawSlots) ? rawSlots[i] : null), i);
    if (slot) slots[key] = slot;
  }
  return {
    version: CONFIG.version || 1,
    dropCursor: safeInt(data.dropCursor),
    slots,
    claims: data.claims && typeof data.claims === "object" ? {...data.claims} : {},
    adTickets: data.adTickets && typeof data.adTickets === "object" ? {...data.adTickets} : {},
    updatedAt: safeInt(data.updatedAt),
  };
}

function slotView(slot, slotIndex, now) {
  if (!slot) {
    return {
      slotIndex,
      status: "empty",
      crateId: null,
    };
  }
  const def = BY_ID[slot.crateId];
  const isUnlocking = slot.status === "unlocking";
  const remainingMs = isUnlocking ? Math.max(0, slot.unlockEndsAt - now) : slot.durationMs;
  const effectiveStatus = isUnlocking && remainingMs <= 0 ? "ready" : slot.status;
  const nextUp = nextUpgradeFor(slot.crateId);
  return {
    slotIndex,
    instanceId: slot.instanceId,
    crateId: slot.crateId,
    title: def.title,
    shortTitle: def.shortTitle || def.title,
    subtitle: def.subtitle,
    specialTag: def.specialTag || null,
    rarity: def.rarity,
    status: effectiveStatus,
    obtainedAt: slot.obtainedAt,
    sourceType: slot.sourceType,
    durationMs: slot.durationMs,
    unlockStartedAt: slot.unlockStartedAt,
    unlockEndsAt: slot.unlockEndsAt,
    remainingMs,
    instantOpenCoins: effectiveStatus === "ready" ? 0 : calcInstantOpenCoins(remainingMs),
    adSpeedupsUsed: slot.adSpeedupsUsed,
    maxAdSpeedups: MAX_AD_SPEEDUPS,
    canAdSpeedup: effectiveStatus === "unlocking" && remainingMs > 0 && slot.adSpeedupsUsed < MAX_AD_SPEEDUPS,
    nextUpgradeId: nextUp ? nextUp.crateId : null,
    nextUpgradeTitle: nextUp ? nextUp.title : null,
    upgradedFrom: slot.upgradedFrom,
  };
}

function catalogView() {
  return CATALOG.map((def) => ({
    crateId: def.crateId,
    title: def.title,
    shortTitle: def.shortTitle || def.title,
    subtitle: def.subtitle,
    specialTag: def.specialTag || null,
    rarity: def.rarity,
    durationMs: def.durationMs,
    coinsMin: def.coinsMin,
    coinsMax: def.coinsMax,
    nextUpgradeId: def.nextUpgradeId || null,
    guaranteedMetaBoost: def.guaranteedMetaBoost === true,
    metaBoostChance: def.metaBoostChance,
    cosmeticChance: def.cosmeticChance,
    supportChance: def.supportChance,
  }));
}

function view(crateState, walletState, now = Date.now()) {
  const s = normalizeState(crateState);
  const slots = [];
  for (let i = 0; i < SLOT_COUNT; i++) {
    slots.push(slotView(s.slots[String(i)] || null, i, now));
  }
  const mbInv = MB.normalize(walletState?.metaBoosts).inventory;
  return {
    version: CONFIG.version || 1,
    serverNowMs: now,
    slotCount: SLOT_COUNT,
    maxAdSpeedupsPerCrate: MAX_AD_SPEEDUPS,
    adSpeedupMinutes: Math.round(AD_SPEEDUP_MS / 60000),
    boostSpeedupMinutes: Math.round(BOOST_SPEEDUP_MS / 60000),
    walletCoins: Number.isSafeInteger(walletState?.balances?.coins) ? walletState.balances.coins : 0,
    crateBoostStock: {
      meta_crate_speedup: mbInv.meta_crate_speedup || 0,
      meta_crate_upgrade: mbInv.meta_crate_upgrade || 0,
    },
    catalog: catalogView(),
    slots,
  };
}

function applyCrateRewardsToWallet(wallet, uid, slot, requestId, now, {priceCoins = 0} = {}) {
  const def = BY_ID[slot.crateId];
  const seedBase = `${uid}|${slot.instanceId}|${slot.crateId}`;
  const openTxKey = `mc_open__${slot.instanceId}`;

  wallet.balances ||= {coins: 0};
  wallet.claims ||= {};
  wallet.purchases ||= {};
  wallet.inventory ||= {};

  if (wallet.claims[openTxKey]?.crateReward) {
    return {
      replayed: true,
      reward: wallet.claims[openTxKey].crateReward,
    };
  }

  const balanceBefore = Number.isSafeInteger(wallet.balances.coins) ? wallet.balances.coins : 0;
  if (priceCoins > 0) {
    if (balanceBefore < priceCoins) {
      return {insufficientCoins: true};
    }
    wallet.balances.coins = balanceBefore - priceCoins;
    wallet.lifetimeSpent = (wallet.lifetimeSpent || 0) + priceCoins;
    const spendKey = `mc_instant__${slot.instanceId}`;
    wallet.purchases[spendKey] = {
      txId: spendKey,
      offerId: slot.crateId,
      sourceType: "match_crate_instant",
      sourceId: slot.crateId,
      itemId: slot.crateId,
      itemType: "match_crate_instant",
      priceCoins,
      balanceBefore,
      balanceAfter: wallet.balances.coins,
      purchasedAt: now,
      economyConfigId: "match-crates-v1",
    };
  }

  // 1. Link Coin range roll.
  const coinSpan = Math.max(0, def.coinsMax - def.coinsMin);
  const baseCoins = def.coinsMin + Math.floor(hashRoll(seedBase + "|coins") * (coinSpan + 1));
  const afterSpend = wallet.balances.coins;
  wallet.balances.coins = afterSpend + baseCoins;
  wallet.lifetimeEarned = (wallet.lifetimeEarned || 0) + baseCoins;

  // 2. Meta Boost roll (with automatic overflow-to-Link-Coin conversion).
  let metaBoost = null;
  const mbRoll = hashRoll(seedBase + "|mb_chance");
  if (def.guaranteedMetaBoost || mbRoll < def.metaBoostChance) {
    const pickedBoostId = MB.pickWeighted(def.metaBoostWeights, hashRoll(seedBase + "|mb_pick"));
    const mbRes = MB.grantMetaBoost(
        wallet,
        `mc_mb__${slot.instanceId}`,
        pickedBoostId,
        "match_crate",
        slot.crateId,
        now,
    );
    metaBoost = {
      boostId: mbRes.boostId,
      title: mbRes.title,
      rarity: mbRes.rarity,
      granted: true,
      overflow: mbRes.overflow,
      convertedCoins: mbRes.convertedCoins,
      stock: mbRes.stock,
      maxStock: mbRes.maxStock,
    };
  }

  // 3. Optional Cosmetic roll (or fallback coins when collection is full).
  let cosmetic = null;
  if (def.cosmeticChance > 0 && def.cosmeticPoolCrateId) {
    const cosRoll = hashRoll(seedBase + "|cos_chance");
    if (cosRoll < def.cosmeticChance) {
      const picked = cosmeticsStore.drawUnownedCrateCosmetic(
          wallet,
          def.cosmeticPoolCrateId,
          uid,
          seedBase + "|cos_pick",
      );
      if (picked) {
        wallet.inventory[picked.itemId] = {
          itemId: picked.itemId,
          itemType: picked.itemType,
          quantity: 1,
          sourceType: "match_crate",
          sourceId: slot.crateId,
          acquiredAt: now,
        };
        cosmetic = {
          itemId: picked.itemId,
          itemType: picked.itemType,
          title: picked.title,
          rarity: picked.rarity,
          isNew: true,
          fallbackCoins: 0,
        };
      } else if (def.cosmeticFallbackCoins > 0) {
        const fbBefore = wallet.balances.coins;
        wallet.balances.coins = fbBefore + def.cosmeticFallbackCoins;
        wallet.lifetimeEarned = (wallet.lifetimeEarned || 0) + def.cosmeticFallbackCoins;
        const fbKey = `mc_cos_fb__${slot.instanceId}`;
        wallet.claims[fbKey] = {
          txId: fbKey,
          sourceType: "match_crate_cosmetic_fallback",
          sourceId: slot.crateId,
          amount: def.cosmeticFallbackCoins,
          balanceBefore: fbBefore,
          balanceAfter: wallet.balances.coins,
          claimedAt: now,
          economyConfigId: "match-crates-v1",
        };
        cosmetic = {
          itemId: "",
          itemType: "coins",
          title: "Koleksiyon Tamamlandı",
          rarity: def.rarity,
          isNew: false,
          fallbackCoins: def.cosmeticFallbackCoins,
        };
      }
    }
  }

  // 4. Optional In-Match Support roll (full bag converts to coins via dailyReturn.grantSupport).
  let support = null;
  if (def.supportChance > 0 && Array.isArray(def.supportPool) && def.supportPool.length) {
    const supRoll = hashRoll(seedBase + "|sup_chance");
    if (supRoll < def.supportChance) {
      const idx = Math.floor(hashRoll(seedBase + "|sup_pick") * def.supportPool.length);
      const itemId = def.supportPool[Math.min(idx, def.supportPool.length - 1)];
      const supRes = dailyReturn.grantSupport(
          wallet,
          `mc_sup__${slot.instanceId}`,
          itemId,
          "match_crate",
          slot.crateId,
          now,
      );
      const grantedId = supRes?.receipt?.itemId || itemId;
      support = {
        itemId: grantedId,
        title: resolveSupportTitle(grantedId, boostsCfg),
        overflowCoins: supRes?.receipt?.coins || 0,
        full: supRes?.receipt?.full === true,
      };
    }
  }

  const totalCoinsAwarded =
    baseCoins +
    (metaBoost?.convertedCoins || 0) +
    (cosmetic?.fallbackCoins || 0) +
    (support?.overflowCoins || 0);

  const reward = {
    crateId: slot.crateId,
    crateTitle: def.title,
    crateRarity: def.rarity,
    coins: baseCoins,
    totalCoinsAwarded,
    metaBoost,
    cosmetic,
    support,
    priceCoins,
    requestId,
  };

  wallet.claims[openTxKey] = {
    txId: openTxKey,
    sourceType: "match_crate",
    sourceId: slot.crateId,
    amount: baseCoins,
    balanceBefore: afterSpend,
    balanceAfter: afterSpend + baseCoins,
    claimedAt: now,
    economyConfigId: "match-crates-v1",
    crateReward: reward,
  };
  wallet.createdAt ||= now;
  wallet.updatedAt = now;

  return {replayed: false, reward};
}

function createService({
  db,
  normalizeWallet,
  project,
  settlePendingAds = null,
  hintsLive = null,
  HttpsError,
  now = () => Date.now(),
}) {
  const fail = (code, message) => {
    if (HttpsError) return new HttpsError(code, message);
    const err = new Error(message);
    err.code = code;
    return err;
  };

  const crateRef = (uid) => db.ref("matchCrateState/" + uid);
  const walletRef = (uid) => db.ref("economyState/" + uid);

  async function readWallet(uid) {
    const snap = await walletRef(uid).get();
    return normalizeWallet(snap.exists() ? snap.val() : null);
  }

  async function grantMatchCrate(uid, claimKey, sourceType, sourceId, {preferredCrateId = null} = {}) {
    if (!uid || !claimKey) return {granted: false, full: false, message: "Geçersiz kasa isteği."};
    const time = now();
    const key = "grant__" + String(claimKey);
    let outcome = null;

    await crateRef(uid).transaction((raw) => {
      outcome = null;
      const state = normalizeState(raw);
      if (state.claims[key]) {
        const prev = state.claims[key];
        outcome = {...prev, replayed: true};
        return state;
      }

      let freeIndex = -1;
      for (let i = 0; i < SLOT_COUNT; i++) {
        if (!state.slots[String(i)]) {
          freeIndex = i;
          break;
        }
      }
      if (freeIndex < 0) {
        outcome = {
          granted: false,
          full: true,
          replayed: false,
          message: "Kasa rafın dolu (4/4). Yeni kasa kazanmak için bir slot boşalt.",
        };
        return state;
      }

      const crateId = preferredCrateId && BY_ID[preferredCrateId] ?
        preferredCrateId :
        DROP_CYCLE[(uidOffset(uid) + state.dropCursor) % DROP_CYCLE.length];
      const def = BY_ID[crateId];
      const instanceId = "mc_" + crypto.createHash("sha256")
          .update(`${uid}|${key}|${state.dropCursor}`)
          .digest("hex")
          .slice(0, 16);

      state.slots[String(freeIndex)] = {
        slotIndex: freeIndex,
        instanceId,
        crateId,
        status: "locked",
        obtainedAt: time,
        sourceType: String(sourceType || "pvp_win"),
        sourceId: String(sourceId || ""),
        durationMs: def.durationMs,
        unlockStartedAt: 0,
        unlockEndsAt: 0,
        adSpeedupsUsed: 0,
        upgradedFrom: null,
      };
      state.dropCursor += 1;
      const record = {
        granted: true,
        full: false,
        slotIndex: freeIndex,
        instanceId,
        crateId,
        title: def.title,
        shortTitle: def.shortTitle || def.title,
        rarity: def.rarity,
        durationMs: def.durationMs,
        obtainedAt: time,
      };
      state.claims[key] = record;
      state.updatedAt = time;
      outcome = {...record, replayed: false};
      return state;
    });

    return outcome || {granted: false, full: false};
  }

  async function getMatchCrates(uid, opts = {}) {
    if (settlePendingAds && !(opts && opts.skipSettle)) {
      try {
        await settlePendingAds(uid);
      } catch (_) {
        // Best-effort settlement on read; do not block shelf display.
      }
    }
    const time = now();
    const [crateSnap, walletState] = await Promise.all([
      crateRef(uid).get(),
      opts && opts.walletState !== undefined ? Promise.resolve(opts.walletState) : readWallet(uid),
    ]);
    return {
      ok: true,
      ...view(crateSnap.exists() ? crateSnap.val() : null, walletState, time),
    };
  }

  async function startMatchCrateUnlock(uid, data = {}) {
    const slotIndex = Number(data?.slotIndex);
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) {
      throw fail("invalid-argument", "Geçersiz kasa slotu (0-3).");
    }
    const time = now();
    let txError = null;

    const tx = await crateRef(uid).transaction((raw) => {
      txError = null;
      const state = normalizeState(raw);
      const slot = state.slots[String(slotIndex)];
      if (!slot) {
        txError = fail("not-found", "Bu slotta açılacak kasa yok.");
        return raw;
      }
      if (slot.status === "unlocking") {
        txError = fail("failed-precondition", "Bu kasanın geri sayımı zaten başladı.");
        return raw;
      }
      const otherUnlocking = Object.values(state.slots).find((s) => s.status === "unlocking");
      if (otherUnlocking) {
        const isReady = otherUnlocking.unlockEndsAt <= time;
        txError = fail(
            "failed-precondition",
            isReady ? "Önce açılmaya hazır olan kasayı aç." : "Aynı anda yalnızca 1 kasa açılabilir.",
        );
        return raw;
      }
      slot.status = "unlocking";
      slot.unlockStartedAt = time;
      slot.unlockEndsAt = time + slot.durationMs;
      state.updatedAt = time;
      return state;
    });

    if (txError) throw txError;
    const walletState = await readWallet(uid);
    return {
      ok: true,
      started: true,
      slotIndex,
      ...view(tx.snapshot.val(), walletState, time),
    };
  }

  async function openMatchCrate(uid, data = {}) {
    const slotIndex = Number(data?.slotIndex);
    const requestId = String(data?.requestId || "").trim();
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) {
      throw fail("invalid-argument", "Geçersiz kasa slotu (0-3).");
    }
    if (!REQUEST_ID_RE.test(requestId)) {
      throw fail("invalid-argument", "Geçersiz işlem kimliği (requestId).");
    }
    const time = now();
    const openKey = "open__" + requestId;

    const currentSnap = await crateRef(uid).get();
    const preState = normalizeState(currentSnap.exists() ? currentSnap.val() : null);
    if (preState.claims[openKey]) {
      const prev = preState.claims[openKey];
      if (prev.slotIndex !== slotIndex) {
        throw fail("already-exists", "Bu işlem kimliği başka bir kasa için kullanıldı.");
      }
      const walletState = await readWallet(uid);
      return {
        ok: true,
        opened: false,
        replayed: true,
        crateId: prev.crateId,
        reward: prev.reward,
        ...view(preState, walletState, time),
      };
    }

    const slot = preState.slots[String(slotIndex)];
    if (!slot) throw fail("not-found", "Bu slotta kasa bulunamadı.");
    if (slot.status !== "unlocking") {
      throw fail("failed-precondition", "Önce bu kasanın geri sayımını başlatmalısın.");
    }
    if (slot.unlockEndsAt > time) {
      throw fail("failed-precondition", "Bu kasanın açılmasına henüz süre var.");
    }

    // Step 1: Credit rewards atomically in wallet (idempotent on slot.instanceId).
    const liveHints = hintsLive ? await hintsLive(uid) : false;
    let rewardOutcome = null;
    let beforeEcon = null;
    const wTx = await walletRef(uid).transaction((raw) => {
      rewardOutcome = null;
      const wallet = normalizeWallet(raw);
      beforeEcon = economySnapshot(wallet);
      if (liveHints) require("./hints").markWallet(wallet, true);
      rewardOutcome = applyCrateRewardsToWallet(wallet, uid, slot, requestId, time, {priceCoins: 0});
      return wallet;
    });
    const finalWallet = normalizeWallet(wTx.snapshot.val());
    await project(db, uid, finalWallet, economyDiff(beforeEcon, finalWallet));

    // Step 2: Clear slot & save receipt in matchCrateState.
    let replayed = false;
    let finalReward = rewardOutcome?.reward || null;
    const cTx = await crateRef(uid).transaction((raw) => {
      replayed = false;
      const state = normalizeState(raw);
      if (state.claims[openKey]) {
        replayed = true;
        finalReward = state.claims[openKey].reward;
        return state;
      }
      const curSlot = state.slots[String(slotIndex)];
      if (curSlot && curSlot.instanceId === slot.instanceId) {
        delete state.slots[String(slotIndex)];
      }
      state.claims[openKey] = {
        kind: "open",
        slotIndex,
        instanceId: slot.instanceId,
        crateId: slot.crateId,
        reward: finalReward,
        at: time,
      };
      state.updatedAt = time;
      return state;
    });

    return {
      ok: true,
      opened: !replayed,
      replayed,
      crateId: slot.crateId,
      reward: finalReward,
      ...view(cTx.snapshot.val(), finalWallet, time),
    };
  }

  async function instantOpenMatchCrate(uid, data = {}) {
    const slotIndex = Number(data?.slotIndex);
    const requestId = String(data?.requestId || "").trim();
    const expectedPriceCoins = data?.expectedPriceCoins;
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) {
      throw fail("invalid-argument", "Geçersiz kasa slotu (0-3).");
    }
    if (!REQUEST_ID_RE.test(requestId)) {
      throw fail("invalid-argument", "Geçersiz işlem kimliği (requestId).");
    }
    if (!Number.isSafeInteger(expectedPriceCoins) || expectedPriceCoins <= 0) {
      throw fail("invalid-argument", "Geçerli bir anında açma fiyat teklifi gerekli.");
    }

    const time = now();
    const instantKey = "instant__" + requestId;
    const currentSnap = await crateRef(uid).get();
    const preState = normalizeState(currentSnap.exists() ? currentSnap.val() : null);

    if (preState.claims[instantKey]) {
      const prev = preState.claims[instantKey];
      if (prev.slotIndex !== slotIndex) {
        throw fail("already-exists", "Bu işlem kimliği başka bir kasa için kullanıldı.");
      }
      const walletState = await readWallet(uid);
      return {
        ok: true,
        opened: false,
        replayed: true,
        priceCoins: prev.priceCoins,
        crateId: prev.crateId,
        reward: prev.reward,
        ...view(preState, walletState, time),
      };
    }

    const slot = preState.slots[String(slotIndex)];
    if (!slot) throw fail("not-found", "Bu slotta kasa bulunamadı.");
    const remainingMs = slot.status === "unlocking" ? Math.max(0, slot.unlockEndsAt - time) : slot.durationMs;
    if (remainingMs <= 0) {
      throw fail("failed-precondition", "Bu kasa zaten açılmaya hazır; ücretsiz açabilirsin.");
    }
    const priceCoins = calcInstantOpenCoins(remainingMs);
    if (priceCoins > expectedPriceCoins) {
      throw fail("failed-precondition", "Anında açma bedeli güncellendi; Coin harcanmadı.");
    }

    // Step 1: Atomically debit priceCoins and credit crate rewards inside wallet transaction.
    const liveHints = hintsLive ? await hintsLive(uid) : false;
    let rewardOutcome = null;
    let walletErr = null;
    let beforeEcon = null;
    const wTx = await walletRef(uid).transaction((raw) => {
      rewardOutcome = null;
      walletErr = null;
      const wallet = normalizeWallet(raw);
      beforeEcon = economySnapshot(wallet);
      if (liveHints) require("./hints").markWallet(wallet, true);
      rewardOutcome = applyCrateRewardsToWallet(wallet, uid, slot, requestId, time, {priceCoins});
      if (rewardOutcome.insufficientCoins) {
        walletErr = fail("failed-precondition", "Yeterli Link Coin yok.");
        return raw;
      }
      return wallet;
    });

    if (walletErr) throw walletErr;
    const finalWallet = normalizeWallet(wTx.snapshot.val());
    await project(db, uid, finalWallet, economyDiff(beforeEcon, finalWallet));

    // Step 2: Remove slot and persist idempotent receipt.
    let replayed = false;
    let finalReward = rewardOutcome?.reward || null;
    const cTx = await crateRef(uid).transaction((raw) => {
      replayed = false;
      const state = normalizeState(raw);
      if (state.claims[instantKey]) {
        replayed = true;
        finalReward = state.claims[instantKey].reward;
        return state;
      }
      const curSlot = state.slots[String(slotIndex)];
      if (curSlot && curSlot.instanceId === slot.instanceId) {
        delete state.slots[String(slotIndex)];
      }
      state.claims[instantKey] = {
        kind: "instant_open",
        slotIndex,
        instanceId: slot.instanceId,
        crateId: slot.crateId,
        priceCoins,
        reward: finalReward,
        at: time,
      };
      state.updatedAt = time;
      return state;
    });

    return {
      ok: true,
      opened: !replayed,
      replayed,
      priceCoins,
      crateId: slot.crateId,
      reward: finalReward,
      ...view(cTx.snapshot.val(), finalWallet, time),
    };
  }

  async function prepareAdSpeedup(uid, context = {}) {
    const slotIndex = Number(context?.slotIndex);
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) return null;
    const time = now();
    const state = normalizeState((await crateRef(uid).get()).val());
    const slot = state.slots[String(slotIndex)];
    if (!slot || slot.status !== "unlocking" || slot.unlockEndsAt <= time) return null;
    if (slot.adSpeedupsUsed >= MAX_AD_SPEEDUPS) return null;
    return {
      amount: 0,
      claimKey: `crate_ad__${slot.instanceId}__${slot.adSpeedupsUsed + 1}`,
      context: {slotIndex, instanceId: slot.instanceId},
      requireVerifiedAd: true,
    };
  }

  async function applyVerifiedAdTicket(uid, ticketId, slotIndex, instanceId = null) {
    const time = now();
    let txError = null;
    let replayed = false;
    let reducedMs = 0;

    const tx = await crateRef(uid).transaction((raw) => {
      txError = null;
      replayed = false;
      reducedMs = 0;
      const state = normalizeState(raw);
      if (state.adTickets[ticketId]) {
        replayed = true;
        reducedMs = state.adTickets[ticketId].reducedMs || 0;
        return state;
      }
      const slot = state.slots[String(slotIndex)];
      if (!slot || (instanceId && slot.instanceId !== instanceId)) {
        txError = fail("not-found", "Hızlandırılacak maç kasası bulunamadı.");
        return raw;
      }
      if (slot.status !== "unlocking" || slot.unlockEndsAt <= time) {
        txError = fail("failed-precondition", "Bu kasa geri sayımda değil.");
        return raw;
      }
      if (slot.adSpeedupsUsed >= MAX_AD_SPEEDUPS) {
        txError = fail(
            "resource-exhausted",
            `Bu kasa için reklamla hızlandırma sınırına ulaştın (${MAX_AD_SPEEDUPS}/${MAX_AD_SPEEDUPS}).`,
        );
        return raw;
      }
      const prevEndsAt = slot.unlockEndsAt;
      slot.unlockEndsAt = Math.max(time, prevEndsAt - AD_SPEEDUP_MS);
      slot.adSpeedupsUsed += 1;
      reducedMs = prevEndsAt - slot.unlockEndsAt;
      state.adTickets[ticketId] = {
        slotIndex,
        instanceId: slot.instanceId,
        reducedMs,
        at: time,
      };
      state.updatedAt = time;
      return state;
    });

    if (txError) throw txError;
    return {state: tx.snapshot.val(), replayed, reducedMs};
  }

  async function settleAdSpeedup(uid, receipt) {
    const slotIndex = Number(receipt?.context?.slotIndex);
    const instanceId = receipt?.context?.instanceId || null;
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) return;
    try {
      await applyVerifiedAdTicket(uid, receipt.id, slotIndex, instanceId);
    } catch (err) {
      // If the crate was already opened or cap reached before delayed SSV arrived,
      // do not leave the rewarded_ads outbox stuck forever.
      if (["not-found", "failed-precondition", "resource-exhausted"].includes(err?.code)) return;
      throw err;
    }
  }

  async function speedupMatchCrateWithAd(uid, data = {}) {
    const ticketId = String(data?.ticketId || "").trim();
    const slotIndex = Number(data?.slotIndex);
    if (!TICKET_ID_RE.test(ticketId)) {
      throw fail("invalid-argument", "Geçersiz ödüllü reklam makbuzu (ticketId).");
    }
    if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) {
      throw fail("invalid-argument", "Geçersiz kasa slotu (0-3).");
    }

    if (settlePendingAds) {
      await settlePendingAds(uid);
    }

    const ticket = (await db.ref(`rewardedAdState/${uid}/tickets/${ticketId}`).get()).val();
    if (!ticket || ticket.placement !== "match_crate_speedup") {
      throw fail("failed-precondition", "Doğrulanmış kasa hızlandırma reklamı bulunamadı.");
    }
    if (!["verified", "credited"].includes(ticket.status)) {
      throw fail("failed-precondition", "Reklam doğrulaması henüz tamamlanmadı.");
    }
    if (Number(ticket.context?.slotIndex) !== slotIndex) {
      throw fail("invalid-argument", "Reklam makbuzu seçilen kasa slotuyla eşleşmiyor.");
    }

    const res = await applyVerifiedAdTicket(uid, ticketId, slotIndex, ticket.context?.instanceId || null);
    const walletState = await readWallet(uid);
    return {
      ok: true,
      slotIndex,
      reducedMs: res.reducedMs,
      replayed: res.replayed,
      ...view(res.state, walletState, now()),
    };
  }

  async function validateBoostAction(uid, boostId, slotIndex, time = now()) {
    const state = normalizeState((await crateRef(uid).get()).val());
    if (boostId === "meta_crate_speedup") {
      const unlocking = Object.values(state.slots).find((s) => s.status === "unlocking" && s.unlockEndsAt > time);
      if (!unlocking) {
        throw fail("failed-precondition", "Şu anda geri sayımda olan bir maç kasası yok.");
      }
      return {slotIndex: unlocking.slotIndex};
    }
    if (boostId === "meta_crate_upgrade") {
      if (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex >= SLOT_COUNT) {
        throw fail("invalid-argument", "Yükseltilecek kasa slotu seçilmelidir (0-3).");
      }
      const slot = state.slots[String(slotIndex)];
      if (!slot) {
        throw fail("not-found", "Seçili slotta yükseltilecek kasa yok.");
      }
      if (slot.status === "unlocking" && slot.unlockEndsAt <= time) {
        throw fail("failed-precondition", "Açılmaya hazır kasa yükseltilemez; önce kasayı aç.");
      }
      const nextDef = nextUpgradeFor(slot.crateId);
      if (!nextDef) {
        throw fail("failed-precondition", "Şampiyonlar Kasası en üst kademededir, daha fazla yükseltilemez.");
      }
      return {slotIndex, fromCrateId: slot.crateId, toCrateId: nextDef.crateId};
    }
    return null;
  }

  async function applyBoostSpeedup(uid, requestId, time = now()) {
    const key = "boost_speedup__" + String(requestId);
    let txError = null;
    let receipt = null;
    let replayed = false;

    const tx = await crateRef(uid).transaction((raw) => {
      txError = null;
      receipt = null;
      replayed = false;
      const state = normalizeState(raw);
      if (state.claims[key]) {
        replayed = true;
        receipt = state.claims[key];
        return state;
      }
      const slot = Object.values(state.slots).find((s) => s.status === "unlocking" && s.unlockEndsAt > time);
      if (!slot) {
        txError = fail("failed-precondition", "Şu anda geri sayımda olan bir maç kasası yok.");
        return raw;
      }
      const prevEndsAt = slot.unlockEndsAt;
      slot.unlockEndsAt = Math.max(time, prevEndsAt - BOOST_SPEEDUP_MS);
      const reducedMs = prevEndsAt - slot.unlockEndsAt;
      receipt = {
        kind: "boost_speedup",
        slotIndex: slot.slotIndex,
        crateId: slot.crateId,
        reducedMs,
        unlockEndsAt: slot.unlockEndsAt,
        readyNow: slot.unlockEndsAt <= time,
        at: time,
      };
      state.claims[key] = receipt;
      state.updatedAt = time;
      return state;
    });

    if (txError) throw txError;
    return {
      replayed,
      ...receipt,
      slots: view(tx.snapshot.val(), null, time).slots,
    };
  }

  async function applyBoostUpgrade(uid, slotIndex, requestId, time = now()) {
    const key = "boost_upgrade__" + String(requestId);
    let txError = null;
    let receipt = null;
    let replayed = false;

    const tx = await crateRef(uid).transaction((raw) => {
      txError = null;
      receipt = null;
      replayed = false;
      const state = normalizeState(raw);
      if (state.claims[key]) {
        replayed = true;
        receipt = state.claims[key];
        return state;
      }
      const slot = state.slots[String(slotIndex)];
      if (!slot) {
        txError = fail("not-found", "Seçili slotta yükseltilecek kasa yok.");
        return raw;
      }
      if (slot.status === "unlocking" && slot.unlockEndsAt <= time) {
        txError = fail("failed-precondition", "Açılmaya hazır kasa yükseltilemez; önce kasayı aç.");
        return raw;
      }
      const nextDef = nextUpgradeFor(slot.crateId);
      if (!nextDef) {
        txError = fail("failed-precondition", "Şampiyonlar Kasası en üst kademededir, daha fazla yükseltilemez.");
        return raw;
      }

      const oldCrateId = slot.crateId;
      const oldDurationMs = slot.durationMs;
      slot.upgradedFrom = oldCrateId;
      slot.crateId = nextDef.crateId;
      slot.durationMs = nextDef.durationMs;

      if (slot.status === "unlocking") {
        // Preserve already elapsed / reduced time during upgrade.
        const oldRemaining = Math.max(0, slot.unlockEndsAt - time);
        const elapsedProgress = Math.max(0, oldDurationMs - oldRemaining);
        const newRemaining = Math.max(0, nextDef.durationMs - elapsedProgress);
        slot.unlockEndsAt = time + newRemaining;
      }

      receipt = {
        kind: "boost_upgrade",
        slotIndex,
        fromCrateId: oldCrateId,
        toCrateId: nextDef.crateId,
        toTitle: nextDef.title,
        toRarity: nextDef.rarity,
        durationMs: nextDef.durationMs,
        unlockEndsAt: slot.unlockEndsAt,
        at: time,
      };
      state.claims[key] = receipt;
      state.updatedAt = time;
      return state;
    });

    if (txError) throw txError;
    return {
      replayed,
      ...receipt,
      slots: view(tx.snapshot.val(), null, time).slots,
    };
  }

  return {
    grantMatchCrate,
    getMatchCrates,
    startMatchCrateUnlock,
    openMatchCrate,
    instantOpenMatchCrate,
    prepareAdSpeedup,
    settleAdSpeedup,
    speedupMatchCrateWithAd,
    validateBoostAction,
    applyBoostSpeedup,
    applyBoostUpgrade,
  };
}

module.exports = {
  CONFIG,
  CATALOG,
  BY_ID,
  DROP_CYCLE,
  SLOT_COUNT,
  MAX_AD_SPEEDUPS,
  AD_SPEEDUP_MS,
  BOOST_SPEEDUP_MS,
  calcInstantOpenCoins,
  nextUpgradeFor,
  normalizeState,
  slotView,
  view,
  createService,
};
