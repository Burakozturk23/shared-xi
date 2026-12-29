"use strict";
const {economySnapshot, economyDiff} = require("./economy_diff");
const crypto = require("node:crypto");
const P = require("./pvp_engine");
const B = require("./boosts");
const H = require("./hints");
const {RewardError} = require("./rewarded_ads");
const {getPlayerSearchIndex, searchPlayers, countryKey, countryListTr, countrySearchTerms,
  localizeCriteria} = require("./support_helpers");
const catalog = {...P.catalog, version: P.catalog.version + "-grid-v1", criteria: {
  ...localizeCriteria(P.catalog.criteria),
  ...Object.fromEntries(Object.entries({GK: "Kaleci", DEF: "Defans", MID: "Orta Saha", ATT: "Forvet"})
      .map(([v, label]) =>
        ["position:" + v, {id: "position:" + v, type: "position", value: v, label}])),
}};
const MODES = ["solo_grid_classic", "solo_grid_reverse", "solo_grid_random",
  "bot_grid_classic", "bot_grid_reverse", "bot_grid_random"];
const fail = (code, message) => {
  throw new RewardError(code, message);
};
const bot = (r) => r.mode.startsWith("bot_");
const kind = (r) => r.mode.split("_").at(-1);
const pos = {GK: "Kaleci", DEF: "Defans", MID: "Orta saha", ATT: "Forvet"};
const lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
// Sessions started with rules 2: fair boards, a cost for wrong solo answers, a bot that
// blocks and misses by difficulty, and a random first mover against the bot.
// Rules 3: random pairs cross every placed criterion (no empty crossing), and the random bot
// misses, completes and blocks lines by difficulty like the classic one.
const RULES = 3;
const POPULAR_RANK = 3000;
const FAIR_MIN_ANSWERS = 3;
const WRONG_COST = {classic: 5, random: 5, reverse: 10};
const BOT_ACCURACY = {easy: .60, medium: .78, hard: .92};
const BOT_BLOCK = {easy: 0, medium: .5, hard: 1};
// Every criterion a player satisfies (teknik direktör included).
const keysOf = (p) => [...p.clubs.map((v) => "club:" + v), ...p.countryKeys.map((v) => "country:" + v),
  ...(p.coaches || []).map((v) => "coach:" + v), "position:" + p.position];
const criterionPlayers = new Map();
for (const p of Object.values(catalog.players)) {
  for (const id of keysOf(p)) {
    if (!criterionPlayers.has(id)) criterionPlayers.set(id, new Set());
    criterionPlayers.get(id).add(p.id);
  }
}
const reverseCriteriaIndex = Object.values(catalog.criteria)
    .filter((k) => ["club", "country", "position", "coach"].includes(k.type))
    .map((k) => {
      const normLabels = k.type === "country" ?
        [...new Set([P.norm(k.label), ...countrySearchTerms(k.id.slice(8))])] :
        [P.norm(k.label)];
      return {id: k.id, label: k.label, type: k.type, normLabels,
        canonical: k.type === "country" ? countryKey(k.id.slice(8)) : k.id,
        pop: criterionPlayers.get(k.id)?.size || 0};
    });
function matches(p, id) {
  return criterionPlayers.get(id)?.has(p.id) === true;
}
// Well-known players of each criterion, for picking fair rows quickly.
const popularCount = new Map([...criterionPlayers].map(([id, ids]) =>
  [id, [...ids].filter((p) => catalog.players[p].rank <= 3000).length]));
// Coaches that may appear on boards: 15+ players, 5+ of them well known (spec §4).
const COACHES = Object.values(catalog.criteria).filter((k) => k.type === "coach" &&
  criterionPlayers.get(k.id)?.size >= 15 && popularCount.get(k.id) >= 5).map((k) => k.id).sort();
