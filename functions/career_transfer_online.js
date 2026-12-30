"use strict";
const crypto = require("node:crypto");
const {RewardError} = require("./rewarded_ads");
const {catalog, players, clubs, shuffled, validId, playerView} = require("./career_transfer");
const cosmeticsStore = require("./cosmetics_store");
const mysteryCatalog = require("./config/mystery_chain_catalog.json");
const fakeClub = require("./fake_club");
const EMOTE_COOLDOWN_MS = 3500;
const ROOM_RETENTION_MS = 24 * 3600000;
const PRUNE_INTERVAL_MS = 6 * 3600000;
const MODES = ["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"];
const modeVersion = (mode) => mode === "fake_club_duel" ? fakeClub.catalog.version :
  mode === "mystery_duel" ? mysteryCatalog.version : catalog.version;
const hash = (v) => crypto.createHash("sha256").update(v).digest("hex");
// Career Race: club country, league and popularity come from the PvP catalog (same club ids).
const clubMeta = require("./pvp_engine").catalog.clubs;
// Clubs that appear in some career; a distractor nobody ever played for is too easy to rule out.
const careerClubs = [...new Set(catalog.careers.flatMap((p) => p.stops.map((s) => s.clubId)))];
const RACE_MIX = ["beginner", "normal", "legend"];
const once = (p, clubId) => p.stops.filter((s) => s.clubId === clubId).length === 1;
// Well-known clubs (the online club list) and careers: a player with a rating of 75+ or a
// spell at one of the best-known clubs (no Russian or Ukrainian league journeymen).
const pvpCatalog = require("./pvp_engine").catalog;
const knownClub = new Set((pvpCatalog.clubOptions || []).map((k) => Number(k.slice(5))));
const gridClub = new Set((pvpCatalog.gridClubs || pvpCatalog.clubOptions || []).map((k) => Number(k.slice(5))));
const knownCareer = (p) => (pvpCatalog.players[String(p.playerId)]?.rating || 0) >= 75 ||
  p.stops.some((s) => gridClub.has(s.clubId));
const clubName = (id) => clubs.get(id).name;
// Three stops in a row with three different club names (so no "1. dönem" label gives the order away).
const cleanStarts = (p) => Array.from({length: Math.max(0, p.stops.length - 2)}, (_, i) => i)
    .filter((i) => new Set(p.stops.slice(i, i + 3).map((s) => clubName(s.clubId))).size === 3);
