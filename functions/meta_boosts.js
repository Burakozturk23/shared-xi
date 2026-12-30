"use strict";

// Faz 3: Server-authoritative Meta Takviyeler (account-level boosters).
// Canonical state lives inside economyState/{uid}/metaBoosts and projects read-only to metaBoosts/{uid}.

const crypto = require("node:crypto");
const CONFIG = require("./config/meta_boosts_v1.json");

const DEFAULT_DURATION_MS = CONFIG.defaultDurationMs || 24 * 60 * 60 * 1000;
const CATALOG = Object.freeze(CONFIG.boosts.map((item) => Object.freeze({...item})));
const BY_ID = Object.freeze(Object.fromEntries(CATALOG.map((item) => [item.id, item])));
const IDS = Object.freeze(CATALOG.map((item) => item.id));

// Match & mission gameplay Link Coin sources multiplied 2x by meta_double_coin.
// Purchases, refunds, overflows, wheel spins, free gifts, piggy bank and season pass claims stay 1x.
const GAMEPLAY_COIN_SOURCES = new Set([
  "mission_reward",
  "ranked_match",
  "squad_challenge",
  "daily_match",
  "daily_question",
  "daily_footballer_reward",
  "daily_word_reward",
  "arcade_achievement",
  "choice_completion",
  "career_transfer",
  "mystery_chain",
  "fake_club_achievement",
  "three_modes",
  "derby_day",
  "dynasties",
  "football_docu",
  "international_glory",
  "player_journey",
  "turkish_nostalgia",
  "ucl_moments",
  "what_if",
  "daily_streak_reward",
]);

const CRATE_DROP_RATES = Object.freeze({
  crate_stadium: 0.35,
  crate_derby: 0.50,
  crate_champions: 0.65,
  crate_tactics: 1.0,
});

const CRATE_POOL_WEIGHTS = Object.freeze([
  {id: "meta_extra_spin", weight: 20},
  {id: "meta_pass_step", weight: 16},
  {id: "meta_crate_speedup", weight: 18},
  {id: "meta_double_coin", weight: 14},
  {id: "meta_double_wheel", weight: 12},
  {id: "meta_streak_shield", weight: 10},
  {id: "meta_crate_upgrade", weight: 5},
  {id: "meta_double_season_xp", weight: 3},
  {id: "meta_ad_free_day", weight: 2},
]);

const WHEEL_POOL_WEIGHTS = Object.freeze([
  {id: "meta_extra_spin", weight: 21},
  {id: "meta_pass_step", weight: 17},
  {id: "meta_crate_speedup", weight: 18},
  {id: "meta_double_wheel", weight: 13},
  {id: "meta_double_coin", weight: 12},
  {id: "meta_streak_shield", weight: 9},
  {id: "meta_crate_upgrade", weight: 5},
  {id: "meta_double_season_xp", weight: 3},
  {id: "meta_ad_free_day", weight: 2},
]);

const TACTICS_CRATE_POOL_WEIGHTS = Object.freeze([
  {id: "meta_double_coin", weight: 20},
  {id: "meta_double_wheel", weight: 16},
  {id: "meta_streak_shield", weight: 14},
  {id: "meta_crate_speedup", weight: 14},
  {id: "meta_crate_upgrade", weight: 16},
  {id: "meta_double_season_xp", weight: 12},
  {id: "meta_ad_free_day", weight: 8},
]);

const REQUEST_ID_RE = /^[A-Za-z0-9_:-]{6,80}$/;

function safeInt(value) {
  return Number.isSafeInteger(value) && value >= 0 ? value : 0;
}

function hashRoll(seed) {
  const digest = crypto.createHash("sha256").update(String(seed)).digest();
  return digest.readUInt32BE(0) / 0x100000000;
}

function pickWeighted(table, rollValue) {
  const total = table.reduce((sum, row) => sum + row.weight, 0);
  let target = rollValue * total;
  for (const row of table) {
    target -= row.weight;
    if (target < 0) return row.id;
  }
  return table[table.length - 1].id;
}

