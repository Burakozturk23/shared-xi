"use strict";
const {economySnapshot, economyDiff} = require("./economy_diff");
const crypto = require("node:crypto");
const P = require("./pvp_engine");
const B = require("./boosts");
const H = require("./hints");
const {RewardError} = require("./rewarded_ads");
const {getPlayerSearchIndex, searchPlayers, countryListTr, localizeCriteria} = require("./support_helpers");
// Four remaining Botla Oyna modes. Each keeps its legacy rules (Loto clocks and
// +10 scoring, Team Race three round wins, Çinko connected cells with -1 wrong
// and 0 pass, Random Five free edits and five rounds) while the board, answers,
// bot moves and paid support live in one account-owned session.
const catalog = {...P.catalog, criteria: localizeCriteria(P.catalog.criteria)};
const VERSION = catalog.version + "-bot-v1";
const MODES = ["bot_loto", "bot_team_race", "bot_cinko", "bot_random_five"];
const fail = (code, message) => {
  throw new RewardError(code, message);
};
const kind = (r) => r.mode.slice(4);
const realtime = (r) => ["loto", "team_race"].includes(kind(r));
const pos = {GK: "Kaleci", DEF: "Defans", MID: "Orta saha", ATT: "Forvet"};
const POPULAR_CLUBS = [11, 631, 31, 281, 985, 148, 762, 405, 29, 379, 1003, 180, 131, 418, 13, 368, 681, 1049,
  1050, 621, 150, 5, 46, 506, 6195, 12, 398, 430, 800, 27, 16, 15, 23826, 24, 18, 583, 1041, 244, 162, 1082, 141,
  36, 114, 449, 610, 720, 294, 336, 465, 124, 383].map((id) => "club:" + id).filter((id) => catalog.criteria[id]);
const POPULAR_LEAGUES = ["Premier League", "LaLiga", "Serie A", "Bundesliga", "Ligue 1", "Süper Lig", "Eredivisie",
  "Liga Portugal", "Scottish Premiership", "Jupiler Pro League"].map((label) =>
  Object.values(catalog.criteria).find((k) => k.type === "league" && k.value === label.toLowerCase())?.id)
    .filter(Boolean);
const POPULAR_COUNTRIES = ["Brazil", "Argentina", "France", "Germany", "Spain", "England", "Italy", "Portugal",
  "Netherlands", "Belgium", "Croatia", "Uruguay", "Colombia", "Turkey", "Poland", "Denmark", "Sweden",
  "Switzerland", "Serbia", "Morocco", "Senegal", "Nigeria", "Mexico", "Japan", "Wales", "Scotland"]
    .map((name) => "country:" + P.norm(name)).filter((id) => catalog.criteria[id]);
let index = null;
// Inverse criterion index with exactly the pvp_engine matching semantics.
function answers(id) {
  if (!index) {
    index = new Map(); const leagues = {};
    for (const k of Object.values(catalog.criteria)) if (k.type === "league") leagues[k.value] = k.id;
    for (const p of Object.values(catalog.players)) {
      for (const key of [...p.clubs.map((v) => "club:" + v), ...p.countryKeys.map((v) => "country:" + v),
        ...p.leagues.map((v) => leagues[v]).filter(Boolean)]) {
        if (!index.has(key)) index.set(key, new Set());
        index.get(key).add(p.id);
      }
    }
  }
  return index.get(id) || new Set();
}
const matches = (id, criterion) => answers(criterion).has(id);
const byRank = (a, b) => catalog.players[a].rank - catalog.players[b].rank || a.localeCompare(b);
// P.shuffle hashes inside the comparator; large pools hash each item once.
const shuffled = (a, key) => a.map((x) => [P.hash(key + JSON.stringify(x)), x])
    .sort((x, y) => x[0].localeCompare(y[0])).map((x) => x[1]);
function random(r, key) {
  return parseInt(P.hash([r.seed, key]).slice(0, 8), 16) / 0x100000000;
}
function pick(r, a, key) {
  return a[Math.floor(random(r, key) * a.length)];
}
function between(r, [low, high], key) {
  return low + Math.floor(random(r, key) * (high - low + 1));
}
const name = (id) => ({id, name: catalog.players[id].name});
function describe(id) {
  const p = catalog.players[id];
  return `milliyeti ${countryListTr(p.countries)}; mevki grubu ${pos[p.position]}`;
}
function restored(raw) {
  const s = {sessions: {}, active: {}, records: {}, assistedRecords: {}, ...raw};
  for (const r of Object.values(s.sessions)) {
    r.actions ||= {}; r.hints ||= {}; r.used ||= {}; r.human ||= {}; r.bot ||= {}; r.skips ||= {};
    if (r.fiveRules) r.botUsed ||= {};
    r.owners ||= {}; r.opponents ||= [];
    // RTDB drops empty objects; five history slots must stay addressable.
    if (r.rounds) r.history = Array.from({length: r.round + 1}, (_, i) => r.history?.[i] || {});
    if (r.race) r.race.found ||= {};
  }
  return s;
}
function finish(r, reason, time) {
  if (r.finished) return;
  r.finished = true; r.reason = reason; r.finishedAt = time; r.turn = "done"; r.completed = reason === "completed";
  r.masteryEligible = false; r.leaderboardEligible = false;
  r.winner = r.userScore > r.botScore ? 1 : r.userScore < r.botScore ? 2 : 0;
}