// Three wrong clubs close to the answer: same country first, then the nearest popularity.
function clubDistractors(p, answer, rng) {
  const a = clubMeta[String(answer)] || {}; const names = new Set(p.stops.map((s) => clubs.get(s.clubId).name));
  // A well-known answer gets well-known wrong clubs, so the odd one out is not the famous one.
  const pool = knownClub.has(answer) && careerClubs.filter((id) => knownClub.has(id)).length > 8 ?
    careerClubs.filter((id) => knownClub.has(id)) : careerClubs;
  const near = pool.filter((id) => id !== answer && !p.stops.some((s) => s.clubId === id) &&
    !names.has(clubs.get(id).name)).map((id) => {
    const m = clubMeta[String(id)] || {};
    return [id, (m.country === a.country ? 0 : m.league === a.league ? 500 : 1000) +
      Math.abs((m.rank || 0) - (a.rank || 0))];
  }).sort((x, y) => x[1] - y[1] || x[0] - y[0]).slice(0, 8).map(([id]) => id);
  return shuffled(near, rng + "near").slice(0, 3);
}
// Order rounds: a random run of three stops with three different clubs when there is one.
function orderWindow(p, rng) {
  const starts = Array.from({length: Math.max(0, p.stops.length - 2)}, (_, i) => i);
  const clean = cleanStarts(p);
  const pool = clean.length ? clean : starts;
  const start = pool[parseInt(hash(rng + "window").slice(0, 8), 16) % pool.length];
  return p.stops.slice(start, start + 3);
}
// Fake Club Duel: difficulty climbs over the match (2 easy, 3 normal, 3 hard, 2 legend); the
// last round counts double. No person twice, and a fake club never shows up again in the
// match, not even as an option; real clubs repeat only when nothing else is left. Options are
// shuffled per match, so the fake club's place carries no signal.
const FAKE_MIX = ["easy", "easy", "normal", "normal", "normal", "hard", "hard", "hard", "legend", "legend"];
const FAKE_FINAL_MULTIPLIER = 2;
const FAKE_KNOWN = {easy: 2, normal: 2, hard: 1, legend: 0};
function fakeClubDuel(seed, policy) {
  const bank = []; const people = new Set(); const shown = new Set(); const fakes = new Set();
  const off = new Set(policy.disabledQuestions || []);
  for (const [i, level] of FAKE_MIX.entries()) {
    let pool = fakeClub.catalog.questions.filter((q) => q.difficulty === level && !off.has(q.questionId) &&
      !people.has(q.playerId) && !shown.has(q.fakeClubId) && q.options.every((o) => !fakes.has(o.id)));
    const fresh = pool.filter((q) => q.options.every((o) => !shown.has(o.id)));
    if (fresh.length) pool = fresh;
    // Easy and normal rounds show careers people know (two of the three real clubs on the
    // online club list), hard one, legend any: Ferguson's Dunfermline-Falkirk-Rangers
    // playing days belong to the last rounds.
    const need = FAKE_KNOWN[level];
    const known = pool.filter((q) => q.realClubIds.filter((id) => knownClub.has(id)).length >= need);
    if (known.length) pool = known;
    // A person first, then one of their questions: some have 32 questions, some 8.
    const persons = [...new Set(pool.map((q) => q.playerId))];
    const who = shuffled(persons, seed + "person" + i)[0];
    const q = shuffled(pool.filter((x) => x.playerId === who), seed + "fake" + i)[0];
    if (!q) fail("failed-precondition", "On farklı doğrulanmış futbolcu bulunamadı.");
    people.add(q.playerId); fakes.add(q.fakeClubId);
    for (const o of q.options) shown.add(o.id);
    const last = i === FAKE_MIX.length - 1;
    bank.push({id: q.questionId, kind: "fake_club_duel", duration: 10000, answer: q.fakeClubId,
      explanation: fakeClub.explanation(q), evidence: q.evidence, ...last ? {multiplier: FAKE_FINAL_MULTIPLIER} : {},
      public: {player: q.player, dataVersion: q.dataVersion, difficulty: q.difficulty,
        ...last ? {multiplier: FAKE_FINAL_MULTIPLIER} : {},
        options: shuffled(q.options, seed + "options" + i).map(({popularity, ...club}) => club)}});
  }
  return bank;
}
// Mystery Duel: 2 easy, 2 medium, 1 hard; well-known players first; no first-hint club or
// more than two of one position in a match. Hints open at 8, 16 and 24 s (club, period, a
// second club). A wrong option who played for a hinted club is left out, so a hint never
// fits two options. An answer before the first hint earns no speed bonus.
const MYSTERY_MIX = ["easy", "easy", "medium", "medium", "hard"];
const MYSTERY_HINT_MS = [8000, 16000, 24000];
const pvpClubs = require("./pvp_engine").catalog;
const clubIdsByName = new Map();
for (const [id, c] of Object.entries(pvpClubs.clubs)) {
  if (!clubIdsByName.has(c.name)) clubIdsByName.set(c.name, []);
  clubIdsByName.get(c.name).push(id);
}
// Club ids a list of hints names: the club hints and the period's club.
function clubsIn(hints) {
  const ids = new Set(hints.filter((h) => /^club_\d+$/.test(h.id)).map((h) => h.id.slice(5)));
  const period = hints.find((h) => h.id === "period")?.text.match(/^[^:]+:\s*(.+),\s*\d{4}/)?.[1];
  for (const id of clubIdsByName.get(period) || []) ids.add(id);
  return ids;
}
// The three timed hints. The catalog's third hint is often another early club (Modrić:
// Dinamo Zagreb, Zrinjski, Inker), so the last one names the player's best-known club
// (online club list order) when it is better known: hard first, easier as time runs out.
const careerOf = new Map(catalog.careers.map((c) => [c.playerId, c]));
const fameOrder = new Map((pvpCatalog.clubOptions || []).map((k, i) => [k.slice(5), i]));
const timedHintCache = new Map();
function mysteryHints(p) {
  if (!timedHintCache.has(p.id)) {
    const early = clubsIn(p.hints.slice(0, 2));
    // Clubs of the reviewed career only (a roster row can name a club with no spell).
    const best = (careerOf.get(p.playerId)?.stops || []).map((x) => String(x.clubId))
        .filter((c) => !early.has(c) && fameOrder.has(c)).sort((a, b) => fameOrder.get(a) - fameOrder.get(b))[0];
    const third = p.hints[2]; const old = /^club_\d+$/.test(third.id) ? third.id.slice(5) : null;
    const better = best && (!old || !fameOrder.has(old) || fameOrder.get(best) < fameOrder.get(old));
    timedHintCache.set(p.id, [p.hints[0], p.hints[1],
      better ? {id: "club_" + best, text: "Bir başka kulübü: " + pvpClubs.clubs[best].name} : third]);
  }
  return timedHintCache.get(p.id);
}
// Club ids the shown hints name.
const hintClubs = (p) => clubsIn(mysteryHints(p));
// Level by how known the player and the hinted clubs are (the catalog's level put Rúben
// Vinagre among the easy ones): easy a star (82+) with one of the best-known clubs in the
// hints, medium 78+ with one, hard 75+ with a well-known club.
const ratingOf = (id) => pvpClubs.players[String(id)]?.rating || 0;
function mysteryTier(p) {
  const r = ratingOf(p.playerId); const hinted = [...hintClubs(p)].map(Number);
  if (r >= 82 && hinted.some((c) => gridClub.has(c))) return "easy";
  if (r >= 78 && hinted.some((c) => gridClub.has(c))) return "medium";
  if (r >= 75 && hinted.some((c) => knownClub.has(c))) return "hard";
  return null;
}
const mysteryTierOf = new Map(mysteryCatalog.mystery.map((p) => [p.id, mysteryTier(p)]));
// Wrong options who never played for a hinted club.
const cleanOptions = new Map();
function clean(p) {
  if (!cleanOptions.has(p.id)) {
    const shown = hintClubs(p);
    cleanOptions.set(p.id, p.options.filter((id) => id !== p.playerId &&
      !(pvpClubs.players[String(id)]?.clubs || []).some((c) => shown.has(String(c)))));
  }
  return cleanOptions.get(p.id);
}
function mysteryDuel(seed) {
  const picked = []; const firstClubs = new Set(); const positions = {};
  for (const [i, level] of MYSTERY_MIX.entries()) {
    let pool = mysteryCatalog.mystery.filter((p) => mysteryTierOf.get(p.id) === level && !picked.includes(p) &&
      !firstClubs.has(p.hints[0].id) && (positions[p.position] || 0) < 2);
    // Players with three unambiguous wrong options first, then the well-known ones, then
    // three well-known wrong options (a lone famous name would give the answer away).
    for (const keep of [(p) => clean(p).length >= 3, (p) => players.get(p.playerId).rank <= TRANSFER_KNOWN_RANK,
      (p) => clean(p).filter((id) => ratingOf(id) >= 75).length >= 3]) {
      if (pool.some(keep)) pool = pool.filter(keep);
    }
    const p = shuffled(pool, seed + "mystery" + i)[0];
    if (!p) fail("failed-precondition", "Gizem düellosu için yeterli futbolcu yok.");
    picked.push(p); firstClubs.add(p.hints[0].id); positions[p.position] = (positions[p.position] || 0) + 1;
  }
  return picked.map((p, i) => {
    const fine = clean(p); const rest = p.options.filter((id) => id !== p.playerId && !fine.includes(id));
    const known = fine.filter((id) => ratingOf(id) >= 75);
    const options = [...shuffled(known, seed + i), ...shuffled(fine.filter((id) => !known.includes(id)), seed + i),
      ...shuffled(rest, seed + i)].slice(0, 3);
    const hints = mysteryHints(p);
    const teammate = p.hints.find((h) => h.id === "teammate");
    return {id: p.id, kind: "mystery_duel", duration: 30000, answer: p.playerId, difficulty: MYSTERY_MIX[i],
      timedHints: hints.map((h) => h.text), hintAt: MYSTERY_HINT_MS,
      explanation: [players.get(p.playerId).name, p.hints[1].text.replace(/^[^:]+:\s*/, ""),
        teammate?.text].filter(Boolean).join(" · "),
      public: {country: p.countryLabel || p.country, position: p.position, difficulty: MYSTERY_MIX[i],
        hintAt: MYSTERY_HINT_MS,
        options: shuffled([p.playerId, ...options], seed + i).map((id) => playerView(players.get(id)))}};
  });
}
// Transfer Duel: 2 easy, 2 medium, 2 hard, the last round worth ×2; no loans or loan
// returns (the catalog's loan flag); a player is drawn first and then one of their
// moves, so players with many loans do not crowd the match; no player or club pair twice,
// one move before 2015 when there is one. A move several players made the same day accepts
// all of them. A round is 45 s; four clues open at 8, 16, 24 and 34 s (nationality,
// position and age, a club from his career, initials), each lowering the base by 12.
// Rooms created before (no hintAt on the question) keep 30 s, two clues and 15.
const TRANSFER_MIX = ["easy", "easy", "medium", "medium", "hard", "hard"];
const TRANSFER_FINAL_MULTIPLIER = 2;
const TRANSFER_HINT_MS = [10000, 20000];
const TRANSFER_HINT_COST = 15;
const TRANSFER_DURATION_MS = 45000;
const TRANSFER_CLUE_MS = [8000, 16000, 24000, 34000];
const TRANSFER_CLUE_COST = 12;
const TRANSFER_KNOWN_RANK = 3000;
const POSITIONS = {GK: "Kaleci", DEF: "Defans", MID: "Orta saha", FWD: "Forvet", ATT: "Forvet"};
const DETAILED_POSITIONS = {"Goalkeeper": "Kaleci", "Centre-Back": "Stoper", "Left-Back": "Sol bek",
  "Right-Back": "Sağ bek", "Defensive Midfield": "Ön libero", "Central Midfield": "Merkez orta saha",
  "Attacking Midfield": "On numara", "Left Midfield": "Sol orta saha", "Right Midfield": "Sağ orta saha",
  "Left Winger": "Sol kanat", "Right Winger": "Sağ kanat", "Second Striker": "İkinci forvet",
  "Centre-Forward": "Santrfor"};