function normalize(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  const rawInv = data.inventory && typeof data.inventory === "object" ? data.inventory : {};
  const rawActive = data.active && typeof data.active === "object" ? data.active : {};
  const rawBonus = data.seasonBonusSteps && typeof data.seasonBonusSteps === "object" ?
    data.seasonBonusSteps : {};
  const rawClaims = data.claims && typeof data.claims === "object" ? data.claims : {};

  const inventory = {};
  for (const id of IDS) {
    const count = safeInt(rawInv[id]);
    if (count > 0) inventory[id] = Math.min(count, BY_ID[id].maxStock);
  }

  const active = {};
  for (const id of IDS) {
    const def = BY_ID[id];
    if (def.kind !== "timed") continue;
    const entry = rawActive[id];
    if (!entry || typeof entry !== "object") continue;
    const expiresAt = safeInt(entry.expiresAt);
    const activatedAt = safeInt(entry.activatedAt);
    if (expiresAt > 0) active[id] = {expiresAt, activatedAt};
  }

  const seasonBonusSteps = {};
  for (const [seasonId, steps] of Object.entries(rawBonus)) {
    const clean = safeInt(steps);
    if (seasonId && clean > 0) seasonBonusSteps[seasonId] = clean;
  }

  return {
    inventory,
    active,
    extraSpins: safeInt(data.extraSpins),
    seasonBonusSteps,
    claims: {...rawClaims},
  };
}

function isBoostActive(wallet, boostId, now = Date.now()) {
  const entry = wallet?.metaBoosts?.active?.[boostId];
  return !!entry && Number.isSafeInteger(entry.expiresAt) && entry.expiresAt > now;
}

function coinMultiplierFor(wallet, sourceType, now = Date.now()) {
  return GAMEPLAY_COIN_SOURCES.has(sourceType) && isBoostActive(wallet, "meta_double_coin", now) ? 2 : 1;
}

function seasonXpMultiplierFor(wallet, now = Date.now()) {
  return isBoostActive(wallet, "meta_double_season_xp", now) ? 2 : 1;
}

function grantMetaBoost(wallet, claimKey, boostId, sourceType, sourceId, now = Date.now()) {
  const def = BY_ID[boostId];
  if (!def) throw new Error("Unknown meta boost: " + boostId);
  const mb = normalize(wallet.metaBoosts);
  wallet.metaBoosts = mb;
  wallet.balances ||= {coins: 0};
  wallet.claims ||= {};

  if (mb.claims[claimKey]) {
    const prev = mb.claims[claimKey];
    const prevDef = BY_ID[prev.boostId] || def;
    return {
      granted: false,
      replayed: true,
      boostId: prev.boostId,
      title: prev.title || prevDef.title,
      rarity: prev.rarity || prevDef.rarity,
      overflow: prev.overflow === true,
      convertedCoins: safeInt(prev.convertedCoins),
      stock: mb.inventory[prev.boostId] || 0,
      maxStock: prevDef.maxStock,
    };
  }

  const currentStock = mb.inventory[boostId] || 0;
  if (currentStock >= def.maxStock) {
    const balanceBefore = Number.isSafeInteger(wallet.balances.coins) ? wallet.balances.coins : 0;
    const balanceAfter = balanceBefore + def.overflowCoins;
    if (!Number.isSafeInteger(balanceAfter)) throw new Error("Balance overflow");
    wallet.balances.coins = balanceAfter;
    wallet.lifetimeEarned = (wallet.lifetimeEarned || 0) + def.overflowCoins;
    const overflowClaimId = "meta_boost_overflow__" + claimKey;
    wallet.claims[overflowClaimId] = {
      txId: overflowClaimId,
      sourceType: "meta_boost_overflow",
      sourceId: boostId,
      amount: def.overflowCoins,
      balanceBefore,
      balanceAfter,
      claimedAt: now,
      economyConfigId: "meta-boosts-v1",
    };
    mb.claims[claimKey] = {
      kind: "grant",
      boostId,
      title: def.title,
      rarity: def.rarity,
      sourceType,
      sourceId,
      stockBefore: currentStock,
      stockAfter: currentStock,
      overflow: true,
      convertedCoins: def.overflowCoins,
      at: now,
    };
    wallet.createdAt ||= now;
    wallet.updatedAt = now;
    return {
      granted: true,
      replayed: false,
      boostId,
      title: def.title,
      rarity: def.rarity,
      overflow: true,
      convertedCoins: def.overflowCoins,
      stock: currentStock,
      maxStock: def.maxStock,
    };
  }

  const nextStock = currentStock + 1;
  mb.inventory[boostId] = nextStock;
  mb.claims[claimKey] = {
    kind: "grant",
    boostId,
    title: def.title,
    rarity: def.rarity,
    sourceType,
    sourceId,
    stockBefore: currentStock,
    stockAfter: nextStock,
    overflow: false,
    convertedCoins: 0,
    at: now,
  };
  wallet.createdAt ||= now;
  wallet.updatedAt = now;
  return {
    granted: true,
    replayed: false,
    boostId,
    title: def.title,
    rarity: def.rarity,
    overflow: false,
    convertedCoins: 0,
    stock: nextStock,
    maxStock: def.maxStock,
  };
}