// Coach criteria on one board (owner): ~25% none, ~60% one, ~15% two.
function coachTarget(seed) {
  const roll = parseInt(P.hash([seed, "coach"]).slice(0, 8), 16) / 0x100000000;
  return roll < 0.25 ? 0 : roll < 0.85 ? 1 : 2;
}
// For one row criterion: every criterion its players share, with the count and the well-known count.
const overlaps = new Map();
function overlap(row) {
  if (!overlaps.has(row)) {
    const m = new Map();
    for (const id of criterionPlayers.get(row) || []) {
      const p = catalog.players[id];
      for (const k of keysOf(p)) {
        const x = m.get(k) || {n: 0, popular: 0}; x.n++; if (p.rank <= POPULAR_RANK) x.popular++; m.set(k, x);
      }
    }
    overlaps.set(row, m);
  }
  return overlaps.get(row);
}
function intersection(a, b) {
  const left = criterionPlayers.get(a) || new Set(); const right = criterionPlayers.get(b) || new Set();
  return [...(left.size < right.size ? left : right)].filter((id) => (left.size < right.size ? right : left).has(id));
}
const byRank = (a, b) => catalog.players[a].rank - catalog.players[b].rank || a.localeCompare(b);
function perfect(answers) {
  const owners = new Map(); const witness = [];
  function assign(cell, visited) {
    for (const id of answers[cell]) {
      if (visited.has(id)) continue; visited.add(id);
      if (!owners.has(id) || assign(owners.get(id), visited)) {
        owners.set(id, cell); witness[cell] = id; return true;
      }
    }
    return false;
  }
  return answers.every((_, i) => assign(i, new Set())) ? witness : null;
}
// Three distinct items by hash; shuffling a 2000-club pool on every try is too slow.
function sample(list, key) {
  const picked = new Set();
  for (let j = 0; picked.size < 3 && j < 50; j++) {
    picked.add(list[parseInt(P.hash([key, j]).slice(0, 8), 16) % list.length]);
  }
  return [...picked];
}
// At most one position column, so one column is not hundreds of answers wide.
function fairColumns(ids) {
  const cols = [];
  for (const id of ids) {
    if (id.startsWith("position:") && cols.some((c) => c.startsWith("position:"))) continue;
    cols.push(id); if (cols.length === 3) break;
  }
  return cols;
}
function makePuzzle(r) {
  // A broad pool (no league filter) uses the best-known clubs, as online Grid.
  const clubs = r.pool.length ? r.pool : catalog.gridClubs || catalog.clubOptions;
  if (clubs.length < 3) fail("failed-precondition", "En az üç uygun kulüp gerekli.");
  const strict = r.rules >= 2;
  // Fair rows: clubs with at least six well-known players (when the pool has three of them).
  const known = clubs.filter((id) => popularCount.get(id) >= 6); const inPool = new Set(clubs);
  // Rows stay the player's clubs; coaches only ever go in columns, so no cell is coach x coach.
  const wanted = strict ? coachTarget(r.seed) : 0;
  for (let attempt = 0; attempt < (strict ? 120 : 60); attempt++) {
    // Rules 2: the first 60 tries look for a fair board (3+ answers per cell, one of them among
    // the 3000 best-known players, one position column at most); narrow pools fall back after.
    const fair = strict && attempt < 60;
    const floor = fair ? Math.max(FAIR_MIN_ANSWERS, r.minimumAnswers) : r.minimumAnswers;
    const fits = (row, id) => {
      const x = overlap(row).get(id); return !!x && x.n >= floor && (!fair || x.popular > 0);
    };
    // A coach board picks its coach first, then rows among the pool clubs that coach fits.
    const lead = fair && wanted && attempt < 40 ? COACHES[parseInt(P.hash([r.seed, "lead", attempt]).slice(0, 8), 16) %
      COACHES.length] : null;
    const base = known.length >= 3 ? known : clubs;
    const rows = !fair ? P.shuffle(clubs, r.seed + attempt).slice(0, 3) :
      lead ? sample(base.filter((id) => fits(id, lead)), r.seed + attempt) : sample(base, r.seed + attempt);
    if (lead && rows.length < 3) continue;
    // Same set as intersecting every criterion with the rows, from the rows' own players.
    const viable = [...overlap(rows[0]).keys()].filter((id) => {
      const k = catalog.criteria[id];
      return k && (["country", "position"].includes(k.type) || k.type === "club" && inPool.has(id) &&
        !rows.includes(id)) && rows.every((row) => fits(row, id));
    });
    if (rows.length < 3 || viable.length < 3) continue;
    const shuffled = P.shuffle(viable, r.seed + "cols" + attempt);
    const coaches = fair && wanted ? [...new Set([lead, ...P.shuffle(COACHES.filter((id) => id !== lead &&
        rows.every((row) => fits(row, id))), r.seed + "coach" + attempt)].filter(Boolean))].slice(0, wanted) : [];
    const cols = fair ? [...coaches, ...fairColumns(shuffled)].slice(0, 3) : shuffled.slice(0, 3);
    if (cols.length < 3) continue;
    const answers = rows.flatMap((row) => cols.map((col) => intersection(row, col)
        .sort((a, b) => catalog.players[a].rank - catalog.players[b].rank || a.localeCompare(b))));
    const witness = perfect(answers);
    if (witness) return {id: P.hash([rows, cols, witness]), rows, cols, answers, witness};
  }
  fail("failed-precondition", "Bu kulüp seçiminde çözülebilir tahta yok. Havuzu genişlet.");
}
// Club labels are short ("Galatasaray", "PSG"); "Galatasaray SK" or "FC Porto" still match.
const AFFIXES = new Set(["fc", "sk", "cf", "ac", "afc", "sc", "cd", "fk", "jk", "if", "bk", "club", "futbol",
  "kulubu", "spor", "as", "ssc", "sv", "vfb", "vfl", "rc", "ca", "se", "the"]);