// ---- Football Loto: same 16 players, separate boards, per-player clock.
const LOTO_SECONDS = {easy: 20, medium: 15, hard: 12};
// Pauses per Loto match (leaving the app uses one too): a pause stops the clock, so an
// unlimited supply would be unlimited thinking time for a player already shown.
const LOTO_PAUSES = 2;
// The bot thinks at a human pace (a full board takes it about 2–4 minutes).
const LOTO_BOT = {easy: [[9000, 15000], .35], medium: [[7000, 12000], .55], hard: [[5000, 9000], .75]};
const lotoTiers = (() => {
  // Boards carry their tier (how known the 16 players are); older catalogs fall
  // back to thirds by average player rank.
  if (catalog.loto.every((b) => b.tier)) {
    return Object.fromEntries(["easy", "medium", "hard"].map((t) => [t, catalog.loto.filter((b) => b.tier === t)]));
  }
  const boards = catalog.loto.map((b) => ({...b, avg: b.players.reduce((n, id) => n + catalog.players[id].rank, 0)}))
      .sort((a, b) => a.avg - b.avg || a.id.localeCompare(b.id));
  const third = Math.ceil(boards.length / 3);
  return {easy: boards.slice(0, third), medium: boards.slice(third, 2 * third), hard: boards.slice(2 * third)};
})();
const lotoValid = (r, id, cell) => matches(id, r.board.criteria[cell]);
function lotoStart(r, time) {
  const board = pick(r, lotoTiers[r.difficulty], "board");
  r.board = {id: board.id, criteria: board.criteria, queue: shuffled(board.players, r.seed + "queue")};
  r.humanIndex = 0; r.botIndex = 0;
  r.deadline = time + 1500 + LOTO_SECONDS[r.difficulty] * 1000;
  r.botAt = time + 1500 + between(r, LOTO_BOT[r.difficulty][0], "bot0");
}
function lotoAdvance(r, cell, reason, time) {
  const id = r.board.queue[r.humanIndex];
  if (cell === null) {
    r.skips[id] = reason;
    r.feedback = reason === "timeout" ? "Süre doldu. Sıradaki oyuncu geldi." : "Pas geçildi.";
  } else {
    r.human[cell] = id; r.feedback = catalog.players[id].name + " yerleştirildi.";
  }
  r.humanIndex++;
}
function lotoBotMove(r) {
  const id = r.board.queue[r.botIndex];
  const empty = Array.from({length: 16}, (_, i) => i).filter((i) => r.bot[i] === undefined);
  const correct = empty.filter((i) => lotoValid(r, id, i)); const wrong = empty.filter((i) => !lotoValid(r, id, i));
  const aims = random(r, "aim" + r.botIndex) < LOTO_BOT[r.difficulty][1];
  let candidates = !correct.length ? wrong : !wrong.length || aims ? correct : wrong;
  if (candidates === correct && correct.length > 1) {
    // Take the cell the players still to come need least, so the bot does not
    // steal another player's only cell.
    const rest = r.board.queue.slice(r.botIndex + 1);
    const need = (cell) => rest.filter((other) => lotoValid(r, other, cell)).length;
    const least = Math.min(...correct.map(need));
    candidates = correct.filter((cell) => need(cell) === least);
  }
  if (candidates.length) r.bot[pick(r, candidates, "cell" + r.botIndex)] = id;
  r.botIndex++;
  if (r.botIndex < 16) r.botAt += between(r, LOTO_BOT[r.difficulty][0], "bot" + r.botIndex);
}
function lotoTick(r, time) {
  if (r.pausedAt) return;
  const seconds = LOTO_SECONDS[r.difficulty] * 1000;
  while (r.humanIndex < 16 && time >= r.deadline) {
    lotoAdvance(r, null, "timeout", time); r.deadline += seconds;
  }
  // Once the player has finished, only the bot's thinking delays are skipped.
  while (r.botIndex < 16 && (time >= r.botAt || r.humanIndex >= 16)) lotoBotMove(r);
  if (r.humanIndex >= 16 && r.botIndex >= 16) {
    const score = (placed) => 10 * Object.entries(placed).filter(([cell, id]) => lotoValid(r, id, Number(cell))).length;
    r.userScore = score(r.human); r.botScore = score(r.bot); finish(r, "completed", time);
  }
}

// ---- Team Race: chosen club against a random partner, first to three rounds.
const RACE_BOT = {easy: [[6500, 9500], .55], medium: [[4200, 7000], .72], hard: [[2600, 4600], .88]};
// A round lasts 70 s at most; the player may also end it early.
const RACE_ROUND_MS = 70000;
// A partner club needs at least 6 shared players; up to 40 partners, drawn
// with weight sqrt(shared players) so small clubs do not always meet the same giants.
const RACE_MIN_SHARED = 6;
const RACE_PARTNERS = 40;
// How well known the round's players are: easy takes the 12 best known,
// medium 12 of the 24 best known, hard any 12. The bot finds players in the
// same spirit: easy only among the 3 best-known left, medium the 6, hard any.
const RACE_BOT_WINDOW = {easy: 3, medium: 6, hard: Infinity};
// Rules 2: a round is drawn from well-known players only (rank limit by level, relaxed for a
// club that has no such partner), and the bot only finds players it knows, at its own pace.
const RACE_RULES = 2;
const RACE_TIER = {easy: 2000, medium: 5000, hard: 10000};
const RACE_BOT2 = {easy: {known: 1500, gap: [10000, 14000]}, medium: {known: 4000, gap: [6500, 9500]},
  hard: {known: Infinity, gap: [4500, 6800]}};
const RACE_PAUSES = 2;
// Rules 2: tied rounds score nobody, so a match lasts at most five rounds; then more rounds
// won decide, then more players found over the match.
const RACE_MAX_ROUNDS = 5;
function partnerCounts(club, limit = Infinity) {
  const counts = new Map();
  for (const id of answers(club)) {
    if (catalog.players[id].rank > limit) continue;
    for (const v of catalog.players[id].clubs) {
      const other = "club:" + v;
      if (other !== club && catalog.criteria[other]) counts.set(other, (counts.get(other) || 0) + 1);
    }
  }
  return [...counts].filter(([, n]) => n >= RACE_MIN_SHARED)
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, RACE_PARTNERS);
}
const partners = (club) => partnerCounts(club).map(([id]) => id);
// The level's rank limit, or the next wider one when the club has no partner within it.
function raceLimit(club, difficulty) {
  const tiers = [RACE_TIER[difficulty], ...Object.values(RACE_TIER), Infinity]
      .filter((t) => t >= RACE_TIER[difficulty]);
  return tiers.find((t) => partnerCounts(club, t).length) ?? Infinity;
}
// Every club a Team Race can start with (computed once).
let raceClubs = null;
function raceClubIds() {
  raceClubs ||= Object.values(catalog.criteria).filter((k) => k.type === "club" && partners(k.id).length)
      .map((k) => k.id);
  return raceClubs;
}
function raceRound(r, time) {
  const limit = r.raceRules >= 2 ? r.raceLimit ?? Infinity : Infinity;
  const pool = partnerCounts(r.club, limit); const fresh = pool.filter(([id]) => !r.opponents.includes(id));
  const options = fresh.length ? fresh : pool;
  const weights = options.map(([, n]) => Math.sqrt(n)); let roll = random(r, "opponent" + r.round) *
    weights.reduce((a, b) => a + b, 0);
  let opponent = options.at(-1)[0];
  for (let i = 0; i < options.length; i++) {
    roll -= weights[i];
    if (roll < 0) {
      opponent = options[i][0]; break;
    }
  }
  const left = answers(r.club);
  const shared = [...answers(opponent)].filter((id) => left.has(id)).sort(byRank);
  r.opponents.push(opponent);
  const target = Math.min(12, shared.length);
  r.race = {round: r.round, opponent, players: shared, target, found: {}, userFound: 0, botFound: 0,
    startsAt: time + 3000, endsAt: time + 3000 + RACE_ROUND_MS, over: false};
  r.race.botAt = r.race.startsAt + between(r, r.raceRules >= 2 ? RACE_BOT2[r.difficulty].gap :
    RACE_BOT[r.difficulty][0], "delay" + r.round + ":0");
  r.botTries = 0; r.feedback = null;
}
const raceTarget = (r) => r.race.target ?? r.race.players.length;
const raceUnfound = (r) => {
  const left = answers(r.club);
  const pool = r.raceRules >= 2 ?
    [...answers(r.race.opponent)].filter((id) => left.has(id)).sort(byRank) :
    r.race.players;
  return pool.filter((id) => !r.race.found[id]);
};
const raceRemainingCount = (r) => {
  const foundCount = Object.keys(r.race.found || {}).length;
  return Math.max(0, Math.min(raceTarget(r) - foundCount, raceUnfound(r).length));
};
const remaining = (r) => raceRemainingCount(r) > 0 ? raceUnfound(r) : [];
// The round ends when the target count is reached, no shared player remains, or time is up (or early end).
function raceEnd(r, time, force = false) {
  if (raceRemainingCount(r) > 0 && !force) return;
  const race = r.race; race.over = true;
  if (race.userFound > race.botFound) r.userScore++;
  else if (race.botFound > race.userFound) r.botScore++;
  if (r.raceRules >= 2) {
    r.finds = {user: (r.finds?.user || 0) + race.userFound, bot: (r.finds?.bot || 0) + race.botFound};
  }
  if (r.userScore >= 3 || r.botScore >= 3) finish(r, "completed", time);
  else if (r.raceRules >= 2 && race.round + 1 >= RACE_MAX_ROUNDS) {
    finish(r, "completed", time);
    if (r.userScore === r.botScore) {
      r.winner = r.finds.user > r.finds.bot ? 1 : r.finds.user < r.finds.bot ? 2 : 0;
      r.feedback = r.winner ? "Turlar eşit; toplamda daha çok futbolcu bulan kazandı." :
        "Turlar ve bulunan futbolcular eşit.";
    }
  }
}
function raceTick(r, time) {
  const race = r.race;
  if (r.pausedAt || !race || race.over) return;
  if (r.raceRules >= 2) {
    const {known, gap} = RACE_BOT2[r.difficulty];
    while (!race.over && time >= race.botAt && race.botAt < race.endsAt) {
      const tries = ++r.botTries;
      // Nobody left that the bot knows: it keeps thinking (no "pass" noise).
      const mine = remaining(r).filter((id) => catalog.players[id].rank <= known).sort(byRank);
      if (mine.length) {
        const id = pick(r, mine, "claim" + race.round + ":" + tries);
        race.found[id] = 2; race.botFound++; r.feedback = "Bot buldu: " + catalog.players[id].name;
        raceEnd(r, race.botAt);
      }
      race.botAt += between(r, gap, "delay" + race.round + ":" + tries);
    }
  } else {
    while (!race.over && time >= race.botAt && race.botAt < (race.endsAt || Infinity)) {
      const tries = ++r.botTries;
      if (random(r, "accuracy" + race.round + ":" + tries) > RACE_BOT[r.difficulty][1]) r.feedback = "Bot pas geçti.";
      else {
        const id = pick(r, remaining(r).sort(byRank).slice(0, RACE_BOT_WINDOW[r.difficulty]),
            "claim" + race.round + ":" + tries);
        race.found[id] = 2; race.botFound++; r.feedback = "Bot buldu: " + catalog.players[id].name;
        raceEnd(r, time);
      }
      race.botAt += between(r, RACE_BOT[r.difficulty][0], "delay" + race.round + ":" + tries);
    }
  }
  if (!race.over && race.endsAt && time >= race.endsAt) {
    r.feedback = "Süre doldu."; raceEnd(r, race.endsAt, true);
  }
}

