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
// Finished rooms stay this long for match history, then the sweep drops them.
const ROOM_RETENTION_MS = 7 * 86400000;
// Full-node housekeeping runs at this cadence; normal minutes only inspect open rooms and queue.
const PRUNE_INTERVAL_MS = 6 * 3600000;
const catalogBody = JSON.stringify(catalog);
const catalogArchive = {hash: hash(catalogBody), gzip: zlib.gzipSync(catalogBody).toString("base64")};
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
function createService({db, isLinked, searchLinked = isLinked, blocked, profile, settle, getPolicy = async () => ({}),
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
  const syncOpen = (s, r) => {
    if (!r?.id) return;
    if (isOpen(r)) s.open[r.id] = true; else delete s.open[r.id];
  };
  async function change(mode, fn) {
    let error; const time = now();
    const tx = await db.ref(`pvpV1/${mode}`).transaction((raw) => {
      error = null;
      const s = {
        rooms: {}, active: {}, queue: {}, requests: {}, rate: {}, pairs: {}, open: {}, ...structuredClone(raw),
      };
      for (const k of ["rooms", "active", "queue", "requests", "rate", "pairs", "open"]) s[k] ||= {};
      try {
        fn(s, time); return s;
      } catch (e) {
        error = e; return raw;
      }
    });
    if (error) throw error;
    if (!tx.committed) fail("aborted", "İşlem çakıştı; aynı isteği yeniden dene.");
    return tx.snapshot.val();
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
  // The rematch or next series game: roles swap so the other side starts.
  function next(s, r, id, time, series, seed) {
    s.rooms[id] = E.hydrate({id, mode: r.mode, playKind: "friend", host: r.guest, guest: r.host,
      names: r.names, cosmetics: r.cosmetics || {}, status: "ready", revision: 0, createdAt: time,
      seed: hash([seed, id]), schemaVersion: 1, ruleVersion: E.RULE, dataRevision: catalog.version,
      profile: r.profile, series, rankedEligible: false, rewardPolicy: {rewardsEnabled: false, eloEnabled: false}});
    s.open[id] = true;
    for (const u of [r.host, r.guest]) if (!s.active[u] || s.active[u] === r.id) s.active[u] = id;
    r.nextRoom = id;
  }
  async function status(uid, input) {
    check(input);
    const p = await policy(input.mode);
    const s = (await db.ref(`pvpV1/${input.mode}`).get()).val() || {};
    const active = E.hydrate(s.rooms?.[s.active?.[uid]]);
    return {schemaVersion: 1, ruleVersion: E.RULE, dataRevision: catalog.version,
      availability: {friendEnabled: p.friendEnabled, rankedEnabled: p.rankedEnabled,
        rewardsEnabled: p.rewardsEnabled, eloEnabled: p.eloEnabled},
      activeId: active?.id || null, activePlayKind: active?.playKind || null, linked: await isLinked(uid),
      history: Object.values(s?.rooms || {}).filter((r) => [r.host, r.guest].includes(uid) && E.terminal(r))
          .sort((a, b) => b.finishedAt - a.finishedAt).slice(0, 20).map((r) => ({id: r.id, mode: r.mode,
            playKind: r.playKind, scores: r.scores, winnerUid: r.winnerUid, status: r.status,
            finishedAt: r.finishedAt, ruleVersion: r.ruleVersion, dataRevision: r.dataRevision})),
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
      await pinCatalog(db, `pvpCatalogs/${catalog.version}`, catalogArchive, "hash");
    }
    const s = await change(input.mode, (s, time) => {
      const key = uid + "__" + input.actionId; const receipt = s.requests[key];
      if (receipt) {
        if (receipt.fingerprint !== fingerprint) {
          fail("invalid-argument",
              "Aynı istek farklı seçimle kullanılamaz.");
        } return;
      }
      const old = E.hydrate(s.rooms[s.active[uid]]);
      if (input.action === "resume") {
        if (!old || old.playKind !== input.playKind) fail("not-found", "Bu modda devam eden maç yok.");
        s.requests[key] = {id: old.id, fingerprint}; return;
      }
      if (old) {
        E.advance(old, time); s.rooms[old.id] = old; syncOpen(s, old);
        if (!E.terminal(old)) fail("already-exists", "Önce kayıtlı maça devam et veya aramayı iptal et.");
      }
      const rate = s.rate[uid] || {at: time, count: 0};
      if (time - rate.at >= 60000) {
        rate.at = time; rate.count = 0;
      }
      if (++rate.count > 12) fail("resource-exhausted", "Çok sık oda isteği; biraz bekle.");
      s.rate[uid] = rate;
      for (const [u, q] of Object.entries(s.queue)) {
        if (time >= q.expiresAt) {
          const stale = E.hydrate(s.rooms[q.id]);
          if (stale && stale.status === "waiting") {
            E.finish(stale, "expired", "Rakip bulunamadı.", time, null); s.rooms[q.id] = stale; syncOpen(s, stale);
          }
          delete s.queue[u];
        }
      }
      let room;
      if (input.action === "join") {
        room = E.hydrate(s.rooms[input.code]);
        if (!room || room.mode !== input.mode || room.playKind !== "friend" || room.status !== "waiting" ||
          room.guest || time >= room.createdAt + 300000 || room.host === uid || room.dataRevision !== catalog.version) {
          fail("failed-precondition", "Bu kod seçilen moda ait değil, oda dolu veya süresi doldu.");
        }
        if (!allowedPeers.has(room.host) || denied.has(room.host) || (room.blocked || []).includes(uid)) {
          fail("permission-denied",
              "Bu odaya katılamazsın.");
        }
      } else if (input.action === "search") {
        for (const [u, q] of Object.entries(s.queue)) {
          const candidate = E.hydrate(s.rooms[q.id]); const pairKey = [uid, u].sort().join("__");
          const recent = s.pairs[pairKey] || [];
          if (u === uid || peers.has(u) && !allowedPeers.has(u) || denied.has(u) || !candidate ||
            candidate.status !== "waiting" ||
              candidate.dataRevision !== catalog.version ||
            (candidate.blocked || []).includes(uid) || recent.filter((t) => time - t < 86400000).length >= 2) continue;
          room = candidate; delete s.queue[u]; s.pairs[pairKey] = [...recent.filter((t) =>
            time - t < 86400000), time]; break;
        }
      }
      if (!room) {
        const code = hash([seed, uid, input.actionId]).slice(0, 8).toUpperCase();
        if (s.rooms[code]) fail("already-exists", "Yeni bir oda isteği oluştur.");
        room = E.hydrate({id: code, mode: input.mode, playKind: input.playKind, schemaVersion: 1, ruleVersion: E.RULE,
          dataRevision: catalog.version, seed, host: uid, guest: null, names: {[uid]: name},
          cosmetics: {[uid]: cosmetic}, blocked: [...denied],
          status: "waiting", revision: 0, createdAt: time, profile: input.profile || "standard",
          ...input.playKind === "ranked" && p.botEnabled !== false ? {botAt: time + BOT.BOT_AFTER_MS} : {},
          rankedEligible: input.playKind === "ranked" && p.rankedEnabled, rewardPolicy: {rewardsEnabled:
              p.rewardsEnabled, eloEnabled: p.eloEnabled},
          series: {id: code, game: 1, limit: input.profile === "series3" ? 3 : 1, wins: {}}});
        if (input.action === "search") s.queue[uid] = {id: code, expiresAt: time + 30000};
      } else {
        room.guest = uid; room.names[uid] = name; room.status = "ready"; room.revision++;
        room.cosmetics = {...(room.cosmetics || {}), [uid]: cosmetic};
        room.presence = {[uid]: time, [room.host]: time};
      }
      s.rooms[room.id] = room; syncOpen(s, room); s.active[uid] = room.id; s.requests[key] = {id: room.id, fingerprint};
      if (room.guest) {
        s.active[room.host] = room.id; s.active[room.guest] = room.id;
      }
    });
    const r = E.hydrate(s.rooms[s.requests[uid + "__" + input.actionId].id]);
    await signalRoom(r);
    return {room: E.view(await pinned(r.dataRevision), r, uid, now())};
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
      const state = await change(input.mode, (s, time) => {
        const room = E.hydrate(s.rooms[before.id]);
        if (!E.terminal(room)) {
          E.finish(room, "cancelled", "Sunucu veri sürümünü doğrulayamadı. Maç tarafsız iptal edildi.", time, null);
          room.revision++;
          room.settlement = Object.fromEntries([room.host, room.guest].filter(Boolean).map((u) =>
            [u, {status: "none", coins: 0, xp: 0, eloDelta: 0}]));
          s.rooms[room.id] = room; syncOpen(s, room);
        }
      });
      const cancelled = E.hydrate(state.rooms[before.id]);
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
      const s = await change(input.mode, (s, time) => {
        const r = E.hydrate(s.rooms[input.roomId]);
        if (!r || ![r.host, r.guest].includes(uid)) fail("permission-denied", "Maç yetkisi değişti.");
        if (["waiting", "cancelled", "expired"].includes(r.status)) {
          fail("failed-precondition", "Bu aşamada tepki gönderilemez.");
        }
        const lastAt = r.emoteAt?.[uid] || 0;
        if (time - lastAt < EMOTE_COOLDOWN_MS) {
          fail("resource-exhausted", "Tepki için birkaç saniye bekle.");
        }
        r.emoteAt[uid] = time;
        r.lastEmote = {
          seq: (r.lastEmote?.seq || 0) + 1,
          uid,
          emoteId: input.emoteId,
          at: time,
        };
        s.rooms[r.id] = r;
      });
      const r = E.hydrate(s.rooms[input.roomId]);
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
    const seed = random(); let receipt;
    const s = await change(input.mode, (s, time) => {
      const r = E.hydrate(s.rooms[input.roomId]);
      if (!r || ![r.host, r.guest].includes(uid)) fail("permission-denied", "Maç yetkisi değişti.");
      const key = uid + "__" + input.actionId;
      if (event && r.receipts[key]) {
        if (r.receipts[key].fingerprint !== fp) fail("invalid-argument", "Aynı hamle kimliği değiştirilemez.");
        receipt = r.receipts[key].result; return;
      }
      const was = hash([r.status, r.turnUid, r.turnDeadline, r.scores, r.fiveStarts || null, r.draft?.k ?? null,
        r.letterRounds || null, r.auction || null]);
      E.advance(r, time);
      // Ranked fallback: nobody came within 20 s, so the bot takes the second seat.
      if (r.botAt && r.status === "waiting" && !r.guest && p.botEnabled !== false && time >= r.botAt) {
        BOT.join(r, time); delete s.queue[uid];
      }
      // The bot moves on the player's polls, by the same rules and clocks.
      if (r.bot && BOT.step(c, r, time)) r.revision++;
      if (was !== hash([r.status, r.turnUid, r.turnDeadline, r.scores, r.fiveStarts || null, r.draft?.k ?? null,
        r.letterRounds || null, r.auction || null])) {
        r.revision++;
      }
      if (r.playKind === "ranked" && r.status === "waiting" && time >= r.createdAt + 30000) {
        E.finish(r, "expired", "Bu modda rakip bulunamadı. Yeniden arayabilirsin.", time, null); delete s.queue[uid];
      }
      if (event && !E.terminal(r)) {
        if (Object.keys(r.audit).length >= 600) fail("resource-exhausted", "Maç hamle sınırı doldu.");
        if (input.action === "leave") {
          // Leaving between series games gives that game to the rival.
          const lost = r.status === "playing" || r.status === "ready" && r.series?.limit > 1 && r.series.game > 1;
          E.finish(r, lost ? "forfeit" : "cancelled", lost && r.status === "ready" ? "Oyuncu seriden çekildi." :
            "Oyuncu maçtan ayrıldı.", time, lost ? uid === r.host ? r.guest : r.host : null); delete s.queue[uid];
          receipt = {accepted: true};
        } else if (input.action === "choose" && r.status === "ready" &&
          ["club_club", "club_country"].includes(r.mode)) {
          // Club modes, friend and ranked: each side picks its club (Club-Country guest: a country).
          const side = uid === r.host ? "left" : "right";
          const options = r.mode === "club_country" && side === "right" ? c.countryOptions : c.clubOptions;
          if (!options.includes(input.choice)) fail("invalid-argument", "Geçersiz seçim.");
          const other = r.choices[side === "left" ? "right" : "left"];
          if (other && !E.pairOptions(c, r.mode, side, other).includes(input.choice)) {
            fail("failed-precondition",
                "Bu seçimle rakibinin seçimi arasında yeterli ortak futbolcu yok; başka seçim yap.");
          }
          r.choices[side] = input.choice; r.ready = {}; receipt = {accepted: true};
        } else if (input.action === "ready" && r.status === "ready") {
          // Club modes: ready without a choice takes a playable one (players pressed
          // ready, got a refusal they did not see, and the room expired); at the start
          // a side still without one (the ranked fallback bot) gets one the same way.
          const pairMode = ["club_club", "club_country"].includes(r.mode);
          const fill = (side) => {
            r.choices[side] ||= E.autoChoice(c, r.mode, side, r.choices[side === "left" ? "right" : "left"],
                r.seed || r.id);
          };
          if (pairMode) fill(uid === r.host ? "left" : "right");
          r.ready[uid] = true;
          if (r.ready[r.host] && r.ready[r.guest]) {
            if (pairMode) ["left", "right"].forEach(fill);
            E.start(r, c, time);
          }
          receipt = {accepted: true};
        } else {
          if (!["answer", "squad"].includes(input.action) &&
            !(input.action === "pass" && (r.mode === "cinko" || r.lotoRules === 3)) &&
            !(input.action === "draw" && r.randomBoard) &&
            !(["pick", "plan"].includes(input.action) && r.managerRules === 3) &&
            !(input.action === "pick" && r.mode === "letter_duel") &&
            !(["bid", "pass"].includes(input.action) && r.mode === "player_auction")) {
            fail("invalid-argument", "Bu aşamada geçersiz işlem.");
          }
          // Simultaneous races validate current target/round atomically; stale turn claims do not consume a new turn.
          if ((["grid_classic", "grid_reverse", "cinko"].includes(r.mode) || r.randomBoard) &&
            input.revision !== r.revision) {
            fail("aborted", "Sıra değişti; güncel maçı yenile.");
          }
          receipt = E.move(c, r, uid, input, time);
        }
        r.revision++;
        r.audit[r.revision] = {uid, at: time, input: structuredClone(input), result: receipt};
      } else if (event && input.action === "rematch" && r.playKind === "friend" && ["finished",
        "forfeit"].includes(r.status)) {
        if (!p.friendEnabled) fail("failed-precondition", "Yeni maçlar geçici olarak kapalı.");
        if (r.dataRevision !== catalog.version) fail("failed-precondition", "Yeni sürümle yeni bir oda aç.");
        r.rematch[uid] = true; receipt = {accepted: true};
        if (r.rematch[r.host] && r.rematch[r.guest] && !r.nextRoom) {
          const id = hash([seed, r.id]).slice(0, 8).toUpperCase();
          if (s.rooms[id]) fail("already-exists", "Rövanşı tekrar dene.");
          // A finished series (or a single game) starts a new series of the same length.
          next(s, r, id, time, {id, game: 1, limit: r.series?.limit || 1, wins: {}}, seed);
        }
      } else if (event && !["leave"].includes(input.action)) {
        fail("failed-precondition", "Maç sona erdi.");
      }
      // A series continues on its own: the next game's room opens as soon as one ends.
      if (r.playKind === "friend" && ["finished", "forfeit"].includes(r.status) && r.series?.limit > 1 &&
        !r.series.over && !r.nextRoom && r.dataRevision === catalog.version) {
        const id = hash([seed, r.id, "series"]).slice(0, 8).toUpperCase();
        if (!s.rooms[id]) {
          const series = structuredClone(r.series); series.game++;
          next(s, r, id, time, series, seed);
        }
      }
      if (!E.terminal(r)) r.presence[uid] = time;
      if (event) r.receipts[key] = {fingerprint: fp, result: receipt || {accepted: false}};
      s.rooms[r.id] = r; syncOpen(s, r);
    });
    let r = E.hydrate(s.rooms[input.roomId]);
    if (E.terminal(r) && !r.settlement && r.playKind === "ranked") {
      const result = await settle(r, p);
      await change(input.mode, (s) => {
        if (s.rooms[r.id]) s.rooms[r.id].settlement = result;
        delete s.open[r.id];
      });
      r = E.hydrate((await db.ref(`pvpV1/${input.mode}/rooms/${r.id}`).get()).val());
    }
    if (r.revision !== before.revision || r.status !== before.status ||
        r.guest !== before.guest || r.nextRoom !== before.nextRoom) {
      await signalRoom(r);
      if (r.nextRoom && r.nextRoom !== before.nextRoom && s.rooms[r.nextRoom]) {
        await signalRoom(E.hydrate(s.rooms[r.nextRoom]));
      }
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
      const fit = e.full.some((x) => x === q) ? 0 : e.full.some((x) => x.startsWith(q)) ? 1 :
        words.length && words.every((w) => e.words.some((x) => x.startsWith(w) ||
          w.length >= 3 && x.length >= 3 && w.startsWith(x))) ? 2 : e.full.some((x) => x.includes(q)) ? 3 : -1;
      if (fit >= 0) hits.push([fit, e.p]);
    }
    // Ordered by how well the typed text fits, then fame: never by the room's criteria.
    return {players: hits.sort(([f, a], [g, b]) => f - g || a.rank - b.rank || a.id.localeCompare(b.id))
        .slice(0, 24).map(([, p]) => E.player(c, p.id))};
  }
  // One sweep pass over a mode's state. Returns true only when something must be written,
  // so an idle minute costs a read and no write.
  function sweepState(s, time, {prune = true} = {}) {
    let dirty = false;
    const pruned = new Set();
    for (const [id, raw] of Object.entries(s.rooms)) {
      const r = E.hydrate(raw); const before = JSON.stringify(r);
      const was = hash([r.status, r.turnUid, r.turnDeadline, r.scores,
        r.letterRounds || null, r.auction || null]);
      E.advance(r, time);
      if (r.status === "waiting" && r.playKind === "ranked" && time >= r.createdAt + 30000) {
        E.finish(r, "expired", "Rakip bulunamadı.", time, null);
      }
      if (was !== hash([r.status, r.turnUid, r.turnDeadline, r.scores,
        r.letterRounds || null, r.auction || null])) r.revision++;
      if (JSON.stringify(r) !== before) {
        s.rooms[id] = r; dirty = true;
      }
      // Finished rooms are kept for history, then dropped. Ranked rooms wait for their settlement.
      if (prune && E.terminal(r) && (r.playKind !== "ranked" || r.settlement) &&
          (r.finishedAt || r.createdAt || 0) + ROOM_RETENTION_MS < time) {
        delete s.rooms[id]; pruned.add(id); dirty = true;
      }
      const wantOpen = !!s.rooms[id] && isOpen(r);
      if (wantOpen && !s.open[id]) {
        s.open[id] = true; dirty = true;
      } else if (!wantOpen && s.open[id]) {
        delete s.open[id]; dirty = true;
      }
    }
    for (const id of Object.keys(s.open)) {
      if (!s.rooms[id]) {
        delete s.open[id]; dirty = true;
      }
    }
    for (const [u, q] of Object.entries(s.queue)) {
      if (time >= q.expiresAt || !s.rooms[q.id] || E.terminal(s.rooms[q.id])) {
        delete s.queue[u]; dirty = true;
      }
    }
    if (prune) {
      if (pruned.size) {
        for (const [u, id] of Object.entries(s.active)) if (pruned.has(id)) delete s.active[u];
        for (const [k, receipt] of Object.entries(s.requests)) if (pruned.has(receipt?.id)) delete s.requests[k];
      }
      // Rate windows and pair limits only look back 1 minute and 24 hours.
      for (const [u, rate] of Object.entries(s.rate)) {
        if (!rate || time - rate.at >= 86400000) {
          delete s.rate[u]; dirty = true;
        }
      }
      for (const [k, times] of Object.entries(s.pairs)) {
        if (!E.list(times).some((t) => time - t < 86400000)) {
          delete s.pairs[k]; dirty = true;
        }
      }
    }
    return dirty;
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
      let roomsToCheck = [];
      if (pruneDue) {
        const raw = (await db.ref(`pvpV1/${mode}`).get()).val();
        const probe = {
          rooms: {}, active: {}, queue: {}, requests: {}, rate: {}, pairs: {}, open: {}, ...structuredClone(raw),
        };
        for (const k of ["rooms", "active", "queue", "requests", "rate", "pairs", "open"]) probe[k] ||= {};
        if (sweepState(probe, time, {prune: true})) {
          const s = await change(mode, (state, t) => {
            sweepState(state, t, {prune: true});
            state.lastPruneAt = t;
          });
          roomsToCheck = Object.values(s?.rooms || {});
        } else {
          await db.ref(`pvpV1/${mode}/lastPruneAt`).set(time);
          roomsToCheck = Object.values(probe.rooms);
        }
      } else {
        const open = openSnap.val() || {};
        const queue = queueSnap.val() || {};
        const ids = [...new Set([...Object.keys(open), ...Object.values(queue).map((q) => q?.id).filter(Boolean)])];
        if (!ids.length && !Object.keys(queue).length) continue;
        const snaps = await Promise.all(ids.map((id) => db.ref(`pvpV1/${mode}/rooms/${id}`).get()));
        const rooms = {};
        for (let i = 0; i < ids.length; i++) {
          const val = snaps[i].val();
          if (val) rooms[ids[i]] = val;
        }
        const probe = {
          rooms: structuredClone(rooms), queue: structuredClone(queue), open: {...open},
          active: {}, requests: {}, rate: {}, pairs: {},
        };
        if (sweepState(probe, time, {prune: false})) {
          const s = await change(mode, (state, t) => sweepState(state, t, {prune: false}));
          roomsToCheck = Object.keys(s?.open || {}).map((id) => s?.rooms?.[id]).filter(Boolean);
        } else {
          roomsToCheck = Object.values(rooms);
        }
      }
      // Durable reward outbox is retried even if neither app returns to the result page.
      let p = null;
      for (const raw of roomsToCheck) {
        const r = E.hydrate(raw);
        if (E.terminal(r) && r.playKind === "ranked" && !r.settlement) {
          p ||= await policy(mode);
          const result = await settle(r, p);
          await change(mode, (state) => {
            if (state.rooms[r.id]) state.rooms[r.id].settlement = result;
            delete state.open[r.id];
          });
        }
      }
    }
  }
  return {status, enter, act, search, sweep};
}
// Isınma: open the catalog and its search index before the first keystroke.
const warm = () => searchIndex(catalog).length;
module.exports = {createService, defaults, warm};