function labelKey(value) {
  return String(value || "").split(/[^\p{L}\p{N}]+/u).map(P.norm).filter((w) => w && !AFFIXES.has(w)).join("");
}
function restored(raw) {
  const s = {sessions: {}, active: {}, records: {}, assistedRecords: {}, ...raw};
  for (const r of Object.values(s.sessions)) {
    r.cells ||= {}; r.axes ||= {}; r.used ||= {}; r.actions ||= {}; r.hints ||= {};
    r.rows ||= {}; r.cols ||= {}; r.pool ||= [];
  }
  return s;
}
function random(r, key) {
  return parseInt(P.hash([r.seed, r.revision, key]).slice(0, 8), 16) / 0x100000000;
}
function pick(r, a, key) {
  return a[Math.floor(random(r, key) * a.length)];
}
function open(r) {
  return Array.from({length: kind(r) === "reverse" ? 6 : 9}, (_, i) => i)
      .filter((i) => !(kind(r) === "reverse" ? r.axes[i] : r.cells[i]));
}
function pendingAnchor(r, target) {
  const i = Number(target);
  return kind(r) === "random" && r.pending && !r.pending.playerId &&
    [2, 4, 6].includes(i) && !r.cells?.[i] && !r.rows?.[i / 3 | 0] && !r.cols?.[i % 3];
}
function answers(r, target) {
  if (target === "pending" || pendingAnchor(r, target)) {
    return (r.pending?.answers || []).filter((id) => !r.used?.[id]);
  }
  const i = Number(target); if (!Number.isInteger(i) || i < 0 || i >= 9 || r.cells[i]) return [];
  if (kind(r) === "classic") return r.puzzle.answers[i].filter((id) => !r.used?.[id]);
  if (kind(r) !== "random" || !r.rows[i / 3 | 0] || !r.cols[i % 3]) return [];
  return intersection(r.rows[i / 3 | 0], r.cols[i % 3]).filter((id) => !r.used?.[id]).sort(byRank);
}
function axisIds(r, i) {
  return Array.from({length: 3}, (_, j) => r.puzzle.witness[i < 3 ? i * 3 + j : j * 3 + i - 3]);
}
function common(r, i) {
  const ps = axisIds(r, i).map((id) => catalog.players[id]);
  const found = Object.values(catalog.criteria).filter((k) => ["club", "country", "coach"].includes(k.type) &&
    ps.every((p) => matches(p, k.id)));
  if (ps.every((p) => p.position === ps[0].position)) {
    found.push({id: "position:" + ps[0].position,
      type: "position", label: pos[ps[0].position]});
  }
  return found;
}
// The shared criterion a typed reverse answer names (a coach also by surname: "Terim").
function answerCriterion(found, answer, rules) {
  return found.find((k) => P.norm(k.label) === P.norm(answer) || k.id === answer ||
    rules >= 2 && labelKey(k.label) && labelKey(k.label) === labelKey(answer) ||
    k.type === "country" && countryKey(k.id.slice(8)) === countryKey(answer) ||
    k.type === "coach" && P.norm(k.label.split(" ").at(-1)) === P.norm(answer));
}
function targetKey(r, target) {
  if (kind(r) === "reverse") {
    const i = Number(target);
    if (!Number.isInteger(i) || i < 0 || i >= 6 || r.axes[i]) fail("failed-precondition", "Bu eksen kapandı.");
    return "axis_" + i;
  }
  const isPending = target === "pending" || pendingAnchor(r, target);
  if (isPending && r.pending?.playerId) fail("failed-precondition", "Oyuncu zaten doğrulandı.");
  if (!answers(r, target).length) fail("failed-precondition", "Bu hedef için kullanılabilir bilgi yok.");
  return isPending ? "pair_" + r.pairNumber : "cell_" + Number(target);
}
function hint(r, target) {
  const key = targetKey(r, target);
  if (r.hints[key]) fail("failed-precondition", "Bu yardım zaten açıldı.");
  if (kind(r) === "reverse") {
    const k = pick(r, common(r, Number(target)), key);
    if (!k) fail("failed-precondition", "Doğrulanmış ortak kriter yok.");
    return {key, text: "Üçünü bağlayan geçerli kriter türlerinden biri: " +
      ({club: "Kulüp", country: "Milliyet", position: "Mevki", coach: "Teknik direktör"}[k.type]) +
        ". Diğer doğru ortak kriterler de kabul edilir."};
  }
  const ids = answers(r, target).sort((a, b) => catalog.players[a].rank - catalog.players[b].rank);
  const p = catalog.players[ids[0]];
  return {key, text: `Geçerli bir adayın milliyeti ${countryListTr(p.countries)}; ` +
      `mevki grubu ${pos[p.position]}.`};
}
// İpucu v2 menus (hints/grid.js).
const adapter = H.register(require("./hints/grid").make({catalog, kind, answers, common, axisIds, matches,
  targetKey}));
