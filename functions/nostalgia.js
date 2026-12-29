"use strict";
const {RewardError} = require("./rewarded_ads");
const baseCatalog = require("./config/nostalgia_catalog.json");
const expansion = require("./config/five_mode_expansion.json");
const Finals = require("./story_finals");
const catalog = {...baseCatalog, chapters: [...baseCatalog.chapters, ...expansion.nostalgia]};
const tasks = Object.fromEntries(catalog.chapters.flatMap((c) => c.tasks.map((t) => [t.id, t])));
const stateOf = (raw) => ({completed: {}, hints: {}, rewards: {}, ...raw});
const fail = (code, message) => {
  throw new RewardError(code, message);
};
function taskOf(input) {
  if (input.version !== catalog.version) fail("failed-precondition", "Nostalji içeriğini güncelle.");
  if (typeof input.taskId !== "string" || !Object.hasOwn(tasks, input.taskId)) {
    fail("invalid-argument", "Geçersiz nostalji görevi.");
  }
  return tasks[input.taskId];
}
function accepts(task, answers) {
  return Array.isArray(answers) && answers.length === task.answerKeys.length &&
    answers.every((key, i) => typeof key === "string" && key === task.answerKeys[i]);
}
function createService({db, documentRef, grantCoins, grantXp, chargeHint, isPro, now = Date.now}) {
  const attempts = require("./story_attempts").create({db, now});
  const ref = documentRef || ((uid) => db.ref("nostalgiaState/" + uid));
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
  function available(state, task) {
    const chapter = catalog.chapters.find((c) => c.id === task.chapterId);
    if (chapter.tasks[1].id === task.id && !state.completed[chapter.tasks[0].id]) {
      fail("failed-precondition", "Önce ilk görevi eşitle.");
    }
  }
  function accrue(s) {
    const earn = (id, coins, xp) => {
      s.rewards[id] ||= {coins, xp, earnedAt: now(), settled: false};
    };
    for (const c of catalog.chapters) {
      for (const t of c.tasks) {
        if (s.completed[t.id]) earn(t.id, catalog.economy.task.coins, catalog.economy.task.xp);
      }
      if (c.tasks.every((t) => s.completed[t.id])) {
        earn(c.id, catalog.economy.chapter.coins, catalog.economy.chapter.xp);
      }
    }
    // Keep the original album target and receipt: earned finals never reset.
    if (baseCatalog.chapters.every((c) => c.tasks.every((t) => s.completed[t.id]))) {
      earn("album", catalog.economy.final.coins, catalog.economy.final.xp);
    }
    // All 15 periods (base + expansion): the expansion's own closing receipt.
    if (catalog.chapters.every((c) => c.tasks.every((t) => s.completed[t.id]))) {
      earn(Finals.KEY, Finals.FINALS.turkish_nostalgia.coins, Finals.FINALS.turkish_nostalgia.xp);
    }
    return s;
  }
  async function reconcile(uid) {
    // Only server-confirmed progress is eligible. Preserve every existing receipt.
    await ref(uid).transaction((raw) => accrue(stateOf(raw)));
  }
  async function settle(uid) {
    const state = await get(uid);
    for (const [id, reward] of Object.entries(state.rewards)) {
      if (reward.settled) continue;
      const receipt = "nostalgia_v2__" + id;
      await grantCoins(uid, receipt, "turkish_nostalgia", id, reward.coins, "nostalgia-v2");
      await grantXp(uid, receipt, reward.xp);
      await change(uid, (s) => {
        s.rewards[id].settled = true;
      });
    }
  }
  async function status(uid, eligible = true) {
    await reconcile(uid);
    if (eligible) await settle(uid);
    const s = await get(uid);
    return {version: catalog.version, completed: s.completed, hints: s.hints, rewards: s.rewards,
      hintTexts: Object.fromEntries(Object.keys(s.hints).filter((id) => tasks[id]?.strongHint)
          .map((id) => [id, tasks[id].strongHint])),
      expansionFinal: Finals.view("turkish_nostalgia", s.rewards),
      // The app asset has no answers: every solved task's answer and story come from here.
      results: Object.fromEntries(Object.keys(s.completed).filter((id) => tasks[id])
          .map((id) => [id, tasks[id].result || {answer: tasks[id].answerKeys.map((k) =>
            tasks[id].options.find((o) => o.id === k).label).join(" → "), story: tasks[id].explanation,
          sources: tasks[id].sources}])),
      pro: eligible && await isPro(uid), rewardEligible: eligible};
  }
  async function submit(uid, input, eligible = true) {
    const task = taskOf(input);
    await attempts.before(uid, "nostalgia", task.id);
    if (!accepts(task, input.answers)) {
      await attempts.wrong(uid, "nostalgia", task.id, input.answers);
      return {correct: false};
    }
    await attempts.solved(uid, "nostalgia", task.id);
    await change(uid, (s) => {
      available(s, task);
      s.completed[task.id] ||= now();
      accrue(s);
    });
    return {correct: true, ...await status(uid, eligible)};
  }
  async function hint(uid, input, eligible = true) {
    const task = taskOf(input);
    await documentRef?.guardHint?.(uid, task.id);
    if (task.expansion) fail("failed-precondition", "Bu pakette ücretsiz ipucunu kullan.");
    if (!eligible) fail("permission-denied", "Güçlü yardım için Google hesabına bağlan.");
    const state = await get(uid);
    available(state, task);
    if (!state.hints[task.id]) {
      // The canonical wallet receipt makes concurrent requests and crash retries
      // safe. Pro is evaluated on the server, never accepted from the caller.
      if (!await isPro(uid)) await chargeHint(uid, task.id, catalog.economy.hintPrice);
      await change(uid, (s) => {
        s.hints[task.id] = true;
      });
    }
    return status(uid, eligible);
  }
  return {status, submit, hint};
}
module.exports = {catalog, tasks, accepts, createService};