// ---- Futbol Çinko: 5×5 board of popular clubs, countries and leagues.
const SIZE = 5;
function component(cells) {
  const left = new Set(cells); let best = [];
  while (left.size) {
    const part = [left.values().next().value]; left.delete(part[0]);
    for (let i = 0; i < part.length; i++) {
      const c = part[i]; const row = Math.floor(c / SIZE);
      for (const n of [c - SIZE, c + SIZE, row === Math.floor((c - 1) / SIZE) ? c - 1 : -1,
        row === Math.floor((c + 1) / SIZE) ? c + 1 : -1]) {
        if (left.delete(n)) part.push(n);
      }
    }
    if (part.length > best.length) best = part;
  }
  return best;
}
function distinct(sets) {
  const owners = new Map();
  function assign(cell, seen) {
    for (const id of sets[cell]) {
      if (seen.has(id)) continue; seen.add(id);
      if (!owners.has(id) || assign(owners.get(id), seen)) {
        owners.set(id, cell); return true;
      }
    }
    return false;
  }
  return sets.every((_, cell) => assign(cell, new Set()));
}
function cinkoBoard(r) {
  for (let attempt = 0; attempt < 20; attempt++) {
    const key = r.seed + attempt; const cells = [];
    const add = (id) => {
      if (!cells.includes(id) && answers(id).size >= 2) cells.push(id);
    };
    const clubs = shuffled(POPULAR_CLUBS, key + "clubs");
    for (const id of clubs) if (cells.length < Math.round(SIZE * SIZE * .7)) add(id);
    for (const id of shuffled(POPULAR_COUNTRIES, key + "countries")) {
      if (cells.length < Math.round(SIZE * SIZE * .7) + Math.round(SIZE * SIZE * .15)) add(id);
    }
    for (const id of shuffled(POPULAR_LEAGUES, key + "leagues")) if (cells.length < SIZE * SIZE) add(id);
    for (const id of clubs) if (cells.length < SIZE * SIZE) add(id);
    const board = shuffled(cells, key + "board");
    if (board.length === SIZE * SIZE && distinct(board.map(answers))) return board;
  }
  fail("failed-precondition", "Çinko tahtası hazırlanamadı. Tekrar dene.");
}
function playable(r) {
  return r.cells.map((_, i) => i).filter((i) => !r.owners[i] &&
    [...answers(r.cells[i])].some((id) => !r.used[id]));
}
// Rules 2 (as online Çinko): a random first mover, +1 for the side that starts second, the
// last moves on the board, and four passes in a row end the match.
const CINKO_RULES = 2;
const CINKO_SECOND_BONUS = 1;
const CINKO_MAX_PASSES = 4;
function cinkoStart(r, time) {
  r.cells = cinkoBoard(r); r.cinkoRules = CINKO_RULES; r.moves = []; r.passes = 0;
  r.botFirst = random(r, "first") < .5;
  if (r.botFirst) {
    r.userScore += CINKO_SECOND_BONUS; r.turn = "bot"; r.botAt = time + between(r, [1200, 1800], "bot-open");
  } else r.botScore += CINKO_SECOND_BONUS;
}
function cinkoMove(r, move, time) {
  r.feedback = null;
  r.last = move;
  if (r.cinkoRules >= 2) {
    r.moves = [move, ...r.moves || []].slice(0, 6);
    r.passes = move.pass ? (r.passes || 0) + 1 : 0;
    if (r.passes >= CINKO_MAX_PASSES) {
      r.feedback = "Dört pas üst üste geldi; maç bitti."; finish(r, "completed", time);
    }
  }
}
function cinkoApply(r, id, cells, owner, time) {
  const correct = cells.filter((i) => matches(id, r.cells[i])); const wrong = cells.filter((i) => !correct.includes(i));
  for (const i of correct) r.owners[i] = {owner, playerId: id};
  r.used[id] = true; r.current = null;
  cinkoMove(r, {owner, playerId: id, correct, wrong, points: correct.length - wrong.length}, time);
  if (owner === 1) r.userScore += correct.length - wrong.length; else r.botScore += correct.length - wrong.length;
  if (!r.finished && !playable(r).length) finish(r, "completed", time);
}
// Easy: well-known players, two cells (often just one), slips often; hard: wide knowledge, any group, rare slips.
const CINKO_BOT = {
  easy: {known: 1500, cap: 2, single: .5, slip: .35},
  medium: {known: 4000, cap: 3, single: 0, slip: .15},
  hard: {known: 12000, cap: SIZE * SIZE, single: 0, slip: .05},
};
function cinkoBot(r, time) {
  if (r.turn !== "bot" || r.botAt > time || r.finished) return;
  const open = playable(r); const options = new Map();
  // The bot knows only players up to its rank limit and takes groups up to its cap.
  const {known, cap, single = 0, slip} = CINKO_BOT[r.difficulty];
  const moveCap = single > 0 && random(r, "single" + r.revision) < single ? 1 : cap;
  for (const i of open) {
    for (const id of answers(r.cells[i])) {
      if (!r.used[id] && catalog.players[id].rank <= known) options.set(id, [...options.get(id) || [], i]);
    }
  }
  let best = []; let chosen = null; let ties = 0;
  // Rank connected components, not scattered matches; ties are seeded per move.
  for (const id of [...options.keys()].sort()) {
    const connected = component(options.get(id)).slice(0, moveCap);
    if (connected.length > best.length) {
      best = connected; chosen = id; ties = 1;
    } else if (connected.length === best.length && random(r, "tie" + r.revision + ":" + id) < 1 / ++ties) {
      best = connected; chosen = id;
    }
  }
  r.turn = "user";
  if (chosen && random(r, "slip" + r.revision) < slip) {
    // Sometimes the bot also marks a wrong neighbouring open cell and loses a point.
    const wrong = open.filter((i) => !best.includes(i) && !matches(chosen, r.cells[i]) && best.some((b) =>
      Math.abs(b - i) === SIZE || Math.abs(b - i) === 1 && Math.floor(b / SIZE) === Math.floor(i / SIZE)));
    if (wrong.length) best = [...best, pick(r, wrong, "slipcell" + r.revision)];
  }
  r.feedback = null;
  if (chosen) cinkoApply(r, chosen, best, 2, time);
  // Nobody the bot knows fits an open cell: it passes (older sessions ended the match here).
  else if (r.cinkoRules >= 2) cinkoMove(r, {owner: 2, pass: true, points: 0}, time);
  else finish(r, "completed", time);
  r.revision++;
}