function usable(r, scope) {
  if (!r || r.finished || r.version !== catalog.version) return false;
  try {
    return hint(r, scope.target).key === scope.targetKey;
  } catch (_) {
    return false;
  }
}
// The reverse axes accept every shared club, country or position; shown after the game.
function accepted(r) {
  return Array.from({length: 6}, (_, i) => common(r, i).map((k) => k.label));
}
// Best-known unused answer of each empty cell, shown after the game.
function solutions(r) {
  return Object.fromEntries(Array.from({length: 9}, (_, i) => i).filter((i) => !r.cells[i])
      .map((i) => [i, answers(r, i).sort((a, b) => catalog.players[a].rank - catalog.players[b].rank)[0]])
      .filter(([, id]) => id).map(([i, id]) => [i, P.player(catalog, id)]));
}
// Wrong solo answers cost points in rules 2 sessions (never below 0).
function wrongAnswer(r) {
  if (bot(r) || r.rules < 2) return "";
  r.wrong = (r.wrong || 0) + 1; const cost = Math.min(r.userScore, WRONG_COST[kind(r)]);
  r.userScore -= cost; return cost ? ` −${cost} puan.` : "";
}
function finish(r, reason, time) {
  if (r.finished) return;
  r.finished = true; r.reason = reason; r.finishedAt = time; r.turn = "done";
  r.completed = reason === "completed"; r.masteryEligible = false; r.leaderboardEligible = false;
  r.winner = r.lineWinner || (r.userScore > r.botScore ? 1 : r.userScore < r.botScore ? 2 : 0);
}
function check(r, time) {
  if (bot(r) && kind(r) !== "reverse") {
    for (const owner of [1, 2]) {
      if (lines.some((l) => l.every((i) => r.cells[i]?.owner === owner))) {
        r.lineWinner = owner; finish(r, "completed", time); return;
      }
    }
  }
  if (!open(r).length) finish(r, "completed", time);
  else if (stuck(r)) {
    // Nobody can move any more: end the game on the score instead of leaving it open forever.
    r.feedback = "Tahtada oynanabilir hamle kalmadı; sonuç puana göre belirlendi.";
    finish(r, "completed", time);
  }
}
// No legal move is left for either side: every open cell is out of unused answers and, on a
// random board, no further pair can be drawn and placed.
function stuck(r) {
  if (kind(r) === "reverse" || open(r).some((i) => answers(r, i).length)) return false;
  if (kind(r) !== "random" || r.roundsUsed >= 3 || ![2, 4, 6].some((i) => !r.cells[i])) return true;
  if (r.pending?.playerId || r.pending && answers(r, "pending").length) return false;
  try {
    makePair({...structuredClone(r), pending: null}); return false;
  } catch (e) {
    if (!(e instanceof RewardError)) throw e; return true;
  }
}
function claim(r, i, id, owner, time) {
  const p = catalog.players[id]; let bonus = p.rank > 4500 ? 30 : p.rank > 2500 ? 15 : p.rank > 1000 ? 5 : 0;
  if (kind(r) === "random") {
    // Pair-relative rarity uses the complete canonical answer pool, not the question filter.
    const all = intersection(r.rows[i / 3 | 0], r.cols[i % 3]).sort(byRank);
    const pct = (all.indexOf(id) + 1) / all.length;
    bonus = pct > .75 ? 30 : pct > .5 ? 15 : pct > .25 ? 5 : 0;
  }
  r.cells[i] = {playerId: id, owner, bonus}; r.used[id] = true;
  if (owner === 1) r.userScore += bot(r) ? 1 : 20 + bonus; else r.botScore++;
  check(r, time);
}
function makePair(r) {
  if (r.roundsUsed >= 3 || r.pending) fail("failed-precondition", "Önce bekleyen çifti tamamla.");
  const used = new Set([...Object.values(r.rows), ...Object.values(r.cols)]);
  const pool = new Set(r.pool);
  const all = P.shuffle(pool.size ? [...pool] : catalog.gridClubs || catalog.clubOptions, r.seed + r.pairNumber)
      .filter((id) => !used.has(id));
  const pairs = []; const fair = r.rules >= 2;
  const floor = fair ? Math.max(FAIR_MIN_ANSWERS, r.minimumAnswers) : r.minimumAnswers;
  // Rules 3: each criterion of a new pair shares an unused player with every placed criterion, so
  // whichever free anchor and orientation is chosen, every crossing of the board has an answer.
  // Pools too narrow for that fall back to the rules 2 draw.
  const crossesAll = (id) => [...used].every((e) => intersection(id, e).some((p) => !r.used[p]));
  const tiers = r.rules >= 3 && used.size ? [all.filter(crossesAll), all] : [all];
  for (const clubs of tiers) {
    // At most one coach pair per board (so never coach x coach); ~35% of draws while none is placed.
    if (fair && ![...used].some((id) => id.startsWith("coach:")) && random(r, "coach" + r.pairNumber) < 0.35) {
      const coaches = P.shuffle(COACHES, r.seed + "coach" + r.pairNumber)
          .filter((id) => clubs === all || crossesAll(id)).slice(0, 6);
      for (const coach of coaches) {
        for (const club of clubs) {
          const ids = intersection(coach, club); const free = ids.filter((id) => !r.used[id]);
          if (free.length >= floor && free.some((id) => catalog.players[id].rank <= POPULAR_RANK)) {
            pairs.push({criteria: [coach, club], answers: ids});
          }
        }
        if (pairs.length) break;
      }
    }
    // Rules 2: 3+ unused answers with a well-known one, gathered from the first three clubs that
    // have pairs (not only the first), so one club does not decide every pair.
    for (let i = 0, from = 0; !pairs.length && i < clubs.length && from < (fair ? 3 : 1); i++) {
      const before = pairs.length;
      for (let j = i + 1; j < clubs.length; j++) {
        const ids = intersection(clubs[i], clubs[j]); const free = ids.filter((id) => !r.used[id]);
        if (free.length >= floor && (!fair || free.some((id) => catalog.players[id].rank <= POPULAR_RANK))) {
          pairs.push({criteria: [clubs[i], clubs[j]], answers: ids});
        }
      }
      if (pairs.length > before) from++;
    }
    if (pairs.length) break;
  }
  const clubs = all;
  if (!pairs.length && fair) {
    // A narrow pool keeps the old floor rather than running out of pairs.
    for (let i = 0; i < clubs.length && !pairs.length; i++) {
      for (let j = i + 1; j < clubs.length; j++) {
        const ids = intersection(clubs[i], clubs[j]);
        if (ids.filter((id) => !r.used[id]).length >= r.minimumAnswers) {
          pairs.push({criteria: [clubs[i], clubs[j]], answers: ids});
        }
      }
    }
  }
  if (!pairs.length) {
    fail(
        "failed-precondition", "Bu havuzda yeni çift yok. Kesişimleri doldurabilir veya bitirebilirsin.");
  }
  r.pending = structuredClone(pick(r, pairs, "pair" + r.pairNumber)); r.pairNumber++;
}
function place(r, i, swap, owner, time) {
  if (![2, 4, 6].includes(i) || r.cells[i] || !r.pending?.playerId || r.rows[i / 3 | 0] || r.cols[i % 3]) {
    fail("failed-precondition", "Uygun bir boş çapa seç.");
  }
  const pair = r.pending; r.rows[i / 3 | 0] = pair.criteria[swap ? 1 : 0];
  r.cols[i % 3] = pair.criteria[swap ? 0 : 1]; r.roundsUsed++; r.pending = null;
  claim(r, i, pair.playerId, owner, time);
}
function schedule(r, time) {
  if (!bot(r) || r.finished) return;
  r.turn = "bot";
  const range = kind(r) === "classic" ? {easy: [900, 1500], medium: [700, 1200], hard: [500, 900]}[r.difficulty] :
    kind(r) === "reverse" ? [1050, 2049] : [1150, 2049];
  r.botAt = time + range[0] + Math.floor(random(r, "delay") * (range[1] - range[0] + 1));
}
// Cells that complete a line of `owner`.
function completing(r, cells, owner) {
  return cells.filter((i) => lines.some((l) => l.includes(i) &&
    l.filter((j) => j !== i).every((j) => r.cells[j]?.owner === owner)));
}
function claimAnchor(r, targetAnchors, time) {
  try {
    if (r.pending && !answers(r, "pending").length) r.pending = null;
    if (!r.pending) makePair(r);
    const pid = pick(r, answers(r, "pending"), "pending");
    if (!pid) {
      r.pending = null;
      return false;
    }
    r.pending.playerId = pid;
    const a = pick(r, targetAnchors, "anchor");
    place(r, a, random(r, "swap") > .5, 2, time);
    r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
    return true;
  } catch (e) {
    if (!(e instanceof RewardError)) throw e;
    r.pending = null;
    return false;
  }
}
function botMove(r, time) {
  if (r.turn !== "bot" || r.botAt > time || r.finished) return;
  r.turn = "user"; r.botNote = null;
  const hit = random(r, "accuracy") <= BOT_ACCURACY[r.difficulty];
  if (kind(r) === "reverse") {
    const i = pick(r, open(r), "axis"); const k = common(r, i)[0];
    // Rules 2: the reverse bot misses by difficulty like the classic one.
    if (k && (r.rules < 2 || hit)) {
      r.axes[i] = {owner: 2, criterionId: k.id, label: k.label}; r.botScore++;
      r.botNote = `Bot çözdü: ${i < 3 ? "Satır" : "Sütun"} ${i % 3 + 1} · ${k.label}`;
    } else if (k) r.botNote = `Bot ${i < 3 ? "satır" : "sütun"} ${i % 3 + 1} için yanlış kriter söyledi.`;
  } else if (kind(r) === "classic") {
    if (hit) {
      const i = aim(r, open(r).filter((i) => answers(r, i).length), "cell");
      if (i !== undefined) {
        const pid = pick(r, answers(r, i), "player");
        claim(r, i, pid, 2, time);
        r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
      } else if (r.rules >= 3) r.botNote = "Bot doldurabileceği kutu bulamadı; pas geçti.";
    } else if (r.rules >= 2) r.botNote = "Bot bu turda doğru oyuncuyu bulamadı.";
  } else if (r.rules >= 3 && !hit) {
    r.botNote = "Bot bu turda doğru oyuncuyu bulamadı.";
  } else if (r.rules >= 3) {
    const cells = open(r).filter((i) => answers(r, i).length);
    const anchors = r.roundsUsed < 3 ?
      [2, 4, 6].filter((i) => !r.cells[i] && !r.rows[i / 3 | 0] && !r.cols[i % 3]) : [];
    const winAnchors = completing(r, anchors, 2);
    const winCells = completing(r, cells, 2);
    const block = random(r, "block") < BOT_BLOCK[r.difficulty];
    const blockAnchors = block ? completing(r, anchors, 1) : [];
    const blockCells = block ? completing(r, cells, 1) : [];
    let moved = false;
    if (winAnchors.length) moved = claimAnchor(r, winAnchors, time);
    if (!moved && winCells.length) {
      const i = pick(r, winCells, "cell");
      const pid = pick(r, answers(r, i), "player");
      claim(r, i, pid, 2, time);
      r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
      moved = true;
    }
    if (!moved && blockAnchors.length) moved = claimAnchor(r, blockAnchors, time);
    if (!moved && blockCells.length) {
      const i = pick(r, blockCells, "cell");
      const pid = pick(r, answers(r, i), "player");
      claim(r, i, pid, 2, time);
      r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
      moved = true;
    }
    if (!moved && cells.length) {
      const i = pick(r, cells, "cell");
      const pid = pick(r, answers(r, i), "player");
      claim(r, i, pid, 2, time);
      r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
      moved = true;
    }
    if (!moved && anchors.length) {
      moved = claimAnchor(r, anchors, time);
      if (!moved) r.botNote = "Bot yeni kulüp çifti kuramadı; pas geçti.";
    } else if (!moved) r.botNote = "Bot doldurabileceği kutu bulamadı; pas geçti.";
  } else {
    const cells = open(r).filter((i) => answers(r, i).length);
    const i = cells[0];
    if (i !== undefined) {
      const pid = pick(r, answers(r, i), "player");
      claim(r, i, pid, 2, time);
      r.botNote = `Bot oynadı: ${catalog.players[pid].name}`;
    } else if (r.roundsUsed < 3) {
      const anchors = [2, 4, 6].filter((a) => !r.cells[a]);
      claimAnchor(r, anchors, time);
    }
  }
  r.revision++; check(r, time);
}
// The bot's target: complete its own line, else block a user line (rules 2+: hard always,
// medium half the time, easy never), else any of `cells`.
function aim(r, cells, key) {
  const winning = completing(r, cells, 2);
  const blocking = r.rules >= 2 && random(r, "block") < BOT_BLOCK[r.difficulty] ? completing(r, cells, 1) : [];
  return pick(r, winning.length ? winning : blocking.length ? blocking : cells, key);
}
function reconcile(s, e, time) {
  for (const [id, r] of Object.entries(s.sessions)) {
    if (r.version !== catalog.version) finish(r, "catalog_changed", time);
    if (r.expiresAt <= time) finish(r, "expired", time);
    if (r.version === catalog.version) botMove(r, time);
    B.recoverUnused(e, r, time, (_, scope) => usable(r, scope));
    H.recoverUnused(e, r, time);
    if (r.finished && !r.recorded) {
      r.recorded = true;
      if (r.completed) {
        const records = r.assisted ? s.assistedRecords : s.records;
        const key = r.mode + ":" + r.difficulty; const old = records[key] || {};
        records[key] = {best: Math.max(old.best || 0, r.userScore), completed: (old.completed || 0) + 1,
          wins: (old.wins || 0) + (bot(r) && r.winner === 1 ? 1 : 0)};
      }
    }
    if (s.active[r.mode] !== id && r.finished && r.createdAt < time - 2 * 86400000 && !r.adCredits && !H.pending(r)) {
      delete s.sessions[id];
    }
  }
  const doneGrid = Object.values(s.sessions).filter((x) => x && x.finished && s.active[x.mode] !== x.id)
      .sort((a, b) => (b.finishedAt || b.createdAt || 0) - (a.finishedAt || a.createdAt || 0));
  for (const x of doneGrid.slice(10)) if (!x.adCredits && !H.pending(x)) delete s.sessions[x.id];
}
function view(r) {
  if (!r) return null;
  const reverse = kind(r) === "reverse"; const criterion = (id) => id ? catalog.criteria[id] : null;
  return {id: r.id, mode: r.mode, version: r.version, revision: r.revision, difficulty: r.difficulty,
    turn: r.turn, botAt: r.botAt || null, finished: r.finished, completed: !!r.completed, reason: r.reason || null,
    rows: reverse && !r.finished ? [] : Array.from({length: 3}, (_, i) => criterion(r.rows[i])),
    cols: reverse && !r.finished ? [] : Array.from({length: 3}, (_, i) => criterion(r.cols[i])),
    witnesses: reverse ? r.puzzle.witness.map((id) => P.player(catalog, id)) : [],
    cells: Object.fromEntries(Object.entries(r.cells).map(([i, x]) =>
      [i, {...x, player: P.player(catalog, x.playerId)}])),
    axes: r.axes, pending: r.pending ? {criteria: r.pending.criteria.map(criterion),
      player: r.pending.playerId ? P.player(catalog, r.pending.playerId) : null} : null,
    roundsUsed: r.roundsUsed, pairNumber: r.pairNumber, userScore: r.userScore, botScore: r.botScore,
    rules: r.rules || 1, wrong: r.wrong || 0, wrongCost: !bot(r) && r.rules >= 2 ? WRONG_COST[kind(r)] : 0,
    botNote: r.botNote || null, botFirst: !!r.botFirst,
    ...r.finished ? reverse ? {accepted: accepted(r)} : {solutions: solutions(r)} : {},
    winner: r.winner ?? null, feedback: r.feedback || null, hints: r.hints, support: B.view(r),
    hintMenu: H.view(r, adapter),
    assisted: r.assisted, adGranted: r.adGranted,
    masteryEligible: false, leaderboardEligible: false, rewardCoins: 0, rewardXp: 0};
}
function createService({db, normalize, project, isLinked, searchLinked = isLinked, now = Date.now}) {
  const mode = (input) => {
    if (!MODES.includes(input.mode)) fail("invalid-argument", "Geçersiz Grid modu."); return input.mode;
  };
  const read = async (uid) => restored((await db.ref("economyState/" + uid + "/gridSupport").get()).val());
  const econKey = (e) => JSON.stringify([e.balances, e.claims, e.purchases, e.inventory, e.storeUses]);
  async function change(uid, fn, forceProject = false) {
    const ref = db.ref("economyState/" + uid); const base = (await ref.get()).val();
    let econChanged = false; let beforeEcon = null;
    const tx = await ref.transaction((raw) => {
      const e = normalize(structuredClone(raw ?? base));
      beforeEcon = economySnapshot(e);
      const beforeEconKey = forceProject ? "" : econKey(e);
      const s = restored(e.gridSupport);
      reconcile(s, e, now()); fn(s, e); reconcile(s, e, now()); e.gridSupport = s;
      if (!forceProject) econChanged = econKey(e) !== beforeEconKey;
      return e;
    });
    if (!tx.committed) fail("aborted", "Oyunu yenile.");
    const latest = normalize(tx.snapshot.val());
    if (forceProject || econChanged) await project(db, uid, latest, economyDiff(beforeEcon, latest));
    return restored(latest.gridSupport);
  }
  const response = (s, m, enabled) => ({legacy: !enabled && !s.active[m], availability: enabled,
    session: view(s.sessions[s.active[m]]), records: s.records, assistedRecords: s.assistedRecords,
    version: catalog.version, serverNow: now(),
    selectionClubIds: Object.values(catalog.criteria).filter((k) => k.type === "club").map((k) => k.id)});
  async function status(uid, input) {
    const m = mode(input); const policy = await B.policyFor(db, uid, await isLinked(uid));
    const before = await read(uid); const s = before.active[m] ? await change(uid, () => {}) : before;
    return response(s, m, policy?.readyModes?.[m] === true);
  }
  async function search(uid, input) {
    const m = mode(input); const s = await read(uid); const r = s.sessions[s.active[m]];
    if (!await searchLinked(uid) || !r || r.finished || r.id !== input.sessionId || r.expiresAt <= now()) {
      fail("failed-precondition", "Aktif Grid bulunamadı.");
    }
    if (typeof input.query !== "string" || input.query.length > 80) fail("invalid-argument", "Arama geçersiz.");
    const q = P.norm(input.query); if (q.length < 2) return {players: []};
    if (kind(r) === "reverse") {
      // Reverse: clubs, countries (Turkish & English) and positions whose name matches the query.
      const hits = [];
      for (const k of reverseCriteriaIndex) {
        let bestTier = 99;
        let bestIdx = 9999;
        for (const n of k.normLabels) {
          if (n === q) {
            bestTier = 0; bestIdx = 0; break;
          }
          if (n.startsWith(q)) {
            if (bestTier > 1) {
              bestTier = 1; bestIdx = 0;
            }
          } else {
            const idx = n.indexOf(q);
            if (idx !== -1 && (bestTier > 2 || bestTier === 2 && idx < bestIdx)) {
              bestTier = 2; bestIdx = idx;
            }
          }
        }
        if (bestTier < 99) hits.push({k, tier: bestTier, idx: bestIdx});
      }
      hits.sort((a, b) => a.tier - b.tier || a.idx - b.idx || b.k.pop - a.k.pop ||
        a.k.label.length - b.k.label.length);
      const seen = new Set();
      const criteria = [];
      for (const {k} of hits) {
        if (seen.has(k.canonical)) continue;
        seen.add(k.canonical);
        criteria.push({id: k.id, label: k.label, type: k.type});
        if (criteria.length >= 12) break;
      }
      return {players: [], criteria};
    }
    // Search is deliberately independent of the selected cell: it is not a free answer oracle.
    return {players: searchPlayers(getPlayerSearchIndex(catalog.players), input.query, r.used || {}, 20)};
  }
  async function act(uid, input) {
    const m = mode(input);
    if (!await isLinked(uid)) fail("permission-denied", "Hesabını bağla.");
    if (!/^[a-f0-9]{32}$/.test(input.requestId || "")) fail("invalid-argument", "İşlem kimliği geçersiz.");
    const policy = await B.policyFor(db, uid, true); const seed = crypto.randomBytes(32).toString("hex");
    const fp = P.hash([m, input.action, input.sessionId, input.version, input.revision, input.target,
      input.playerId, input.answer, input.swap, input.difficulty, input.clubIds, input.minimumAnswers,
      ...B.paymentFingerprint(input), input.itemId]);
    const s = await change(uid, (s, e) => {
      if (input.action === "start") {
        const id = "grid_" + input.requestId;
        if (s.sessions[id]) {
          if (s.sessions[id].startFingerprint !== fp) fail("invalid-argument", "İstek değiştirilemez."); return;
        }
        if (policy?.readyModes?.[m] !== true || input.version !== catalog.version) {
          fail("failed-precondition", "Yeni Grid oturumu şu anda kapalı veya katalog değişti.");
        }
        if (s.sessions[s.active[m]] && !s.sessions[s.active[m]].finished) {
          fail("failed-precondition", "Önce açık oyunu bitir.");
        }
        const difficulty = input.difficulty || "medium";
        if (!["easy", "medium", "hard"].includes(difficulty)) fail("invalid-argument", "Zorluk geçersiz.");
        const pool = input.clubIds || [];
        if (!Array.isArray(pool) || pool.length > 2000 || pool.some((id) => !catalog.criteria[id] ||
            catalog.criteria[id].type !== "club")) fail("invalid-argument", "Kulüp havuzu geçersiz.");
        const r = {id, mode: m, version: catalog.version, revision: 0, seed, difficulty, pool,
          minimumAnswers: input.minimumAnswers === 1 ? 1 : 2, startFingerprint: fp,
          createdAt: now(), expiresAt: now() + 86400000, turn: "user", finished: false,
          cells: {}, axes: {}, used: {}, rows: {}, cols: {}, actions: {}, hints: {}, roundsUsed: 0,
          pairNumber: 0, userScore: 0, botScore: 0, adCredits: 0, adGranted: 0, rules: RULES, wrong: 0};
        if (kind(r) !== "random") {
          r.puzzle = makePuzzle(r);
          r.rows = {...r.puzzle.rows}; r.cols = {...r.puzzle.cols};
        }
        // Against the bot the first move goes to either side (including random Grid).
        if (bot(r) && random(r, "first") < .5) {
          r.botFirst = true; schedule(r, now());
        }
        H.pinAny(r, policy, e, now()); s.sessions[id] = r; s.active[m] = id; return;
      }
      const r = s.sessions[input.sessionId];
      if (!r || r.mode !== m || r.version !== input.version) fail("failed-precondition", "Grid oturumu değişti.");
      if (r.actions[input.requestId]) {
        if (r.actions[input.requestId] !== fp) fail("invalid-argument", "İstek değiştirilemez."); return;
      }
      if (r.finished || r.version !== catalog.version || r.revision !== input.revision) {
        fail("failed-precondition", "Oyun güncellendi. Yenile.");
      }
      if (input.action === "finish") finish(r, "partial", now());
      else {
        if (r.turn !== "user") fail("failed-precondition", "Sıra botta.");
        if (input.action === "hint" && H.active(r)) {
          H.use(e, r, adapter, input, now(), {target: input.target});
        } else if (input.action === "hint") {
          const info = hint(r, input.target);
          if (input.paymentSource === "ad" && r.adScopes?.boost_basic?.targetKey !== info.key) {
            fail("failed-precondition", "Reklam hakkı başka Grid hedefine ait.");
          }
          B.consume(e, r, input, "boost_basic", info.key, {text: info.text}, now()); r.hints[info.key] = info.text;
        } else if (input.action === "generate" && kind(r) === "random") makePair(r);
        else if (input.action === "cancel" && kind(r) === "random") r.pending = null;
        else if (input.action === "place" && kind(r) === "random") {
          place(r, Number(input.target), input.swap === true, 1, now()); schedule(r, now());
        } else if (input.action === "guess") {
          if (kind(r) === "reverse") {
            const i = Number(input.target); targetKey(r, i);
            if (typeof input.answer !== "string" || input.answer.length > 100 || !input.answer.trim()) {
              fail("invalid-argument", "Bir kriter yaz.");
            }
            const k = answerCriterion(common(r, i), input.answer, r.rules);
            if (k) {
              r.axes[i] = {owner: 1, criterionId: k.id, label: k.label}; r.userScore += bot(r) ? 1 : 40;
            }
            r.feedback = k ? "Doğru." : "Bu kriter üç oyuncunun tamamına uymuyor." + wrongAnswer(r);
            check(r, now()); schedule(r, now());
          } else {
            const i = input.target === "pending" ? "pending" : Number(input.target);
            const anchorGuess = pendingAnchor(r, i);
            if (i === "pending" ? !r.pending || !!r.pending.playerId :
                !anchorGuess && (!Number.isInteger(i) || i < 0 || i >= 9 ||
                  r.cells[i] || !r.rows[i / 3 | 0] || !r.cols[i % 3])) {
              fail("failed-precondition", "Geçersiz hedef.");
            }
            if (!catalog.players[input.playerId] || r.used[input.playerId]) {
              fail("invalid-argument", "Oyuncu kullanılamaz.");
            }
            const ok = answers(r, anchorGuess ? "pending" : i).includes(input.playerId);
            r.feedback = ok ? "Doğru." : "Oyuncu iki kritere uymuyor." + wrongAnswer(r);
            if (ok && i === "pending") r.pending.playerId = input.playerId;
            else if (ok && anchorGuess) {
              r.pending.playerId = input.playerId;
              place(r, i, input.swap === true, 1, now());
              schedule(r, now());
            } else {
              if (ok) claim(r, i, input.playerId, 1, now());
              if (!ok && bot(r)) r.pending = null;
              schedule(r, now());
            }
          }
        } else fail("invalid-argument", "İşlem geçersiz.");
        // A move can leave nothing playable (also on solo boards, where no bot turn follows).
        check(r, now());
      }
      r.actions[input.requestId] = fp; r.revision++;
    }, input.action === "hint");
    return response(s, m, policy?.readyModes?.[m] === true);
  }
  async function prepareHint(uid, placement, input) {
    if (!await isLinked(uid) || placement !== "grid_support_hint") fail("permission-denied", "Hesap gerekli.");
    const s = await read(uid); const r = s.sessions[input.sessionId];
    if (H.active(r)) {
      if (r.finished || r.turn !== "user" || r.expiresAt <= now() || r.version !== catalog.version) {
        fail("failed-precondition", "Grid yardımı şu anda kullanılamaz.");
      }
      return H.adBenefit(r, input.itemId, {amount: 0, claimKey: `grid_hint_${r.id}_${input.itemId}_${r.adGranted || 0}`,
        context: {sessionId: r.id}});
    }
    if (!B.paid(r) || r.finished || r.turn !== "user" || r.expiresAt <= now() || r.version !== catalog.version ||
        input.boostId !== "boost_basic") fail("failed-precondition", "Grid yardımı şu anda kullanılamaz.");
    if (r.adProducts?.boost_basic > 0) {
      fail("failed-precondition", "Önce bekleyen reklam hakkını kullan veya ilgili hedefi tamamla.");
    }
    const info = hint(r, input.target);
    return B.adBenefit(r, {amount: 0, claimKey: "grid_hint_" + r.id + "_" + info.key,
      context: {sessionId: r.id, target: input.target, targetKey: info.key}}, "boost_basic");
  }
  async function settleHint(uid, receipt) {
    await change(uid, (s, e) => {
      const r = s.sessions[receipt.context?.sessionId];
      if (receipt.context?.hintPolicyVersion === H.VERSION) {
        if (!H.recoverAd(e, r, receipt, now(), !!r && H.active(r) && !r.finished)) H.grantAd(r, receipt);
        return;
      }
      if (!B.recoverAd(e, r, receipt, now(), "boost_basic", usable(r, receipt.context))) B.grantAd(r, receipt);
    }, true);
  }
  return {status, search, act, prepareHint, settleHint};
}
module.exports = {createService, MODES, catalog, hint, common, answers, view, makePuzzle, perfect, labelKey, botMove,
  makePair, answerCriterion, countryKey, COACHES, stuck,
  RULES, POPULAR_RANK, WRONG_COST, BOT_ACCURACY, BOT_BLOCK};
