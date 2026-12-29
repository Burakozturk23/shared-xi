"use strict";
const {economySnapshot, economyDiff} = require("./economy_diff");
const {pinCompressedCatalog, readPinnedCatalog} = require("./catalog_pin");
const crypto = require("node:crypto");
const B = require("./boosts");
const H = require("./hints");
const E = require("./arcade_engine");
// İpucu v2 menus (hints/arcade.js).
const adapter = H.register(require("./hints/arcade").arcade({E}));
const energy = require("./energy");
const {dayKey} = require("./rewarded_ads");
const {normalize: nameKey} = require("./daily_words");
const {validId} = require("./career_transfer");
const {countryTr} = require("./countries_tr");
const {catalog, fail, hydrate} = E;
const defaults = {enabled: false, rewardsEnabled: false};
const hash = (s) => crypto.createHash("sha256").update(s).digest("hex");
const state = (s) => ({sessions: {}, active: {}, records: {}, claims: {}, medals: {}, pending: {}, paid: {},
  daily: {}, ...s});
const isSyntheticId = (id) => /^(?:3000|4100)\d{6}$/.test(String(id || ""));
function searchRank(c, p) {
  if ((p.type || "player") !== "player") return p.rank ?? 1e9;
  const base = p.playerId ? c.players[p.playerId] : p;
  const raw = p.rank ?? 1e9;
  const synthetic = isSyntheticId(base?.id || p.id);
  const hasAvatar = Boolean(base?.avatarKey);
  return raw + (synthetic ? 100000 : 0) + (hasAvatar ? 0 : 50000);
}
const disambiguatorCache = new WeakMap();
const burstKitCache = new WeakMap();
function sortedClubNames(c, clubIds) {
  return [...(clubIds || [])]
      .filter((id) => c.clubs?.[id]?.name)
      .sort((a, b) => (c.clubs[b].popularity || 0) - (c.clubs[a].popularity || 0) ||
        c.clubs[a].name.localeCompare(c.clubs[b].name))
      .map((id) => c.clubs[id].name);
}
function clubFor(c, mode, p) {
  let byMode = disambiguatorCache.get(c);
  if (!byMode) {
    byMode = new Map();
    disambiguatorCache.set(c, byMode);
  }
  const bucket = mode === "pyramid" ? "pyramid" : "burst";
  let map = byMode.get(bucket);
  if (!map) {
    map = new Map();
    const pool = bucket === "pyramid" ?
      Object.values(c.entities || {}).filter((x) => x.type === "player") :
      Object.values(c.players || {});
    const groups = new Map();
    for (const row of pool) {
      const key = `${nameKey(row.name)}|${row.countryId || ""}`;
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(row);
    }
    for (const rows of groups.values()) {
      const enriched = rows.map((row) => ({row, clubs: sortedClubNames(c, row.clubs)}));
      const firstCounts = new Map();
      for (const item of enriched) {
        const first = item.clubs[0] || "";
        firstCounts.set(first, (firstCounts.get(first) || 0) + 1);
      }
      const labels = new Map();
      for (const item of enriched) {
        const first = item.clubs[0] || "";
        let label = first;
        if (rows.length > 1 && firstCounts.get(first) > 1) {
          const otherClubs = new Set(enriched.filter((o) => o !== item).flatMap((o) => o.clubs));
          const unique = item.clubs.find((name) => !otherClubs.has(name));
          label = unique || item.clubs.slice(0, 2).join(" · ") || first;
        }
        labels.set(item.row.id, label);
      }
      if (rows.length > 1) {
        const labelCounts = new Map();
        for (const label of labels.values()) labelCounts.set(label, (labelCounts.get(label) || 0) + 1);
        for (const row of rows) {
          const current = labels.get(row.id) || "";
          if (labelCounts.get(current) > 1) {
            const alias = (row.aliases || []).find((a) => nameKey(a) !== nameKey(row.name));
            if (alias) labels.set(row.id, alias);
          }
        }
      }
      for (const [id, label] of labels.entries()) map.set(id, label);
    }
    byMode.set(bucket, map);
  }
  return map.get(p.id) || "";
}
function buildBurstKit(c) {
  let kit = burstKitCache.get(c);
  if (kit) return kit;
  const byClub = new Map();
  for (const p of Object.values(c.players || {})) {
    for (const clubId of p.clubs || []) {
      let arr = byClub.get(clubId);
      if (!arr) {
        arr = [];
        byClub.set(clubId, arr);
      }
      arr.push(p);
    }
  }
  const questions = (c.burst || []).map((q) => {
    const [, a] = String(q.id).split(":");
    const seen = new Set(q.answers || []);
    const extra = [];
    for (const p of byClub.get(a) || []) {
      if (!seen.has(p.id) && E.fitsPair(c, q, p.id)) {
        seen.add(p.id);
        extra.push(p.id);
      }
    }
    extra.sort();
    return {
      ...q,
      right: q.pairType === "clubCountry" ? countryTr(q.right) : q.right,
      answers: [...(q.answers || []), ...extra],
    };
  });
  const players = Object.fromEntries(Object.values(c.players || {}).map((p) => [p.id, {
    id: p.id,
    name: p.name,
    country: p.country ? countryTr(p.country) : "",
    countryId: p.countryId,
    aliases: p.aliases,
    rank: searchRank(c, p),
    club: clubFor(c, "burst", p),
  }]));
  kit = {version: c.version, questions, players};
  burstKitCache.set(c, kit);
  return kit;
}
// Hard Matching mastery: stricter than three stars (14 moves for 8 pairs).
const MATCHING_MASTER_MOVES = 12;
const recordKey = (r) => r.mode === "burst" ? `burst__${r.style}__${r.pairType}` : r.mode + "__" + r.difficulty;
function check(input) {
  if (!["burst", "pyramid", "matching"].includes(input.mode)) fail("invalid-argument", "Geçersiz mod.");
  if (input.style && !["speed", "survival"].includes(input.style) || input.pairType && !["clubClub",
    "clubCountry"].includes(input.pairType) ||
    input.difficulty && !["easy", "normal", "hard"].includes(input.difficulty) ||
    input.daily != null && (input.daily !== true || input.mode === "burst")) {
    fail("invalid-argument",
        "Geçersiz oyun seçimi.");
  }
}
function finalize(s, r, time, rewarded) {
  if (!r.finished || r.recorded || r.phase !== "active") return;
  r.recorded = true; r.finishedAt = time;
  // Boards already played, so the next pick prefers new ones.
  if (r.mode === "pyramid" && r.board?.id) s.seenBoards = [...E.list(s.seenBoards), r.board.id].slice(-200);
  const key = recordKey(r) + "__" + r.dataVersion + (r.assisted ? "__assisted" : "");
  const rec = s.records[key] ||= {mode: r.mode, style: r.style, pairType: r.pairType, difficulty: r.difficulty,
    dataVersion: r.dataVersion, sessions: 0, bestScore: 0, bestRounds: 0, bestStreak: 0, bestCorrect: 0};
  rec.assisted = r.assisted === true;
  rec.sessions++; rec.bestScore = Math.max(rec.bestScore, r.score); rec.bestRounds = Math.max(rec.bestRounds, r.rounds);
  rec.bestStreak = Math.max(rec.bestStreak, r.bestStreak); rec.bestCorrect = Math.max(rec.bestCorrect, r.correct);
  if (!r.hints) rec.bestNoHintScore = Math.max(rec.bestNoHintScore || 0, r.score);
  // Lives only exist in Survival; answer pace is only comparable under Speed's clock.
  if (r.mode === "burst" && r.style === "survival") rec.bestLives = Math.max(rec.bestLives || 0, r.lives);
  if (r.mode === "burst" && r.style === "speed" && r.correct) {
    rec.bestAverageAnswerMs = Math.min(rec.bestAverageAnswerMs || Infinity, r.activeMs / r.correct);
  }
  if (r.won) {
    // A paused run can still set a move record, never a time record.
    const timed = !r.pauses;
    if (timed) rec.bestTimeMs = Math.min(rec.bestTimeMs ?? Infinity, r.activeMs);
    if (r.mode === "matching") {
      rec.bestStars = Math.max(rec.bestStars || 0, r.stars || 0);
      if (rec.bestMoves == null || r.moves < rec.bestMoves) {
        rec.bestMoves = r.moves; rec.timeAtBestMoves = timed ? r.activeMs : null;
      } else if (r.moves === rec.bestMoves && timed && r.activeMs < (rec.timeAtBestMoves ?? Infinity)) {
        rec.timeAtBestMoves = r.activeMs;
      }
    }
  }
  // Medals are progress: recorded even when rewards are off or for guests;
  // coins follow only for rewarded runs.
  function award(id, coins) {
    (s.medals ||= {})[id] ||= time;
    if (!rewarded || s.claims[id]) return;
    s.claims[id] = {at: time, coins, sessionId: r.id}; s.pending[id] = {coins, mode: r.mode};
    r.rewardKeys.push(id); r.earnedCoins += coins;
  }
  if (r.mode === "burst") {
    const thresholds = r.style === "speed" ? [2, 3, 5, 7] : [3, 6, 9, 12];
    thresholds.forEach((n, i) => {
      const master = r.style === "speed" ? r.wrong <= 1 && r.passes === 0 : r.hints === 0 && r.passes === 0 &&
        r.lives >= 3;
      if (r.rounds >= n && (i !== 3 ||
        master)) award(`burst:v1:${r.style}:${["bronze", "silver", "gold", "master"][i]}`, i === 3 ? 3 : 2);
    });
  } else if (r.won) {
    const coins = r.mode === "pyramid" ? {easy: 2, normal: 2, hard: 3} : {easy: 1, normal: 2, hard: 2};
    award(`${r.mode}:v1:${r.difficulty}`, coins[r.difficulty]);
    if (!r.assisted && r.difficulty === "hard" && (r.mode === "pyramid" ? r.wrong === 0 &&
      r.hints === 0 && !r.undos : r.moves <= MATCHING_MASTER_MOVES)) award(`${r.mode}:v1:master`, 3);
  }
  if (!rewarded) return;
  const qualifies = r.mode === "burst" ? r.rounds >= (r.style === "speed" ? 2 : 3) : r.won && r.difficulty !== "easy";
  if (qualifies) {
    const group = r.mode === "burst" ? "burst" : "logic"; const day = dayKey(time); const k = group + "__" + day;
    s.daily[k] ||= {day, group, at: time, status: "pending", sessionId: r.id};
  }
}
function createService({db, normalize, project, grantCoins, grantXp, dailyClaim, isLinked,
  getRollout = async () => ({}), getPolicy = async () => ({}), now = Date.now}) {
  const read = async (uid) => state((await db.ref(`economyState/${uid}/arcade`).get()).val());
  async function pinned(version) {
    if (version === catalog.version) return catalog;
    const c = await readPinnedCatalog(db, `arcadeCatalogs/${version}`);
    if (!c) fail("unavailable", "Kayıtlı veri sürümü yüklenemedi. Hak harcanmadı; yeniden dene.");
    c.pyramids = E.list(c.pyramids); c.burst = E.list(c.burst); c.careers = E.list(c.careers);
    return c;
  }
  async function change(uid, fn) {
    let error; let beforeEcon = null; const time = now();
    const tx = await db.ref(`economyState/${uid}`).transaction((raw) => {
      error = null; const e = normalize(structuredClone(raw));
      beforeEcon = economySnapshot(e);
      e.arcade = state(e.arcade); e.energy = energy.refreshed(e.energy, time);
      try {
        for (const r of Object.values(e.arcade.sessions)) B.recoverUnused(e, r, time);
        for (const r of Object.values(e.arcade.sessions)) H.recoverUnused(e, r, time);
        fn(e.arcade, e, time);
        for (const r of Object.values(e.arcade.sessions)) B.recoverUnused(e, r, time); e.updatedAt = time; return e;
      } catch (err) {
        error = err; return raw;
      }
    });
    if (error) throw error;
    if (!tx.committed) fail("aborted", "İsteği aynı kimlikle yeniden gönder.");
    const e = normalize(tx.snapshot.val()); e.arcade = state(e.arcade); e.energy = energy.refreshed(e.energy, time);
    await project(db, uid, e, economyDiff(beforeEcon, e)); return e;
  }
  async function cost(uid, mode) {
    if (!await isLinked(uid)) return 0;
    const p = {...energy.policy.rollout, ...await getRollout()};
    return energy.inRollout(p, uid) && (p.sessionModes ||
      []).includes(mode) ? 1 : 0;
  }
  async function settle(uid) {
    if (!await isLinked(uid)) return;
    const s = await read(uid);
    for (const [id, p] of Object.entries(s.pending)) {
      // Ledger-safe spelling, while canonical achievement keys retain the PDF contract.
      const txId = id.replaceAll(":", "__");
      await grantCoins(uid, txId, "arcade_achievement", p.mode, p.coins, "arcade-v1");
      await grantXp(uid, txId, p.coins * 2);
      await change(uid, (s) => {
        s.paid[id] = true; delete s.pending[id];
      });
    }
    for (const [key, d] of Object.entries(s.daily)) {
      if (d.status !== "pending") continue;
      const result = await dailyClaim(uid, d.day, d.group);
      await change(uid, (s) => {
        if (s.daily[key]) s.daily[key].status = result;
      });
    }
  }
  async function result(uid, mode, kitVersion) {
    const s = await read(uid); const r = hydrate(s.sessions[s.active[mode]]);
    const c = r ? await pinned(r.dataVersion) : catalog;
    return {version: catalog.version,
      ...(mode === "burst" && kitVersion != null && kitVersion !== c.version ? {burstKit: buildBurstKit(c)} : {}),
      availability: {...defaults, ...await getPolicy()},
      energyCost: await cost(uid, mode), linked: await isLinked(uid),
      session: E.publicRun(c, r, now()), records: s.records,
      medals: {
        ...Object.fromEntries(Object.entries(s.medals || {}).map(([id, v]) => [
          id,
          v && typeof v === "object" ? v : {at: v, coins: 0, unrewarded: true},
        ])),
        ...(s.claims || {}),
      },
      paid: s.paid,
      pendingCoins: Object.values(s.pending).reduce((n, p) => n + p.coins, 0), daily: s.daily,
      recent: Object.values(s.sessions).filter((x) => x.mode === mode && x.finished).sort((a,
          b) => b.finishedAt - a.finishedAt)
          .slice(0, 10).map((x) => ({id: x.id, score: x.score, rounds: x.rounds, moves: x.moves,
            activeMs: x.activeMs, difficulty: x.difficulty, style: x.style, pairType: x.pairType,
            finishedAt: x.finishedAt, assisted: x.assisted === true}))};
  }
  async function status(uid, input) {
    check(input);
    const s = await read(uid); const r = hydrate(s.sessions[s.active[input.mode]]);
    if (r) {
      const c = await pinned(r.dataVersion); const p = {...defaults, ...await getPolicy()};
      const linked = await isLinked(uid);
      await change(uid, (s, e, t) => {
        const live = hydrate(s.sessions[r.id]);
        const before = JSON.stringify([live.activeMs, live.finished, live.question?.id, live.open]);
        E.tick(c, live, t);
        if (input.reopen && live.mode === "matching" && !live.finished) live.open = [];
        if (live.phase === "prepared" && t >= live.preparedUntil) {
          live.finished = true; live.reason = "Hazırlık süresi doldu. Enerji harcanmadı.";
          if (e.energy.sessions[live.id]?.status === "reserved") e.energy.sessions[live.id].status = "cancelled";
        }
        if (before !== JSON.stringify([live.activeMs, live.finished, live.question?.id, live.open])) live.revision++;
        finalize(s, live, t, p.rewardsEnabled && linked && !live.practice); s.sessions[live.id] = live;
      });
    }
    await settle(uid); return result(uid, input.mode, input.kitVersion || "none");
  }
  async function prepare(uid, input) {
    const boostPolicy = await B.policyFor(db, uid, await isLinked(uid));
    check(input);
    if (!validId(input.requestId) || input.version !== catalog.version) {
      fail("invalid-argument",
          "Oyun verisini yenile.");
    }
    const p = {...defaults, ...await getPolicy()};
    if (!p.enabled) fail("failed-precondition", "Bu güncelleme henüz açılmadı.");
    const charge = await cost(uid, input.mode); const linked = await isLinked(uid);
    const rollout = {...energy.policy.rollout, ...await getRollout()};
    if (charge && (!Number.isSafeInteger(input.clientVersion) || input.clientVersion < rollout.minClientVersion)) {
      fail("failed-precondition", "Enerji sistemi için uygulamayı güncelle.");
    }
    // All expensive selection/solver work precedes the energy reservation.
    const seen = input.mode === "pyramid" ? E.list((await read(uid)).seenBoards) : [];
    const draft = E.create(catalog, {...input, seen}, now());
    H.pinAny(draft, boostPolicy, null, now());
    // Pyramid and Matching are timed boards: their hints are stock, Joker or Coin, never an ad.
    if (H.active(draft) && ["pyramid", "matching"].includes(draft.mode)) draft.hintPolicy.ads = false;
    await pinCompressedCatalog(db, `arcadeCatalogs/${catalog.version}`, catalog, catalog.version, now());
    await change(uid, (s, e, time) => {
      if (s.sessions[input.requestId]) {
        const r = s.sessions[input.requestId];
        if (recordKey(r) !== recordKey(draft)) fail("invalid-argument", "İstek başka oyun seçimine ait.");
        return;
      }
      const previous = hydrate(s.sessions[s.active[input.mode]]);
      if (previous && !previous.finished && previous.expiresAt > time &&
        (previous.phase === "active" || previous.preparedUntil > time)) {
        fail("already-exists",
            "Önce kayıtlı oyuna devam et veya bitir.");
      }
      if (charge && e.energy.balance - energy.held(e.energy) < 1) fail("resource-exhausted", "1 enerji gerekli.");
      draft.preparedUntil = time + energy.policy.reservationMs; draft.practice = !linked;
      draft.energyCharged = false; draft.energyReserved = charge === 1;
      if (charge) {
        e.energy.sessions[draft.id] = {mode: draft.mode, unitId: "session", key: "",
          status: "reserved", createdAt: time, expiresAt: draft.preparedUntil};
      }
      s.sessions[draft.id] = draft; s.active[draft.mode] = draft.id;
      const old = Object.values(s.sessions).filter((x) => x.finished &&
        !Object.values(s.active).includes(x.id)).sort((a, b) => b.createdAt - a.createdAt);
      for (const x of old.slice(15)) if (!(x.adCredits > 0) && !H.pending(x)) delete s.sessions[x.id];
    });
    return result(uid, input.mode, "none");
  }
  function applyRequest(s, e, t, input, c, p, linked, {online = false, lenient = false} = {}) {
    const canonical = Object.fromEntries(["mode", "sessionId", "requestId", "revision", "action", "questionId",
      "entityId", "query", "slotId", "cardId", "elapsedMs", "boostId", "paymentSource", "expectedPriceCoins",
      "itemId"]
        .filter((k) => input[k] != null).map((k) => [k, input[k]]));
    const fp = hash(JSON.stringify(canonical));
    const r = hydrate(s.sessions[input.sessionId]);
    if (!r || r.mode !== input.mode || !validId(input.requestId)) fail("invalid-argument", "Geçersiz olay.");
    if (r.actions[input.requestId]) {
      if (r.actions[input.requestId] !== fp) fail("invalid-argument", "Aynı istek değiştirilemez.");
      return;
    }
    if (r.revision !== input.revision) fail("aborted", "Oyun başka cihazda değişti. Yenile.");
    if (r.finished) fail("failed-precondition", "Oyun sona erdi.");
    if (!p.enabled && input.action !== "finish" && input.action !== "cancel") {
      fail("unavailable",
          "Mod geçici olarak kapalı; kaydın korunuyor.");
    }
    if (input.action === "cancel" && r.phase === "prepared") {
      r.finished = true; r.reason = "Hazırlık iptal edildi; enerji harcanmadı.";
      if (e.energy.sessions[r.id]?.status === "reserved") e.energy.sessions[r.id].status = "cancelled";
    } else if (input.action === "confirm") {
      if (r.phase !== "prepared" || t >= r.preparedUntil) {
        fail("failed-precondition",
            "Hazırlık süresi doldu; yeniden hazırla.");
      }
      if (r.energyReserved) {
        const reservation = e.energy.sessions[r.id];
        if (!reservation || !["reserved",
          "confirmed"].includes(reservation.status)) fail("failed-precondition", "Enerji rezervasyonu doldu.");
        // Generic energy confirmation may have already debited this same receipt.
        if (reservation.status === "reserved") {
          if (e.energy.balance < 1) fail("resource-exhausted", "Enerji yetersiz.");
          if (e.energy.balance === energy.policy.capacity) e.energy.refillAt = t;
          e.energy.balance--; reservation.status = "confirmed"; reservation.expiresAt = t + energy.policy.resumeMs;
        }
        r.energyCharged = true;
      }
      r.phase = "active"; r.paused = false; r.startedAt = t; r.lastAt = t; r.expiresAt = t + energy.policy.resumeMs;
    } else {
      if (r.phase !== "active") fail("failed-precondition", "Önce hazır tahtayı başlat.");
      let eventTime = t;
      if (r.mode === "burst" && input.elapsedMs != null) {
        if (!Number.isSafeInteger(input.elapsedMs) || input.elapsedMs < 0 ||
            r.lastAt + input.elapsedMs > t + 1000) fail("invalid-argument", "Olay süresi doğrulanamadı.");
        eventTime = r.lastAt + E.effectiveElapsed(r, input.action, input.elapsedMs);
        // Online, the server's own clock is the floor: at most 2 s of network
        // and loading per event are not counted.
        if (online && !r.paused) eventTime = Math.max(eventTime, t - 2000);
        eventTime = Math.min(eventTime, t + 1000);
      }
      if (t >= r.expiresAt) {
        r.finished = true; r.reason = "24 saatlik devam süresi doldu.";
      }
      E.tick(c, r, eventTime);
      if (!r.finished) {
        const previousHints = r.hints;
        try {
          if (input.action === "hint" && H.active(r)) H.use(e, r, adapter, input, t, {c, input, eventTime});
          else E.act(c, r, input, eventTime);
        } catch (err) {
          // Offline: an answer for a round the clock already closed is dropped,
          // not allowed to throw away the whole batch.
          if (!lenient || err.code !== "aborted") throw err;
          r.message = "Tur süresi dolmuştu; geç gelen cevap sayılmadı.";
        }
        if (input.action === "hint" && B.paid(r) && r.hints > previousHints) {
          B.consume(e, r, input, r.mode === "burst" ? "boost_basic" : "boost_strong",
              r.mode === "pyramid" ? "slot:" + input.slotId : r.mode === "matching" ? "pair" :
                "hint:" + previousHints, r.mode === "matching" ? r.matchingHint : {text: r.hint}, t);
        }
      }
      finalize(s, r, t, p.rewardsEnabled && linked && !r.practice);
    }
    r.actions[input.requestId] = fp; r.revision++;
    // Older retries fail the revision fence; they can never execute twice.
    const ids = Object.keys(r.actions); for (const k of ids.slice(0, Math.max(0,
        ids.length - 1500))) delete r.actions[k];
    s.sessions[r.id] = r;
  }
  async function replay(uid, input) {
    const events = input.events;
    if (input.mode !== "burst" || !Array.isArray(events) || !events.length || events.length > 1000) {
      fail("invalid-argument", "Geçersiz çevrimdışı olay paketi.");
    }
    const saved = hydrate((await read(uid)).sessions[events[0].sessionId]);
    if ((B.paid(saved) || H.active(saved)) && events.some((e) => e.action === "hint")) {
      fail("failed-precondition", "Ücretli destek çevrimiçi doğrulanır; hak harcanmadı.");
    }
    if (!saved || saved.mode !== "burst") fail("not-found", "Kayıt bu hesaba ait değil.");
    const c = await pinned(saved.dataVersion); const p = {...defaults, ...await getPolicy()};
    const linked = await isLinked(uid);
    await change(uid, (s, e, t) => {
      for (const event of events) {
        if (event.mode !== "burst" || event.sessionId !== saved.id ||
          !["answer", "tick", "pass", "hint", "pause", "resume", "finish"].includes(event.action)) {
          fail("invalid-argument", "Çevrimdışı paket oturum sınırını aşamaz.");
        }
        applyRequest(s, e, t, event, c, p, linked, {lenient: true});
      }
      s.sessions[saved.id].lastAt = t;
    });
    await settle(uid); return result(uid, "burst");
  }
  async function act(uid, input) {
    check(input);
    if (!validId(input.requestId) || !validId(input.sessionId)) fail("invalid-argument", "Geçersiz işlem kimliği.");
    const snapshot = await read(uid); const saved = hydrate(snapshot.sessions[input.sessionId]);
    if (!saved || saved.mode !== input.mode) fail("not-found", "Bu hesaba ait oturum bulunamadı.");
    const c = await pinned(saved.dataVersion); const p = {...defaults, ...await getPolicy()};
    const linked = await isLinked(uid);
    await change(uid, (s, e, t) => {
      applyRequest(s, e, t, input, c, p, linked, {online: true});
      // Network/loading time is excluded after the server validates the monotonic event.
      if (input.elapsedMs != null) s.sessions[input.sessionId].lastAt = t;
    });
    await settle(uid); return result(uid, input.mode);
  }
  async function search(uid, input) {
    check(input);
    const query = nameKey(String(input.query || "").slice(0, 120)); if (query.length < 2) return {items: []};
    let c = catalog;
    if (input.sessionId) {
      const r = (await read(uid)).sessions[input.sessionId];
      if (!r || r.mode !== input.mode) fail("not-found", "Oturum bulunamadı.");
      c = await pinned(r.dataVersion);
    }
    // No question/answers/filled state is consulted, including ranking and cache keys.
    const pool = input.mode === "pyramid" ? Object.values(c.entities) : Object.values(c.players);
    const displayName = (p) => p.type === "country" ? countryTr(p.name) : p.name;
    const items = pool.filter((p) => {
      const names = p.type === "country" ? [p.name, displayName(p), ...(p.aliases || [])] :
        [p.name, ...(p.aliases || [])];
      return names.some((x) => nameKey(x).includes(query));
    })
        // Better known players first among equal matches (question independent).
        .sort((a, b) => {
          const da = displayName(a); const db = displayName(b);
          return Number(nameKey(db).startsWith(query) || nameKey(b.name).startsWith(query)) -
            Number(nameKey(da).startsWith(query) || nameKey(a.name).startsWith(query)) ||
            searchRank(c, a) - searchRank(c, b) ||
            (b.clubs?.length || 0) - (a.clubs?.length || 0) ||
            nameKey(da).localeCompare(nameKey(db)) ||
            a.id.localeCompare(b.id);
        }).slice(0, 12)
        .map((p) => {
          const type = p.type || "player";
          if (type === "player") {
            const playerId = p.playerId || p.id;
            const base = c.players[playerId];
            const rawCountry = base?.country || c.entities?.["n" + p.countryId]?.name || "";
            return {
              id: p.id,
              playerId,
              name: p.name,
              type: "player",
              country: rawCountry ? countryTr(rawCountry) : "",
              club: clubFor(c, input.mode, p),
            };
          }
          return {id: p.id, name: displayName(p), type, country: ""};
        });
    return {items};
  }
  async function prepareHint(uid, placement, context) {
    const r = hydrate((await read(uid)).sessions[context?.sessionId]);
    if (H.active(r)) {
      if (placement !== "burst_survival_hint" || r.mode !== "burst" || r.phase !== "active" || r.finished ||
        r.expiresAt <= now()) fail("failed-precondition", "Bu oturumda reklam ipucu kullanılamaz.");
      return H.adBenefit(r, context.itemId, {amount: 0, claimKey: `burst_hint_${r.id}_${r.adGranted}`,
        context: {sessionId: r.id, credit: r.adGranted}});
    }
    if (placement !== "burst_survival_hint" || !r || r.mode !== "burst" || r.style !== "survival" ||
      r.phase !== "active" || r.finished || r.expiresAt <= now() || r.adGranted >= 2 ||
      !r.question.answers.some((id) => !r.found.includes(id) &&
        !r.hinted.includes(id))) fail("failed-precondition", "Bu oturumda reklam ipucu kullanılamaz.");
    return B.adBenefit(r, {amount: 0, claimKey: `burst_hint_${r.id}_${r.adGranted}`,
      context: {sessionId: r.id, credit: r.adGranted}}, context?.boostId);
  }
  async function settleHint(uid, receipt) {
    await change(uid, (s, e, t) => {
      const r = hydrate(s.sessions[receipt.context?.sessionId]);
      if (receipt.context?.hintPolicyVersion === H.VERSION) {
        const ok = r && H.active(r) && !r.finished && r.adGranted === receipt.context.credit;
        if (H.recoverAd(e, r, receipt, t, ok)) {
          if (r) s.sessions[r.id] = r; return;
        }
        H.grantAd(r, receipt); s.sessions[r.id] = r; return;
      }
      if (B.recoverAd(e, r, receipt, t)) {
        if (r) s.sessions[r.id] = r; return;
      }
      if (!r || r.mode !== "burst" || r.style !== "survival" || r.finished || r.expiresAt <= t ||
        r.adReceipts[receipt.id] || r.adGranted >= 2 || r.adGranted !== receipt.context.credit) return;
      B.grantAd(r, receipt); s.sessions[r.id] = r;
    });
  }
  return {status, prepare, act, replay, search, settle, prepareHint, settleHint};
}
module.exports = {createService, defaults, catalog, finalize, recordKey};
