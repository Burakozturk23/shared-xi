"use strict";
const {pinCatalog} = require("./catalog_pin");
const crypto = require("node:crypto");
const zlib = require("node:zlib");
const E = require("./pvp_engine");
const BOT = require("./pvp_bot");
const {validId} = require("./career_transfer");
const cosmeticsStore = require("./cosmetics_store");
const {fail, hash, norm, catalog} = E;
const EMOTE_COOLDOWN_MS = 3500;
// Finished rooms stay this long (24h) for cleanup grace, then the sweep drops them.
const ROOM_RETENTION_MS = 24 * 3600000;
// Full-node housekeeping runs at this cadence; normal minutes only inspect open rooms and queue.
const PRUNE_INTERVAL_MS = 6 * 3600000;
let cachedCatalogArchive = null;
function getCatalogArchive() {
  if (!cachedCatalogArchive) {
    const body = JSON.stringify(catalog);
    cachedCatalogArchive = {hash: hash(body), gzip: zlib.gzipSync(body).toString("base64")};
  }
  return cachedCatalogArchive;
}
const defaults = {friendEnabled: false, rankedEnabled: false, rewardsEnabled: false, eloEnabled: false};
// Normalised names, built once per catalog: a search then scans prepared strings.
const searchIndexes = new WeakMap();
function searchIndex(c) {
  let index = searchIndexes.get(c);
  if (!index) {
    index = Object.values(c.players).map((p) => {
      const names = [p.name, ...(p.aliases || [])];
      return {p, full: names.map(norm), words: names.flatMap((x) => String(x).toLowerCase()
          .split(/[\s\-.']+/).map(norm).filter(Boolean))};
    });
    searchIndexes.set(c, index);
  }
  return index;
}
function createService({db, isLinked, searchLinked = isLinked, blocked, profile, settle,
  onFriendFinish = async () => {}, getPolicy = async () => ({}),
  now = Date.now, random = () => crypto.randomBytes(32).toString("hex")}) {
  const caches = new Map([[catalog.version, catalog]]);
  async function pinned(version) {
    if (caches.has(version)) return caches.get(version);
    const data = (await db.ref(`pvpCatalogs/${version}`).get()).val();
    if (!data?.gzip) fail("unavailable", "Maçın veri sürümü yüklenemedi; kaydın korunuyor.");
    const c = JSON.parse(zlib.gunzipSync(Buffer.from(data.gzip, "base64")));
    if (c.version !== version || hash(JSON.stringify(c)) !== data.hash) {
      fail("unavailable",
          "Veri sürümü doğrulanamadı.");
    }
    caches.set(version, c); return c;
  }
  function check(input, current = false) {
    if (!E.MODES.includes(input.mode) || input.schemaVersion !== 1 || input.ruleVersion !== E.RULE ||
      current && input.dataRevision !== catalog.version) {
      fail("failed-precondition",
          "Online sürüm güncellendi; ekranı yeniden aç.");
    }
  }
  async function policy(mode) {
    const p = await getPolicy(); const result = {...defaults, ...p, ...p.modes?.[mode]};
    return result;
  }
  const isOpen = (r) => !!r && (!E.terminal(r) || r.playKind === "ranked" && !r.settlement);
  async function syncOpenRoom(mode, r) {
    if (!r?.id) return;
    await db.ref(`pvpV1/${mode}/open/${r.id}`).set(isOpen(r) ? true : null);
  }
  async function changeRoom(mode, roomId, fn) {
    let error; const time = now();
    let beforeOpen = false;
    let existed = false;
    let afterRoom = null;
    let deletedQueueUid = null;
    const tx = await db.ref(`pvpV1/${mode}/rooms/${roomId}`).transaction((raw) => {
      error = null; deletedQueueUid = null;
      if (!raw) return null;
      existed = true;
      const r = E.hydrate(structuredClone(raw));
      beforeOpen = isOpen(r);
      try {
        const res = fn(r, time, {deleteQueue: (u) => deletedQueueUid = u});
        afterRoom = res === null ? null : r;
        return res === null ? null : r;
      } catch (e) {
        error = e; return raw;
      }
    });
    if (error) throw error;
    if (!tx.committed) fail("aborted", "İşlem çakıştı; aynı isteği yeniden dene.");
    const committed = tx.snapshot.val();
    if (!committed && !existed) {
      const missing = fn(null, time, {deleteQueue: (u) => deletedQueueUid = u});
      if (deletedQueueUid) {
        await db.ref(`pvpV1/${mode}/queue/${deletedQueueUid}`).transaction((q) => q?.id === roomId ? null : q);
      }
      return missing || null;
    }
    const out = committed ? E.hydrate(committed) : afterRoom;
    const wantOpen = !!committed && isOpen(out);
    if (wantOpen !== beforeOpen || (!committed && beforeOpen)) {
      await syncOpenRoom(mode, committed ? out : {id: roomId, status: "cancelled", playKind: "friend"});
    }
    if (deletedQueueUid) {
      await db.ref(`pvpV1/${mode}/queue/${deletedQueueUid}`).transaction((q) => q?.id === roomId ? null : q);
    }
    return out;
  }
  async function recordHistory(r) {
    if (!r?.id || !r?.mode || !E.terminal(r)) return;
    const entry = {id: r.id, mode: r.mode, playKind: r.playKind, scores: r.scores || {},
      winnerUid: r.winnerUid || null, status: r.status, finishedAt: r.finishedAt || now(),
      ruleVersion: r.ruleVersion, dataRevision: r.dataRevision};
    for (const u of [r.host, r.guest]) {
      if (!u || typeof u !== "string" || u.startsWith("bot:")) continue;
      const base = `pvpHistory/${u}/${r.mode}`;
      await db.ref(`${base}/${r.id}`).set(entry);
      const snap = await db.ref(base).get();
      const rows = snap.val() || {};
      const keys = Object.keys(rows);
      if (keys.length > 20) {
        keys.sort((a, b) => Number(rows[b]?.finishedAt || 0) - Number(rows[a]?.finishedAt || 0));
        const prune = {};
        for (const oldId of keys.slice(20)) prune[oldId] = null;
        await db.ref(base).update(prune);
      }
    }
  }
  async function signalRoom(r) {
    if (!r?.id || !r?.mode) return;
    await db.ref(`pvpSignals/${r.mode}/${r.id}`).set({
      rev: r.revision || 0,
      status: r.status || "waiting",
      host: r.host || null,
      guest: r.guest || null,
      nextRoom: r.nextRoom || null,
      ...(r.lastEmote ? {emote: r.lastEmote} : {}),
      at: now(),
    }).catch(() => {});
  }
  // Build rematch / next series room object (roles swap so the other side starts).
  function buildNextRoom(r, id, time, series, seed) {
    return E.hydrate({id, mode: r.mode, playKind: "friend", host: r.guest, guest: r.host,
      names: r.names, cosmetics: r.cosmetics || {}, status: "ready", readyAt: time, revision: 0, createdAt: time,
      seed: hash([seed, id]), schemaVersion: 1, ruleVersion: E.RULE, dataRevision: catalog.version,
      profile: r.profile, series, rankedEligible: false, rewardPolicy: {rewardsEnabled: false, eloEnabled: false}});
  }
  async function persistNextRoom(mode, prevId, nextRoom) {
    const ref = db.ref(`pvpV1/${mode}/rooms/${nextRoom.id}`);
    await ref.transaction((cur) => cur || nextRoom);
    const updates = {[`pvpV1/${mode}/open/${nextRoom.id}`]: true};
    for (const u of [nextRoom.host, nextRoom.guest]) {
      if (!u || u.startsWith("bot:")) continue;
      const curActive = (await db.ref(`pvpV1/${mode}/active/${u}`).get()).val();
      if (!curActive || curActive === prevId) updates[`pvpV1/${mode}/active/${u}`] = nextRoom.id;
    }
    await db.ref().update(updates);
  }
  async function status(uid, input) {
    check(input);
    const p = await policy(input.mode);
    const time = now();
    const [rawActiveSnap, histSnap] = await Promise.all([
      db.ref(`pvpV1/${input.mode}/active/${uid}`).get(),
      db.ref(`pvpHistory/${uid}/${input.mode}`).get(),
    ]);
    const rawActiveId = rawActiveSnap.val() || null;
    let active = rawActiveId ? E.hydrate((await db.ref(`pvpV1/${input.mode}/rooms/${rawActiveId}`).get()).val()) : null;
    if (active) {
      const wasTerminal = E.terminal(active);
      E.advance(active, time);
      if (active.playKind === "ranked" && active.status === "waiting" && time >= active.createdAt + 30000) {
        E.finish(active, "expired", "Bu modda rakip bulunamadı. Yeniden arayabilirsin.", time, null);
      }
      if (E.terminal(active)) {
        let persisted = active;
        let transitioned = false;
        if (!wasTerminal) {
          persisted = await changeRoom(input.mode, rawActiveId, (cur, t, ctx) => {
            if (!cur) return cur;
            const curWasTerminal = E.terminal(cur);
            E.advance(cur, t);
            if (cur.playKind === "ranked" && cur.status === "waiting" && t >= cur.createdAt + 30000) {
              E.finish(cur, "expired", "Bu modda rakip bulunamadı. Yeniden arayabilirsin.", t, null);
            }
            if (!curWasTerminal && E.terminal(cur)) {
              transitioned = true;
              cur.revision++;
              ctx.deleteQueue(uid);
            }
            return cur;
          });
        }
        const activeUpdates = {};
        const clearUids = transitioned && persisted?.status === "cancelled" ?
          [persisted.host, persisted.guest].filter((u) => u && !u.startsWith("bot:")) : [uid];
        for (const u of clearUids) {
          const curAct = (await db.ref(`pvpV1/${input.mode}/active/${u}`).get()).val();
          if (curAct === rawActiveId) activeUpdates[`pvpV1/${input.mode}/active/${u}`] = null;
        }
        if (Object.keys(activeUpdates).length) await db.ref().update(activeUpdates);
        if (transitioned && persisted) {
          await recordHistory(persisted);
          if (persisted.playKind === "ranked" && !persisted.settlement) {
            const result = await settle(persisted, p);
            await changeRoom(input.mode, persisted.id, (cur) => {
              if (!cur) return cur;
              cur.settlement = result;
              return cur;
            });
          }
          if (persisted.playKind === "friend" && persisted.status === "finished") {
            try {
              await onFriendFinish(persisted);
            } catch (_) {
              // Mission recording never blocks room transitions.
            }
          }
          await signalRoom(persisted);
        }
        active = null;
      }
    } else if (rawActiveId) {
      await db.ref(`pvpV1/${input.mode}/active/${uid}`).set(null);
    }
    const histRows = Object.values(histSnap.val() || {})
        .filter((r) => r && r.id)
        .sort((a, b) => Number(b.finishedAt || 0) - Number(a.finishedAt || 0))
        .slice(0, 20);
    return {schemaVersion: 1, ruleVersion: E.RULE, dataRevision: catalog.version,
      availability: {friendEnabled: p.friendEnabled, rankedEnabled: p.rankedEnabled,
        rewardsEnabled: p.rewardsEnabled, eloEnabled: p.eloEnabled},
      activeId: active?.id || null, activePlayKind: active?.playKind || null, linked: await isLinked(uid),
      history: histRows,
      clubs: catalog.clubOptions.map((id) => catalog.criteria[id]), countries:
          catalog.countryOptions.map((id) => catalog.criteria[id])};
  }
  async function enter(uid, input) {
    check(input, input.action !== "resume");
    if (!await isLinked(uid)) fail("permission-denied", "Online maç için kalıcı Google hesabını bağla.");
    if (!validId(input.actionId) || !["create", "join", "search", "resume"].includes(input.action) ||
      !["friend", "ranked"].includes(input.playKind)) fail("invalid-argument", "Geçersiz oda isteği.");
    if (input.action === "search" && input.playKind !== "ranked" ||
      ["create", "join"].includes(input.action) && input.playKind !== "friend") {
      fail("invalid-argument",
          "Eşleşme türü uyuşmuyor.");
    }
    const p = await policy(input.mode);
    if (input.action !== "resume" && !(input.playKind === "ranked" ? p.rankedEnabled : p.friendEnabled)) {
      fail("failed-precondition", input.playKind === "ranked" ?
          "Bu modda sıralamalı maç henüz açılmadı." : "Arkadaş güncellemesi henüz açılmadı.");
    }
    if (input.action === "join" && !/^[A-F0-9]{8}$/.test(input.code || "")) {
      fail("invalid-argument",
          "Oda kodu 8 karakter olmalı.");
    }
    if (input.playKind === "ranked" && input.profile && input.profile !== "standard" ||
      input.profile && !["standard", "series3"].includes(input.profile)) {
      fail("invalid-argument",
          "Geçersiz kural profili.");
    }
    const playerCosmetic = (u) => {
      const p0 = u && typeof u === "object" ? u : {};
      return {
        avatarId: typeof p0.avatarId === "string" && p0.avatarId.trim() ?
          p0.avatarId.trim().slice(0, 64) : "starter_ball",
        frameId: typeof p0.frameId === "string" ? p0.frameId.trim().slice(0, 64) : "",
        vsCardId: typeof p0.vsCardId === "string" ? p0.vsCardId.trim().slice(0, 64) : "",
        stageId: typeof p0.stageId === "string" ? p0.stageId.trim().slice(0, 64) : "",
        victoryId: typeof p0.victoryId === "string" ? p0.victoryId.trim().slice(0, 64) : "",
        kitId: typeof p0.kitId === "string" ? p0.kitId.trim().slice(0, 64) : "",
        elo: Number.isFinite(Number(p0.elo)) ? Number(p0.elo) : 1000,
        emoteLoadout: cosmeticsStore.normalizeEmoteLoadout(p0.emoteLoadout),
      };
    };
    const prof = (await profile(uid)) || {};
    const name = prof.displayName || "Oyuncu";
    const cosmetic = playerCosmetic(prof);
    const denied = await blocked(uid); const seed = random();
    // Recheck both sides at join time: a host may block an account after opening a room.
    // Fresh queue candidates retain their creation-time checks so simultaneous arrivals can pair.
    const peers = new Set();
    if (input.action === "join") {
      const room = (await db.ref(`pvpV1/${input.mode}/rooms/${input.code}`).get()).val();
      if (room?.host) peers.add(room.host);
    } else if (input.action === "search") {
      const queue = (await db.ref(`pvpV1/${input.mode}/queue`).get()).val() || {};
      for (const peer of Object.keys(queue)) if (peer !== uid) peers.add(peer);
    }
    const allowedPeers = new Set();
    await Promise.all([...peers].map(async (peer) => {
      if (!denied.has(peer) && await isLinked(peer) && !(await blocked(peer)).has(uid)) allowedPeers.add(peer);
    }));
    const fingerprint = hash([input.action, input.code || null, input.playKind, input.profile || "standard"]);
    if (input.action !== "resume") {
      await pinCatalog(db, `pvpCatalogs/${catalog.version}`, getCatalogArchive, "hash");
    }
    const mode = input.mode;
    const reqKey = uid + "__" + input.actionId;
    const reqRef = db.ref(`pvpV1/${mode}/requests/${reqKey}`);
    const existingReceipt = (await reqRef.get()).val();
    if (existingReceipt) {
      if (existingReceipt.fingerprint !== fingerprint) {
        fail("invalid-argument", "Aynı istek farklı seçimle kullanılamaz.");
      }
      const r = E.hydrate((await db.ref(`pvpV1/${mode}/rooms/${existingReceipt.id}`).get()).val());
      return {room: E.view(await pinned(r.dataRevision), r, uid, now())};
    }
    const time = now();
    const oldId = (await db.ref(`pvpV1/${mode}/active/${uid}`).get()).val();
    const old = oldId ? E.hydrate((await db.ref(`pvpV1/${mode}/rooms/${oldId}`).get()).val()) : null;
    if (input.action === "resume") {
      if (!old || old.playKind !== input.playKind) fail("not-found", "Bu modda devam eden maç yok.");
      await reqRef.set({id: old.id, fingerprint});
      return {room: E.view(await pinned(old.dataRevision), old, uid, now())};
    }
    if (old) {
      const updatedOld = await changeRoom(mode, old.id, (cur, t) => {
        if (!cur) return cur;
        E.advance(cur, t);
        return cur;
      });
      if (updatedOld && !E.terminal(updatedOld)) {
        fail("already-exists", "Önce kayıtlı maça devam et veya aramayı iptal et.");
      }
    }
    let rateExceeded = false;
    await db.ref(`pvpV1/${mode}/rate/${uid}`).transaction((raw) => {
      rateExceeded = false;
      const rate = raw && typeof raw === "object" ? {...raw} : {at: time, count: 0};
      if (time - rate.at >= 60000) {
        rate.at = time; rate.count = 0;
      }
      if (++rate.count > 12) {
        rateExceeded = true;
        return raw;
      }
      return rate;
    });
    if (rateExceeded) fail("resource-exhausted", "Çok sık oda isteği; biraz bekle.");

    let room = null;
    if (input.action === "join") {
      room = await changeRoom(mode, input.code, (cur, t) => {
        if (!cur || cur.mode !== mode || cur.playKind !== "friend" || cur.status !== "waiting" ||
            cur.guest || t >= cur.createdAt + 300000 || cur.host === uid ||
            cur.dataRevision !== catalog.version) {
          fail("failed-precondition", "Bu kod seçilen moda ait değil, oda dolu veya süresi doldu.");
        }
        if (!allowedPeers.has(cur.host) || denied.has(cur.host) || (cur.blocked || []).includes(uid)) {
          fail("permission-denied", "Bu odaya katılamazsın.");
        }
        cur.guest = uid; cur.names[uid] = name; cur.status = "ready"; cur.readyAt = t; cur.revision++;
        cur.cosmetics = {...(cur.cosmetics || {}), [uid]: cosmetic};
        cur.presence = {[uid]: t, [cur.host]: t};
        return cur;
      });
    } else if (input.action === "search") {
      const queueRef = db.ref(`pvpV1/${mode}/queue`);
      const qSnap = (await queueRef.get()).val() || {};
      const validPairs = new Set();
      await Promise.all(Object.keys(qSnap).map(async (u) => {
        if (u === uid || (peers.has(u) && !allowedPeers.has(u)) || denied.has(u)) return;
        const pairKey = [uid, u].sort().join("__");
        const recent = E.list((await db.ref(`pvpV1/${mode}/pairs/${pairKey}`).get()).val());
        if (recent.filter((t) => time - t < 86400000).length < 2) validPairs.add(u);
      }));
      // Pre-create our waiting room before entering the atomic queue transaction so a
      // simultaneous arrival that claims our queue entry always finds the room doc.
      const code = hash([seed, uid, input.actionId]).slice(0, 8).toUpperCase();
      const created = E.hydrate({id: code, mode, playKind: input.playKind, schemaVersion: 1, ruleVersion: E.RULE,
        dataRevision: catalog.version, seed, host: uid, guest: null, names: {[uid]: name},
        cosmetics: {[uid]: cosmetic}, blocked: [...denied],
        status: "waiting", revision: 0, createdAt: time, profile: input.profile || "standard",
        ...input.playKind === "ranked" && p.botEnabled !== false ? {botAt: time + BOT.BOT_AFTER_MS} : {},
        rankedEligible: input.playKind === "ranked" && p.rankedEnabled, rewardPolicy: {rewardsEnabled:
            p.rewardsEnabled, eloEnabled: p.eloEnabled},
        series: {id: code, game: 1, limit: input.profile === "series3" ? 3 : 1, wins: {}}});
      let exists = false;
      await db.ref(`pvpV1/${mode}/rooms/${code}`).transaction((cur) => {
        if (cur) {
          exists = true; return cur;
        }
        return created;
      });
      if (exists) fail("already-exists", "Yeni bir oda isteği oluştur.");
      let claimedPeer = null;
      let claimedEntry = null;
      let enqueuedSelf = false;
      await queueRef.transaction((raw) => {
        claimedPeer = null; claimedEntry = null; enqueuedSelf = false;
        const q = raw && typeof raw === "object" ? {...raw} : {};
        for (const [u, entry] of Object.entries(q)) {
          if (!entry || time >= entry.expiresAt) {
            delete q[u]; continue;
          }
          if (!claimedPeer && u !== uid &&
              !(peers.has(u) && !allowedPeers.has(u)) && !denied.has(u) &&
              (validPairs.has(u) || !Object.prototype.hasOwnProperty.call(qSnap, u)) &&
              (!entry.dataRevision || entry.dataRevision === catalog.version) &&
              !(entry.blocked || []).includes(uid)) {
            claimedPeer = u; claimedEntry = entry;
            delete q[u];
          }
        }
        if (!claimedPeer) {
          q[uid] = {id: code, expiresAt: time + 30000, dataRevision: catalog.version, blocked: [...denied]};
          enqueuedSelf = true;
        }
        return q;
      });
      if (claimedPeer && claimedEntry?.id) {
        try {
          room = await changeRoom(mode, claimedEntry.id, (cur, t) => {
            if (!cur || cur.status !== "waiting" || cur.guest ||
                cur.dataRevision !== catalog.version || (cur.blocked || []).includes(uid)) {
              fail("aborted", "Aday oda kapandı.");
            }
            cur.guest = uid; cur.names[uid] = name; cur.status = "ready"; cur.readyAt = t; cur.revision++;
            cur.cosmetics = {...(cur.cosmetics || {}), [uid]: cosmetic};
            cur.presence = {[uid]: t, [cur.host]: t};
            return cur;
          });
          // Drop our unused pre-created waiting room now that we joined the peer's room.
          await db.ref(`pvpV1/${mode}/rooms/${code}`).set(null);
          const pairKey = [uid, claimedPeer].sort().join("__");
          await db.ref(`pvpV1/${mode}/pairs/${pairKey}`).transaction((raw) =>
            [...E.list(raw).filter((t) => time - t < 86400000), time]);
        } catch (_) {
          room = created;
          await queueRef.transaction((raw) => {
            const q = raw && typeof raw === "object" ? {...raw} : {};
            q[uid] = {id: code, expiresAt: time + 30000, dataRevision: catalog.version, blocked: [...denied]};
            return q;
          });
        }
      } else if (enqueuedSelf) {
        room = created;
      }
    }
    if (!room) {
      const code = hash([seed, uid, input.actionId]).slice(0, 8).toUpperCase();
      const created = E.hydrate({id: code, mode, playKind: input.playKind, schemaVersion: 1, ruleVersion: E.RULE,
        dataRevision: catalog.version, seed, host: uid, guest: null, names: {[uid]: name},
        cosmetics: {[uid]: cosmetic}, blocked: [...denied],
        status: "waiting", revision: 0, createdAt: time, profile: input.profile || "standard",
        ...input.playKind === "ranked" && p.botEnabled !== false ? {botAt: time + BOT.BOT_AFTER_MS} : {},
        rankedEligible: input.playKind === "ranked" && p.rankedEnabled, rewardPolicy: {rewardsEnabled:
            p.rewardsEnabled, eloEnabled: p.eloEnabled},
        series: {id: code, game: 1, limit: input.profile === "series3" ? 3 : 1, wins: {}}});
      let exists = false;
      await db.ref(`pvpV1/${mode}/rooms/${code}`).transaction((cur) => {
        if (cur) {
          exists = true; return cur;
        }
        return created;
      });
      if (exists) fail("already-exists", "Yeni bir oda isteği oluştur.");
      room = created;
    }
    const postUpdates = {
      [`pvpV1/${mode}/open/${room.id}`]: isOpen(room) ? true : null,
      [`pvpV1/${mode}/active/${uid}`]: room.id,
      [`pvpV1/${mode}/requests/${reqKey}`]: {id: room.id, fingerprint},
    };
    if (room.host && !room.host.startsWith("bot:")) postUpdates[`pvpV1/${mode}/active/${room.host}`] = room.id;
    if (room.guest && !room.guest.startsWith("bot:")) postUpdates[`pvpV1/${mode}/active/${room.guest}`] = room.id;
    await db.ref().update(postUpdates);
    await signalRoom(room);
    return {room: E.view(await pinned(room.dataRevision), room, uid, now())};
  }
  async function act(uid, input) {
    check(input);
    if (!await isLinked(uid)) fail("permission-denied", "Kalıcı hesap gerekli.");
    if (!/^[A-F0-9]{8}$/.test(input.roomId || "")) fail("invalid-argument", "Geçersiz oda.");
    const before = E.hydrate((await db.ref(`pvpV1/${input.mode}/rooms/${input.roomId}`).get()).val());
    if (!before || ![before.host, before.guest].includes(uid)) {
      fail("permission-denied",
          "Bu maçın katılımcısı değilsin.");
    }
    if (before.schemaVersion !== 1 || before.ruleVersion !== E.RULE) {
      fail("failed-precondition", "Maç kural sürümü desteklenmiyor; kayıt korunuyor.");
    }
    let c;
    try {
      c = await pinned(before.dataRevision);
    } catch (error) {
      if (E.terminal(before)) throw error;
      const cancelled = await changeRoom(input.mode, before.id, (room, time) => {
        if (room && !E.terminal(room)) {
          E.finish(room, "cancelled", "Sunucu veri sürümünü doğrulayamadı. Maç tarafsız iptal edildi.", time, null);
          room.revision++;
          room.settlement = Object.fromEntries([room.host, room.guest].filter(Boolean).map((u) =>
            [u, {status: "none", coins: 0, xp: 0, eloDelta: 0}]));
        }
        return room;
      });
      await recordHistory(cancelled);
      await signalRoom(cancelled);
      return {room: E.view(catalog, cancelled, uid, now()), receipt: null};
    }
    const p = await policy(input.mode);
    if (input.action === "emote") {
      if (!cosmeticsStore.isValidEmoteId(input.emoteId)) {
        fail("invalid-argument", "Geçersiz tepki.");
      }
      if (!cosmeticsStore.isStarterEmoteId(input.emoteId)) {
        const ownVal = (await db.ref(`economyState/${uid}/inventory/${input.emoteId}`).get()).val();
        if (!ownVal || ownVal.itemType !== "emote" || !(ownVal.quantity > 0)) {
          fail("permission-denied", "Bu tepkiye sahip değilsin.");
        }
      }
      const r = await changeRoom(input.mode, input.roomId, (room, time) => {
        if (!room || ![room.host, room.guest].includes(uid)) fail("permission-denied", "Maç yetkisi değişti.");
        if (["waiting", "cancelled", "expired"].includes(room.status)) {
          fail("failed-precondition", "Bu aşamada tepki gönderilemez.");
        }
        const lastAt = room.emoteAt?.[uid] || 0;
        if (time - lastAt < EMOTE_COOLDOWN_MS) {
          fail("resource-exhausted", "Tepki için birkaç saniye bekle.");
        }
        room.emoteAt[uid] = time;
        room.lastEmote = {
          seq: (room.lastEmote?.seq || 0) + 1,
          uid,
          emoteId: input.emoteId,
          at: time,
        };
        return room;
      });
      await signalRoom(r);
      return {ok: true, room: E.view(c, r, uid, now()), receipt: {accepted: true, emote: r.lastEmote}};
    }
    const event = input.action !== "poll";
    if (event && !validId(input.actionId)) fail("invalid-argument", "Hamle kimliği gerekli.");
    const allowed = new Set(["mode", "schemaVersion", "ruleVersion", "dataRevision", "roomId",
      "actionId", "action", "revision", "emoteId",
      "playerId", "targetId", "criterionId", "round", "lot", "amount",
      "playerIds", "formation", "tactics", "choice", "cells", "swap",
      "plan", "captain",
      "clientVersion", "platform"]);
    if (Object.keys(input).some((k) => !allowed.has(k))) {
      fail("invalid-argument",
          "İstemci skor veya kanıt gönderemez.");
    }
    const fp = hash(Object.fromEntries(Object.entries(input).sort(([a], [b]) => a.localeCompare(b))));
    const seed = random(); let receipt; let createdNext = null;
    const roomStateHash = (r) => hash([r.status, r.turnUid, r.turnDeadline, r.scores, r.fiveStarts || null,
      r.draft?.k ?? null, r.letterRounds || null, r.auction || null]);
    let r;
    try {
      r = await changeRoom(input.mode, input.roomId, (room, time, ctx) => {
        if (!room || ![room.host, room.guest].includes(uid)) fail("permission-denied", "Maç yetkisi değişti.");
        const key = uid + "__" + input.actionId;
        if (event && room.receipts[key]) {
          if (room.receipts[key].fingerprint !== fp) fail("invalid-argument", "Aynı hamle kimliği değiştirilemez.");
          receipt = room.receipts[key].result; return room;
        }
        const was = roomStateHash(room);
        E.advance(room, time);
        // Ranked fallback: nobody came within 20 s, so the bot takes the second seat.
        if (room.botAt && room.status === "waiting" && !room.guest && p.botEnabled !== false && time >= room.botAt) {
          BOT.join(room, time); ctx.deleteQueue(uid);
        }
        if (room.bot && !E.terminal(room)) {
          room.presence[room.bot.uid] = time;
          if (room.status === "ready") room.ready[room.bot.uid] = true;
        }
        if (!event && room.bot && BOT.step(c, room, time)) room.revision++;
        if (was !== roomStateHash(room)) room.revision++;
        if (room.playKind === "ranked" && room.status === "waiting" && time >= room.createdAt + 30000) {
          E.finish(room, "expired", "Bu modda rakip bulunamadı. Yeniden arayabilirsin.", time, null);
          ctx.deleteQueue(uid);
        }
        if (event && !E.terminal(room)) {
          if (Object.keys(room.audit).length >= 600) fail("resource-exhausted", "Maç hamle sınırı doldu.");
          if (input.action === "leave") {
            const lost = room.status === "playing" ||
              room.status === "ready" && room.series?.limit > 1 && room.series.game > 1;
            E.finish(room, lost ? "forfeit" : "cancelled", lost && room.status === "ready" ? "Oyuncu seriden çekildi." :
              "Oyuncu maçtan ayrıldı.", time, lost ? uid === room.host ? room.guest : room.host : null);
            ctx.deleteQueue(uid);
            receipt = {accepted: true};
          } else if (input.action === "choose" && room.status === "ready" &&
            ["club_club", "club_country"].includes(room.mode)) {
            const side = uid === room.host ? "left" : "right";
            const options = room.mode === "club_country" && side === "right" ? c.countryOptions : c.clubOptions;
            if (!options.includes(input.choice)) fail("invalid-argument", "Geçersiz seçim.");
            const other = room.choices[side === "left" ? "right" : "left"];
            if (other && !E.pairOptions(c, room.mode, side, other).includes(input.choice)) {
              fail("failed-precondition",
                  "Bu seçimle rakibinin seçimi arasında yeterli ortak futbolcu yok; başka seçim yap.");
            }
            room.choices[side] = input.choice; room.ready = {}; receipt = {accepted: true};
          } else if (input.action === "ready" && room.status === "ready") {
            const pairMode = ["club_club", "club_country"].includes(room.mode);
            const fill = (side) => {
              room.choices[side] ||= E.autoChoice(c, room.mode, side, room.choices[side === "left" ? "right" : "left"],
                  room.seed || room.id);
            };
            if (pairMode) fill(uid === room.host ? "left" : "right");
            room.ready[uid] = true;
            if (room.ready[room.host] && room.ready[room.guest]) {
              if (pairMode) ["left", "right"].forEach(fill);
              E.start(room, c, time);
            }
            receipt = {accepted: true};
          } else {
            if (!["answer", "squad"].includes(input.action) &&
              !(input.action === "pass" && (room.mode === "cinko" || room.lotoRules === 3)) &&
              !(input.action === "draw" && room.randomBoard) &&
              !(["pick", "plan"].includes(input.action) && room.managerRules === 3) &&
              !(input.action === "pick" && room.mode === "letter_duel") &&
              !(["bid", "pass"].includes(input.action) && room.mode === "player_auction")) {
              fail("invalid-argument", "Bu aşamada geçersiz işlem.");
            }
            if ((["grid_classic", "grid_reverse", "cinko"].includes(room.mode) || room.randomBoard) &&
              input.revision !== room.revision) {
              fail("aborted", "Sıra değişti; güncel maçı yenile.");
            }
            receipt = E.move(c, room, uid, input, time);
          }
          room.revision++;
          room.audit[room.revision] = {uid, at: time, input: structuredClone(input), result: receipt};
          if (room.bot && !E.terminal(room) && BOT.step(c, room, time)) room.revision++;
        } else if (event && input.action === "rematch" && room.playKind === "friend" && ["finished",
          "forfeit"].includes(room.status)) {
          if (!p.friendEnabled) fail("failed-precondition", "Yeni maçlar geçici olarak kapalı.");
          if (room.dataRevision !== catalog.version) fail("failed-precondition", "Yeni sürümle yeni bir oda aç.");
          room.rematch[uid] = true; receipt = {accepted: true};
          if (room.rematch[room.host] && room.rematch[room.guest] && !room.nextRoom) {
            const id = hash([seed, room.id]).slice(0, 8).toUpperCase();
            room.nextRoom = id;
            createdNext = buildNextRoom(room, id, time, {id, game: 1, limit: room.series?.limit || 1, wins: {}}, seed);
          }
        } else if (event && !["leave"].includes(input.action)) {
          fail("failed-precondition", "Maç sona erdi.");
        }
        if (room.playKind === "friend" && ["finished", "forfeit"].includes(room.status) && room.series?.limit > 1 &&
          !room.series.over && !room.nextRoom && room.dataRevision === catalog.version) {
          const id = hash([seed, room.id, "series"]).slice(0, 8).toUpperCase();
          const series = structuredClone(room.series); series.game++;
          room.nextRoom = id;
          createdNext = buildNextRoom(room, id, time, series, seed);
        }
        if (!E.terminal(room)) room.presence[uid] = time;
        if (event) room.receipts[key] = {fingerprint: fp, result: receipt || {accepted: false}};
        return room;
      });
    } catch (txErr) {
      if (event && !E.terminal(before) && txErr &&
          ["failed-precondition", "aborted", "invalid-argument"].includes(txErr.code)) {
        try {
          let changed = false;
          const synced = await changeRoom(input.mode, input.roomId, (room, time) => {
            if (!room || E.terminal(room)) return room;
            const prev = roomStateHash(room);
            const prevRev = room.revision;
            E.advance(room, time);
            if (room.bot && !E.terminal(room)) {
              room.presence[room.bot.uid] = time;
              if (room.status === "ready") room.ready[room.bot.uid] = true;
              if (BOT.step(c, room, time)) room.revision++;
            }
            if (prev !== roomStateHash(room)) room.revision++;
            if (room.revision !== prevRev) changed = true;
            return room;
          });
          if (changed && synced) await signalRoom(synced);
        } catch (_) {
          // Best-effort catch-up; still surface the original action error.
        }
      }
      throw txErr;
    }
    if (createdNext) await persistNextRoom(input.mode, r.id, createdNext);
    if (!E.terminal(before) && E.terminal(r)) await recordHistory(r);
    if (E.terminal(r) && !r.settlement && r.playKind === "ranked") {
      const result = await settle(r, p);
      r = await changeRoom(input.mode, r.id, (room) => {
        if (!room) return room;
        room.settlement = result;
        return room;
      });
    }
    if (before.status !== "finished" && r.status === "finished" && r.playKind === "friend") {
      try {
        await onFriendFinish(r);
      } catch (_) {
        // Mission recording never blocks match responses.
      }
    }
    if (r.revision !== before.revision || r.status !== before.status ||
        r.guest !== before.guest || r.nextRoom !== before.nextRoom) {
      await signalRoom(r);
      if (createdNext) await signalRoom(createdNext);
    }
    return {room: E.view(c, r, uid, now()), receipt: receipt || null};
  }
  async function search(uid, input) {
    check(input); if (!await searchLinked(uid)) fail("permission-denied", "Kalıcı hesap gerekli.");
    const q = norm(input.query).slice(0, 80); if (q.length < 2) return {players: []};
    // Full allowed snapshot, never the question's answer set or relevance to its criteria.
    let c = catalog;
    if (input.roomId) {
      const r = (await db.ref(`pvpV1/${input.mode}/rooms/${input.roomId}`).get()).val();
      if (!r || ![r.host, r.guest].includes(uid)) fail("permission-denied", "Maç yetkisi yok.");
      c = await pinned(r.dataRevision);
    }
    const words = String(input.query).toLowerCase().split(/[\s\-.']+/).map(norm).filter(Boolean).slice(0, 6);
    const hits = [];
    for (const e of searchIndex(c)) {
      if (input.mode === "letter_duel" && E.letterPlayerPairs(e.p).size === 0) continue;
      const fit = e.full.some((x) => x === q) ? 0 : e.full.some((x) => x.startsWith(q)) ? 1 :
        words.length && words.every((w) => e.words.some((x) => x.startsWith(w) ||
          w.length >= 3 && x.length >= 3 && w.startsWith(x))) ? 2 : e.full.some((x) => x.includes(q)) ? 3 : -1;
      if (fit >= 0) hits.push([fit, e.p]);
    }
    // Ordered by how well the typed text fits, then fame: never by the room's criteria.
    return {players: hits.sort(([f, a], [g, b]) => f - g || a.rank - b.rank || a.id.localeCompare(b.id))
        .slice(0, 24).map(([, p]) => E.player(c, p.id))};
  }
  async function sweep() {
    for (const mode of E.MODES) {
      const time = now();
      const [lastPruneSnap, openSnap, queueSnap] = await Promise.all([
        db.ref(`pvpV1/${mode}/lastPruneAt`).get(),
        db.ref(`pvpV1/${mode}/open`).get(),
        db.ref(`pvpV1/${mode}/queue`).get(),
      ]);
      const lastPruneAt = lastPruneSnap.val();
      const pruneDue = typeof lastPruneAt !== "number" || time - lastPruneAt >= PRUNE_INTERVAL_MS;
      const open = openSnap.val() || {};
      const queue = queueSnap.val() || {};
      const openIds = [...new Set([
        ...Object.keys(open),
        ...Object.values(queue).map((q) => q?.id).filter(Boolean),
      ])];
      const finishedFriends = [];
      const justSettled = new Set();
      let p = null;

      // Clean expired queue entries narrowly without touching rooms.
      const staleQueue = Object.entries(queue).filter(([, q]) => !q || time >= q.expiresAt);
      if (staleQueue.length) {
        const qUpdates = {};
        for (const [u] of staleQueue) qUpdates[`pvpV1/${mode}/queue/${u}`] = null;
        await db.ref().update(qUpdates);
      }

      // Advance ONLY open rooms, room-by-room.
      for (const id of openIds) {
        const raw = (await db.ref(`pvpV1/${mode}/rooms/${id}`).get()).val();
        if (!raw) {
          await db.ref(`pvpV1/${mode}/open/${id}`).set(null);
          continue;
        }
        const probe = E.hydrate(structuredClone(raw));
        const probeBefore = JSON.stringify(probe);
        E.advance(probe, time);
        if (probe.status === "waiting" && probe.playKind === "ranked" && time >= probe.createdAt + 30000) {
          E.finish(probe, "expired", "Rakip bulunamadı.", time, null);
        }
        let current = probe;
        if (JSON.stringify(probe) !== probeBefore) {
          let becameFriendFinished = false;
          let becameTerminal = false;
          current = await changeRoom(mode, id, (r, t, ctx) => {
            if (!r) return r;
            const beforeStatus = r.status;
            const wasTerm = E.terminal(r);
            const was = hash([r.status, r.turnUid, r.turnDeadline, r.scores,
              r.letterRounds || null, r.auction || null]);
            E.advance(r, t);
            if (r.status === "waiting" && r.playKind === "ranked" && t >= r.createdAt + 30000) {
              E.finish(r, "expired", "Rakip bulunamadı.", t, null);
            }
            if (was !== hash([r.status, r.turnUid, r.turnDeadline, r.scores,
              r.letterRounds || null, r.auction || null])) r.revision++;
            if (!wasTerm && E.terminal(r)) {
              becameTerminal = true;
              if (r.host) ctx.deleteQueue(r.host);
            }
            if (beforeStatus !== "finished" && r.status === "finished" && r.playKind === "friend") {
              becameFriendFinished = true;
            }
            return r;
          });
          if (becameTerminal && current) await recordHistory(current);
          if (becameFriendFinished && current) finishedFriends.push(current);
        }
        if (current && E.terminal(current) && current.playKind === "ranked" && !current.settlement) {
          p ||= await policy(mode);
          const result = await settle(current, p);
          await changeRoom(mode, current.id, (r) => {
            if (!r) return r;
            r.settlement = result;
            return r;
          });
          justSettled.add(current.id);
        } else if (current && !isOpen(current) && open[id]) {
          await db.ref(`pvpV1/${mode}/open/${id}`).set(null);
        }
      }

      if (pruneDue) {
        const roomsRef = db.ref(`pvpV1/${mode}/rooms`);
        const cursor = typeof db.ref === "function" ?
          (await db.ref(`pvpV1/${mode}/pruneCursor`).get()).val() || "" : "";
        let q = typeof roomsRef.orderByKey === "function" ? roomsRef.orderByKey() : null;
        if (q && cursor && typeof q.startAfter === "function") q = q.startAfter(cursor);
        const pageSnap = q && typeof q.limitToFirst === "function" ?
          await q.limitToFirst(100).get() : await roomsRef.get();
        const page = pageSnap.val() || {};
        const keys = Object.keys(page).sort();
        const prunedIds = new Set();
        const updates = {};
        for (const id of keys) {
          const r = E.hydrate(page[id]);
          if (!justSettled.has(id) && E.terminal(r) && (r.playKind !== "ranked" || r.settlement) &&
              (r.finishedAt || r.createdAt || 0) + ROOM_RETENTION_MS < time) {
            updates[`pvpV1/${mode}/rooms/${id}`] = null;
            updates[`pvpV1/${mode}/open/${id}`] = null;
            updates[`pvpSignals/${mode}/${id}`] = null;
            prunedIds.add(id);
          }
        }
        if (prunedIds.size) {
          const [activeSnap, reqSnap] = await Promise.all([
            db.ref(`pvpV1/${mode}/active`).get(),
            db.ref(`pvpV1/${mode}/requests`).get(),
          ]);
          for (const [u, id] of Object.entries(activeSnap.val() || {})) {
            if (prunedIds.has(id)) updates[`pvpV1/${mode}/active/${u}`] = null;
          }
          for (const [k, rec] of Object.entries(reqSnap.val() || {})) {
            if (prunedIds.has(rec?.id)) updates[`pvpV1/${mode}/requests/${k}`] = null;
          }
        }
        const [rateSnap, pairsSnap] = await Promise.all([
          db.ref(`pvpV1/${mode}/rate`).get(),
          db.ref(`pvpV1/${mode}/pairs`).get(),
        ]);
        for (const [u, rate] of Object.entries(rateSnap.val() || {})) {
          if (!rate || time - rate.at >= 86400000) updates[`pvpV1/${mode}/rate/${u}`] = null;
        }
        for (const [k, times] of Object.entries(pairsSnap.val() || {})) {
          if (!E.list(times).some((t) => time - t < 86400000)) updates[`pvpV1/${mode}/pairs/${k}`] = null;
        }
        updates[`pvpV1/${mode}/lastPruneAt`] = time;
        updates[`pvpV1/${mode}/pruneCursor`] = keys.length === 100 ? keys.at(-1) : "";
        await db.ref().update(updates);
      }

      for (const fr of finishedFriends) {
        try {
          await onFriendFinish(fr);
        } catch (_) {
          // Mission recording never blocks sweep.
        }
      }
    }
  }
  return {status, enter, act, search, sweep};
}
// Isınma: open the catalog and its search index before the first keystroke.
const warm = () => searchIndex(catalog).length;
module.exports = {createService, defaults, warm};