// ---- Random Five: five shared boards, one user and one bot answer each.
// Most clubs the bot aims for, and how far its knowledge reaches (player rank).
const FIVE_LIMIT = {easy: 3, medium: 4, hard: 5};
const FIVE_KNOWN = {easy: 2000, medium: 5000, hard: 12000};
// After three names that fit none of the five clubs, the round is passed.
const FIVE_MAX_WRONG = 3;
// Popular clubs plus the best-known online clubs; no club repeats within a match.
const FIVE_POOL = [...new Set([...POPULAR_CLUBS, ...catalog.gridClubs || catalog.clubOptions])];
let fiveSeeds = null;
function fiveRound(r, previous, i) {
  const pool = FIVE_POOL.filter((id) => answers(id).size >= 2); const inPool = new Set(pool);
  fiveSeeds ||= Object.values(catalog.players).map((p) => p.clubs.map((v) => "club:" + v)
      .filter((id) => inPool.has(id))).filter((ids) => ids.length >= 3);
  const seeds = shuffled(fiveSeeds, r.seed + "seeds" + i).slice(0, 64);
  let best = null; let bestQuality = -1;
  for (const avoid of [true, false]) {
    for (const [n, seed] of seeds.entries()) {
      const key = r.seed + i + ":" + avoid + ":" + n;
      const core = shuffled(seed.filter((id) => !avoid || !previous.includes(id)), key);
      if (core.length < 3) continue;
      const selected = core.slice(0, core.length >= 4 && random(r, key + "four") < .5 ? 4 : 3);
      const counts = new Map();
      const include = (club) => {
        for (const id of answers(club)) counts.set(id, (counts.get(id) || 0) + 1);
      };
      selected.forEach(include);
      while (selected.length < 5) {
        // Club quality = sum over its players already counted: 5 for overlaps of two or more, else 1.
        const quality = new Map();
        for (const [p, n] of counts) {
          for (const v of catalog.players[p].clubs) {
            const id = "club:" + v;
            if (inPool.has(id) && !selected.includes(id) && !(avoid && previous.includes(id))) {
              quality.set(id, (quality.get(id) || 0) + (n >= 2 ? 5 : 1));
            }
          }
        }
        const ranked = [...quality].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
        if (!ranked.length) break;
        const next = pick(r, ranked.slice(0, 5), key + "next" + selected.length)[0];
        selected.push(next); include(next);
      }
      if (selected.length !== 5 || counts.size < 10) continue;
      const triples = [...counts.values()].filter((v) => v >= 3).length;
      const doubles = [...counts.values()].filter((v) => v >= 2).length;
      if (triples * 5 + doubles <= bestQuality) continue;
      bestQuality = triples * 5 + doubles; best = shuffled(selected, key + "order");
      if (triples >= 10 && doubles >= 15) return best;
    }
    if (best) return best;
  }
  fail("failed-precondition", "Beşler için yeterli bağlantısı olan tahta üretilemedi.");
}
const matched = (r, id) => r.rounds[r.round].filter((club) => matches(id, club));
// Rounds alternate who moves first: the player in rounds 1, 3, 5; the bot in 2 and 4.
function fiveAfter(r, side, time) {
  const h = r.history[r.round];
  if (side === "user" && !h.bot) {
    r.turn = "bot"; r.botAt = time + between(r, [900, 1400], "bot" + r.round);
  } else if (side === "bot" && !h.user) r.turn = "user";
  else {
    r.turn = "result";
    if (r.round === 4) finish(r, "completed", time);
  }
}
// The best answers of a round: most clubs first, then the best known.
function fiveBest(clubs, rules = 1) {
  const all = new Set();
  for (const club of clubs) for (const id of answers(club)) all.add(id);
  return [...all].map((id) => [id, clubs.filter((club) => matches(id, club)).length])
      .sort((a, b) => b[1] - a[1] || byRank(a[0], b[0])).slice(0, 3)
      .map(([id, n]) => ({...name(id), clubs: n, points: fivePoints(n, rules)}));
}