function rollCrateBonusBoost(wallet, uid, crateId, requestId, now = Date.now()) {
  const rate = Object.prototype.hasOwnProperty.call(CRATE_DROP_RATES, crateId) ?
    CRATE_DROP_RATES[crateId] : 0.50;
  const triggerRoll = hashRoll(`${uid}:${requestId}:${crateId}:meta_boost`);
  if (triggerRoll >= rate) return null;
  const pickRoll = hashRoll(`${uid}:${requestId}:${crateId}:meta_boost:pick`);
  const boostId = pickWeighted(CRATE_POOL_WEIGHTS, pickRoll);
  const res = grantMetaBoost(
      wallet,
      "crate_bonus__" + requestId,
      boostId,
      "store_crate_bonus",
      crateId,
      now,
  );
  return {
    boostId: res.boostId,
    title: res.title,
    rarity: res.rarity,
    granted: true,
    overflow: res.overflow,
    convertedCoins: res.convertedCoins,
    stock: res.stock,
    maxStock: res.maxStock,
  };
}

function pickWheelMetaBoost(uid, seedKey) {
  const r = hashRoll(`${uid}:${seedKey}:wheel_meta_boost`);
  return pickWeighted(WHEEL_POOL_WEIGHTS, r);
}

function pickTacticsCrateMetaBoost(uid, seedKey) {
  const r = hashRoll(`${uid}:${seedKey}:tactics_crate_meta_boost`);
  return pickWeighted(TACTICS_CRATE_POOL_WEIGHTS, r);
}

function consumeStreakShieldInWallet(wallet, missedDay, now = Date.now()) {
  const mb = normalize(wallet.metaBoosts);
  wallet.metaBoosts = mb;
  const key = "streak_shield__" + missedDay;
  if (mb.claims[key]) {
    return {
      consumed: true,
      replayed: true,
      remainingStock: mb.inventory.meta_streak_shield || 0,
    };
  }
  const current = mb.inventory.meta_streak_shield || 0;
  if (current <= 0) {
    return {
      consumed: false,
      replayed: false,
      remainingStock: 0,
    };
  }
  mb.inventory.meta_streak_shield = current - 1;
  if (mb.inventory.meta_streak_shield <= 0) delete mb.inventory.meta_streak_shield;
  mb.claims[key] = {
    kind: "auto_consume",
    boostId: "meta_streak_shield",
    missedDay,
    at: now,
  };
  wallet.createdAt ||= now;
  wallet.updatedAt = now;
  return {
    consumed: true,
    replayed: false,
    remainingStock: mb.inventory.meta_streak_shield || 0,
  };
}

function buildActiveSummary(mb, now) {
  const active = {};
  for (const def of CATALOG) {
    if (def.kind !== "timed") continue;
    const row = mb.active[def.id];
    if (!row || row.expiresAt <= now) continue;
    active[def.id] = {
      boostId: def.id,
      activatedAt: row.activatedAt || 0,
      expiresAt: row.expiresAt,
      remainingMs: Math.max(0, row.expiresAt - now),
      isActive: true,
    };
  }
  return active;
}

function buildMultipliers(wallet, now) {
  return {
    coinMultiplier: isBoostActive(wallet, "meta_double_coin", now) ? 2 : 1,
    wheelMultiplier: isBoostActive(wallet, "meta_double_wheel", now) ? 2 : 1,
    seasonXpMultiplier: isBoostActive(wallet, "meta_double_season_xp", now) ? 2 : 1,
    adFreeActive: isBoostActive(wallet, "meta_ad_free_day", now),
  };
}

function projection(wallet, now = Date.now()) {
  const mb = normalize(wallet?.metaBoosts);
  const inventory = Object.fromEntries(IDS.map((id) => [id, mb.inventory[id] || 0]));
  return {
    version: CONFIG.version,
    inventory,
    active: buildActiveSummary(mb, now),
    multipliers: buildMultipliers({metaBoosts: mb}, now),
    extraSpins: mb.extraSpins,
    updatedAt: wallet?.updatedAt || now,
  };
}

