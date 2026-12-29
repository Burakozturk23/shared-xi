"use strict";
const {RewardError} = require("./rewarded_ads");
const baseCatalog = require("./config/journey_catalog.json");
const expansion = require("./config/five_mode_expansion.json");
const Finals = require("./story_finals");
// Per solved career, per complete chapter, and the original 32-career finale.
const REWARDS = Object.freeze({player: {coins: 20, xp: 40}, chapter: {coins: 80, xp: 120},
  final: {coins: 150, xp: 300}});
const catalog = {...baseCatalog, chapters: [...baseCatalog.chapters, ...[expansion.journey]]};
const chapters = catalog.chapters;
const journeys = Object.fromEntries(chapters.flatMap((c) => c.journeys.map((j) => [j.id, j])));
const fail = (code, text) => {
  throw new RewardError(code, text);
};
const stateOf = (raw) => ({journeys: {}, hints: {}, rewards: {}, favorites: [], ...raw});
function taskOf(input) {
  const journey = typeof input.journeyId === "string" && Object.hasOwn(journeys, input.journeyId) ?
    journeys[input.journeyId] : null;
  const index = journey?.tasks.findIndex((t) => t.id === input.taskId) ?? -1;
  if (!journey || index < 0) fail("invalid-argument", "Geçersiz kariyer görevi.");
  return {journey, task: journey.tasks[index], index};
}
function accepts(task, keys) {
  if (!Array.isArray(keys) || keys.length !== task.requiredCount || new Set(keys).size !== keys.length) return false;
  const options = Object.fromEntries(task.options.map((o) => [o.key, o.label]));
  if (keys.some((k) => typeof k !== "string" || !Object.hasOwn(options, k))) return false;
  return task.type === "timeline" ? keys.every((k, i) => options[k] === options[task.answerKeys[i]]) :
    keys.every((k) => task.answerKeys.includes(k));
}
// The app asset no longer carries answers: after a correct answer the server
// returns the explanation, and bought coin/ad hints are computed here.
function resultOf(task) {
  if (task.result) return task.result;
  const label = (k) => task.options.find((o) => o.key === k)?.label;
  return {answer: task.answerKeys.map(label).join(task.type === "timeline" ? " → " : ", "), story: task.explanation};
}
function assistOf(task, hints) {
  if (task.expansion || !hints || !(hints.coin || hints.ad)) return null;
  const label = (k) => task.options.find((o) => o.key === k)?.label;
  if (task.type === "timeline") {
    return {eliminated: [],
      text: "Doğru başlangıç: " + task.answerKeys.slice(0, hints.coin ? 2 : 1).map(label).join(" → ")};
  }
  if (task.type === "missingClub" && !hints.coin) {
    return {eliminated: [], text: "Kulübün ilk harfi: " + [...label(task.answerKeys[0])][0]};
  }
  const wrong = task.options.filter((o) => !task.answerKeys.includes(o.key)).map((o) => o.key);
  return hints.coin ? {eliminated: wrong, text: "Yanlış seçenekler elendi. Kalan seçeneklerden cevabını oluştur."} :
    {eliminated: wrong.slice(0, 2), text: "İki yanlış seçenek elendi."};
}
function createService({db, documentRef, grantCoins, grantXp, chargeHint, projectBadges, now = Date.now}) {
  const attempts = require("./story_attempts").create({db, now});
  const ref = documentRef || ((uid) => db.ref("journeyRewardState/" + uid));
  const get = async (uid) => stateOf((await ref(uid).get()).val());
  async function change(uid, fn) {
    let error;
    const tx = await ref(uid).transaction((raw) => {
      error = null;
      const state = stateOf(raw);
      try {
        fn(state); return state;
      } catch (e) {
        error = e; return raw;
      }
    });
    if (error) throw error;
    return stateOf(tx.snapshot.val());
  }
  function earned(state, id, coins, xp) {
    state.rewards[id] ||= {coins, xp, earnedAt: now(), settled: false};
  }
  function counts(state) {
    return baseCatalog.chapters.map((c) => c.journeys.filter((j) => state.journeys[j.id]?.solved === 4).length);
  }
  function accrue(s) {
    for (const c of chapters) {
      for (const j of c.journeys) {
        if (s.journeys[j.id]?.solved === 4) earned(s, "player__" + j.id, REWARDS.player.coins, REWARDS.player.xp);
      }
      if (c.journeys.every((j) => s.journeys[j.id]?.solved === 4)) {
        earned(s, "chapter__" + (chapters.indexOf(c) + 1), REWARDS.chapter.coins, REWARDS.chapter.xp);
      }
    }
    // Original 32-career finale and badge requirements remain stable.
    if (counts(s).every((n) => n === 8)) earned(s, "final", REWARDS.final.coins, REWARDS.final.xp);
    // All 40 careers (base + expansion): the expansion's own closing receipt.
    if (Object.values(journeys).every((j) => s.journeys[j.id]?.solved === 4)) {
      earned(s, Finals.KEY, Finals.FINALS.player_journey.coins, Finals.FINALS.player_journey.xp);
    }
  }
  async function settle(uid) {
    const state = await get(uid);
    for (const [id, reward] of Object.entries(state.rewards)) {
      if (reward.settled) continue;
      await grantCoins(uid, "journey_v1__" + id, "player_journey", id, reward.coins, "journey-v1");
      if (reward.xp) await grantXp(uid, id, reward.xp);
      await change(uid, (s) => {
        s.rewards[id].settled = true;
      });
    }
    await projectBadges(uid, counts(state));
  }
  async function status(uid, eligible = true) {
    await change(uid, accrue);
    if (eligible) await settle(uid);
    const s = await get(uid);
    const completed = Object.keys(journeys).filter((id) => s.journeys[id]?.solved === 4);
    return {ok: true, version: catalog.version, rewardEligible: eligible, completed, progress: s.journeys,
      hints: s.hints, rewards: s.rewards, favorites: s.favorites, chapterCounts: counts(s),
      results: Object.fromEntries(Object.values(journeys).flatMap((j) => j.tasks
          .filter((t, i) => i < (s.journeys[j.id]?.solved || 0)).map((t) => [t.id, resultOf(t)]))),
      assist: Object.fromEntries(Object.values(journeys).flatMap((j) => j.tasks
          .map((t) => [t.id, assistOf(t, s.hints[t.id])]).filter(([, v]) => v))),
      finalUnlocked: counts(s).every((n) => n === 8), hintPrice: 10,
      playerReward: REWARDS.player, chapterReward: REWARDS.chapter, finalReward: REWARDS.final,
      expansionFinal: Finals.view("player_journey", s.rewards)};
  }
  async function submit(uid, input, eligible = true) {
    if (input.version !== catalog.version) fail("failed-precondition", "Uygulamanı güncelle.");
    const {journey, task, index} = taskOf(input);
    await attempts.before(uid, "player_journey", task.id);
    if (!accepts(task, input.answers)) {
      await attempts.wrong(uid, "player_journey", task.id, input.answers);
      fail("invalid-argument", "Cevap doğrulanamadı.");
    }
    await attempts.solved(uid, "player_journey", task.id);
    await change(uid, (s) => {
      const progress = s.journeys[journey.id] ||= {solved: 0};
      if (index > progress.solved) fail("failed-precondition", "Önceki aşamaların eşitlenmesi bekleniyor.");
      if (index === progress.solved) progress.solved++;
      if (progress.solved === 4) progress.completedAt ||= now();
      accrue(s);
    });
    return status(uid, eligible);
  }
  async function favorites(uid, input, eligible = true) {
    if (!eligible) fail("permission-denied", "Vitrin için Google hesabına bağlan.");
    const ids = input.ids;
    if (!Array.isArray(ids) || ids.length > 3 || new Set(ids).size !== ids.length ||
      ids.some((id) => typeof id !== "string" || !Object.hasOwn(journeys, id))) {
      fail("invalid-argument", "En fazla üç farklı kariyer seç.");
    }
    await change(uid, (s) => {
      if (ids.some((id) => s.journeys[id]?.solved !== 4)) fail("permission-denied", "Önce bu kariyeri tamamla.");
      s.favorites = ids;
    });
    return status(uid, eligible);
  }
  async function hint(uid, input, eligible = true) {
    const {task, index, journey} = taskOf(input);
    await documentRef?.guardHint?.(uid, task.id);
    if (!eligible) fail("permission-denied", "Ek yardım için Google hesabına bağlan.");
    if (task.expansion) fail("failed-precondition", "Bu pakette ücretsiz ipucunu kullan.");
    const s = await get(uid);
    if (index > (s.journeys[journey.id]?.solved || 0)) fail("failed-precondition", "Önceki aşamayı eşitle.");
    // Debit receipt persists in the canonical wallet. A crash before entitlement
    // creation is repaired by retrying exactly this task, never charging again.
    await chargeHint(uid, task.id, 10);
    await change(uid, (latest) => {
      (latest.hints[task.id] ||= {}).coin = true;
    });
    return status(uid, eligible);
  }
  async function prepareReward(uid, placement, input = {}) {
    const s = await get(uid);
    if (placement === "story_double") {
      const chapter = input.chapter;
      if (!Number.isInteger(chapter) || chapter < 1 || chapter > chapters.length) {
        fail("invalid-argument", "Geçersiz bölüm.");
      }
      if (!s.rewards["chapter__" + chapter]?.settled || s.rewards["double__" + chapter]) {
        fail("failed-precondition", "Bölüm bonusu hazır değil veya zaten alındı.");
      }
      return {amount: 80, claimKey: "story_double__" + chapter, context: {chapter}};
    }
    if (placement !== "story_hint") fail("invalid-argument", "Geçersiz yardım.");
    const {task, index, journey} = taskOf(input);
    await documentRef?.guardHint?.(uid, task.id);
    if (task.expansion) fail("failed-precondition", "Bu pakette ücretsiz ipucunu kullan.");
    if (index !== (s.journeys[journey.id]?.solved || 0) || s.hints[task.id]?.ad || s.hints[task.id]?.coin) {
      fail("failed-precondition", "Bu aşama için yardım hazır değil veya zaten açıldı.");
    }
    return {amount: 0, claimKey: "story_hint__" + task.id, context: {journeyId: journey.id, taskId: task.id}};
  }
  async function settleReward(uid, receipt) {
    await change(uid, (s) => {
      if (receipt.placement === "story_double") {
        const chapter = receipt.context?.chapter;
        if (!s.rewards["chapter__" + chapter]) fail("failed-precondition", "Bölüm tamamlanmamış.");
        earned(s, "double__" + chapter, 80, 0);
      } else if (receipt.placement === "story_hint") {
        const {task} = taskOf(receipt.context || {});
        (s.hints[task.id] ||= {}).ad = true;
      } else fail("invalid-argument", "Geçersiz reklam.");
    });
    await settle(uid);
  }
  return {status, submit, favorites, hint, prepareReward, settleReward};
}
module.exports = {createService, catalog, accepts, journeys, REWARDS};