// Rules 2 (as online Random Five): both sides answer each round at once, a rarer answer pays
// more, and each side only repeats none of its own names.
const FIVE_RULES = 2;
const FIVE_POINTS = [0, 1, 2, 4, 6, 8];
const fivePoints = (n, rules) => rules >= 2 ? FIVE_POINTS[n] : n;
// Bot levels: how far its knowledge reaches, how often it has nothing, and the most clubs it
// aims for (one cap drawn per round). Easy names 1–2 club answers, medium mostly 3 and now and
// then 4, hard always the best it knows.
const FIVE_BOT = {
  easy: {known: 2000, pass: .2, caps: [1, 2, 2]},
  medium: {known: 3500, pass: 0, caps: [2, 2, 2, 2, 3, 3, 3, 3, 4]},
  hard: {known: 12000, pass: 0, caps: [5]},
};
// The bot's answer, locked in when the round opens; shown once the player has answered.
function fiveBotPick(r) {
  const cfg = FIVE_BOT[r.difficulty]; const clubs = r.rounds[r.round];
  if (random(r, "fivepass" + r.round) < cfg.pass) return {pass: true, points: 0};
  const cap = pick(r, cfg.caps, "fivecap" + r.round);
  const scored = new Map();
  for (const club of clubs) {
    for (const id of answers(club)) {
      if (!r.botUsed[id] && catalog.players[id].rank <= cfg.known && !scored.has(id)) {
        scored.set(id, clubs.filter((c) => matches(id, c)).length);
      }
    }
  }
  const within = [...scored].filter(([, n]) => n <= cap);
  if (!within.length) return {pass: true, points: 0};
  const best = Math.max(...within.map(([, n]) => n));
  const id = pick(r, within.filter(([, n]) => n === best).map(([id]) => id).sort(), "fivebot" + r.round);
  return {playerId: id, clubs: clubs.filter((c) => matches(id, c)), points: FIVE_POINTS[best]};
}
// Rules 2: the player has answered; the bot's locked answer opens and the round closes.
function fiveReveal(r, time) {
  const move = r.botPick || {pass: true, points: 0};
  if (move.playerId) r.botUsed[move.playerId] = true;
  r.history[r.round].bot = move; r.botScore += move.points || 0; r.botPick = null;
  r.turn = "result"; r.revision++;
  if (r.round === 4) finish(r, "completed", time);
}
function fiveBot(r, time) {
  if (r.turn !== "bot" || r.botAt > time || r.finished) return;
  const candidates = new Set();
  for (const club of r.rounds[r.round]) {
    for (const id of answers(club)) {
      if (!r.used[id] && catalog.players[id].rank <= FIVE_KNOWN[r.difficulty]) candidates.add(id);
    }
  }
  const all = [...candidates].sort();
  const preferred = all.filter((id) => matched(r, id).length <= FIVE_LIMIT[r.difficulty]);
  const available = preferred.length ? preferred : all; let move = {pass: true};
  if (available.length) {
    const scores = available.map((id) => matched(r, id).length);
    const target = preferred.length ? Math.max(...scores) : Math.min(...scores);
    const id = pick(r, available.filter((id) => matched(r, id).length === target), "five" + r.round);
    r.used[id] = true; move = {playerId: id, clubs: matched(r, id), points: matched(r, id).length};
  }
  r.history[r.round].bot = move; r.botScore += move.clubs?.length || 0; fiveAfter(r, "bot", time); r.revision++;
}

// ---- Server-generated support. Text never names the hidden answer.
function targetKey(r, target) {
  const k = kind(r);
  if (k === "loto") {
    if (Number(target) !== r.humanIndex || r.humanIndex >= 16) {
      fail("failed-precondition", "Bu oyuncunun sırası geçti.");
    }
    return "player_" + r.humanIndex;
  }
  if (k === "team_race") {
    if (!r.race || r.race.over || Number(target) !== r.race.round || !remaining(r).length) {
      fail("failed-precondition", "Bu tur kapandı.");
    }
    return "round_" + r.race.round;
  }
  if (k === "cinko") {
    const i = Number(target);
    if (!Number.isInteger(i) || !playable(r).includes(i)) {
      fail("failed-precondition", "Açık ve oynanabilir bir kutu seç.");
    }
    return "cell_" + i;
  }
  if (Number(target) !== r.round || r.turn !== "user") fail("failed-precondition", "Bu tur kapandı.");
  return "round_" + r.round;
}
function hint(r, target) {
  const key = targetKey(r, target);
  if (r.hints[key]) fail("failed-precondition", "Bu yardım zaten açıldı.");
  const k = kind(r);
  if (k === "loto") return {key, text: "Bu oyuncunun " + describe(r.board.queue[r.humanIndex]) + "."};
  if (k === "team_race") {
    return {key, text: "Kalan ortak oyunculardan birinin " + describe(remaining(r).sort(byRank)[0]) + "."};
  }
  if (k === "cinko") {
    const criterion = catalog.criteria[r.cells[Number(target)]];
    const id = [...answers(criterion.id)].filter((id) => !r.used[id]).sort(byRank)[0]; const p = catalog.players[id];
    return {key, text: criterion.type === "country" ?
      `Bu kutuya uyan kullanılmamış bir adayın mevki grubu ${pos[p.position]}; adı "${p.name[0]}" harfiyle başlıyor.` :
      `Bu kutuya uyan kullanılmamış bir adayın ${describe(id)}.`};
  }
  const pool = new Set();
  for (const club of r.rounds[r.round]) for (const id of answers(club)) if (!r.used[id]) pool.add(id);
  const id = [...pool].sort((a, b) => matched(r, b).length - matched(r, a).length || byRank(a, b))[0];
  if (!id) fail("failed-precondition", "Bu turda kullanılabilir aday kalmadı.");
  return {key, text: `Kalan adaylardan biri beş kulübün ${matched(r, id).length} tanesine uyuyor; ${describe(id)}.`};
}
// İpucu v2 menus (hints/bot.js).
const adapter = H.register(require("./hints/bot").make({catalog, kind, targetKey, answers, matches, remaining,
  matched, byRank, playable}));
function usable(r, scope) {
  if (!r || r.finished || r.version !== VERSION) return false;
  try {
    return hint(r, scope.target).key === scope.targetKey;
  } catch (_) {
    return false;
  }
}
function tick(r, time) {
  const k = kind(r);
  if (k === "loto") lotoTick(r, time);
  else if (k === "team_race") raceTick(r, time);
  else if (k === "cinko") cinkoBot(r, time);
  else fiveBot(r, time);
}
function reconcile(s, e, time) {
  for (const [id, r] of Object.entries(s.sessions)) {
    if (r.version !== VERSION) finish(r, "catalog_changed", time);
    if (r.expiresAt <= time) finish(r, "expired", time);
    if (!r.finished) tick(r, time);
    B.recoverUnused(e, r, time, (_, scope) => usable(r, scope));
    H.recoverUnused(e, r, time);
    if (r.finished && !r.recorded) {
      r.recorded = true;
      if (r.completed) {
        const records = r.assisted ? s.assistedRecords : s.records;
        const key = r.mode + ":" + r.difficulty; const old = records[key] || {};
        records[key] = {best: Math.max(old.best || 0, r.userScore), completed: (old.completed || 0) + 1,
          wins: (old.wins || 0) + (r.winner === 1 ? 1 : 0)};
      }
    }
    if (s.active[r.mode] !== id && r.finished && r.createdAt < time - 2 * 86400000 && !r.adCredits && !H.pending(r)) {
      delete s.sessions[id];
    }
  }
  const doneBot = Object.values(s.sessions).filter((x) => x && x.finished && s.active[x.mode] !== x.id)
      .sort((a, b) => (b.finishedAt || b.createdAt || 0) - (a.finishedAt || a.createdAt || 0));
  for (const x of doneBot.slice(10)) if (!x.adCredits && !H.pending(x)) delete s.sessions[x.id];
}
const side = (m) => m ? {pass: !m.playerId, player: m.playerId ? name(m.playerId) : null,
  clubs: (m.clubs || []).map((id) => catalog.criteria[id]), points: m.points ?? (m.clubs || []).length} : null;
