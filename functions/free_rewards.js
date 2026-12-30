"use strict";
const crypto = require("node:crypto");
const {RewardError, dayKey} = require("./rewarded_ads");
const dailyReturn = require("./daily_return");

const CONFIG_ID = "free-rewards-v1";
const PIGGY_RATE = 0.5;
const PIGGY_DAILY_CAP = 50;
const PIGGY_MATCH_SOURCES = Object.freeze(new Set([
  "ranked_match",
  "daily_match",
  "squad_challenge",
  "daily_question",
  "daily_footballer_reward",
  "daily_word_reward",
  "career_transfer",
  "mystery_chain",
  "choice_completion",
  "three_modes",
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
]));

const FREE_GIFT_TIERS = Object.freeze([
  Object.freeze({id: "coins_25", weight: 55, coins: 25, supportItemId: null, label: "+25 Link Coin"}),
  Object.freeze({id: "coins_40", weight: 25, coins: 40, supportItemId: null, label: "+40 Link Coin"}),
  Object.freeze({
    id: "hint_plus_10",
    weight: 15,
    coins: 10,
    supportItemId: "boost_basic",
    label: "+1 İpucu & +10 Link Coin",
  }),
  Object.freeze({id: "coins_65", weight: 5, coins: 65, supportItemId: null, label: "+65 Link Coin"}),
]);

const WHEEL_SLICES = Object.freeze([
  Object.freeze({
    index: 0, id: "coins_10", label: "+10", title: "+10 Link Coin",
    kind: "coins", coins: 10, supportItemId: null, weight: 26,
  }),
  Object.freeze({
    index: 1, id: "coins_15", label: "+15", title: "+15 Link Coin",
    kind: "coins", coins: 15, supportItemId: null, weight: 24,
  }),
  Object.freeze({
    index: 2, id: "coins_25", label: "+25", title: "+25 Link Coin",
    kind: "coins", coins: 25, supportItemId: null, weight: 18,
  }),
  Object.freeze({
    index: 3, id: "hint_basic", label: "İpucu", title: "+1 Temel İpucu",
    kind: "support", coins: 0, supportItemId: "boost_basic", weight: 11,
  }),
  Object.freeze({
    index: 4, id: "coins_35", label: "+35", title: "+35 Link Coin",
    kind: "coins", coins: 35, supportItemId: null, weight: 9,
  }),
  Object.freeze({
    index: 5, id: "hint_strong", label: "Güçlü", title: "+1 Güçlü İpucu",
    kind: "support", coins: 0, supportItemId: "boost_strong", weight: 6,
  }),
  Object.freeze({
    index: 6, id: "meta_boost", label: "Takviye", title: "+1 Meta Takviye",
    kind: "meta_boost", coins: 0, supportItemId: null, metaBoostPool: true, weight: 4,
  }),
  Object.freeze({
    index: 7,
    id: "jackpot_100", label: "100 ★", title: "+100 Link Coin", kind: "jackpot", coins: 100,
    supportItemId: null, weight: 2,
  }),
]);

function roll(uid, key) {
  return parseInt(
      crypto.createHash("sha256").update(String(uid) + "|" + String(key)).digest("hex").slice(0, 13),
      16,
  ) / 2 ** 52;
}

function pickWeighted(rows, uid, key) {
  const total = rows.reduce((sum, item) => sum + item.weight, 0);
  let target = roll(uid, key) * total;
  let picked = rows[rows.length - 1];
  for (const item of rows) {
    target -= item.weight;
    if (target < 0) {
      picked = item;
      break;
    }
  }
  return picked;
}

function pickFreeGift(uid, day) {
  return pickWeighted(FREE_GIFT_TIERS, uid, "free_gift|" + day);
}

function pickWheelSlice(uid, day) {
  return pickWeighted(WHEEL_SLICES, uid, "daily_wheel|" + day);
}