const {countryTr} = require("./countries_tr");
// Initials of the shown name: "Youssef El-Arabi" -> "Y. E.".
const initials = (name) => name.split(/\s+/).filter(Boolean).map((w) => w[0].toUpperCase() + ".").join(" ");
// A club from his career besides the two in the move: the best known one.
function careerClub(p) {
  const ids = (pvpCatalog.players[String(p.playerId)]?.clubs || []).map(Number)
      .filter((id) => id !== p.fromClubId && id !== p.toClubId && clubMeta[String(id)]);
  ids.sort((a, b) => (knownClub.has(b) - knownClub.has(a)) ||
    (clubMeta[String(b)].rank || 0) - (clubMeta[String(a)].rank || 0) || a - b);
  return ids.length ? clubMeta[String(ids[0])].name : null;
}
function transferClues(p, who) {
  const position = DETAILED_POSITIONS[p.detailedPosition] || POSITIONS[who.position] || p.detailedPosition ||
    who.position || "bilinmiyor";
  const club = careerClub(p);
  return [`Milliyet: ${countryTr(who.country)}`,
    `Mevki: ${position}${p.age ? ` · transferde ${p.age} yaşında` : ""}`,
    club ? `Kariyerinde: ${club}` : `Transfer yılı: ${p.year}`,
    `Baş harfler: ${initials(who.name)}`];
}
// How well known a move is, by how well known the player is (selection rank in the
// PvP catalog: 1 = best known) and the two clubs. The first version went by a rating,
// which put Kvaratskhelia's Napoli -> PSG among the hard ones and Granada -> Al-Duhail
// of a little-known striker there too.
// easy: a top-400 name between two of the best-known clubs, 2010 or later;
// medium: a top-1200 name between a best-known and a well-known club, 2005 or later;
// hard: a top-2000 name with both clubs well known (one exotic club, Granada -> Al-Duhail,
// is out even for a top-800 name: the rank alone does not make a move known).
const TRANSFER_TIER = {easy: {rank: 400, year: 2010}, medium: {rank: 1200, year: 2005}, hard: {rank: 2000}};
function transferTier(p) {
  const rank = pvpCatalog.players[String(p.playerId)]?.rank || Infinity;
  const known = (id) => knownClub.has(id); const best = (id) => gridClub.has(id);
  const t = TRANSFER_TIER;
  // A loan or its return (Werder -> Chelsea 2013) is not the move people remember.
  if (p.loan) return null;
  if (rank <= t.easy.rank && best(p.fromClubId) && best(p.toClubId) && p.year >= t.easy.year) return "easy";
  if (rank <= t.medium.rank && p.year >= t.medium.year &&
    (best(p.toClubId) && known(p.fromClubId) || best(p.fromClubId) && known(p.toClubId))) return "medium";
  if (rank <= t.hard.rank && known(p.fromClubId) && known(p.toClubId)) return "hard";
  return null;
}
const tierOf = new Map(catalog.transfers.map((p) => [p.id, transferTier(p)]));
function transferDuel(seed) {
  const picked = []; const usedPlayers = new Set(); const usedPairs = new Set();
  const pair = (p) => [p.fromClubId, p.toClubId].sort((a, b) => a - b).join("-");
  for (const [i, level] of TRANSFER_MIX.entries()) {
    const fits = (p) => tierOf.get(p.id) === level && ![p.playerId, ...p.alsoPlayerIds || []]
        .some((id) => usedPlayers.has(id)) && !usedPairs.has(pair(p)) &&
      (i !== 0 || p.year < 2015);
    let pool = catalog.transfers.filter(fits);
    if (!pool.length && i === 0) {
      pool = catalog.transfers.filter((p) => tierOf.get(p.id) === level && !usedPairs.has(pair(p)));
    }
    // Well-known players first (the 3000 best known); the whole tier only when none is left.
    const known = pool.filter((p) => players.get(p.playerId).rank <= TRANSFER_KNOWN_RANK);
    if (known.length) pool = known;
    const byPlayer = [...new Set(pool.map((p) => p.playerId))];
    if (!byPlayer.length) fail("failed-precondition", "Transfer düellosu için yeterli transfer yok.");
    const player = shuffled(byPlayer, seed + "player" + i)[0];
    const p = shuffled(pool.filter((x) => x.playerId === player), seed + "move" + i)[0];
    picked.push({...p, difficulty: level}); usedPairs.add(pair(p));
    for (const id of [p.playerId, ...p.alsoPlayerIds || []]) usedPlayers.add(id);
  }
  return picked.map((p, i) => {
    const who = players.get(p.playerId);
    const accepted = [p.playerId, ...p.alsoPlayerIds || []]; const season = p.precision === "season";
    const last = i === TRANSFER_MIX.length - 1 ? {multiplier: TRANSFER_FINAL_MULTIPLIER} : {};
    return {id: p.id, kind: "transfer", duration: TRANSFER_DURATION_MS, answer: p.playerId,
      difficulty: p.difficulty, ...accepted.length > 1 ? {accepted} : {}, ...last,
      timedHints: transferClues(p, who), hintAt: TRANSFER_CLUE_MS, hintCost: TRANSFER_CLUE_COST,
      // A season-precision move (summer 2026 from club rosters) has no day or month.
      explanation: `${who.name} · ${season ? `${p.year} yaz dönemi` : p.date}` +
        `${p.age ? ` · ${p.age} yaşında` : ""}` +
        (accepted.length > 1 ? ` · aynı ${season ? "dönemde" : "gün"} geçen ${accepted.slice(1)
            .map((id) => players.get(id).name).join(", ")} de doğru sayıldı` : ""),
      public: {from: clubs.get(p.fromClubId), to: clubs.get(p.toClubId), year: p.year,
        ...season ? {season: "summer"} : {month: p.date.slice(5, 7)}, difficulty: p.difficulty,
        duration: TRANSFER_DURATION_MS, hintAt: TRANSFER_CLUE_MS, hintCost: TRANSFER_CLUE_COST, ...last}};
  });
}
// Six careers: two of each difficulty; missing-club careers need a club that appears once.
function raceCareers(seed) {
  const picked = []; const fits = [(p) => p.stops.some((s) => once(p, s.clubId)), (p) => cleanStarts(p).length > 0,
    () => true];
  const plan = [[0, 0], [1, 0], [2, 0], [0, 1], [2, 1], [1, 2]];
  for (const [d, kind] of plan) {
    let pool = catalog.careers.filter((x) => x.difficulty === RACE_MIX[d] && fits[kind](x) && !picked.includes(x));
    if (pool.some(knownCareer)) pool = pool.filter(knownCareer);
    const p = shuffled(pool, seed + "race" + picked.length)[0];
    if (!p) fail("failed-precondition", "Kariyer yarışı için yeterli kariyer yok.");
    picked.push(p);
  }
  return picked;
}
const fail = (c, m) => {
  throw new RewardError(c, m);
};
function questions(mode, seed, policy = fakeClub.policyOf({})) {
  if (mode === "fake_club_duel") return fakeClubDuel(seed, policy);
  if (mode === "mystery_duel") return mysteryDuel(seed);
  if (mode === "transfer_duel") return transferDuel(seed);
  // Missing clubs hide a club the route shows only once, with distractors from the same
  // country and popularity; order rounds use a random run of stops; 2 careers per difficulty.
  const chosen = raceCareers(seed);
  return chosen.map((p, i) => {
    const rng = seed + i;
    if (i < 3) {
      // The hidden stop is a well-known club when the route has one.
      let slots = p.stops.map((s, j) => j).filter((j) => once(p, p.stops[j].clubId));
      const famous = slots.filter((j) => knownClub.has(p.stops[j].clubId));
      if (famous.length) slots = famous;
      const slot = slots[parseInt(hash(rng).slice(0, 8), 16) % slots.length];
      const answer = p.stops[slot].clubId;
      return {id: p.id + "_missing", kind: "missing", duration: 20000, answer, difficulty: p.difficulty,
        public: {player: playerView(players.get(p.playerId)), difficulty: p.difficulty,
          route: p.stops.map((s, j) => j === slot ? "?" : clubs.get(s.clubId).name),
          years: p.stops.map((s) => (s.start || "").slice(0, 4)),
          options: shuffled([answer, ...clubDistractors(p, answer, rng)], rng)
              .map((id) => ({id, name: clubs.get(id).name}))}};
    }
    if (i < 5) {
      const stops = orderWindow(p, rng);
      return {id: p.id + "_order", kind: "order", duration: 25000, answer: stops.map((s) => s.id),
        public: {player: playerView(players.get(p.playerId)), difficulty: p.difficulty,
          options: shuffled(stops, rng).map((s) => ({
            id: s.id, name: clubs.get(s.clubId).name + (stops.filter((x) => x.clubId === s.clubId).length > 1 ?
            ` (${stops.filter((x) => x.clubId === s.clubId).indexOf(s) + 1}. dönem)` : ""),
          }))}};
    }
    // Wrong players who share a club with this route, so the route alone does not give it away.
    const route = new Set(p.stops.map((s) => s.clubId));
    const name = players.get(p.playerId).name;
    let others = catalog.careers.filter((x) => x.playerId !== p.playerId && players.get(x.playerId).name !== name);
    if (others.filter(knownCareer).length >= 3) others = others.filter(knownCareer);
    const close = shuffled(others.filter((x) => x.stops.some((s) => route.has(s.clubId))), rng);
    const distractors = [...close, ...shuffled(others.filter((x) => !close.includes(x)), rng)]
        .slice(0, 3).map((x) => x.playerId);
    return {id: p.id + "_mystery", kind: "mystery", duration: 20000, answer: p.playerId,
      public: {difficulty: p.difficulty, route: p.stops.map((s) => clubs.get(s.clubId).name),
        options: shuffled([p.playerId, ...distractors], rng).map((id) => ({id, name: players.get(id).name}))}};
  });
}
// A round's token: answers must name the round as it stood when the question opened.
const roundToken = (room, index) => hash(room.id + "|" + index + "|" + room.version + "|" + timing(room, index).start);
function roomOf(raw) {
  if (!raw) return null;
  return {
    ...raw,
    answers: raw.answers || {},
    receipts: raw.receipts || {},
    presence: raw.presence || {},
    emoteAt: raw.emoteAt || {},
    lastEmote: raw.lastEmote || null,
    rematch: raw.rematch || {},
    nextRoom: raw.nextRoom || null,
    revision: Number.isSafeInteger(raw.revision) ? raw.revision : 0,
  };
}
// Rounds follow each other with 2 s between; a round both players
// answered closes then (closedAt), so the next one starts 2 s after the second answer.
function timing(room, index) {
  let start = room.startedAt;
  for (let i = 0; ; i++) {
    const end = room.closedAt?.[i] ?? start + room.questions[i].duration;
    if (i === index) return {start, end};
    start = end + 2000;
  }
}
function totals(room, uid, time = Infinity) {
  let score = 0; let correct = 0; let elapsed = 0;
  for (let i = 0; i < room.questions.length; i++) {
    if (timing(room, i).end > time) continue;
    const a = room.answers[uid]?.[i];
    if (a?.correct) {
      score += a.score; correct++; elapsed += a.elapsed;
    }
  }
  return {score, correct, elapsed};
}
function outcome(room) {
  const a = totals(room, room.host); const b = totals(room, room.guest);
  const delta = a.score - b.score || a.correct - b.correct || b.elapsed - a.elapsed;
  return delta > 0 ? room.host : delta < 0 ? room.guest : null;
}
const expiresAt = (room) => room.createdAt + (room.ranked ? 30000 : 300000);
// Scores an answer already checked against the round's rules (a person's or the bot's).
function record(room, uid, round, answer, time) {
  const q = room.questions[round]; const clock = timing(room, round);
  room.answers[uid] ||= {};
  const correct = q.accepted ? q.accepted.includes(answer) : JSON.stringify(answer) === JSON.stringify(q.answer);
  const elapsed = time - clock.start;
  // Transfer Duel: every hint already open lowers the base score.
  const base = 100 - (q.kind === "transfer" && q.timedHints ?
    (q.hintAt || TRANSFER_HINT_MS).filter((ms) => elapsed >= ms).length *
      (q.hintCost || TRANSFER_HINT_COST) : 0);
  // Mystery Duel: no speed bonus before the first hint; full bonus right when it opens.
  const from = q.kind === "mystery_duel" && q.hintAt ? q.hintAt[0] : 0;
  const bonus = elapsed < from ? 0 : Math.floor(50 * (q.duration - elapsed) / (q.duration - from));
  room.answers[uid][round] = {value: answer, correct, elapsed,
    score: correct ? (base + bonus) * (q.multiplier || 1) : 0};
  const other = uid === room.host ? room.guest : room.host;
  if (["transfer_duel", "mystery_duel", "fake_club_duel", "career_race"].includes(room.mode) &&
    room.answers[other]?.[round]) {
    (room.closedAt ||= {})[round] = time;
  }
}
// Ranked fallback bot (as in the board modes, pvp_bot.js): after 20 s with nobody, it
// takes the second seat, answers each round some seconds in, right about six times in
// ten (more on easy rounds, less on hard ones), and keeps its presence fresh.
const {BOT_AFTER_MS, BOT_NAME, BOT_PREFIX, roll: botRoll} = require("./pvp_bot");
const BOT_RIGHT = {easy: 0.78, medium: 0.6, hard: 0.45};
let playerIds = null; // every career player id, for a wrong transfer guess
function playerCosmetic(p) {
  const u = p && typeof p === "object" ? p : {};
  return {
    avatarId: typeof u.avatarId === "string" && u.avatarId.trim() ?
      u.avatarId.trim().slice(0, 64) : "starter_ball",
    frameId: typeof u.frameId === "string" ? u.frameId.trim().slice(0, 64) : "",
    vsCardId: typeof u.vsCardId === "string" ? u.vsCardId.trim().slice(0, 64) : "",
    stageId: typeof u.stageId === "string" ? u.stageId.trim().slice(0, 64) : "",
    victoryId: typeof u.victoryId === "string" ? u.victoryId.trim().slice(0, 64) : "",
    kitId: typeof u.kitId === "string" ? u.kitId.trim().slice(0, 64) : "",
    elo: Number.isFinite(Number(u.elo)) ? Number(u.elo) : 1000,
    emoteLoadout: cosmeticsStore.normalizeEmoteLoadout(u.emoteLoadout),
  };
}
function botJoin(room, time) {
  const uid = BOT_PREFIX + room.id;
  room.guest = uid; room.bot = {uid, name: BOT_NAME}; room.status = "playing"; room.startedAt = time + 5000;
  room.names = {...(room.names || {}), [uid]: BOT_NAME};
  room.cosmetics = {...(room.cosmetics || {}), [uid]: {avatarId: "tactician_board",
    frameId: "frame_tactic_grid", vsCardId: "vs_tactic_board",
    stageId: "stage_emerald_night", victoryId: "victory_pitch_default", kitId: "", elo: 1150,
    emoteLoadout: ["emote_gg", "emote_helal"]}};
  room.presence = {[uid]: time, [room.host]: time};
}
function botStep(room, time) {
  const uid = room.bot?.uid; if (!uid || room.status !== "playing") return;
  room.presence[uid] = time;
  for (let i = 0; i < room.questions.length; i++) {
    const clock = timing(room, i); if (time < clock.start || time >= clock.end) continue;
    if (room.answers[uid]?.[i]) return;
    const q = room.questions[i];
    const at = clock.start + Math.floor(q.duration * (0.3 + 0.45 * botRoll(room.id, "at", i)));
    if (time < at) return;
    const right = botRoll(room.id, "right", i) < (BOT_RIGHT[q.difficulty] ?? 0.6);
    const truth = q.accepted ? q.accepted[0] : q.answer;
    let answer = truth;
    if (!right) {
      const options = (q.public?.options || []).map((o) => o.id)
          .filter((id) => JSON.stringify(id) !== JSON.stringify(truth));
      if (q.kind === "order") answer = [...truth].reverse();
      else if (options.length) answer = options[Math.floor(botRoll(room.id, "opt", i) * options.length)];
      else if (q.kind === "transfer") {
        const ids = playerIds ||= [...players.keys()];
        answer = ids[Math.floor(botRoll(room.id, "who", i) * ids.length)];
        if (q.accepted?.includes(answer)) answer = ids[(ids.indexOf(answer) + 1) % ids.length];
      }
    }
    record(room, uid, i, answer, time);
    return;
  }
}
function advance(room, time) {
  if (room.status === "waiting" && time >= expiresAt(room)) {
    room.status = "cancelled"; room.finishedAt = expiresAt(room);
  }
  if (room.status !== "playing") return;
  const end = timing(room, room.questions.length - 1).end;
  // A participant missing for 60s forfeits before even a late final poll.
  const absent = [room.host, room.guest].filter((u) => Math.min(time, end) - room.presence[u] > 60000);
  if (absent.length) {
    room.status = "forfeit"; room.winner = absent.length === 1 ?
      [room.host, room.guest].find((u) => u !== absent[0]) : null;
    room.finishedAt = time;
  } else if (time >= end) {
    room.status = "finished"; room.winner = outcome(room); room.finishedAt = end;
  }
}
function view(room, uid, time) {
  const other = uid === room.host ? room.guest : room.host;
  const v = {id: room.id, code: room.code, mode: room.mode, ranked: room.ranked, status: room.status,
    revision: room.revision || 0, nextRoom: room.nextRoom || null, rematch: room.rematch || {},
    serverNow: time, expiresAt: expiresAt(room), host: uid === room.host, myUid: uid,
    names: room.names || {}, cosmetics: room.cosmetics || {},
    ...room.lastEmote ? {lastEmote: room.lastEmote} : {},
    opponent: other || null, version: room.version, ...room.bot ? {opponentBot: room.bot.name} : {},
    ...room.status === "waiting" && room.botAt ? {botAt: room.botAt} : {},
    totalRounds: room.questions.length, startedAt: room.startedAt || null,
    mine: totals(room, uid, time), theirs: other ? totals(room, other, time) : null};
  if (room.status === "playing") {
    const index = room.questions.findIndex((_, i) => timing(room, i).end + 2000 > time);
    const q = room.questions[index]; const clock = timing(room, index);
    const a = room.answers[uid]?.[index];
    v.round = index; v.startsAt = clock.start; v.deadline = clock.end;
    if (time >= clock.start) {
      v.questionId = hash(room.id + "|" + index + "|" + q.id);
      v.question = {kind: q.kind, ...q.public};
      if (q.kind === "mystery_duel" || q.kind === "transfer" && q.timedHints) {
        // Hints open on the question's own schedule (older rooms: every 10 s).
        const open = q.hintAt ? q.hintAt.filter((ms) => time - clock.start >= ms).length :
          Math.floor((time - clock.start) / 10000);
        v.question.hints = (q.timedHints || []).slice(0, open);
      }
      if (["mystery_duel", "fake_club_duel", "career_race", "transfer_duel"].includes(room.mode)) {
        v.roundToken = roundToken(room, index);
      }
    }
    v.submitted = !!a;
    if (time >= clock.end || room.mode === "fake_club_duel" && a && room.answers[other]?.[index]) {
      if (q.explanation) v.explanation = q.explanation;
      v.reveal = q.answer; v.opponentAnswer = room.answers[other]?.[index]?.value ?? null;
      v.correct = a?.correct || false;
      v.opponentCorrect = room.answers[other]?.[index]?.correct === true;
    }
  }
  if (["finished", "forfeit"].includes(room.status)) {
    v.result = room.winner == null ? "draw" : room.winner === uid ? "win" : "loss";
    // A player who answered nothing (or played against a bot) earns no ranked reward in any duel.
    v.rewardEligible = room.status === "finished" && room.ranked && !room.bot &&
      Object.keys(room.answers[uid] || {}).length > 0;
    if (room.awardedCrates?.[uid]) v.awardedCrate = room.awardedCrates[uid];
    v.rounds = room.questions.map((q, i) => ({kind: q.kind, ...q.public, answer: q.answer,
      ...(q.explanation ? {explanation: q.explanation, evidence: q.evidence} : {}),
      mine: room.answers[uid]?.[i] || null, theirs: room.answers[other]?.[i] || null}));
  }
  return v;
}
function createService({db, isLinked, blocked, settleRanked, onFriendFinish = async () => {},
  getFakePolicy = async () => ({}),
  getBotEnabled = async () => true, profile = async () => ({}), now = Date.now,
  random = () => crypto.randomBytes(16).toString("hex")}) {
  const needsSettle = (room) => !!room && ["finished", "forfeit"].includes(room.status) &&
    room.ranked && !room.settled;
  const isOpen = (room) => !!room && (room.status === "waiting" || room.status === "playing" || needsSettle(room));
  async function syncOpenRoom(mode, room) {
    if (!room?.id) return;
    await db.ref(`careerTransferOnline/${mode}/open/${room.id}`).set(isOpen(room) ? true : null);
  }
  async function changeRoom(mode, roomId, fn) {
    let error; const time = now();
    let beforeOpen = false;
    let existed = false;
    let afterRoom = null;
    let deletedQueueUid = null;
    const tx = await db.ref(`careerTransferOnline/${mode}/rooms/${roomId}`).transaction((raw) => {
      error = null; deletedQueueUid = null;
      if (!raw) return null;
      existed = true;
      const room = roomOf(structuredClone(raw));
      beforeOpen = isOpen(room);
      try {
        const res = fn(room, time, {deleteQueue: (u) => deletedQueueUid = u});
        afterRoom = res === null ? null : room;
        return res === null ? null : room;
      } catch (err) {
        error = err; return raw;
      }
    });
    if (error) throw error;
    if (!tx.committed) fail("aborted", "İsteği tekrar gönder.");
    const committed = tx.snapshot.val();
    if (!committed && !existed) {
      const missing = fn(null, time, {deleteQueue: (u) => deletedQueueUid = u});
      if (deletedQueueUid) {
        await db.ref(`careerTransferOnline/${mode}/queue/${deletedQueueUid}`)
            .transaction((q) => q?.id === roomId ? null : q);
      }
      return missing || null;
    }
    const out = committed ? roomOf(committed) : afterRoom;
    const wantOpen = !!committed && isOpen(out);
    if (wantOpen !== beforeOpen || (!committed && beforeOpen)) {
      await syncOpenRoom(mode, committed ? out : {id: roomId, status: "cancelled", ranked: false});
    }
    if (deletedQueueUid) {
      await db.ref(`careerTransferOnline/${mode}/queue/${deletedQueueUid}`)
          .transaction((q) => q?.id === roomId ? null : q);
    }
    return out;
  }
  async function persistNextRoom(mode, prevId, nextRoom) {
    await db.ref(`careerTransferOnline/${mode}/rooms/${nextRoom.id}`).transaction((cur) => cur || nextRoom);
    const updates = {[`careerTransferOnline/${mode}/open/${nextRoom.id}`]: true};
    for (const u of [nextRoom.host, nextRoom.guest]) {
      if (!u || u.startsWith("bot:")) continue;
      const curActive = (await db.ref(`careerTransferOnline/${mode}/active/${u}`).get()).val();
      if (!curActive || curActive === prevId) updates[`careerTransferOnline/${mode}/active/${u}`] = nextRoom.id;
    }
    await db.ref().update(updates);
  }
  async function signalRoom(room) {
    if (!room?.id || !room?.mode || room.ranked) return;
    await db.ref(`pvpSignals/${room.mode}/${room.id}`).set({
      rev: room.revision || 0,
      status: room.status || "waiting",
      host: room.host || null,
      guest: room.guest || null,
      nextRoom: room.nextRoom || null,
      ...(room.lastEmote ? {emote: room.lastEmote} : {}),
      at: now(),
    }).catch(() => {});
  }
  function check(input) {
    if (!MODES.includes(input.mode) || input.version !== modeVersion(input.mode)) {
      fail("failed-precondition", "Online sürüm güncellendi; yeniden aç.");
    }
  }
  async function enter(uid, input) {
    check(input);
    if (!await isLinked(uid)) fail("permission-denied", "Online oyun için Google hesabını bağla.");
    if (!validId(input.requestId) || !["create", "join", "ranked", "resume"].includes(input.action)) {
      fail("invalid-argument", "Geçersiz oda isteği.");
    }
    const botOn = input.action === "ranked" && await getBotEnabled();
    if (input.action === "join" && !/^[A-F0-9]{8}$/.test(input.code || "")) {
      fail("invalid-argument", "Oda kodu 8 karakter.");
    }
    const policy = fakeClub.policyOf(await getFakePolicy());
    if (input.mode === "fake_club_duel" && input.action !== "resume" &&
      (!policy.dataEnabled || !policy.friendsEnabled || input.action === "ranked" && !policy.rankedEnabled)) {
      fail("failed-precondition", "Sahte Kulüp Düellosu bu eşleşme türünde henüz açılmadı.");
    }
    const seed = random(); const bank = input.action === "resume" ? [] : questions(input.mode, seed, policy);
    const prof = input.action === "resume" ? {} : ((await profile(uid)) || {});
    const playerName = String(prof.displayName || "").trim().slice(0, 32) || "Oyuncu";
    const cosmetic = playerCosmetic(prof);
    // Block lists are read server-side; clients cannot choose opponents in ranked.
    const denied = await blocked(uid);
    const peers = new Set();
    if (input.action === "join") {
      const room = (await db.ref(`careerTransferOnline/${input.mode}/rooms/${input.code}`).get()).val();
      if (room?.host) peers.add(room.host);
    } else if (input.action === "ranked") {
      const queue = (await db.ref(`careerTransferOnline/${input.mode}/queue`).get()).val() || {};
      for (const peer of Object.keys(queue)) if (peer !== uid) peers.add(peer);
    }
    const allowedPeers = new Set();
    await Promise.all([...peers].map(async (peer) => {
      if (!denied.has(peer) && await isLinked(peer) && !(await blocked(peer)).has(uid)) allowedPeers.add(peer);
    }));
    const fingerprint = hash(JSON.stringify([input.action, input.code || null]));
    const mode = input.mode;
    const reqKey = uid + "__" + input.requestId;
    const reqRef = db.ref(`careerTransferOnline/${mode}/requests/${reqKey}`);
    const existingReceipt = (await reqRef.get()).val();
    if (existingReceipt?.expired) fail("failed-precondition", "Eski oda süresi doldu; yeni oda oluştur.");
    if (existingReceipt) {
      if (existingReceipt.fingerprint !== fingerprint) fail("invalid-argument", "İstek başka odaya ait.");
      const r = roomOf((await db.ref(`careerTransferOnline/${mode}/rooms/${existingReceipt.id}`).get()).val());
      return {room: view(r, uid, now())};
    }
    const time = now();
    const oldId = (await db.ref(`careerTransferOnline/${mode}/active/${uid}`).get()).val();
    const old = oldId ? roomOf((await db.ref(`careerTransferOnline/${mode}/rooms/${oldId}`).get()).val()) : null;
    if (old) {
      const updatedOld = await changeRoom(mode, old.id, (cur, t) => {
        if (!cur) return cur;
        advance(cur, t);
        return cur;
      });
      if (updatedOld && (updatedOld.status === "playing" || updatedOld.status === "waiting")) {
        if (input.action !== "resume" && (updatedOld.ranked !== (input.action === "ranked") ||
            input.action === "join" && input.code !== updatedOld.code)) {
          fail("already-exists", "Bu modda devam eden başka maçın var. Önce kayıtlı maçını tamamla veya iptal et.");
        }
        await reqRef.set({id: updatedOld.id, fingerprint});
        await signalRoom(updatedOld);
        return {room: view(updatedOld, uid, now())};
      }
      if (input.action === "resume" && updatedOld) {
        await reqRef.set({id: updatedOld.id, fingerprint});
        await signalRoom(updatedOld);
        return {room: view(updatedOld, uid, now())};
      }
    }
    if (input.action === "resume") fail("not-found", "Devam eden maç bulunamadı.");

    let room = null;
    if (input.action === "join") {
      room = await changeRoom(mode, input.code, (cur, t) => {
        if (!cur || cur.ranked || cur.status !== "waiting" || cur.createdAt + 300000 <= t || cur.host === uid) {
          fail("failed-precondition", "Oda dolu, süresi dolmuş veya bulunamadı.");
        }
        if (!allowedPeers.has(cur.host) || denied.has(cur.host) || (cur.blocked || []).includes(uid)) {
          fail("permission-denied", "Bu odaya katılamazsın.");
        }
        cur.guest = uid; cur.status = "playing"; cur.startedAt = t + 5000;
        cur.revision = (cur.revision || 0) + 1;
        cur.names = {...(cur.names || {}), [uid]: playerName};
        cur.cosmetics = {...(cur.cosmetics || {}), [uid]: cosmetic};
        cur.presence = {[uid]: t, [cur.host]: t};
        return cur;
      });
    } else if (input.action === "ranked") {
      const queueRef = db.ref(`careerTransferOnline/${mode}/queue`);
      const qSnap = (await queueRef.get()).val() || {};
      const validPairs = new Set();
      await Promise.all(Object.keys(qSnap).map(async (id) => {
        if (id === uid || denied.has(id) || (peers.has(id) && !allowedPeers.has(id))) return;
        const pairKey = [uid, id].sort().join("__");
        const rawTimes = (await db.ref(`careerTransferOnline/${mode}/pairs/${pairKey}`).get()).val();
        const recent = Array.isArray(rawTimes) ? rawTimes.filter((t) => time - t < 86400000) : [];
        if (recent.length < 2) validPairs.add(id);
      }));
      let claimedPeer = null;
      let claimedEntry = null;
      await queueRef.transaction((raw) => {
        claimedPeer = null; claimedEntry = null;
        const q = raw && typeof raw === "object" ? {...raw} : {};
        for (const [id, entry] of Object.entries(q)) {
          if (!entry || entry.at + 30000 <= time) {
            delete q[id]; continue;
          }
          if (!claimedPeer && validPairs.has(id) && !(entry.blocked || []).includes(uid)) {
            claimedPeer = id; claimedEntry = entry;
            delete q[id];
          }
        }
        return q;
      });
      if (claimedPeer && claimedEntry?.id) {
        try {
          room = await changeRoom(mode, claimedEntry.id, (cur, t) => {
            if (!cur || cur.status !== "waiting" || expiresAt(cur) <= t ||
                (cur.blocked || []).includes(uid)) {
              fail("aborted", "Aday oda kapandı.");
            }
            cur.guest = uid; cur.status = "playing"; cur.startedAt = t + 5000;
            cur.revision = (cur.revision || 0) + 1;
            cur.names = {...(cur.names || {}), [uid]: playerName};
            cur.cosmetics = {...(cur.cosmetics || {}), [uid]: cosmetic};
            cur.presence = {[uid]: t, [cur.host]: t};
            return cur;
          });
          const pairKey = [uid, claimedPeer].sort().join("__");
          await db.ref(`careerTransferOnline/${mode}/pairs/${pairKey}`).transaction((raw) => {
            const list = Array.isArray(raw) ? raw.filter((t) => time - t < 86400000) : [];
            return [...list, time];
          });
        } catch (_) {
          room = null;
        }
      }
    }
    if (!room) {
      const code = hash(uid + input.requestId).slice(0, 8).toUpperCase();
      const created = {id: code, code, host: uid, guest: null, ranked: input.action === "ranked",
        blocked: [...denied], names: {[uid]: playerName}, cosmetics: {[uid]: cosmetic}, revision: 0, rematch: {},
        nextRoom: null, status: "waiting", mode, version: modeVersion(mode), questions: bank, createdAt: time,
        answers: {}, receipts: {}, presence: {[uid]: time}, ...botOn ? {botAt: time + BOT_AFTER_MS} : {}};
      let exists = false;
      await db.ref(`careerTransferOnline/${mode}/rooms/${code}`).transaction((cur) => {
        if (cur) {
          exists = true; return cur;
        }
        return created;
      });
      if (exists) fail("already-exists", "Yeni oda isteği oluştur.");
      room = created;
      if (room.ranked) {
        await db.ref(`careerTransferOnline/${mode}/queue/${uid}`).set({id: code, at: time, blocked: [...denied]});
      }
    }
    const postUpdates = {
      [`careerTransferOnline/${mode}/open/${room.id}`]: isOpen(room) ? true : null,
      [`careerTransferOnline/${mode}/active/${uid}`]: room.id,
      [`careerTransferOnline/${mode}/requests/${reqKey}`]: {id: room.id, fingerprint},
    };
    if (room.host && !room.host.startsWith("bot:")) {
      postUpdates[`careerTransferOnline/${mode}/active/${room.host}`] = room.id;
    }
    if (room.guest && !room.guest.startsWith("bot:")) {
      postUpdates[`careerTransferOnline/${mode}/active/${room.guest}`] = room.id;
    }
    await db.ref().update(postUpdates);
    await signalRoom(room);
    return {room: view(room, uid, now())};
  }
  async function act(uid, input) {
    check(input);
    if (!/^[A-F0-9]{8}$/.test(input.roomId || "") ||
        !["poll", "answer", "leave", "emote", "rematch"].includes(input.action)) {
      fail("invalid-argument", "Geçersiz maç işlemi.");
    }
    if (!["poll", "emote"].includes(input.action) && !validId(input.requestId)) {
      fail("invalid-argument", "İşlem kimliği gerekli.");
    }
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
      const room = await changeRoom(input.mode, input.roomId, (room, time) => {
        if (!room || ![room.host, room.guest].includes(uid)) {
          fail("permission-denied", "Bu maçın oyuncusu değilsin.");
        }
        advance(room, time);
        if (["waiting", "cancelled"].includes(room.status)) {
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
        room.revision = (room.revision || 0) + 1;
        return room;
      });
      await signalRoom(room);
      return {room: view(room, uid, now()), receipt: {accepted: true, emote: room.lastEmote}};
    }
    const botOn = await getBotEnabled();
    let rematchSeed = null;
    let rematchBank = null;
    if (input.action === "rematch") {
      const policy = fakeClub.policyOf(await getFakePolicy());
      if (input.mode === "fake_club_duel" && (!policy.dataEnabled || !policy.friendsEnabled)) {
        fail("failed-precondition", "Yeni maçlar geçici olarak kapalı.");
      }
      rematchSeed = random();
      rematchBank = questions(input.mode, rematchSeed, policy);
    }
    let beforeStatus = null;
    let signalNeeded = false;
    let createdNextRoom = null;
    let room = await changeRoom(input.mode, input.roomId, (room, time, ctx) => {
      if (!room || ![room.host, room.guest].includes(uid)) fail("permission-denied", "Bu maçın oyuncusu değilsin.");
      beforeStatus = room.status;
      const fingerprint = hash(JSON.stringify([input.action, input.round ?? null, input.answer ?? null,
        input.roundToken ?? null]));
      if (input.requestId && room.receipts[uid + input.requestId]) {
        if (room.receipts[uid + input.requestId] !== fingerprint) fail("invalid-argument", "İstek başka cevaba ait.");
        advance(room, time); return room;
      }
      const beforeSig = hash(JSON.stringify([room.status, room.guest, room.nextRoom, room.closedAt || null,
        Object.keys(room.answers[room.host] || {}).length, Object.keys(room.answers[room.guest] || {}).length,
        room.rematch]));
      advance(room, time);
      if (room.botAt && room.status === "waiting" && !room.guest && botOn && time >= room.botAt) {
        botJoin(room, time); ctx.deleteQueue(uid);
      }
      botStep(room, time);
      if (input.action === "leave") {
        if (room.status === "waiting") room.status = "cancelled";
        else if (room.status === "playing") {
          room.status = "forfeit"; room.winner = uid === room.host ? room.guest : room.host; room.finishedAt = time;
        }
        ctx.deleteQueue(uid);
      } else if (input.action === "rematch") {
        if (room.ranked || !["finished", "forfeit"].includes(room.status)) {
          fail("failed-precondition", "Bu maçta rövanş başlatılamaz.");
        }
        if (!room.guest) fail("failed-precondition", "Rövanş için iki oyuncu gerekli.");
        room.rematch[uid] = true;
        if (room.rematch[room.host] && room.rematch[room.guest] && !room.nextRoom) {
          const nextId = hash(rematchSeed + "|" + room.id).slice(0, 8).toUpperCase();
          const nextRoom = {
            id: nextId, code: nextId, host: room.guest, guest: room.host, ranked: false,
            blocked: room.blocked || [], names: {...(room.names || {})}, cosmetics: {...(room.cosmetics || {})},
            status: "playing", startedAt: time + 5000, mode: input.mode, version: modeVersion(input.mode),
            questions: rematchBank, createdAt: time, revision: 0, rematch: {}, nextRoom: null,
            answers: {}, receipts: {}, presence: {[room.host]: time, [room.guest]: time},
          };
          room.nextRoom = nextId;
          createdNextRoom = nextRoom;
        }
      } else if (input.action === "answer") {
        if (room.status !== "playing" || !Number.isInteger(input.round) || !room.questions[input.round]) {
          fail("failed-precondition", "Tur açık değil.");
        }
        const q = room.questions[input.round]; const clock = timing(room, input.round);
        if (["mystery_duel", "fake_club_duel", "career_race", "transfer_duel"].includes(room.mode) &&
            input.roundToken !==
            roundToken(room, input.round)) {
          fail("failed-precondition", "Tur kimliği güncel değil. Yeniden bağlan.");
        }
        if (time < clock.start || time >= clock.end) {
          fail("failed-precondition", "Tur süresi dışında cevap kabul edilmez.");
        }
        room.answers[uid] ||= {};
        if (room.answers[uid][input.round]) fail("already-exists", "Bu tur için kesin cevabın kaydedildi.");
        if (q.kind === "order") {
          if (!Array.isArray(input.answer) || input.answer.length !== 3 || new Set(input.answer).size !== 3 ||
              input.answer.some((id) => !q.public.options.some((o) => o.id === id))) {
            fail("invalid-argument", "Üç farklı dönemi sırala.");
          }
        } else if (!Number.isSafeInteger(input.answer) || (q.kind === "transfer" ? !players.has(input.answer) :
          !q.public.options.some((o) => o.id === input.answer))) fail("invalid-argument", "Geçerli cevap seç.");
        record(room, uid, input.round, input.answer, time);
      }
      room.presence[uid] = time;
      if (room.status !== "waiting") ctx.deleteQueue(uid);
      if (input.requestId) room.receipts[uid + input.requestId] = fingerprint;
      const afterSig = hash(JSON.stringify([room.status, room.guest, room.nextRoom, room.closedAt || null,
        Object.keys(room.answers[room.host] || {}).length, Object.keys(room.answers[room.guest] || {}).length,
        room.rematch]));
      if (afterSig !== beforeSig) {
        room.revision = (room.revision || 0) + 1;
        signalNeeded = true;
      }
      return room;
    });
    if (createdNextRoom) await persistNextRoom(input.mode, room.id, createdNextRoom);
    if (needsSettle(room)) {
      await settleRanked(room);
      const fresh = (await db.ref(`careerTransferOnline/${input.mode}/rooms/${input.roomId}`).get()).val();
      if (fresh) room = roomOf(fresh);
    }
    if (beforeStatus !== "finished" && room.status === "finished" && room.ranked === false) {
      try {
        await onFriendFinish(room);
      } catch (_) {
        // Mission recording never blocks duel responses.
      }
    }
    if (signalNeeded) await signalRoom(room);
    if (createdNextRoom) await signalRoom(createdNextRoom);
    return {room: view(room, uid, now())};
  }
  async function sweep() {
    for (const mode of MODES) {
      const time = now();
      const [lastPruneSnap, openSnap, queueSnap] = await Promise.all([
        db.ref(`careerTransferOnline/${mode}/lastPruneAt`).get(),
        db.ref(`careerTransferOnline/${mode}/open`).get(),
        db.ref(`careerTransferOnline/${mode}/queue`).get(),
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

      const staleQueue = Object.entries(queue).filter(([, q]) => !q || q.at + 30000 <= time);
      if (staleQueue.length) {
        const qUpdates = {};
        for (const [u] of staleQueue) qUpdates[`careerTransferOnline/${mode}/queue/${u}`] = null;
        await db.ref().update(qUpdates);
      }

      for (const id of openIds) {
        const raw = (await db.ref(`careerTransferOnline/${mode}/rooms/${id}`).get()).val();
        if (!raw) {
          await db.ref(`careerTransferOnline/${mode}/open/${id}`).set(null);
          continue;
        }
        const probe = roomOf(structuredClone(raw));
        const probeBefore = JSON.stringify(probe);
        advance(probe, time);
        let current = probe;
        if (JSON.stringify(probe) !== probeBefore) {
          let becameFriendFinished = false;
          current = await changeRoom(mode, id, (r, t, ctx) => {
            if (!r) return r;
            const beforeStatus = r.status;
            advance(r, t);
            if (r.status !== "waiting" && r.host) ctx.deleteQueue(r.host);
            if (beforeStatus !== "finished" && r.status === "finished" && r.ranked === false) {
              becameFriendFinished = true;
            }
            return r;
          });
          if (becameFriendFinished && current) finishedFriends.push(current);
        }
        if (current && needsSettle(current)) {
          await settleRanked(current);
        } else if (current && !isOpen(current) && open[id]) {
          await db.ref(`careerTransferOnline/${mode}/open/${id}`).set(null);
        }
      }

      if (pruneDue) {
        const roomsRef = db.ref(`careerTransferOnline/${mode}/rooms`);
        const cursor = (await db.ref(`careerTransferOnline/${mode}/pruneCursor`).get()).val() || "";
        let q = typeof roomsRef.orderByKey === "function" ? roomsRef.orderByKey() : null;
        if (q && cursor && typeof q.startAfter === "function") q = q.startAfter(cursor);
        const pageSnap = q && typeof q.limitToFirst === "function" ?
          await q.limitToFirst(100).get() : await roomsRef.get();
        const page = pageSnap.val() || {};
        const keys = Object.keys(page).sort();
        const prunedIds = new Set();
        const updates = {};
        for (const id of keys) {
          const room = roomOf(page[id]);
          if (!needsSettle(room) && room.createdAt + ROOM_RETENTION_MS < time) {
            updates[`careerTransferOnline/${mode}/rooms/${id}`] = null;
            updates[`careerTransferOnline/${mode}/open/${id}`] = null;
            updates[`pvpSignals/${mode}/${id}`] = null;
            prunedIds.add(id);
          }
        }
        if (prunedIds.size) {
          const [activeSnap, reqSnap] = await Promise.all([
            db.ref(`careerTransferOnline/${mode}/active`).get(),
            db.ref(`careerTransferOnline/${mode}/requests`).get(),
          ]);
          for (const [u, activeId] of Object.entries(activeSnap.val() || {})) {
            if (prunedIds.has(activeId)) updates[`careerTransferOnline/${mode}/active/${u}`] = null;
          }
          for (const [k, rec] of Object.entries(reqSnap.val() || {})) {
            if (prunedIds.has(rec?.id)) updates[`careerTransferOnline/${mode}/requests/${k}/expired`] = true;
          }
        }
        const pairsSnap = await db.ref(`careerTransferOnline/${mode}/pairs`).get();
        for (const [k, times] of Object.entries(pairsSnap.val() || {})) {
          if (!Array.isArray(times) || !times.some((t) => time - t < 86400000)) {
            updates[`careerTransferOnline/${mode}/pairs/${k}`] = null;
          }
        }
        updates[`careerTransferOnline/${mode}/lastPruneAt`] = time;
        updates[`careerTransferOnline/${mode}/pruneCursor`] = keys.length === 100 ? keys.at(-1) : "";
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
  return {enter, act, sweep};
}
module.exports = {MODES, createService, questions, timing, totals, outcome, advance, view, roundToken,
  TRANSFER_MIX, TRANSFER_HINT_COST, TRANSFER_KNOWN_RANK, TRANSFER_CLUE_MS, TRANSFER_CLUE_COST,
  TRANSFER_DURATION_MS, TRANSFER_FINAL_MULTIPLIER, transferTier, transferClues, MYSTERY_MIX, MYSTERY_HINT_MS, hintClubs,
  FAKE_MIX, FAKE_FINAL_MULTIPLIER};