function view(r, time) {
  if (!r) return null;
  const k = kind(r); const label = (id) => catalog.criteria[id] || null; const done = r.finished;
  const v = {id: r.id, mode: r.mode, version: r.version, revision: r.revision, difficulty: r.difficulty,
    turn: r.turn, finished: r.finished, completed: !!r.completed, reason: r.reason || null,
    userScore: r.userScore, botScore: r.botScore, winner: r.winner ?? null, feedback: r.feedback || null,
    paused: !!r.pausedAt, hints: r.hints, support: B.view(r), hintMenu: H.view(r, adapter),
    assisted: r.assisted, adGranted: r.adGranted,
    masteryEligible: false, leaderboardEligible: false, rewardCoins: 0, rewardXp: 0, serverNow: time};
  if (k === "loto") {
    // Placement correctness and the bot board stay hidden until both boards are complete.
    Object.assign(v, {criteria: r.board.criteria.map(label), index: r.humanIndex, botIndex: r.botIndex,
      seconds: LOTO_SECONDS[r.difficulty], deadline: r.humanIndex < 16 ? r.deadline : null,
      // When the bot next places: the client asks again then instead of every second.
      botAt: r.botIndex < 16 && !r.pausedAt && !done ? r.botAt : null,
      pausesLeft: Math.max(0, LOTO_PAUSES - (r.pauses || 0)), pauses: LOTO_PAUSES,
      // A paused clock must not become free thinking time for the shown player.
      current: r.humanIndex < 16 && !r.pausedAt ? name(r.board.queue[r.humanIndex]) : null,
      placements: Object.fromEntries(Object.entries(r.human).map(([cell, id]) =>
        [cell, {...name(id), ...done ? {correct: lotoValid(r, id, Number(cell))} : {}}])),
      passed: Object.values(r.skips).filter((x) => x === "pass").length,
      timedOut: Object.values(r.skips).filter((x) => x === "timeout").length});
    if (done) {
      v.botPlacements = Object.fromEntries(Object.entries(r.bot).map(([cell, id]) =>
        [cell, {...name(id), correct: lotoValid(r, id, Number(cell))}]));
    }
  } else if (k === "team_race") {
    const race = r.race;
    const remCount = raceRemainingCount(r);
    Object.assign(v, {club: label(r.club), round: race.round, opponent: label(race.opponent),
      startsAt: race.startsAt, endsAt: race.endsAt || null, over: race.over, total: raceTarget(r),
      remaining: remCount, userFound: race.userFound, botFound: race.botFound,
      found: Object.entries(race.found).map(([id, owner]) => ({...name(id), owner})),
      // Players nobody found, shown once the round is over.
      missed: race.over ? raceUnfound(r).slice(0, remCount).map(name) : [],
      rules: r.raceRules || 1, botAt: !race.over && !r.pausedAt ? race.botAt : null,
      maxRounds: r.raceRules >= 2 ? RACE_MAX_ROUNDS : null, finds: r.finds || {user: 0, bot: 0},
      ...r.raceRules >= 2 ? {pausesLeft: Math.max(0, RACE_PAUSES - (r.pauses || 0)), pauses: RACE_PAUSES} : {}});
  } else if (k === "cinko") {
    const open = playable(r);
    Object.assign(v, {cells: r.cells.map((id, i) => ({...label(id), owner: r.owners[i]?.owner || 0,
      player: r.owners[i] ? name(r.owners[i].playerId) : null, playable: open.includes(i)})),
    current: r.current ? name(r.current) : null, botAt: r.turn === "bot" ? r.botAt : null,
    rules: r.cinkoRules || 1, botFirst: !!r.botFirst, passes: r.passes || 0, maxPasses: CINKO_MAX_PASSES,
    secondBonus: r.cinkoRules >= 2 ? CINKO_SECOND_BONUS : 0,
    moves: (r.moves || []).map((m) => ({owner: m.owner, pass: !!m.pass, points: m.points || 0,
      correct: m.correct || [], wrong: m.wrong || [], player: m.playerId ? name(m.playerId) : null})),
    last: r.last ? {owner: r.last.owner, pass: !r.last.playerId, points: r.last.points || 0,
      correct: r.last.correct || [], wrong: r.last.wrong || [],
      player: r.last.playerId ? name(r.last.playerId) : null} : null});
  } else {
    Object.assign(v, {round: r.round, totalRounds: 5, clubs: r.rounds[r.round].map(label),
      botAt: r.turn === "bot" ? r.botAt : null,
      history: r.history.map((h, i) => ({round: i, clubs: r.rounds[i].map(label),
        user: side(h.user), bot: side(h.bot),
        ...h.user && h.bot ? {best: fiveBest(r.rounds[i], r.fiveRules || 1)} : {}})),
      wrongLeft: FIVE_MAX_WRONG - (r.fiveWrong?.[r.round] || 0),
      // Rules 2: answers are simultaneous; the bot's locked answer stays hidden until the player's.
      rules: r.fiveRules || 1, simultaneous: r.fiveRules >= 2,
      botReady: r.fiveRules >= 2 && r.turn === "user" && !r.finished,
      fivePoints: r.fiveRules >= 2 ? FIVE_POINTS : null,
      botFirst: r.fiveRules >= 2 ? false : r.round % 2 === 1});
  }
  return v;
}
function begin(r, input, time) {
  const k = kind(r);
  if (k === "loto") lotoStart(r, time);
  else if (k === "team_race") {
    if (catalog.criteria[input.clubId]?.type !== "club" || !partners(input.clubId).length) {
      fail("invalid-argument", "Bu kulüp için yeterli ortak oyuncu yok.");
    }
    r.club = input.clubId; r.round = 0; r.opponents = [];
    r.raceRules = RACE_RULES; r.raceLimit = raceLimit(input.clubId, r.difficulty); r.pauses = 0;
    raceRound(r, time);
  } else if (k === "cinko") cinkoStart(r, time);
  else {
    r.rounds = [];
    for (let i = 0; i < 5; i++) r.rounds.push(fiveRound(r, r.rounds.flat(), i));
    r.round = 0; r.history = [{}];
    r.fiveRules = FIVE_RULES; r.botUsed = {}; r.botPick = fiveBotPick(r);
  }
}
function move(r, input, time) {
  const k = kind(r); const action = input.action;
  if (action === "pause" && realtime(r)) {
    if (k === "team_race" && r.race?.over) {
      fail("failed-precondition", "Tur bitti; duraklatma kullanılamaz.");
    }
    if (!r.pausedAt) {
      if (k === "loto" || r.raceRules >= 2) {
        if ((r.pauses || 0) >= (k === "loto" ? LOTO_PAUSES : RACE_PAUSES)) {
          fail("failed-precondition", "Bu maçtaki duraklatma hakların bitti.");
        }
        r.pauses = (r.pauses || 0) + 1;
      }
      r.pausedAt = time;
    }
    return;
  }
  if (action === "resume" && realtime(r)) {
    if (r.pausedAt) {
      const shift = time - r.pausedAt; delete r.pausedAt;
      if (k === "loto") {
        r.deadline += shift; r.botAt += shift;
      } else if (!r.race.over) {
        r.race.startsAt += shift; r.race.botAt += shift;
        if (r.race.endsAt) r.race.endsAt += shift;
      }
    }
    return;
  }
  if (r.pausedAt) fail("failed-precondition", "Oyun duraklatıldı. Devam et.");
  if (k === "loto") {
    if (input.index !== r.humanIndex || r.humanIndex >= 16) fail("failed-precondition", "Sıradaki oyuncu değişti.");
    const cell = Number(input.target);
    if (action === "place") {
      if (!Number.isInteger(cell) || cell < 0 || cell >= 16 || r.human[cell] !== undefined) {
        fail("invalid-argument", "Boş bir kutu seç.");
      }
      lotoAdvance(r, cell, null, time);
    } else if (action === "pass") lotoAdvance(r, null, "pass", time);
    else fail("invalid-argument", "İşlem geçersiz.");
    r.deadline = time + LOTO_SECONDS[r.difficulty] * 1000; lotoTick(r, time); return;
  }
  if (k === "team_race") {
    const race = r.race;
    if (action === "next") {
      if (!race.over) fail("failed-precondition", "Tur sürüyor.");
      r.round++; raceRound(r, time); return;
    }
    if (action === "end_round") {
      if (race.over || Number(input.round) !== race.round) fail("failed-precondition", "Bu tur kapandı.");
      if (time < race.startsAt) fail("failed-precondition", "Geri sayım sürüyor.");
      // Rules 2: the round closes on the current score (the bot's due finds count, no more).
      // Older sessions let the bot play out the rest of the round's time.
      raceTick(r, r.raceRules >= 2 ? time : race.endsAt); r.feedback = "Turu bitirdin.";
      if (!race.over) raceEnd(r, time, true);
      return;
    }
    if (action !== "guess") fail("invalid-argument", "İşlem geçersiz.");
    if (race.over || Number(input.round) !== race.round) fail("failed-precondition", "Bu tur kapandı.");
    if (time < race.startsAt) fail("failed-precondition", "Geri sayım sürüyor.");
    if (!catalog.players[input.playerId]) fail("invalid-argument", "Listeden bir futbolcu seç.");
    const validShared = r.raceRules >= 2 ?
      (matches(input.playerId, r.club) && matches(input.playerId, race.opponent)) :
      race.players.includes(input.playerId);
    if (race.found[input.playerId]) r.feedback = "Bu oyuncu zaten bulundu.";
    else if (!validShared) r.feedback = "Bu oyuncu bu eşleşmeye uymuyor.";
    else {
      race.found[input.playerId] = 1; race.userFound++;
      r.feedback = "Doğru! " + catalog.players[input.playerId].name + " · +1"; raceEnd(r, time);
    }
    return;
  }
  if (k === "random_five" && action === "next") {
    if (r.turn !== "result") fail("failed-precondition", "Tur sonucu henüz hazır değil.");
    r.round++; r.history.push({}); r.turn = "user"; r.feedback = null;
    if (r.fiveRules >= 2) {
      r.botPick = fiveBotPick(r); return;
    }
    if (r.round % 2) {
      r.turn = "bot"; r.botAt = time + between(r, [900, 1400], "bot" + r.round);
    }
    return;
  }
  if (r.turn !== "user") fail("failed-precondition", "Sıra botta.");
  if (k === "cinko") {
    if (action === "choose") {
      const id = input.playerId;
      // Choosing tells nothing about the board; wrong cells cost points on confirm.
      if (!catalog.players[id] || r.used[id]) fail("invalid-argument", "Bu oyuncu bu maçta kullanıldı.");
      r.current = id; r.feedback = null; return;
    }
    if (action === "cancel") {
      r.current = null; return;
    }
    if (action === "confirm") {
      // Rules 2 sends the player with the cells (online flow: cells first, then the name).
      if (input.playerId !== undefined && r.cinkoRules >= 2) {
        if (!catalog.players[input.playerId] || r.used[input.playerId]) {
          fail("invalid-argument", "Bu oyuncu bu maçta kullanıldı.");
        }
        r.current = input.playerId;
      }
      const cells = input.cells; const open = playable(r);
      if (!r.current || !Array.isArray(cells) || !cells.length || new Set(cells).size !== cells.length ||
        cells.some((i) => !open.includes(i))) fail("invalid-argument", "Önce oyuncu ve açık kutular seç.");
      if (component(cells).length !== cells.length) {
        fail("invalid-argument", "Kutular yan yana veya üst üste bağlı kalmalı. Çapraz bağlantı sayılmaz.");
      }
      cinkoApply(r, r.current, cells, 1, time);
    } else if (action === "pass") {
      r.current = null; cinkoMove(r, {owner: 1, pass: true, points: 0}, time);
    } else fail("invalid-argument", "İşlem geçersiz.");
    if (!r.finished) {
      r.turn = "bot"; r.botAt = time + (action === "pass" ? 0 : 1100) + between(r, [850, 1300], "bot" + r.revision);
    }
    return;
  }
  if (action === "guess") {
    const id = input.playerId;
    if (!catalog.players[id]) fail("invalid-argument", "Listeden bir futbolcu seç.");
    // A rejected name is an edit, not a spent turn.
    if (r.used[id]) {
      r.feedback = "Bu oyuncu bu maçta zaten kullanıldı. Başka bir isim seç."; return;
    }
    if (!matched(r, id).length) {
      const wrong = r.fiveWrong ||= {}; wrong[r.round] = (wrong[r.round] || 0) + 1;
      if (wrong[r.round] < FIVE_MAX_WRONG) {
        r.feedback = catalog.players[id].name + " bu beş kulübe uymuyor. " +
          (FIVE_MAX_WRONG - wrong[r.round]) + " deneme hakkın kaldı."; return;
      }
      r.history[r.round].user = {pass: true, wrong: true, points: 0};
      if (r.fiveRules >= 2) fiveReveal(r, time); else fiveAfter(r, "user", time);
      r.feedback = "Üç isim de uymadı; bu tur pas sayıldı."; return;
    }
    const points = fivePoints(matched(r, id).length, r.fiveRules);
    r.used[id] = true; r.history[r.round].user = {playerId: id, clubs: matched(r, id), points};
    r.userScore += points;
  } else if (action === "pass") r.history[r.round].user = {pass: true, points: 0};
  else fail("invalid-argument", "İşlem geçersiz.");
  r.feedback = null;
  if (r.fiveRules >= 2) fiveReveal(r, time); else fiveAfter(r, "user", time);
}
function createService({db, normalize, project, isLinked, searchLinked = isLinked, now = Date.now}) {
  const mode = (input) => {
    if (!MODES.includes(input.mode)) fail("invalid-argument", "Geçersiz bot modu."); return input.mode;
  };
  const read = async (uid) => restored((await db.ref("economyState/" + uid + "/botSupport").get()).val());
  const econKey = (e) => JSON.stringify([e.balances, e.claims, e.purchases, e.inventory, e.storeUses]);
  async function change(uid, fn, forceProject = false) {
    const ref = db.ref("economyState/" + uid); const base = (await ref.get()).val();
    let econChanged = false; let beforeEcon = null;
    const tx = await ref.transaction((raw) => {
      const e = normalize(structuredClone(raw ?? base));
      beforeEcon = economySnapshot(e);
      const beforeEconKey = forceProject ? "" : econKey(e);
      const s = restored(e.botSupport);
      reconcile(s, e, now()); fn(s, e); reconcile(s, e, now()); e.botSupport = s;
      if (!forceProject) econChanged = econKey(e) !== beforeEconKey;
      return e;
    });
    if (!tx.committed) fail("aborted", "Oyunu yenile.");
    const latest = normalize(tx.snapshot.val());
    if (forceProject || econChanged) await project(db, uid, latest, economyDiff(beforeEcon, latest));
    return restored(latest.botSupport);
  }
  const response = (s, m, enabled) => ({legacy: !enabled && !s.active[m], availability: enabled,
    session: view(s.sessions[s.active[m]], now()), records: s.records, assistedRecords: s.assistedRecords,
    version: VERSION, serverNow: now(), clubIds: POPULAR_CLUBS,
    // Team Race setup: the clubs a match can start with (only while no match is open).
    ...m === "bot_team_race" && !(s.sessions[s.active[m]] && !s.sessions[s.active[m]].finished) ?
      {raceClubIds: raceClubIds()} : {}});
  async function status(uid, input) {
    const m = mode(input); const policy = await B.policyFor(db, uid, await isLinked(uid));
    const before = await read(uid); const s = before.active[m] ? await change(uid, () => {}) : before;
    return response(s, m, policy?.readyModes?.[m] === true);
  }
  async function search(uid, input) {
    const m = mode(input); const s = await read(uid); const r = s.sessions[s.active[m]];
    if (!await searchLinked(uid) || !r || r.finished || r.id !== input.sessionId || r.expiresAt <= now() ||
      kind(r) === "loto") fail("failed-precondition", "Aktif bot oyunu bulunamadı.");
    if (typeof input.query !== "string" || input.query.length > 80) fail("invalid-argument", "Arama geçersiz.");
    // Search covers the whole catalog: it never narrows suggestions to correct answers.
    const used = kind(r) === "team_race" ? r.race.found : r.used;
    return {players: searchPlayers(getPlayerSearchIndex(catalog.players), input.query, used, 20)};
  }
  async function act(uid, input) {
    const m = mode(input);
    if (!await isLinked(uid)) fail("permission-denied", "Hesabını bağla.");
    if (!/^[a-f0-9]{32}$/.test(input.requestId || "")) fail("invalid-argument", "İşlem kimliği geçersiz.");
    const policy = await B.policyFor(db, uid, true); const seed = crypto.randomBytes(32).toString("hex");
    const fp = P.hash([m, input.action, input.sessionId, input.version, input.revision, input.target,
      input.playerId, input.cells, input.index, input.round, input.difficulty, input.clubId,
      ...B.paymentFingerprint(input), input.itemId]);
    const s = await change(uid, (s, e) => {
      const time = now();
      if (input.action === "start") {
        const id = "bot_" + input.requestId;
        if (s.sessions[id]) {
          if (s.sessions[id].startFingerprint !== fp) fail("invalid-argument", "İstek değiştirilemez."); return;
        }
        if (policy?.readyModes?.[m] !== true || input.version !== VERSION) {
          fail("failed-precondition", "Yeni bot oyunu şu anda kapalı veya katalog değişti.");
        }
        if (s.sessions[s.active[m]] && !s.sessions[s.active[m]].finished) {
          fail("failed-precondition", "Önce açık oyunu bitir.");
        }
        const difficulty = input.difficulty || "medium";
        if (!["easy", "medium", "hard"].includes(difficulty)) fail("invalid-argument", "Zorluk geçersiz.");
        const r = {id, mode: m, version: VERSION, revision: 0, seed, difficulty, startFingerprint: fp,
          createdAt: time, expiresAt: time + 86400000, turn: "user", finished: false, actions: {}, hints: {},
          used: {}, userScore: 0, botScore: 0, adCredits: 0, adGranted: 0};
        begin(r, input, time); H.pinAny(r, policy, e, time);
        if (realtime(r) && H.active(r)) r.hintPolicy.ads = false;
        // Real-time modes (Loto and Team Race) keep live clocks; ads would drain time, so stock/Coin only.
        if (realtime(r) && r.boostPolicy) r.boostPolicy.products.boost_basic.ads = false;
        s.sessions[id] = r; s.active[m] = id; return;
      }
      const r = s.sessions[input.sessionId];
      if (!r || r.mode !== m || r.version !== input.version) fail("failed-precondition", "Bot oyunu değişti.");
      if (r.actions[input.requestId]) {
        if (r.actions[input.requestId] !== fp) fail("invalid-argument", "İstek değiştirilemez."); return;
      }
      // Real-time modes guard by player index / round; bot clock ticks do not stale the client.
      if (r.finished || r.version !== VERSION || !realtime(r) && r.revision !== input.revision) {
        fail("failed-precondition", "Oyun güncellendi. Yenile.");
      }
      if (input.action === "finish") finish(r, "partial", time);
      else if (input.action === "hint") {
        if (r.pausedAt) fail("failed-precondition", "Oyun duraklatıldı. Devam et.");
        if (!realtime(r) && r.turn !== "user") fail("failed-precondition", "Sıra botta.");
        if (H.active(r)) {
          H.use(e, r, adapter, input, time, {target: input.target});
          r.actions[input.requestId] = fp; r.revision++; return;
        }
        const info = hint(r, input.target);
        if (input.paymentSource === "ad" && r.adScopes?.boost_basic?.targetKey !== info.key) {
          fail("failed-precondition", "Reklam hakkı başka bir hedefe ait.");
        }
        B.consume(e, r, input, "boost_basic", info.key, {text: info.text}, time); r.hints[info.key] = info.text;
      } else move(r, input, time);
      r.actions[input.requestId] = fp; r.revision++;
    }, input.action === "hint");
    return response(s, m, policy?.readyModes?.[m] === true);
  }
  async function prepareHint(uid, placement, input) {
    if (!await isLinked(uid) || placement !== "bot_support_hint") fail("permission-denied", "Hesap gerekli.");
    const s = await read(uid); const r = s.sessions[input.sessionId];
    if (H.active(r)) {
      if (r.finished || r.expiresAt <= now() || r.version !== VERSION || !realtime(r) && r.turn !== "user") {
        fail("failed-precondition", "Bu ipucu şu anda reklamla alınamaz.");
      }
      return H.adBenefit(r, input.itemId, {amount: 0, claimKey: `bot_hint_${r.id}_${input.itemId}_${r.adGranted || 0}`,
        context: {sessionId: r.id}});
    }
    if (!B.paid(r) || r.finished || r.expiresAt <= now() || r.version !== VERSION || input.boostId !== "boost_basic" ||
      !r.boostPolicy.products.boost_basic.ads || !realtime(r) && r.turn !== "user") {
      fail("failed-precondition", "Bu destek şu anda reklamla alınamaz.");
    }
    if (r.adProducts?.boost_basic > 0) {
      fail("failed-precondition", "Önce bekleyen reklam hakkını kullan veya ilgili hedefi tamamla.");
    }
    const info = hint(r, input.target);
    return B.adBenefit(r, {amount: 0, claimKey: "bot_hint_" + r.id + "_" + info.key,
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
module.exports = {createService, MODES, VERSION, catalog, answers, matches, hint, view, lotoTiers, cinkoBoard,
  fiveRound, fiveBot, component, partners, POPULAR_CLUBS, POPULAR_LEAGUES, LOTO_PAUSES, CINKO_SECOND_BONUS,
  CINKO_MAX_PASSES, CINKO_BOT, cinkoBot, raceClubIds, raceLimit, RACE_TIER, RACE_BOT2, RACE_PAUSES, RACE_MAX_ROUNDS,
  FIVE_MAX_WRONG, FIVE_KNOWN, FIVE_POINTS, FIVE_BOT, fiveBotPick, RACE_ROUND_MS, RACE_MIN_SHARED};