function dayState(raw, day) {
  const sameDay = raw && typeof raw === "object" && raw.dayKey === day;
  const src = sameDay ? raw : {};
  const fg = src.freeGift && typeof src.freeGift === "object" ? src.freeGift : {};
  const pb = src.piggyBank && typeof src.piggyBank === "object" ? src.piggyBank : {};
  const dw = src.dailyWheel && typeof src.dailyWheel === "object" ? src.dailyWheel : {};
  return {
    dayKey: day,
    freeGift: {
      claimed: fg.claimed === true,
      claimedAt: Number.isSafeInteger(fg.claimedAt) ? fg.claimedAt : 0,
      reward: fg.reward && typeof fg.reward === "object" ? {...fg.reward} : null,
      ticketId: fg.ticketId ? String(fg.ticketId) : null,
    },
    piggyBank: {
      accumulated: Number.isSafeInteger(pb.accumulated) ?
        Math.max(0, Math.min(PIGGY_DAILY_CAP, pb.accumulated)) : 0,
      cap: PIGGY_DAILY_CAP,
      claimed: pb.claimed === true,
      doubled: pb.doubled === true,
      paidCoins: Number.isSafeInteger(pb.paidCoins) ? Math.max(0, pb.paidCoins) : 0,
      claimedAt: Number.isSafeInteger(pb.claimedAt) ? pb.claimedAt : 0,
      matches: Number.isSafeInteger(pb.matches) ? Math.max(0, pb.matches) : 0,
    },
    dailyWheel: {
      spun: dw.spun === true,
      spunAt: Number.isSafeInteger(dw.spunAt) ? dw.spunAt : 0,
      sliceIndex: Number.isSafeInteger(dw.sliceIndex) ? dw.sliceIndex : null,
      reward: dw.reward && typeof dw.reward === "object" ? {...dw.reward} : null,
      extraSpinsUsed: Number.isSafeInteger(dw.extraSpinsUsed) ? Math.max(0, dw.extraSpinsUsed) : 0,
    },
  };
}

function recordMatchPiggy(state, sourceType, amount, now = Date.now()) {
  if (!PIGGY_MATCH_SOURCES.has(sourceType) || !Number.isSafeInteger(amount) || amount <= 0) {
    return 0;
  }
  const day = dayKey(now);
  const fr = dayState(state.freeRewards, day);
  state.freeRewards = fr;
  const pb = fr.piggyBank;
  if (pb.claimed || pb.accumulated >= PIGGY_DAILY_CAP) {
    return 0;
  }
  const add = Math.min(PIGGY_DAILY_CAP - pb.accumulated, Math.max(2, Math.ceil(amount * PIGGY_RATE)));
  pb.accumulated += add;
  pb.matches += 1;
  return add;
}