function view(wallet, now = Date.now(), {proActive = false} = {}) {
  const mb = normalize(wallet?.metaBoosts);
  const inventory = Object.fromEntries(IDS.map((id) => [id, mb.inventory[id] || 0]));
  return {
    version: CONFIG.version,
    serverNowMs: now,
    proActive: proActive === true,
    walletCoins: Number.isSafeInteger(wallet?.balances?.coins) ? wallet.balances.coins : 0,
    extraSpins: mb.extraSpins,
    catalog: CATALOG.map((item) => ({...item})),
    inventory,
    active: buildActiveSummary(mb, now),
    multipliers: buildMultipliers({metaBoosts: mb}, now),
  };
}

function createService({
  db,
  normalize: normalizeWallet,
  project,
  isPro = async () => false,
  HttpsError,
  seasonPass = require("./season_pass"),
  matchCrates = null,
  now = () => Date.now(),
}) {
  const fail = (code, message) => {
    if (HttpsError) return new HttpsError(code, message);
    const err = new Error(message);
    err.code = code;
    return err;
  };

  async function getMetaBoosts(uid, opts = {}) {
    const time = now();
    let state;
    if (opts && opts.walletState !== undefined) {
      state = opts.walletState;
    } else {
      const snap = await db.ref("economyState/" + uid).get();
      state = normalizeWallet(snap.exists() ? snap.val() : null);
    }
    const proActive = opts && opts.proActive !== undefined ? opts.proActive : await isPro(uid);
    return {
      ok: true,
      ...view(state, time, {proActive}),
    };
  }

  async function rollbackCrateBoost(uid, boostId, actKey, time) {
    await db.ref("economyState/" + uid).transaction((raw) => {
      const state = normalizeWallet(raw);
      const mb = normalize(state.metaBoosts);
      state.metaBoosts = mb;
      if (!mb.claims[actKey] || mb.claims[actKey].boostId !== boostId) return state;
      delete mb.claims[actKey];
      const def = BY_ID[boostId];
      mb.inventory[boostId] = Math.min(def.maxStock, (mb.inventory[boostId] || 0) + 1);
      state.updatedAt = time;
      return state;
    });
  }

  async function activateMetaBoost(uid, data = {}) {
    const boostId = String(data?.boostId || "").trim();
    const requestId = String(data?.requestId || "").trim();
    const def = BY_ID[boostId];
    if (!def) throw fail("invalid-argument", "Geçersiz meta takviye kimliği.");
    if (!REQUEST_ID_RE.test(requestId)) {
      throw fail("invalid-argument", "Geçersiz işlem kimliği (requestId).");
    }
    if (boostId === "meta_streak_shield" || def.kind === "auto") {
      throw fail(
          "failed-precondition",
          "Seri Kalkanı manuel kullanılamaz; 1 gün giriş yapmadığında otomatik devreye girer.",
      );
    }

    const isCrateBoost = boostId === "meta_crate_speedup" || boostId === "meta_crate_upgrade";
    const slotIndex = data?.slotIndex == null ? null : Number(data.slotIndex);
    if (boostId === "meta_crate_upgrade" && (!Number.isInteger(slotIndex) || slotIndex < 0 || slotIndex > 3)) {
      throw fail("invalid-argument", "Yükseltilecek kasa slotu seçilmelidir (0-3).");
    }

    const time = now();
    const proActive = await isPro(uid);
    const actKey = "activate__" + requestId;

    // Pre-validate match crate eligibility before touching wallet inventory (skip if replaying).
    if (isCrateBoost) {
      const preSnap = await db.ref("economyState/" + uid).get();
      const preState = normalizeWallet(preSnap.exists() ? preSnap.val() : null);
      const preMb = normalize(preState.metaBoosts);
      if (!preMb.claims[actKey]) {
        if (!matchCrates) {
          throw fail("failed-precondition", "Maç kasası servisi şu anda kullanılamıyor.");
        }
        await matchCrates.validateBoostAction(uid, boostId, slotIndex, time);
      }
    }

    let txError = null;
    let replayed = false;
    let receipt = null;

    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      txError = null;
      replayed = false;
      receipt = null;
      const state = normalizeWallet(raw);
      const mb = normalize(state.metaBoosts);
      state.metaBoosts = mb;

      if (mb.claims[actKey]) {
        const existing = mb.claims[actKey];
        if (existing.boostId !== boostId) {
          txError = fail("already-exists", "Bu işlem kimliği başka bir takviye için kullanıldı.");
          return raw;
        }
        replayed = true;
        receipt = existing;
        return state;
      }

      const currentStock = mb.inventory[boostId] || 0;
      if (currentStock <= 0) {
        txError = fail("failed-precondition", "Çantanda bu takviyeden kalmadı.");
        return raw;
      }

      if (boostId === "meta_extra_spin") {
        mb.inventory[boostId] = currentStock - 1;
        if (mb.inventory[boostId] <= 0) delete mb.inventory[boostId];
        mb.extraSpins += 1;
        receipt = {
          kind: "activate",
          boostId,
          extraSpinsAfter: mb.extraSpins,
          at: time,
        };
      } else if (boostId === "meta_pass_step") {
        const season = seasonPass.currentSeason(time);
        const currentSp = seasonPass.totalSp(state, season, time);
        const level = Math.min(seasonPass.STEPS, Math.floor(currentSp / seasonPass.STEP_SP));
        if (level >= seasonPass.STEPS) {
          txError = fail(
              "failed-precondition",
              `Sezon Rotası'nda zaten son kademedesin (${seasonPass.STEPS}/${seasonPass.STEPS}).`,
          );
          return raw;
        }
        mb.inventory[boostId] = currentStock - 1;
        if (mb.inventory[boostId] <= 0) delete mb.inventory[boostId];
        mb.seasonBonusSteps[season.id] = (mb.seasonBonusSteps[season.id] || 0) + 1;
        const nextSp = seasonPass.totalSp(state, season, time);
        receipt = {
          kind: "activate",
          boostId,
          seasonId: season.id,
          levelBefore: level,
          levelAfter: Math.min(seasonPass.STEPS, Math.floor(nextSp / seasonPass.STEP_SP)),
          at: time,
        };
      } else if (boostId === "meta_crate_speedup" || boostId === "meta_crate_upgrade") {
        mb.inventory[boostId] = currentStock - 1;
        if (mb.inventory[boostId] <= 0) delete mb.inventory[boostId];
        receipt = {
          kind: "activate",
          boostId,
          ...(slotIndex != null ? {slotIndex} : {}),
          at: time,
        };
      } else if (def.kind === "timed") {
        const prevExpiresAt = mb.active[boostId]?.expiresAt || 0;
        const durationMs = def.durationMs || DEFAULT_DURATION_MS;
        const expiresAt = Math.max(time, prevExpiresAt) + durationMs;
        mb.inventory[boostId] = currentStock - 1;
        if (mb.inventory[boostId] <= 0) delete mb.inventory[boostId];
        mb.active[boostId] = {
          activatedAt: time,
          expiresAt,
        };
        receipt = {
          kind: "activate",
          boostId,
          previousExpiresAt: prevExpiresAt,
          expiresAt,
          at: time,
        };
      } else {
        txError = fail("failed-precondition", "Bu takviye etkinleştirilemiyor.");
        return raw;
      }

      mb.claims[actKey] = receipt;
      state.createdAt ||= time;
      state.updatedAt = time;
      return state;
    });

    if (txError) throw txError;

    let crateResult = null;
    if (isCrateBoost && matchCrates) {
      try {
        crateResult = boostId === "meta_crate_speedup" ?
          await matchCrates.applyBoostSpeedup(uid, requestId, time) :
          await matchCrates.applyBoostUpgrade(uid, slotIndex, requestId, time);
      } catch (err) {
        if (!replayed) {
          await rollbackCrateBoost(uid, boostId, actKey, time);
        }
        throw err;
      }
    }

    const finalState = normalizeWallet(tx.snapshot.val());
    if (!replayed) {
      await project(db, uid, finalState, {walletOnly: true});
    }

    const proWarning = boostId === "meta_ad_free_day" && proActive ?
      "Linkball Pro aboneliğin zaten reklamsız deneyim sağlıyor." : null;

    return {
      ok: true,
      activated: !replayed,
      replayed,
      boostId,
      proWarning,
      receipt: receipt || finalState.metaBoosts.claims[actKey] || null,
      ...(crateResult ? {crateResult} : {}),
      ...view(finalState, time, {proActive}),
    };
  }

  return {
    getMetaBoosts,
    activateMetaBoost,
  };
}

module.exports = {
  CONFIG,
  CATALOG,
  BY_ID,
  IDS,
  DEFAULT_DURATION_MS,
  GAMEPLAY_COIN_SOURCES,
  CRATE_DROP_RATES,
  CRATE_POOL_WEIGHTS,
  WHEEL_POOL_WEIGHTS,
  TACTICS_CRATE_POOL_WEIGHTS,
  hashRoll,
  pickWeighted,
  normalize,
  isBoostActive,
  coinMultiplierFor,
  seasonXpMultiplierFor,
  grantMetaBoost,
  rollCrateBonusBoost,
  pickWheelMetaBoost,
  pickTacticsCrateMetaBoost,
  consumeStreakShieldInWallet,
  projection,
  view,
  createService,
};