function createService({
  db,
  normalize,
  project,
  grantCoins,
  isLinked,
  isPro,
  hintsLive,
  rewardedStatus,
  hasPendingTicket,
  now = Date.now,
}) {
  const walletRef = (uid) => db.ref("economyState/" + uid);

  async function buildStatus(uid, rawState, platform = "android") {
    const time = now();
    const day = dayKey(time);
    const state = normalize(rawState);
    const fr = dayState(state.freeRewards, day);
    const [linked, pro, bonus] = await Promise.all([
      isLinked(uid),
      isPro(uid),
      rewardedStatus(uid, platform),
    ]);
    const doubledAmount = Math.min(PIGGY_DAILY_CAP * 2, fr.piggyBank.accumulated * 2);
    const pendingTicket = bonus?.freeRewardsPendingTicket || null;
    const dailyBonus = {
      enabled: Boolean(bonus?.enabled),
      amount: Number.isSafeInteger(bonus?.amount) ? bonus.amount : 0,
      remaining: Number.isSafeInteger(bonus?.remaining) ? bonus.remaining : 0,
      dailyLimit: Number.isSafeInteger(bonus?.dailyLimit) ? bonus.dailyLimit : 0,
      pro: Boolean(bonus?.pro),
      testingOnly: Boolean(bonus?.testingOnly),
    };
    const MB = require("./meta_boosts");
    const extraSpins = Number.isSafeInteger(state.metaBoosts?.extraSpins) ?
      Math.max(0, state.metaBoosts.extraSpins) : 0;
    const doubleWheelActive = MB.isBoostActive(state, "meta_double_wheel", time);
    const wheelReady = !fr.dailyWheel.spun || extraSpins > 0;
    const readyCount =
      (!fr.freeGift.claimed ? 1 : 0) +
      (fr.piggyBank.accumulated > 0 && !fr.piggyBank.claimed ? 1 : 0) +
      (dailyBonus.enabled && dailyBonus.remaining > 0 ? 1 : 0) +
      (wheelReady ? 1 : 0);

    return {
      ok: true,
      dayKey: day,
      resetTimeZone: "Europe/Istanbul",
      linked: Boolean(linked),
      pro: Boolean(pro),
      freeGift: {
        ready: !fr.freeGift.claimed,
        claimed: fr.freeGift.claimed,
        claimedAt: fr.freeGift.claimedAt,
        reward: fr.freeGift.reward,
      },
      piggyBank: {
        ...fr.piggyBank,
        doubledAmount,
      },
      dailyBonus,
      dailyWheel: {
        ready: wheelReady,
        spun: fr.dailyWheel.spun,
        spunAt: fr.dailyWheel.spunAt,
        sliceIndex: fr.dailyWheel.sliceIndex,
        reward: fr.dailyWheel.reward,
        extraSpins,
        extraSpinsUsed: fr.dailyWheel.extraSpinsUsed,
        doubleActive: doubleWheelActive,
        slices: WHEEL_SLICES,
      },
      pendingTicket,
      readyCount,
    };
  }

  async function status(uid, platform = "android") {
    const raw = (await walletRef(uid).get()).val();
    return buildStatus(uid, raw, platform);
  }

  async function prepareReward(uid, placement) {
    const day = dayKey(now());
    const state = normalize((await walletRef(uid).get()).val());
    const fr = dayState(state.freeRewards, day);
    if (placement === "free_gift_ad") {
      if (fr.freeGift.claimed) return null;
      const tier = pickFreeGift(uid, day);
      return {
        amount: tier.coins,
        claimKey: "free_gift__" + day,
        context: {dayKey: day, tierId: tier.id, supportItemId: tier.supportItemId},
      };
    }
    if (placement === "piggy_bank_double") {
      if (fr.piggyBank.claimed || !(fr.piggyBank.accumulated > 0)) return null;
      const amount = Math.min(PIGGY_DAILY_CAP * 2, fr.piggyBank.accumulated * 2);
      return {
        amount,
        claimKey: "piggy_bank__" + day,
        context: {dayKey: day, baseAmount: fr.piggyBank.accumulated},
      };
    }
    return null;
  }

  async function settleReward(uid, receipt) {
    const time = now();
    const day = receipt?.context?.dayKey || receipt?.dayKey || dayKey(time);
    const live = await hintsLive(uid);

    if (receipt.placement === "free_gift_ad") {
      const tier = FREE_GIFT_TIERS.find((t) => t.id === receipt?.context?.tierId) || pickFreeGift(uid, day);
      let needCoins = false;
      const tx = await walletRef(uid).transaction((raw) => {
        const e = normalize(raw);
        const fr = dayState(e.freeRewards, day);
        e.freeRewards = fr;
        if (!fr.freeGift.claimed) {
          let overflowCoins = 0;
          if (tier.supportItemId) {
            require("./hints").markWallet(e, live);
            const sup = dailyReturn.grantSupport(
                e, "free_gift_sup__" + day, tier.supportItemId, "free_gift", day, time,
            );
            overflowCoins = sup?.receipt?.coins || 0;
          }
          fr.freeGift = {
            claimed: true,
            claimedAt: time,
            ticketId: receipt.id || null,
            reward: {
              id: tier.id,
              label: tier.label,
              title: tier.label,
              kind: tier.supportItemId ? "combo" : "coins",
              coins: tier.coins,
              supportItemId: tier.supportItemId,
              overflowCoins,
            },
          };
          e.createdAt = e.createdAt || time;
          e.updatedAt = time;
        }
        needCoins = tier.coins > 0 && !e.claims["free_gift__" + day];
        return e;
      });
      await project(db, uid, normalize(tx.snapshot.val()), {
        itemIds: tier.supportItemId ? [tier.supportItemId] : [],
        claimIds: ["support_overflow__free_gift__" + day],
      });
      if (needCoins) {
        await grantCoins(uid, "free_gift__" + day, "free_gift", day, tier.coins, CONFIG_ID);
      }
      return;
    }

    if (receipt.placement === "piggy_bank_double") {
      let paidCoins = 0;
      let needCoins = false;
      const tx = await walletRef(uid).transaction((raw) => {
        const e = normalize(raw);
        const fr = dayState(e.freeRewards, day);
        e.freeRewards = fr;
        const pb = fr.piggyBank;
        if (!pb.claimed) {
          paidCoins = Math.min(PIGGY_DAILY_CAP * 2, Math.max(receipt.amount || 0, pb.accumulated * 2));
          if (paidCoins <= 0) return e;
          pb.claimed = true;
          pb.doubled = true;
          pb.paidCoins = paidCoins;
          pb.claimedAt = time;
          e.createdAt = e.createdAt || time;
          e.updatedAt = time;
        } else {
          paidCoins = pb.paidCoins;
        }
        needCoins = paidCoins > 0 && !e.claims["piggy_bank__" + day];
        return e;
      });
      await project(db, uid, normalize(tx.snapshot.val()), {walletOnly: true});
      if (needCoins) {
        await grantCoins(uid, "piggy_bank__" + day, "piggy_bank", day, paidCoins, CONFIG_ID);
      }
    }
  }

  async function claimPiggy(uid, platform = "android") {
    if (hasPendingTicket && await hasPendingTicket(uid, "piggy_bank_double")) {
      throw new RewardError("failed-precondition", "Kumbara reklam doğrulaması bekleniyor.");
    }
    const time = now();
    const day = dayKey(time);
    let granted = false;
    let paidCoins = 0;
    let needCoins = false;
    let error = null;

    const tx = await walletRef(uid).transaction((raw) => {
      error = null;
      const e = normalize(raw);
      const fr = dayState(e.freeRewards, day);
      e.freeRewards = fr;
      const pb = fr.piggyBank;
      if (pb.claimed) {
        granted = false;
        paidCoins = pb.paidCoins;
        needCoins = paidCoins > 0 && !e.claims["piggy_bank__" + day];
        return e;
      }
      if (!(pb.accumulated > 0)) {
        error = new RewardError("failed-precondition", "Kumbarada biriken Link Coin yok.");
        return raw;
      }
      granted = true;
      paidCoins = pb.accumulated;
      pb.claimed = true;
      pb.doubled = false;
      pb.paidCoins = paidCoins;
      pb.claimedAt = time;
      e.createdAt = e.createdAt || time;
      e.updatedAt = time;
      needCoins = !e.claims["piggy_bank__" + day];
      return e;
    });
    if (error) throw error;

    let finalState = normalize(tx.snapshot.val());
    await project(db, uid, finalState, {walletOnly: true});
    if (needCoins && paidCoins > 0) {
      const res = await grantCoins(uid, "piggy_bank__" + day, "piggy_bank", day, paidCoins, CONFIG_ID);
      if (res?.state) finalState = res.state;
    }
    return {
      ok: true,
      granted,
      alreadyClaimed: !granted,
      coins: paidCoins,
      walletCoins: finalState.balances.coins,
      status: await buildStatus(uid, finalState, platform),
    };
  }

  async function spinWheel(uid, platform = "android") {
    const time = now();
    const day = dayKey(time);
    const live = await hintsLive(uid);
    const MB = require("./meta_boosts");
    const freeRolled = pickWheelSlice(uid, day);
    let granted = false;
    let isExtraSpin = false;
    let wonSlice = freeRolled;
    let reward = null;
    let awardCoins = 0;
    let coinClaimKey = "daily_wheel__" + day;
    let needCoins = false;

    const tx = await walletRef(uid).transaction((raw) => {
      const e = normalize(raw);
      e.metaBoosts = MB.normalize(e.metaBoosts);
      const fr = dayState(e.freeRewards, day);
      e.freeRewards = fr;
      const dw = fr.dailyWheel;
      granted = false;
      isExtraSpin = false;
      awardCoins = 0;
      needCoins = false;

      if (dw.spun && dw.reward && e.metaBoosts.extraSpins <= 0) {
        wonSlice = WHEEL_SLICES[dw.sliceIndex] || freeRolled;
        reward = {...dw.reward};
        awardCoins = Number.isSafeInteger(dw.reward.coins) ? dw.reward.coins : wonSlice.coins;
        coinClaimKey = dw.reward.claimKey || ("daily_wheel__" + day);
        needCoins = awardCoins > 0 && !e.claims[coinClaimKey];
        return e;
      }

      granted = true;
      let spinSeed = "daily_wheel|" + day;
      let claimPrefix = "daily_wheel__" + day;
      if (dw.spun) {
        isExtraSpin = true;
        e.metaBoosts.extraSpins -= 1;
        const nextExtra = dw.extraSpinsUsed + 1;
        dw.extraSpinsUsed = nextExtra;
        spinSeed = "daily_wheel_extra|" + day + "|" + nextExtra;
        claimPrefix = "daily_wheel_extra__" + day + "__" + nextExtra;
        wonSlice = pickWeighted(WHEEL_SLICES, uid, spinSeed);
      } else {
        wonSlice = freeRolled;
      }

      const doubleWheel = MB.isBoostActive(e, "meta_double_wheel", time);
      const mult = doubleWheel ? 2 : 1;
      const sourceType = isExtraSpin ? "daily_wheel_extra" : "daily_wheel";

      if (wonSlice.kind === "meta_boost") {
        const boostId = MB.pickWheelMetaBoost(uid, spinSeed);
        let overflowCoins = 0;
        let boostCount = 0;
        let boostTitle = "";
        let boostRarity = "common";
        for (let i = 1; i <= mult; i++) {
          const key = mult === 1 ? claimPrefix : `${claimPrefix}__${i}`;
          const res = MB.grantMetaBoost(e, key, boostId, sourceType, day, time);
          boostTitle = res.title;
          boostRarity = res.rarity;
          if (res.overflow) overflowCoins += res.convertedCoins || 0;
          else boostCount += 1;
        }
        reward = {
          id: wonSlice.id,
          label: mult > 1 ? `2x ${boostTitle}` : boostTitle,
          title: mult > 1 ? `2x ${boostTitle}` : `+1 ${boostTitle}`,
          kind: "meta_boost",
          coins: 0,
          supportItemId: null,
          metaBoostId: boostId,
          metaBoostTitle: boostTitle,
          metaBoostRarity: boostRarity,
          metaBoostCount: boostCount,
          doubled: doubleWheel,
          overflowCoins,
          claimKey: claimPrefix,
        };
      } else if (wonSlice.supportItemId) {
        require("./hints").markWallet(e, live);
        let overflowCoins = 0;
        for (let i = 1; i <= mult; i++) {
          const key = i === 1 ? claimPrefix : `${claimPrefix}__${i}`;
          const sup = dailyReturn.grantSupport(e, key, wonSlice.supportItemId, sourceType, day, time);
          overflowCoins += sup?.receipt?.coins || 0;
        }
        reward = {
          id: wonSlice.id,
          label: mult > 1 ? `2x ${wonSlice.label}` : wonSlice.label,
          title: mult > 1 ? `${wonSlice.title} (2x)` : wonSlice.title,
          kind: wonSlice.kind,
          coins: 0,
          supportItemId: wonSlice.supportItemId,
          supportCount: mult,
          doubled: doubleWheel,
          overflowCoins,
          claimKey: claimPrefix,
        };
      } else {
        awardCoins = wonSlice.coins * mult;
        coinClaimKey = claimPrefix;
        reward = {
          id: wonSlice.id,
          label: mult > 1 ? `+${awardCoins}` : wonSlice.label,
          title: mult > 1 ? `+${awardCoins} Link Coin (2x)` : wonSlice.title,
          kind: wonSlice.kind,
          coins: awardCoins,
          supportItemId: null,
          doubled: doubleWheel,
          overflowCoins: 0,
          claimKey: claimPrefix,
        };
        needCoins = awardCoins > 0 && !e.claims[coinClaimKey];
      }

      fr.dailyWheel = {
        spun: true,
        spunAt: time,
        sliceIndex: wonSlice.index,
        reward,
        extraSpinsUsed: dw.extraSpinsUsed,
      };
      e.createdAt = e.createdAt || time;
      e.updatedAt = time;
      return e;
    });

    let finalState = normalize(tx.snapshot.val());
    await project(db, uid, finalState, {
      itemIds: reward?.supportItemId ? [reward.supportItemId] : [],
      claimIds: [
        ...(reward?.claimKey ? ["support_overflow__" + reward.claimKey] : []),
        ...(coinClaimKey ? [coinClaimKey] : []),
      ],
    });
    if (needCoins && awardCoins > 0) {
      const res = await grantCoins(uid, coinClaimKey, "daily_wheel", day, awardCoins, CONFIG_ID);
      if (res?.state) finalState = res.state;
    }
    return {
      ok: true,
      granted,
      alreadySpun: !granted,
      extraSpinUsed: isExtraSpin,
      doubled: Boolean(reward?.doubled),
      sliceIndex: wonSlice.index,
      reward,
      walletCoins: finalState.balances.coins,
      status: await buildStatus(uid, finalState, platform),
    };
  }

  return {status, prepareReward, settleReward, claimPiggy, spinWheel};
}

module.exports = {
  CONFIG_ID,
  PIGGY_RATE,
  PIGGY_DAILY_CAP,
  PIGGY_MATCH_SOURCES,
  FREE_GIFT_TIERS,
  WHEEL_SLICES,
  roll,
  pickWeighted,
  pickFreeGift,
  pickWheelSlice,
  dayState,
  recordMatchPiggy,
  createService,
};
