/**
 * Shared XI - Daily Fixtures Cloud Functions
 *
 * Secret: API_FOOTBALL_KEY
 *   firebase functions:secrets:set API_FOOTBALL_KEY
 *
 * RTDB: daily_fixtures/{YYYY-MM-DD}/ { updatedAt, matches[], topMatch }
 */
// The v2 options module, not the package root: the root loads every v1 provider too
// (about 1.4 s of each cold start) for this one function.
const {setGlobalOptions} = require("firebase-functions/v2/options");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {defineSecret} = require("firebase-functions/params");
const {initializeApp} = require("firebase-admin/app");
const {getDatabase} = require("firebase-admin/database");
const {getAuth} = require("firebase-admin/auth");
const logger = require("firebase-functions/logger");

// App Check, switchable without a deploy. Callables made with lbGuardedOnCall are
// not enforced by the platform: they accept a missing token until
// runtimeConfig/appCheck/enforce is true. Until then the gate only counts missing
// tokens (logged at 1, 10, 100, 1000 and every 10 000 per instance) so the share of
// unverified clients is known before switching. New callables should use
// enforceAppCheck: true or lbGuardedOnCall (a contract test checks it).
let lbAppCheckPolicy = {value: {}, expires: 0};
let lbAppCheckMissing = 0;
async function lbAppCheckGate(request) {
  if (request.app) return; // verified App Check token
  const now = Date.now();
  if (now >= lbAppCheckPolicy.expires) {
    try {
      const value = (await getDatabase().ref("runtimeConfig/appCheck").get()).val() || {};
      lbAppCheckPolicy = {value, expires: now + 60000};
    } catch (error) {
      lbAppCheckPolicy = {value: lbAppCheckPolicy.value, expires: now + 10000};
    }
  }
  lbAppCheckMissing++;
  const enforce = lbAppCheckPolicy.value.enforce === true;
  if ([1, 10, 100, 1000].includes(lbAppCheckMissing) || lbAppCheckMissing % 10000 === 0) {
    logger.warn("App Check token missing", {count: lbAppCheckMissing, enforce});
  }
  if (enforce) {
    throw new httpsV2.HttpsError("failed-precondition",
        "Uygulama doğrulanamadı. Linkball'u Play Store'dan güncelleyip yeniden dene.");
  }
}
function lbGuardedOnCall(options, handler) {
  return httpsV2.onCall(options, async (request) => {
    await lbAppCheckGate(request);
    return handler(request);
  });
}
const httpsV2 = require("firebase-functions/v2/https");
const {onValueWritten} = require("firebase-functions/v2/database");
const crypto = require("node:crypto");
const {GoogleAuth} = require("google-auth-library");
const {getRemoteConfig} = require("firebase-admin/remote-config");
const economyConfig = require("./economy_config");
const lbGetEconomyConfig = economyConfig.createProvider({
  fetch: async () => {
    const template = await getRemoteConfig().getServerTemplate({
      defaultConfig: {[economyConfig.PARAMETER]: JSON.stringify(economyConfig.defaults)},
    });
    return template.evaluate().getString(economyConfig.PARAMETER);
  },
  warn: (message, detail) => logger.warn(message, detail),
});
const priceConfig = require("./price_config");
const dailyReturn = require("./daily_return");
const lbGetPrices = economyConfig.createProvider({
  fetch: async () => {
    const template = await getRemoteConfig().getServerTemplate({
      defaultConfig: {[priceConfig.PARAMETER]: JSON.stringify(priceConfig.defaults)},
    });
    return template.evaluate().getString(priceConfig.PARAMETER);
  },
  warn: (message, detail) => logger.warn(message, detail),
  validate: priceConfig.validatePrices, initial: priceConfig.DEFAULT_PRICES,
});
require("./boosts").usePrices(lbGetPrices);
if (typeof process !== "undefined" && process.env?.K_SERVICE) require("./boosts").usePolicyCache(30000);

initializeApp();
setGlobalOptions({maxInstances: 10});

const apiKey = defineSecret("GOAL_API_KEY");

// Günün maçları: the only GOAL API caller (one key, shared daily budget, no overlap).
// Only today is requested: at 00:05, then every 30 minutes 13:00-23:30 while matches are open.
// europe-west1 like every other function: one image repository and one source bucket to keep.
async function lbFixtureSync(mode) {
  const {runSync, failed} = require("./daily_fixture_api");
  const result = await runSync({db: getDatabase(), apiKey: apiKey.value(), mode});
  if (failed(result)) {
    logger.warn("Daily fixture sync", mode, result);
    // Red in Cloud Scheduler; retryCount 0, so a failure spends no further request.
    throw new Error("Daily fixture sync failed: " + result.state);
  }
  logger.info("Daily fixture sync", mode, result);
}
exports.syncDailyFixtures = onSchedule(
    {region: "europe-west1", schedule: "5 0 * * *", timeZone: "Europe/Istanbul", secrets: [apiKey], memory: "256MiB",
      timeoutSeconds: 120, retryCount: 0},
    () => lbFixtureSync("day"),
);
exports.syncLiveFixtures = onSchedule(
    {region: "europe-west1", schedule: "*/30 13-23 * * *", timeZone: "Europe/Istanbul", secrets: [apiKey],
      memory: "256MiB",
      timeoutSeconds: 120, retryCount: 0},
    () => lbFixtureSync("live"),
);
// LINKBALL_05B_DAILY_AUTHORITY_START

/** @param {string} value @return {Date|null} */
function lbParseDailyDate(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const parsed = new Date(value + "T00:00:00.000Z");
  if (Number.isNaN(parsed.getTime())) return null;
  if (parsed.toISOString().slice(0, 10) !== value) return null;
  return parsed;
}

/** @param {Date} date @return {string} */
function lbDailyDateKey(date) {
  return date.toISOString().slice(0, 10);
}

/** @param {string} dateStr @param {number} delta @return {string} */
function lbShiftDailyDate(dateStr, delta) {
  const date = lbParseDailyDate(dateStr);
  if (!date) return dateStr;
  date.setUTCDate(date.getUTCDate() + delta);
  return lbDailyDateKey(date);
}

/** @param {string} dateStr @return {string} */
function lbDailyWeekKey(dateStr) {
  const date = lbParseDailyDate(dateStr);
  if (!date) return "";

  const weekday = date.getUTCDay() || 7;
  const thursday = new Date(date.getTime());
  thursday.setUTCDate(date.getUTCDate() + 4 - weekday);

  const weekYear = thursday.getUTCFullYear();
  const jan4 = new Date(Date.UTC(weekYear, 0, 4));
  const jan4Weekday = jan4.getUTCDay() || 7;
  const week1Thursday = new Date(jan4.getTime());
  week1Thursday.setUTCDate(jan4.getUTCDate() + 4 - jan4Weekday);

  const diffMs = thursday.getTime() - week1Thursday.getTime();
  const week = 1 + Math.round(diffMs / 604800000);
  return weekYear + "-W" + String(week).padStart(2, "0");
}

/** @param {string} dateStr @return {Promise<Object>} */
async function lbDailyLimits(dateStr) {
  const db = getDatabase();
  const snap = await db.ref("daily_fixtures/" + dateStr + "/topMatch").get();
  if (snap.exists() && snap.val()) {
    const fixture = snap.val();
    const leagueId = Number(fixture.leagueId || 0);
    const derby = fixture.isDerby === true;
    if (derby || leagueId === 2 || leagueId === 3 || leagueId === 848) {
      return {roundSeconds: 60, maxLives: 3};
    }
    return {roundSeconds: 90, maxLives: 5};
  }
  const date = lbParseDailyDate(dateStr);
  const weekday = date ? date.getUTCDay() : 0;
  if (weekday === 1 || weekday === 2) {
    return {roundSeconds: 90, maxLives: 5};
  }
  return {roundSeconds: 60, maxLives: 3};
}

/** @param {string} dateStr */
function lbValidateDailyDateWindow(dateStr) {
  const date = lbParseDailyDate(dateStr);
  if (!date) {
    throw new httpsV2.HttpsError("invalid-argument", "Invalid daily challenge date.");
  }
  const now = new Date();
  const today = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const ageDays = Math.floor((today.getTime() - date.getTime()) / 86400000);
  if (ageDays < -1 || ageDays > 1095) {
    throw new httpsV2.HttpsError("invalid-argument", "Daily challenge date is outside the allowed window.");
  }
}

/** @param {*} value @param {string} field @param {number} min @param {number} max @return {number} */
function lbDailyInt(value, field, min, max) {
  const parsed = Number(value);
  if (!Number.isInteger(parsed) || parsed < min || parsed > max) {
    throw new httpsV2.HttpsError("invalid-argument", field + " is outside the allowed range.");
  }
  return parsed;
}

/** @param {string} uid @return {Promise<Object>} */
async function lbDailyPublicIdentity(uid) {
  const fallback = {
    displayName: "Oyuncu_" + uid.slice(0, 5),
    normalizedName: null,
    avatarId: "starter_ball",
    frameId: "",
    kitId: "",
  };

  try {
    const snap = await getDatabase().ref("users/" + uid).get();
    if (!snap.exists() || !snap.val()) return fallback;

    const profile = snap.val();
    const rawName = String(profile.displayName || "");
    const displayName =
      rawName.trim().replace(/\s+/g, " ").slice(0, 32) ||
      fallback.displayName;

    const rawNormalized = String(profile.normalizedName || "").trim();
    const normalizedName = /^[a-z0-9_]{3,16}$/.test(rawNormalized) ?
      rawNormalized : null;

    const rawAvatar = String(profile.avatarId || "").trim();
    const avatarId = rawAvatar.slice(0, 64) || fallback.avatarId;

    const frameId = cosmeticsStore.isValidFrameId(profile.frameId) ?
      profile.frameId : "";
    const kitId = typeof profile.kitId === "string" ?
      profile.kitId.trim().slice(0, 64) : "";

    return {
      displayName: displayName,
      normalizedName: normalizedName,
      avatarId: avatarId,
      frameId: frameId,
      kitId: kitId,
    };
  } catch (err) {
    logger.warn("Daily public identity lookup failed", {
      uid: uid,
      error: String(err),
    });
    return fallback;
  }
}

exports.startDailyScoreSession = lbGuardedOnCall(
    {region: "europe-west1", maxInstances: 30},
    async (request) => {
      if (!request.auth || !request.auth.uid) {
        throw new httpsV2.HttpsError("unauthenticated", "Authentication is required.");
      }
      const data = request.data || {};
      const dateStr = String(data.dateKey || "");
      lbValidateDailyDateWindow(dateStr);
      const uid = request.auth.uid;
      const limits = await lbDailyLimits(dateStr);
      const ref = getDatabase().ref("dailyScoreSessions/" + uid + "/" + dateStr);
      const now = Date.now();
      const result = await ref.transaction((current) => {
        if (current && typeof current === "object" && Number.isFinite(Number(current.startedAt))) {
          return current;
        }
        return {
          dateKey: dateStr,
          startedAt: now,
          roundSeconds: limits.roundSeconds,
          maxLives: limits.maxLives,
          validationVersion: 1,
        };
      });
      const session = result.snapshot.val() || {};
      return {
        ok: true,
        dateKey: dateStr,
        startedAt: Number(session.startedAt || now),
        roundSeconds: Number(session.roundSeconds || limits.roundSeconds),
        maxLives: Number(session.maxLives || limits.maxLives),
        alreadySubmitted: session.submittedAt != null,
      };
    },
);

exports.submitDailyScore = lbGuardedOnCall(
    {region: "europe-west1", maxInstances: 30},
    async (request) => {
      if (!request.auth || !request.auth.uid) {
        throw new httpsV2.HttpsError("unauthenticated", "Authentication is required.");
      }
      const data = request.data || {};
      const dateStr = String(data.dateKey || "");
      lbValidateDailyDateWindow(dateStr);
      const foundCount = lbDailyInt(data.foundCount, "foundCount", 0, 80);
      const targetCount = lbDailyInt(data.targetCount, "targetCount", 1, 80);
      const wrongCount = lbDailyInt(data.wrongCount, "wrongCount", 0, 10);
      if (foundCount > targetCount) {
        throw new httpsV2.HttpsError("invalid-argument", "foundCount cannot exceed targetCount.");
      }

      const uid = request.auth.uid;
      const db = getDatabase();
      const sessionRef = db.ref("dailyScoreSessions/" + uid + "/" + dateStr);
      const sessionSnap = await sessionRef.get();
      if (!sessionSnap.exists() || !sessionSnap.val()) {
        throw new httpsV2.HttpsError("failed-precondition", "Daily score session was not started.");
      }
      const session = sessionSnap.val();
      const startedAt = Number(session.startedAt || 0);
      const roundSeconds = lbDailyInt(session.roundSeconds, "roundSeconds", 30, 180);
      const maxLives = lbDailyInt(session.maxLives, "maxLives", 1, 10);
      if (wrongCount > maxLives) {
        throw new httpsV2.HttpsError("invalid-argument", "wrongCount exceeds the server challenge limit.");
      }
      if (!Number.isFinite(startedAt) || startedAt <= 0) {
        throw new httpsV2.HttpsError("failed-precondition", "Daily score session is invalid.");
      }

      const now = Date.now();
      const elapsedSeconds = Math.floor(Math.max(0, now - startedAt) / 1000);
      const secondsLeft = Math.max(0, roundSeconds - elapsedSeconds);
      const score = foundCount * 10;
      const successRate = Math.max(0, Math.min(1, foundCount / targetCount));

      const previousDate = lbShiftDailyDate(dateStr, -1);
      const previousSnap = await db.ref("dailyLeaderboard/" + previousDate + "/" + uid).get();
      let serverStreak = 1;
      if (previousSnap.exists() && previousSnap.val()) {
        const previousStreak = Number(previousSnap.val().streak || 0);
        if (Number.isFinite(previousStreak) && previousStreak > 0) {
          serverStreak = Math.min(3660, previousStreak + 1);
        }
      }

      const identity = await lbDailyPublicIdentity(uid);
      const displayName = identity.displayName;
      const leaderboardRef = db.ref("dailyLeaderboard/" + dateStr + "/" + uid);
      let accepted = false;
      const transaction = await leaderboardRef.transaction((current) => {
        if (current && typeof current === "object") {
          const oldScore = Number(current.score || 0);
          const oldSeconds = Number(current.secondsLeft || -1);
          if (score < oldScore) return current;
          if (score === oldScore && secondsLeft <= oldSeconds) return current;
        }
        accepted = true;
        return {
          displayName: displayName,
          normalizedName: identity.normalizedName,
          avatarId: identity.avatarId,
          frameId: identity.frameId,
          kitId: identity.kitId,
          score: score,
          successRate: successRate,
          secondsLeft: secondsLeft,
          streak: serverStreak,
          foundCount: foundCount,
          targetCount: targetCount,
          wrongCount: wrongCount,
          finishedAt: now,
          serverValidated: true,
          validationVersion: 1,
        };
      });

      const saved = transaction.snapshot.val() || {};
      const savedScore = Number(saved.score || score);
      const weekKey = lbDailyWeekKey(dateStr);

      if (!weekKey) {
        throw new httpsV2.HttpsError(
            "internal",
            "Weekly leaderboard period could not be resolved.",
        );
      }

      await db.ref(
          "leaderboardState/weeklyUserIndex/" + uid + "/" + weekKey,
      ).set(true);

      const weeklyRef =
        db.ref("weeklyLeaderboard/" + weekKey + "/" + uid);

      const weeklyTx = await weeklyRef.transaction((current) => {
        const row = current && typeof current === "object" ?
          {...current} : {};
        const dailyScores = row.dailyScores &&
            typeof row.dailyScores === "object" ?
          {...row.dailyScores} : {};

        dailyScores[dateStr] = savedScore;

        const values = Object.values(dailyScores)
            .map((value) => Number(value || 0))
            .filter((value) => Number.isFinite(value) && value >= 0);

        const weeklyScore = values.reduce(
            (total, value) => total + value,
            0,
        );
        const bestDailyScore = values.length > 0 ?
          Math.max(...values) : 0;

        return {
          displayName: displayName,
          normalizedName: identity.normalizedName,
          avatarId: identity.avatarId,
          frameId: identity.frameId,
          kitId: identity.kitId,
          score: weeklyScore,
          daysPlayed: Object.keys(dailyScores).length,
          bestDailyScore: bestDailyScore,
          dailyScores: dailyScores,
          updatedAt: now,
          serverValidated: true,
          validationVersion: 1,
        };
      });

      const weeklySaved = weeklyTx.snapshot.val() || {};

      await sessionRef.update({
        submittedAt: now,
        lastSubmittedScore: Number(saved.score || score),
        lastSubmittedSecondsLeft: Number(saved.secondsLeft ?? secondsLeft),
      });
      // No per-submission log: the result is stored above, and a log line per play
      // (with the uid) only adds Cloud Logging volume.
      return {
        ok: true,
        accepted: accepted,
        score: Number(saved.score || score),
        successRate: Number(saved.successRate ?? successRate),
        secondsLeft: Number(saved.secondsLeft ?? secondsLeft),
        streak: Number(saved.streak ?? serverStreak),
        weekKey: weekKey,
        weeklyScore: Number(weeklySaved.score || savedScore),
      };
    },
);

// LINKBALL_05B_DAILY_AUTHORITY_END


// LINKBALL_16_3C_TRUSTED_RANKED_AUTHORITY_START

const LB_RANKED_DEFAULT_ELO = 1000;
const LB_RANKED_K_FACTOR = 32;
const LB_RANKED_VALIDATION_VERSION = 1;

const LB_RANKED_MODES = {
  shared_xi: "matches",
  grid: "gridMatches",
  cinko: "cinkoMatches",
  five: "fiveMatches",
  career_race: "careerTransferOnline/career_race/rooms",
  transfer_duel: "careerTransferOnline/transfer_duel/rooms",
  mystery_duel: "careerTransferOnline/mystery_duel/rooms",
  fake_club_duel: "careerTransferOnline/fake_club_duel/rooms",
};

/**
 * @param {Object} request
 */
function lbRequireGoogleLinked(request) {
  if (!request.auth || !request.auth.uid) {
    throw new httpsV2.HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const firebase = request.auth.token.firebase || {};
  const identities = firebase.identities || {};
  const googleIds = identities["google.com"];

  if (!Array.isArray(googleIds) || googleIds.length === 0) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "A Google-linked account is required.",
    );
  }
}

/**
 * @param {number} myElo
 * @param {number} opponentElo
 * @return {number}
 */
function lbRankedExpectedScore(myElo, opponentElo) {
  return 1 / (1 + Math.pow(10, (opponentElo - myElo) / 400));
}

/**
 * @param {number} myElo
 * @param {number} opponentElo
 * @param {number} score
 * @return {number}
 */
function lbRankedNextElo(myElo, opponentElo, score) {
  const expected = lbRankedExpectedScore(myElo, opponentElo);
  return Math.round(
      myElo + LB_RANKED_K_FACTOR * (score - expected),
  );
}

/**
 * @param {Object|null|undefined} raw
 * @return {Object}
 */
function lbRankedModeStat(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  return {
    wins: Number.isFinite(Number(data.wins)) ? Number(data.wins) : 0,
    losses: Number.isFinite(Number(data.losses)) ? Number(data.losses) : 0,
    draws: Number.isFinite(Number(data.draws)) ? Number(data.draws) : 0,
  };
}

/**
 * @param {Object|null|undefined} raw
 * @return {Object}
 */
function lbRankedModeStats(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  return {
    ...Object.fromEntries(require("./pvp_engine").MODES.map((mode) => [mode, lbRankedModeStat(data[mode])])),
    shared_xi: lbRankedModeStat(data.shared_xi),
    grid: lbRankedModeStat(data.grid),
    cinko: lbRankedModeStat(data.cinko),
    five: lbRankedModeStat(data.five),
    career_race: lbRankedModeStat(data.career_race),
    transfer_duel: lbRankedModeStat(data.transfer_duel),
    mystery_duel: lbRankedModeStat(data.mystery_duel),
    fake_club_duel: lbRankedModeStat(data.fake_club_duel),
  };
}

/**
 * @param {Object|null|undefined} raw
 * @return {Object}
 */
function lbRankedProfile(raw, now = Date.now()) {
  const data = raw && typeof raw === "object" ? raw : {};
  const elo = Number.isFinite(Number(data.elo)) ?
    Number(data.elo) : LB_RANKED_DEFAULT_ELO;
  const peakElo = Number.isFinite(Number(data.peakElo)) ?
    Math.max(Number(data.peakElo), elo) : elo;
  const base = {
    elo: elo,
    peakElo: peakElo,
    wins: Number.isFinite(Number(data.wins)) ? Number(data.wins) : 0,
    losses: Number.isFinite(Number(data.losses)) ? Number(data.losses) : 0,
    draws: Number.isFinite(Number(data.draws)) ? Number(data.draws) : 0,
    currentWinStreak: Number.isFinite(Number(data.currentWinStreak)) ?
      Number(data.currentWinStreak) : 0,
    bestWinStreak: Number.isFinite(Number(data.bestWinStreak)) ?
      Number(data.bestWinStreak) : 0,
    modeStats: lbRankedModeStats(data.modeStats),
    seasonId: typeof data.seasonId === "string" ? data.seasonId : "",
    seasonPeakElo: Number.isFinite(Number(data.seasonPeakElo)) ?
      Number(data.seasonPeakElo) : elo,
    seasonBadges: data.seasonBadges && typeof data.seasonBadges === "object" ?
      data.seasonBadges : {},
  };
  return require("./ranked_season").rolloverProfile(base, now);
}

/**
 * @param {Object} profile
 * @param {string} result
 * @param {string} mode
 * @param {number} eloAfter
 * @param {number} now
 * @return {Object}
 */
function lbRankedNextProfile(profile, result, mode, eloAfter, now) {
  const modeStats = lbRankedModeStats(profile.modeStats);
  const row = lbRankedModeStat(modeStats[mode]);

  row.wins += result === "win" ? 1 : 0;
  row.losses += result === "loss" ? 1 : 0;
  row.draws += result === "draw" ? 1 : 0;
  modeStats[mode] = row;

  const currentWinStreak =
    result === "win" ? profile.currentWinStreak + 1 : 0;

  const rolled = require("./ranked_season").rolloverProfile(profile, now);
  return {
    elo: eloAfter,
    peakElo: Math.max(rolled.peakElo, eloAfter),
    wins: rolled.wins + (result === "win" ? 1 : 0),
    losses: rolled.losses + (result === "loss" ? 1 : 0),
    draws: rolled.draws + (result === "draw" ? 1 : 0),
    currentWinStreak: currentWinStreak,
    bestWinStreak: Math.max(rolled.bestWinStreak, currentWinStreak),
    modeStats: modeStats,
    seasonId: rolled.seasonId,
    seasonPeakElo: Math.max(rolled.seasonPeakElo || eloAfter, eloAfter),
    seasonBadges: rolled.seasonBadges || {},
    updatedAt: now,
  };
}

/**
 * @param {string} mode
 * @param {Object} match
 * @return {Object}
 */
function lbRankedMatchFacts(mode, match) {
  const player1Uid = String(match.player1Uid || "");
  const player2Uid = String(match.player2Uid || "");

  if (!player1Uid || !player2Uid || player1Uid === player2Uid) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Ranked match participants are invalid.",
    );
  }

  if (match.ranked !== true) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "The match is not ranked.",
    );
  }

  const game = match.game && typeof match.game === "object" ?
    match.game : {};

  if (match.status !== "finished" || game.gameOver !== true) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "The ranked match is not finished.",
    );
  }

  let winnerUid = null;

  if (mode === "shared_xi") {
    const winner = String(game.winner || "");
    if (winner && winner !== "draw") {
      if (winner === player1Uid || winner === match.player1Name) {
        winnerUid = player1Uid;
      } else if (winner === player2Uid || winner === match.player2Name) {
        winnerUid = player2Uid;
      } else {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "The ranked winner cannot be resolved.",
        );
      }
    }
  } else if (game.winnerUid != null) {
    const rawWinner = String(game.winnerUid);
    if (rawWinner !== player1Uid && rawWinner !== player2Uid) {
      throw new httpsV2.HttpsError(
          "failed-precondition",
          "The ranked winner is not a participant.",
      );
    }
    winnerUid = rawWinner;
  }

  const scores = game.scores && typeof game.scores === "object" ?
    game.scores : {};
  const players = match.players && typeof match.players === "object" ?
    match.players : {};

  const player1Score = mode === "shared_xi" ?
    Number((players[player1Uid] || {}).score || 0) :
    Number(scores[player1Uid] || 0);

  const player2Score = mode === "shared_xi" ?
    Number((players[player2Uid] || {}).score || 0) :
    Number(scores[player2Uid] || 0);

  return {
    player1Uid,
    player2Uid,
    winnerUid,
    player1Score,
    player2Score,
  };
}

/**
 * @param {string} uid
 * @param {string} winnerUid
 * @return {string}
 */
function lbRankedResultName(uid, winnerUid) {
  if (!winnerUid) return "draw";
  return uid === winnerUid ? "win" : "loss";
}

/**
 * @param {string} result
 * @return {number}
 */
function lbRankedResultScore(result) {
  if (result === "win") return 1;
  if (result === "loss") return 0;
  return 0.5;
}

/**
 * @param {Object} facts
 * @return {string}
 */
function lbRankedWinnerSlot(facts) {
  if (!facts.winnerUid) return "draw";
  if (facts.winnerUid === facts.player1Uid) return "player1";
  if (facts.winnerUid === facts.player2Uid) return "player2";

  throw new httpsV2.HttpsError(
      "failed-precondition",
      "Ranked winner is not a participant.",
  );
}

/**
 * @param {Object} facts
 * @return {string}
 */
function lbRankedStateSignature(facts) {
  return [
    lbRankedWinnerSlot(facts),
    Math.trunc(facts.player1Score),
    Math.trunc(facts.player2Score),
  ].join("|");
}

/**
 * Turn a caller observation into a canonical server-side attestation.
 *
 * The caller declaration is NEVER used as the result authority. Every field is
 * checked against the server-read finished match first.
 *
 * @param {string} uid
 * @param {Object} data
 * @param {Object} facts
 * @return {Object}
 */
function lbRankedObservation(uid, data, facts) {
  const result = String(data.result || "");
  const opponentUid = String(data.opponentUid || "");
  const myScore = Number(data.myScore);
  const opponentScore = Number(data.opponentScore);

  if (!["win", "loss", "draw"].includes(result)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid ranked result attestation.",
    );
  }

  const expectedOpponent = uid === facts.player1Uid ?
    facts.player2Uid : facts.player1Uid;

  if (opponentUid !== expectedOpponent) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Ranked opponent does not match the stored match.",
    );
  }

  if (!Number.isInteger(myScore) || !Number.isInteger(opponentScore) ||
      myScore < 0 || opponentScore < 0 ||
      myScore > 10000 || opponentScore > 10000) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Ranked score attestation is invalid.",
    );
  }

  const expectedResult = lbRankedResultName(uid, facts.winnerUid);
  const expectedMyScore = uid === facts.player1Uid ?
    facts.player1Score : facts.player2Score;
  const expectedOpponentScore = uid === facts.player1Uid ?
    facts.player2Score : facts.player1Score;

  if (result !== expectedResult ||
      myScore !== expectedMyScore ||
      opponentScore !== expectedOpponentScore) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Ranked observation does not match the stored final state.",
    );
  }

  return {
    result: result,
    winnerSlot: lbRankedWinnerSlot(facts),
    player1Score: facts.player1Score,
    player2Score: facts.player2Score,
    stateSignature: lbRankedStateSignature(facts),
    observedAt: Date.now(),
    serverValidated: true,
    validationVersion: LB_RANKED_VALIDATION_VERSION,
  };
}

/**
 * @param {Object} rawUser
 * @param {Object} trusted
 * @param {Object} context
 * @return {Object}
 */
function lbRankedUserMirror(rawUser, trusted, context) {
  const user = rawUser && typeof rawUser === "object" ? rawUser : {};
  const history = user.matchHistory &&
      typeof user.matchHistory === "object" ?
    {...user.matchHistory} : {};
  const recorded = user.recordedMatches &&
      typeof user.recordedMatches === "object" ?
    {...user.recordedMatches} : {};

  history[context.matchId] = {
    result: context.result,
    opponentName: context.opponentName,
    myScore: context.myScore,
    opponentScore: context.opponentScore,
    playedAt: context.now,
    eloBefore: context.eloBefore,
    eloAfter: context.eloAfter,
    eloDelta: context.eloAfter - context.eloBefore,
    serverValidated: true,
    validationVersion: LB_RANKED_VALIDATION_VERSION,
  };

  const historyKeys = Object.keys(history);
  historyKeys.sort((a, b) => {
    const av = Number((history[a] || {}).playedAt || 0);
    const bv = Number((history[b] || {}).playedAt || 0);
    return bv - av;
  });
  for (const key of historyKeys.slice(15)) {
    delete history[key];
  }

  recorded[context.matchId] = context.result;
  const recordedKeys = Object.keys(recorded);
  for (const key of recordedKeys.slice(0, Math.max(0, recordedKeys.length - 50))) {
    delete recorded[key];
  }

  return {
    elo: trusted.elo,
    wins: trusted.wins,
    losses: trusted.losses,
    draws: trusted.draws,
    seasonId: trusted.seasonId || "",
    seasonBadges: trusted.seasonBadges || {},
    matchHistory: history,
    recordedMatches: recorded,
    updatedAt: context.now,
  };
}

/**
 * @param {Object} user
 * @param {Object} trusted
 * @param {number} now
 * @return {Object}
 */
function lbRankedLeaderboardProjection(user, trusted, now) {
  const profile = user && typeof user === "object" ? user : {};
  return {
    displayName: String(profile.displayName || "Oyuncu").slice(0, 32),
    normalizedName: profile.normalizedName || null,
    avatarId: profile.avatarId || "starter_ball",
    frameId: cosmeticsStore.isValidFrameId(profile.frameId) ?
      profile.frameId : "",
    kitId: typeof profile.kitId === "string" ?
      profile.kitId.trim().slice(0, 64) : "",
    elo: trusted.elo,
    wins: trusted.wins,
    losses: trusted.losses,
    draws: trusted.draws,
    played: trusted.wins + trusted.losses + trusted.draws,
    updatedAt: now,
    serverValidated: true,
    validationVersion: LB_RANKED_VALIDATION_VERSION,
  };
}

exports.submitRankedResult = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const data = request.data || {};
      const mode = String(data.mode || "");
      const matchId = String(data.matchId || "").trim();

      if (["shared_xi", "grid", "cinko", "five"].includes(mode)) {
        throw new httpsV2.HttpsError("failed-precondition",
            "Eski online sonuç yolu kapatıldı. Güncel maç ekranını kullan.");
      }

      if (!Object.prototype.hasOwnProperty.call(LB_RANKED_MODES, mode)) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Unknown ranked mode.",
        );
      }

      if (!/^[A-Za-z0-9_-]{3,180}$/.test(matchId)) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid match id.",
        );
      }

      const uid = request.auth.uid;
      const db = getDatabase();
      const matchPath = LB_RANKED_MODES[mode] + "/" + matchId;
      const matchSnap = await db.ref(matchPath).get();

      if (!matchSnap.exists() || !matchSnap.val()) {
        throw new httpsV2.HttpsError(
            "not-found",
            "Ranked match was not found.",
        );
      }

      const match = matchSnap.val();
      if (["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"].includes(mode)) {
        if (![match.host, match.guest].includes(uid)) {
          throw new httpsV2.HttpsError("permission-denied", "Bu maçın oyuncusu değilsin.");
        }
        if (match.status !== "finished" || match.ranked !== true) {
          throw new httpsV2.HttpsError("failed-precondition", "Sunucuda tamamlanan dereceli maç gerekli.");
        }
        await lbSettleCareerTransferRanked(match);
        return {ok: true, pendingOpponent: false, result: lbRankedResultName(uid, match.winner)};
      }
      let facts = lbRankedMatchFacts(mode, match);

      if (uid !== facts.player1Uid && uid !== facts.player2Uid) {
        throw new httpsV2.HttpsError(
            "permission-denied",
            "Only ranked match participants may settle the result.",
        );
      }

      const settlementRef = db.ref(
          "rankedState/settlements/" + mode + "/" + matchId,
      );
      const previous = await settlementRef.get();

      if (previous.exists() && previous.val()) {
        const settled = previous.val();
        const mySide = uid === facts.player1Uid ? "player1" : "player2";
        return {
          ok: true,
          alreadySettled: true,
          pendingOpponent: false,
          result: settled[mySide + "Result"] || "draw",
          myElo: Number(settled[mySide + "EloAfter"] || LB_RANKED_DEFAULT_ELO),
          eloDelta: Number(settled[mySide + "EloDelta"] || 0),
        };
      }

      const observation = lbRankedObservation(uid, data, facts);
      const otherUid = uid === facts.player1Uid ?
        facts.player2Uid : facts.player1Uid;
      const attestationBase =
        "rankedState/attestations/" + mode + "/" + matchId;

      await db.ref(attestationBase + "/" + uid).set(observation);

      const peerSnap = await db.ref(attestationBase + "/" + otherUid).get();

      if (!peerSnap.exists() || !peerSnap.val()) {
        const eloSnap = await db.ref(
            "rankedState/profiles/" + uid + "/elo",
        ).get();

        return {
          ok: true,
          alreadySettled: false,
          pendingOpponent: true,
          result: observation.result,
          myElo: Number(eloSnap.val() || LB_RANKED_DEFAULT_ELO),
          eloDelta: 0,
        };
      }

      const peer = peerSnap.val();
      if (peer.serverValidated !== true ||
          Number(peer.validationVersion || 0) <
            LB_RANKED_VALIDATION_VERSION ||
          peer.stateSignature !== observation.stateSignature) {
        throw new httpsV2.HttpsError(
            "aborted",
            "Ranked participant attestations do not match.",
        );
      }

      // Close the read/attest/settle time-of-check window with one final read.
      const finalMatchSnap = await db.ref(matchPath).get();
      if (!finalMatchSnap.exists() || !finalMatchSnap.val()) {
        throw new httpsV2.HttpsError(
            "not-found",
            "Ranked match disappeared before settlement.",
        );
      }

      const finalFacts = lbRankedMatchFacts(mode, finalMatchSnap.val());
      if (lbRankedStateSignature(finalFacts) !== observation.stateSignature) {
        throw new httpsV2.HttpsError(
            "aborted",
            "Ranked final state changed during attestation.",
        );
      }
      facts = finalFacts;

      const userSnaps = await Promise.all([
        db.ref("users/" + facts.player1Uid).get(),
        db.ref("users/" + facts.player2Uid).get(),
      ]);
      const user1 = userSnaps[0].exists() ? userSnaps[0].val() : {};
      const user2 = userSnaps[1].exists() ? userSnaps[1].val() : {};
      const now = Date.now();

      const stateRef = db.ref("rankedState");
      const tx = await stateRef.transaction((current) => {
        const state = current && typeof current === "object" ?
          {...current} : {};
        const profiles = state.profiles &&
            typeof state.profiles === "object" ?
          {...state.profiles} : {};
        const settlements = state.settlements &&
            typeof state.settlements === "object" ?
          {...state.settlements} : {};
        const modeSettlements = settlements[mode] &&
            typeof settlements[mode] === "object" ?
          {...settlements[mode]} : {};

        if (modeSettlements[matchId]) {
          return;
        }

        const p1 = lbRankedProfile(profiles[facts.player1Uid]);
        const p2 = lbRankedProfile(profiles[facts.player2Uid]);
        const p1Result = lbRankedResultName(
            facts.player1Uid,
            facts.winnerUid,
        );
        const p2Result = lbRankedResultName(
            facts.player2Uid,
            facts.winnerUid,
        );

        const p1After = lbRankedNextElo(
            p1.elo,
            p2.elo,
            lbRankedResultScore(p1Result),
        );
        const p2After = lbRankedNextElo(
            p2.elo,
            p1.elo,
            lbRankedResultScore(p2Result),
        );

        const next1 = lbRankedNextProfile(
            p1,
            p1Result,
            mode,
            p1After,
            now,
        );
        const next2 = lbRankedNextProfile(
            p2,
            p2Result,
            mode,
            p2After,
            now,
        );

        profiles[facts.player1Uid] = next1;
        profiles[facts.player2Uid] = next2;

        modeSettlements[matchId] = {
          matchId,
          mode,
          player1Uid: facts.player1Uid,
          player2Uid: facts.player2Uid,
          winnerUid: facts.winnerUid,
          player1Result: p1Result,
          player2Result: p2Result,
          player1EloBefore: p1.elo,
          player2EloBefore: p2.elo,
          player1EloAfter: p1After,
          player2EloAfter: p2After,
          player1EloDelta: p1After - p1.elo,
          player2EloDelta: p2After - p2.elo,
          settledAt: now,
          serverValidated: true,
          validationVersion: LB_RANKED_VALIDATION_VERSION,
        };

        settlements[mode] = modeSettlements;
        state.profiles = profiles;
        state.settlements = settlements;
        return state;
      });

      let settlement;
      let trusted1;
      let trusted2;

      if (tx.committed) {
        const state = tx.snapshot.val() || {};
        settlement =
          (((state.settlements || {})[mode] || {})[matchId]) || null;
        trusted1 = (state.profiles || {})[facts.player1Uid] || null;
        trusted2 = (state.profiles || {})[facts.player2Uid] || null;
      } else {
        const settledSnap = await settlementRef.get();
        settlement = settledSnap.val();

        const trustedSnaps = await Promise.all([
          db.ref("rankedState/profiles/" + facts.player1Uid).get(),
          db.ref("rankedState/profiles/" + facts.player2Uid).get(),
        ]);
        trusted1 = trustedSnaps[0].val();
        trusted2 = trustedSnaps[1].val();
      }

      if (!settlement || !trusted1 || !trusted2) {
        throw new httpsV2.HttpsError(
            "aborted",
            "Ranked settlement could not be finalized.",
        );
      }

      const p1Name = String(user1.displayName || match.player1Name || "Oyuncu");
      const p2Name = String(user2.displayName || match.player2Name || "Oyuncu");

      const p1Context = {
        matchId,
        result: settlement.player1Result,
        opponentName: p2Name,
        myScore: facts.player1Score,
        opponentScore: facts.player2Score,
        now,
        eloBefore: settlement.player1EloBefore,
        eloAfter: settlement.player1EloAfter,
      };
      const p2Context = {
        matchId,
        result: settlement.player2Result,
        opponentName: p1Name,
        myScore: facts.player2Score,
        opponentScore: facts.player1Score,
        now,
        eloBefore: settlement.player2EloBefore,
        eloAfter: settlement.player2EloAfter,
      };

      const mirror1 = lbRankedUserMirror(user1, trusted1, p1Context);
      const mirror2 = lbRankedUserMirror(user2, trusted2, p2Context);

      const updates = {};
      for (const [key, value] of Object.entries(mirror1)) {
        updates["users/" + facts.player1Uid + "/" + key] = value;
      }
      for (const [key, value] of Object.entries(mirror2)) {
        updates["users/" + facts.player2Uid + "/" + key] = value;
      }

      updates["globalLeaderboard/" + facts.player1Uid] =
        lbRankedLeaderboardProjection(user1, trusted1, now);
      updates["globalLeaderboard/" + facts.player2Uid] =
        lbRankedLeaderboardProjection(user2, trusted2, now);

      await db.ref().update(updates);

      const mySide = uid === facts.player1Uid ? "player1" : "player2";

      return {
        ok: true,
        alreadySettled: !tx.committed,
        pendingOpponent: false,
        result: settlement[mySide + "Result"],
        myElo: settlement[mySide + "EloAfter"],
        eloDelta: settlement[mySide + "EloDelta"],
      };
    },
);

// LINKBALL_16_3C_TRUSTED_RANKED_AUTHORITY_END


// LINKBALL_16_4B_FRIENDS_FOUNDATION_START

const LB_SOCIAL_MAX_FRIENDS = 250;
const LB_SOCIAL_MAX_OUTGOING_REQUESTS = 30;
const storeCollection = require("./store_collection");
const cosmeticsStore = require("./cosmetics_store");
const LB_SOCIAL_AVATAR_IDS = new Set([
  ...storeCollection.avatarIds,
  "starter_ball",
  "captain_shield",
  "keeper_glove",
  "playmaker_star",
  "speedster_bolt",
  "tactician_board",
  "night_owl",
  "champion_cup",
]);

/**
 * @param {string} value
 * @return {string}
 */
function lbSocialNormalizeNickname(value) {
  let text = String(value || "").trim();

  const replacements = {
    "Ç": "c",
    "ç": "c",
    "Ğ": "g",
    "ğ": "g",
    "İ": "i",
    "I": "i",
    "ı": "i",
    "Ö": "o",
    "ö": "o",
    "Ş": "s",
    "ş": "s",
    "Ü": "u",
    "ü": "u",
  };

  for (const [from, to] of Object.entries(replacements)) {
    text = text.split(from).join(to);
  }

  return text.toLowerCase();
}

/**
 * @param {Object} raw
 * @param {string} normalizedName
 * @return {string}
 */
function lbSocialDisplayName(raw, normalizedName) {
  const value = String((raw || {}).displayName || "").trim();
  const pattern =
    /^[A-Za-z0-9ÇĞİÖŞÜçğıöşü][A-Za-z0-9_ÇĞİÖŞÜçğıöşü]{2,15}$/u;

  if (pattern.test(value)) return value;
  return normalizedName;
}

/**
 * @param {string} raw
 * @return {string}
 */
function lbSocialAvatarId(raw) {
  const value = String(raw || "").trim();
  if (LB_SOCIAL_AVATAR_IDS.has(value)) return value;
  return "starter_ball";
}

/**
 * @param {string} uid
 * @return {Promise<boolean>}
 */
async function lbSocialHasGoogleProvider(uid) {
  try {
    const authUser = await getAuth().getUser(uid);
    return authUser.providerData.some(
        (provider) => provider.providerId === "google.com",
    );
  } catch (error) {
    if (error && error.code === "auth/user-not-found") {
      return false;
    }
    throw error;
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object|null>}
 */
async function lbSocialBuildPublicProfile(db, uid) {
  if (!await lbSocialHasGoogleProvider(uid)) {
    return null;
  }

  const userSnap = await db.ref("users/" + uid).get();
  if (!userSnap.exists() || !userSnap.val()) {
    return null;
  }

  const user = userSnap.val();
  if (!user || typeof user !== "object") return null;
  if (user.nicknameNeedsSetup === true) return null;

  let safeNickname;
  try {
    safeNickname = lbNicknameValidateDisplay(
        user.displayName,
    );
  } catch {
    return null;
  }

  const normalizedName = safeNickname.normalizedName;
  const storedNormalized = lbSocialNormalizeNickname(
      user.normalizedName || "",
  );

  if (storedNormalized !== normalizedName) {
    return null;
  }

  const ownerSnap = await db.ref(
      "usernames/" + normalizedName,
  ).get();

  if (!ownerSnap.exists() || ownerSnap.val() !== uid) {
    return null;
  }

  const rankedSnap = await db.ref(
      "rankedState/profiles/" + uid,
  ).get();
  const ranked = rankedSnap.exists() && rankedSnap.val() ?
    rankedSnap.val() : {};

  const trustedElo = Number.isFinite(Number(ranked.elo)) ?
    Number(ranked.elo) : 1000;

  return {
    uid: uid,
    displayName: lbSocialDisplayName(user, normalizedName),
    normalizedName: normalizedName,
    avatarId: lbSocialAvatarId(user.avatarId),
    kitId: typeof user.kitId === "string" ? user.kitId : "",
    frameId: cosmeticsStore.isValidFrameId(user.frameId) ? user.frameId : "",
    vsCardId: cosmeticsStore.isValidVsCardId(user.vsCardId) ? user.vsCardId : "",
    stageId: cosmeticsStore.isValidStageId(user.stageId) ? user.stageId : "",
    victoryId: cosmeticsStore.isValidVictoryId(user.victoryId) ? user.victoryId : "",
    elo: trustedElo,
    updatedAt: Date.now(),
    profileVersion: 1,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object|null>}
 */
async function lbSocialSyncPublicProfile(db, uid) {
  const projection = await lbSocialBuildPublicProfile(db, uid);
  await db.ref("publicProfiles/" + uid).set(projection);
  return projection;
}

/**
 * @param {string} a
 * @param {string} b
 * @return {string}
 */
function lbSocialPairKey(a, b) {
  const parts = [a, b].sort();
  return crypto.createHash("sha256")
      .update(parts.join("|"))
      .digest("hex");
}

/**
 * @param {string} uid
 * @param {string} otherUid
 * @return {Array<string>}
 */
function lbSocialSortedUids(uid, otherUid) {
  return [uid, otherUid].sort();
}

/**
 * @param {Object|null} raw
 * @param {string} uidA
 * @param {string} uidB
 * @return {Object}
 */
function lbSocialPairState(raw, uidA, uidB) {
  const state = raw && typeof raw === "object" ? {...raw} : {};
  state.uidA = uidA;
  state.uidB = uidB;

  if (!state.blocks || typeof state.blocks !== "object") {
    state.blocks = {};
  } else {
    state.blocks = {...state.blocks};
  }

  return state;
}

/**
 * @param {Object|null} state
 * @param {string} uid
 * @param {string} otherUid
 * @return {string}
 */
function lbSocialRelation(state, uid, otherUid) {
  if (!state || typeof state !== "object") return "none";

  const blocks = state.blocks && typeof state.blocks === "object" ?
    state.blocks : {};

  if (blocks[uid] === true) return "blocked_by_me";
  if (blocks[otherUid] === true) return "blocked_by_them";

  if (state.status === "friends") return "friends";

  if (state.status === "pending") {
    if (state.requesterUid === uid) return "outgoing_pending";
    if (state.requesterUid === otherUid) return "incoming_pending";
  }

  return "none";
}

/**
 * @param {Object|null} state
 * @param {string} uid
 * @return {string|null}
 */
function lbSocialOtherUid(state, uid) {
  if (!state || typeof state !== "object") return null;
  if (state.uidA === uid) return state.uidB || null;
  if (state.uidB === uid) return state.uidA || null;
  return null;
}

/**
 * @param {Object} db
 * @param {string} pairKey
 * @param {string} uidA
 * @param {string} uidB
 * @param {Object|null} state
 * @return {Promise<void>}
 */
async function lbSocialProjectPair(
    db,
    pairKey,
    uidA,
    uidB,
    state,
) {
  const updates = {};

  for (const [left, right] of [[uidA, uidB], [uidB, uidA]]) {
    updates[
        "friendRequestsIncoming/" + left + "/" + right
    ] = null;
    updates[
        "friendRequestsOutgoing/" + left + "/" + right
    ] = null;
    updates["friends/" + left + "/" + right] = null;
    updates["blocks/" + left + "/" + right] = null;
  }

  if (!state || typeof state !== "object") {
    updates[
        "socialState/userPairs/" + uidA + "/" + pairKey
    ] = null;
    updates[
        "socialState/userPairs/" + uidB + "/" + pairKey
    ] = null;
    await db.ref().update(updates);
    return;
  }

  updates[
      "socialState/userPairs/" + uidA + "/" + pairKey
  ] = true;
  updates[
      "socialState/userPairs/" + uidB + "/" + pairKey
  ] = true;

  if (state.status === "pending") {
    const sender = state.requesterUid;
    const target = sender === uidA ? uidB : uidA;

    updates[
        "friendRequestsOutgoing/" + sender + "/" + target
    ] = {
      uid: target,
      pairKey: pairKey,
      createdAt: Number(state.requestedAt || Date.now()),
    };
    updates[
        "friendRequestsIncoming/" + target + "/" + sender
    ] = {
      uid: sender,
      pairKey: pairKey,
      createdAt: Number(state.requestedAt || Date.now()),
    };
  }

  if (state.status === "friends") {
    const since = Number(state.friendsSince || Date.now());

    updates["friends/" + uidA + "/" + uidB] = {
      uid: uidB,
      pairKey: pairKey,
      since: since,
    };
    updates["friends/" + uidB + "/" + uidA] = {
      uid: uidA,
      pairKey: pairKey,
      since: since,
    };
  }

  const blocks = state.blocks && typeof state.blocks === "object" ?
    state.blocks : {};

  if (blocks[uidA] === true) {
    updates["blocks/" + uidA + "/" + uidB] = {
      uid: uidB,
      pairKey: pairKey,
      createdAt: Number(state.blockedAt || Date.now()),
    };
  }

  if (blocks[uidB] === true) {
    updates["blocks/" + uidB + "/" + uidA] = {
      uid: uidA,
      pairKey: pairKey,
      createdAt: Number(state.blockedAt || Date.now()),
    };
  }

  await db.ref().update(updates);
}

/**
 * @param {Object} data
 * @param {string} key
 * @return {string}
 */
function lbSocialTargetUid(data, key) {
  const uid = String((data || {})[key] || "").trim();

  if (!uid || uid.length > 128 || /[.#$[\]/]/.test(uid)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid Linkball user id.",
    );
  }

  return uid;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} path
 * @param {number} maximum
 * @param {string} message
 * @return {Promise<void>}
 */
async function lbSocialRequireBelowLimit(
    db,
    uid,
    path,
    maximum,
    message,
) {
  const snap = await db.ref(path + "/" + uid).get();
  const value = snap.exists() && snap.val() ?
    snap.val() : {};

  const count = value && typeof value === "object" ?
    Object.keys(value).length : 0;

  if (count >= maximum) {
    throw new httpsV2.HttpsError(
        "resource-exhausted",
        message,
    );
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} otherUid
 * @return {Promise<Object>}
 */
/**
 * Runs a social pair transaction. The RTDB SDK first calls the handler with
 * the locally cached value, usually null on a server: returning undefined
 * there aborts the whole transaction, so a request that exists could never be
 * answered. A null is handed back unchanged instead, the server answers with
 * its value and the handler runs again. `update` gets the stored pair and
 * returns the new value (null deletes it) or undefined to leave it.
 * @param {Object} ref
 * @param {function(Object): (Object|null|undefined)} update
 * @return {Promise<Object>} committed, snapshot and applied (update changed it).
 */
async function lbSocialPairTransaction(ref, update) {
  let applied = false;
  const tx = await ref.transaction((current) => {
    applied = false;
    if (current === null) return null;
    if (typeof current !== "object") return;
    const next = update(current);
    if (next === undefined) return;
    applied = true;
    return next;
  });
  return {committed: tx.committed, snapshot: tx.snapshot, applied: tx.committed && applied};
}

async function lbSocialPairSnapshot(db, uid, otherUid) {
  const pairKey = lbSocialPairKey(uid, otherUid);
  const uids = lbSocialSortedUids(uid, otherUid);
  const ref = db.ref("socialState/pairs/" + pairKey);
  const snap = await ref.get();

  return {
    pairKey: pairKey,
    uidA: uids[0],
    uidB: uids[1],
    ref: ref,
    state: snap.exists() && snap.val() ? snap.val() : null,
  };
}

exports.syncPublicProfileProjection = onValueWritten(
    {
      ref: "/users/{uid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      const uid = event.params.uid;
      const db = getDatabase();

      if (!event.data.after.exists()) {
        await db.ref("publicProfiles/" + uid).remove();
        return;
      }

      await lbSocialSyncPublicProfile(db, uid);
    },
);

exports.syncMyPublicProfile = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const profile = await lbSocialSyncPublicProfile(db, uid);

      if (!profile) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Complete your Linkball nickname first.",
        );
      }

      return {
        ok: true,
        profile: profile,
      };
    },
);

exports.searchFriendByNickname = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const normalized = lbSocialNormalizeNickname(
          (request.data || {}).nickname,
      );

      if (!/^[a-z0-9_]{3,16}$/.test(normalized)) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid Linkball nickname.",
        );
      }

      const ownerSnap = await db.ref(
          "usernames/" + normalized,
      ).get();

      if (!ownerSnap.exists() || !ownerSnap.val()) {
        return {
          ok: true,
          found: false,
          relationship: "none",
        };
      }

      const targetUid = String(ownerSnap.val());
      const profile = await lbSocialSyncPublicProfile(
          db,
          targetUid,
      );

      if (!profile) {
        return {
          ok: true,
          found: false,
          relationship: "none",
        };
      }

      if (targetUid === uid) {
        return {
          ok: true,
          found: true,
          relationship: "self",
          profile: profile,
        };
      }

      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          targetUid,
      );
      const relation = lbSocialRelation(
          pair.state,
          uid,
          targetUid,
      );

      if (relation === "blocked_by_them") {
        return {
          ok: true,
          found: false,
          relationship: "none",
        };
      }

      return {
        ok: true,
        found: true,
        relationship: relation,
        profile: profile,
      };
    },
);

exports.sendFriendRequest = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );

      if (uid === targetUid) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "You cannot add yourself.",
        );
      }

      const db = getDatabase();
      const targetProfile = await lbSocialSyncPublicProfile(
          db,
          targetUid,
      );

      if (!targetProfile) {
        throw new httpsV2.HttpsError(
            "not-found",
            "Linkball player was not found.",
        );
      }

      await lbSocialSyncPublicProfile(db, uid);
      await lbSocialRequireBelowLimit(
          db,
          uid,
          "friendRequestsOutgoing",
          LB_SOCIAL_MAX_OUTGOING_REQUESTS,
          "Too many pending friend requests.",
      );
      await lbSocialRequireBelowLimit(
          db,
          uid,
          "friends",
          LB_SOCIAL_MAX_FRIENDS,
          "Friend limit reached.",
      );

      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          targetUid,
      );
      const now = Date.now();
      const currentRelation = lbSocialRelation(
          pair.state,
          uid,
          targetUid,
      );

      if (currentRelation === "none") {
        await lbSafetyConsumeActionLimit(
            db,
            uid,
            "friend_request",
            now,
            LB_SAFETY_FRIEND_REQUEST_WINDOW_MS,
            LB_SAFETY_FRIEND_REQUEST_WINDOW_LIMIT,
        );
        await lbSafetyConsumePairCooldown(
            db,
            uid,
            "friend_request",
            targetUid,
            now,
            LB_SAFETY_FRIEND_REQUEST_PAIR_COOLDOWN_MS,
        );
      }

      const tx = await pair.ref.transaction((current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );
        const relation = lbSocialRelation(
            state,
            uid,
            targetUid,
        );

        if (relation === "blocked_by_me" ||
            relation === "blocked_by_them") {
          return;
        }

        if (relation === "friends" ||
            relation === "outgoing_pending" ||
            relation === "incoming_pending") {
          return state;
        }

        state.status = "pending";
        state.requesterUid = uid;
        state.requestedAt = now;
        state.updatedAt = now;
        delete state.friendsSince;
        delete state.blockedAt;
        return state;
      });

      const state = tx.snapshot.exists() ?
        tx.snapshot.val() : null;
      const relation = lbSocialRelation(
          state,
          uid,
          targetUid,
      );

      if (!tx.committed &&
          (relation === "blocked_by_me" ||
           relation === "blocked_by_them")) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Friend request is unavailable.",
        );
      }

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          state,
      );

      return {
        ok: true,
        relationship: relation,
      };
    },
);

exports.respondFriendRequest = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const senderUid = lbSocialTargetUid(
          request.data,
          "senderUid",
      );
      const accept = (request.data || {}).accept === true;

      if (uid === senderUid) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid friend request.",
        );
      }

      const db = getDatabase();

      if (accept) {
        await lbSocialRequireBelowLimit(
            db,
            uid,
            "friends",
            LB_SOCIAL_MAX_FRIENDS,
            "Friend limit reached.",
        );
        await lbSocialRequireBelowLimit(
            db,
            senderUid,
            "friends",
            LB_SOCIAL_MAX_FRIENDS,
            "The other player's friend list is full.",
        );
      }

      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          senderUid,
      );
      const now = Date.now();

      const tx = await lbSocialPairTransaction(pair.ref, (current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );
        const relation = lbSocialRelation(
            state,
            uid,
            senderUid,
        );

        if (relation !== "incoming_pending") {
          return;
        }

        if (!accept) {
          return null;
        }

        state.status = "friends";
        state.friendsSince = now;
        state.updatedAt = now;
        delete state.requesterUid;
        delete state.requestedAt;
        return state;
      });

      if (!tx.applied) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Friend request is no longer pending.",
        );
      }

      const state = tx.snapshot.exists() ?
        tx.snapshot.val() : null;

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          state,
      );

      await lbSocialSyncPublicProfile(db, uid);
      await lbSocialSyncPublicProfile(db, senderUid);

      return {
        ok: true,
        relationship: accept ? "friends" : "none",
      };
    },
);

exports.cancelFriendRequest = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );
      const db = getDatabase();
      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          targetUid,
      );

      const tx = await lbSocialPairTransaction(pair.ref, (current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );

        if (lbSocialRelation(
            state,
            uid,
            targetUid,
        ) !== "outgoing_pending") {
          return;
        }

        return null;
      });

      if (!tx.applied) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Outgoing request is no longer pending.",
        );
      }

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          null,
      );

      return {
        ok: true,
        relationship: "none",
      };
    },
);

exports.removeFriend = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const friendUid = lbSocialTargetUid(
          request.data,
          "friendUid",
      );
      const db = getDatabase();
      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          friendUid,
      );

      const tx = await lbSocialPairTransaction(pair.ref, (current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );

        if (lbSocialRelation(
            state,
            uid,
            friendUid,
        ) !== "friends") {
          return;
        }

        return null;
      });

      if (!tx.applied) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Friendship no longer exists.",
        );
      }

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          null,
      );

      return {
        ok: true,
        relationship: "none",
      };
    },
);

exports.blockUser = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );

      if (uid === targetUid) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "You cannot block yourself.",
        );
      }

      const db = getDatabase();
      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          targetUid,
      );
      const now = Date.now();

      const tx = await pair.ref.transaction((current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );

        state.blocks[uid] = true;
        state.status = "blocked";
        state.blockedAt = now;
        state.updatedAt = now;
        delete state.requesterUid;
        delete state.requestedAt;
        delete state.friendsSince;
        return state;
      });

      const state = tx.snapshot.val();

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          state,
      );
      await lbSafetyPurgePairInvites(
          db,
          uid,
          targetUid,
      );

      return {
        ok: true,
        relationship: "blocked_by_me",
      };
    },
);

exports.unblockUser = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );
      const db = getDatabase();
      const pair = await lbSocialPairSnapshot(
          db,
          uid,
          targetUid,
      );

      const tx = await lbSocialPairTransaction(pair.ref, (current) => {
        const state = lbSocialPairState(
            current,
            pair.uidA,
            pair.uidB,
        );

        if (state.blocks[uid] !== true) {
          return;
        }

        delete state.blocks[uid];

        if (Object.values(state.blocks).some((value) => value === true)) {
          state.status = "blocked";
          state.updatedAt = Date.now();
          return state;
        }

        return null;
      });

      if (!tx.applied) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Block no longer exists.",
        );
      }

      const state = tx.snapshot.exists() ?
        tx.snapshot.val() : null;

      await lbSocialProjectPair(
          db,
          pair.pairKey,
          pair.uidA,
          pair.uidB,
          state,
      );

      return {
        ok: true,
        relationship: "none",
      };
    },
);

// LINKBALL_16_4B_FRIENDS_FOUNDATION_END

// LINKBALL_16_4D_FRIEND_MATCH_INVITES_START

const LB_SOCIAL_INVITE_TTL_MS = 10 * 60 * 1000;
const LB_SOCIAL_MAX_INCOMING_MATCH_INVITES = 20;
const LB_SOCIAL_INVITE_MODES = new Set([
  "career_race", "transfer_duel", "mystery_duel", "fake_club_duel",
  "club_club",
  "club_country",
  "grid_classic",
  "grid_random",
  "grid_reverse",
  "random_five",
  "cinko",
  "loto",
  "club_manager",
  "letter_duel",
  "player_auction",
]);

/**
 * @param {Object} data
 * @return {string}
 */
function lbSocialInviteMode(data) {
  const mode = String((data || {}).mode || "").trim();

  if (!LB_SOCIAL_INVITE_MODES.has(mode)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unsupported friend match mode.",
    );
  }

  return mode;
}

/**
 * @param {Object} data
 * @return {string}
 */
function lbSocialInviteRoomCode(data) {
  const roomCode = String(
      (data || {}).roomCode || "",
  ).trim().toUpperCase();

  if (!/^[A-Z0-9]{4,8}$/.test(roomCode)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid friend match room.",
    );
  }

  return roomCode;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} targetUid
 * @return {Promise<void>}
 */
async function lbSocialRequireFriends(
    db,
    uid,
    targetUid,
) {
  const pair = await lbSocialPairSnapshot(
      db,
      uid,
      targetUid,
  );

  if (lbSocialRelation(
      pair.state,
      uid,
      targetUid,
  ) !== "friends") {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Players are no longer friends.",
    );
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} mode
 * @param {string} roomCode
 * @param {Object} senderProfile
 * @return {Promise<void>}
 */
async function lbSocialValidateInviteRoom(
    db,
    uid,
    mode,
    roomCode,
    senderProfile,
) {
  if (require("./pvp_engine").MODES.includes(mode)) {
    const room = (await db.ref(`pvpV1/${mode}/rooms/${roomCode}`).get()).val();
    if (!room || room.host !== uid || room.playKind !== "friend" || room.status !== "waiting" ||
      room.guest || room.createdAt + 300000 <= Date.now()) {
      throw new httpsV2.HttpsError("failed-precondition", "Bu moda ait açık bir arkadaş odası gerekli.");
    }
    return;
  }
  if (["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"].includes(mode)) {
    const room = (await db.ref(`careerTransferOnline/${mode}/rooms/${roomCode}`).get()).val();
    if (!room || room.host !== uid || room.ranked || room.status !== "waiting" ||
        room.createdAt + 300000 <= Date.now()) {
      throw new httpsV2.HttpsError("failed-precondition", "Arkadaş odası açık değil.");
    }
    return;
  }
  if (mode === "club_club" ||
      mode === "club_country" ||
      mode === "loto") {
    const snap = await db.ref(
        "rooms/" + roomCode,
    ).get();
    const room = snap.exists() && snap.val() ?
      snap.val() : null;

    const ownsRoom =
      room &&
      (
        room.hostUid === uid ||
        (
          !room.hostUid &&
          room.host === senderProfile.displayName
        )
      );

    if (!room ||
        !ownsRoom ||
        room.status !== "waiting" ||
        room.matchType !== mode) {
      throw new httpsV2.HttpsError(
          "failed-precondition",
          "Friend match room is no longer available.",
      );
    }

    return;
  }

  if (mode === "club_manager") {
    const snap = await db.ref(
        "rooms/" + roomCode,
    ).get();
    const room = snap.exists() && snap.val() ?
      snap.val() : null;

    const ownsRoom =
      room &&
      (
        room.hostUid === uid ||
        (
          !room.hostUid &&
          room.host === senderProfile.displayName
        )
      );
    const players = room &&
      room.players &&
      typeof room.players === "object" ?
      room.players : {};
    const statusAllowed =
      room &&
      (
        room.status === "waiting" ||
        room.status === "squad"
      );

    if (!room ||
        !ownsRoom ||
        room.mode !== "clubManager" ||
        !statusAllowed ||
        Object.keys(players).length >= 2) {
      throw new httpsV2.HttpsError(
          "failed-precondition",
          "Club Manager room is no longer available.",
      );
    }

    return;
  }

  let root = "";
  if (mode.startsWith("grid_")) root = "gridMatches";
  if (mode === "random_five") root = "fiveMatches";
  if (mode === "cinko") root = "cinkoMatches";

  if (!root) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unsupported friend match mode.",
    );
  }

  const snap = await db.ref(
      root + "/" + roomCode,
  ).get();
  const match = snap.exists() && snap.val() ?
    snap.val() : null;

  if (!match ||
      match.status !== "waiting" ||
      match.player1Uid !== uid ||
      match.player2Uid != null) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Friend match room is no longer available.",
    );
  }

  if (mode.startsWith("grid_")) {
    const expectedSubtype = mode.substring("grid_".length);

    if (String(match.subType || "") !== expectedSubtype) {
      throw new httpsV2.HttpsError(
          "failed-precondition",
          "Grid invite mode does not match the room.",
      );
    }
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} inviteId
 * @return {Promise<Object>}
 */
async function lbSocialLoadInvite(
    db,
    uid,
    inviteId,
) {
  const ref = db.ref(
      "matchInvites/" + uid + "/" + inviteId,
  );
  const snap = await ref.get();

  if (!snap.exists() || !snap.val()) {
    throw new httpsV2.HttpsError(
        "not-found",
        "Friend match invite was not found.",
    );
  }

  return {
    invite: snap.val(),
  };
}

exports.sendFriendMatchInvite = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );

      if (uid === targetUid) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "You cannot invite yourself.",
        );
      }

      const mode = lbSocialInviteMode(request.data);
      const roomCode = lbSocialInviteRoomCode(request.data);
      const db = getDatabase();

      await lbSocialRequireFriends(
          db,
          uid,
          targetUid,
      );

      const senderProfile = await lbSocialSyncPublicProfile(
          db,
          uid,
      );

      if (!senderProfile) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Linkball social profile is unavailable.",
        );
      }

      await lbSocialValidateInviteRoom(
          db,
          uid,
          mode,
          roomCode,
          senderProfile,
      );

      await lbSocialRequireBelowLimit(
          db,
          targetUid,
          "matchInvites",
          LB_SOCIAL_MAX_INCOMING_MATCH_INVITES,
          "The player has too many pending match invites.",
      );

      const now = Date.now();
      await lbSafetyConsumeActionLimit(
          db,
          uid,
          "match_invite",
          now,
          LB_SAFETY_INVITE_WINDOW_MS,
          LB_SAFETY_INVITE_WINDOW_LIMIT,
      );
      await lbSafetyConsumePairCooldown(
          db,
          uid,
          "match_invite",
          targetUid,
          now,
          LB_SAFETY_INVITE_PAIR_COOLDOWN_MS,
      );

      const inviteId = crypto.randomBytes(12).toString("hex");
      const invite = {
        inviteId: inviteId,
        senderUid: uid,
        senderDisplayName: senderProfile.displayName,
        senderAvatarId: senderProfile.avatarId,
        senderFrameId: senderProfile.frameId || "",
        senderKitId: senderProfile.kitId || "",
        senderVsCardId: senderProfile.vsCardId || "",
        senderElo: senderProfile.elo,
        mode: mode,
        roomCode: roomCode,
        createdAt: now,
        expiresAt: now + LB_SOCIAL_INVITE_TTL_MS,
      };

      const updates = {};
      updates[
          "matchInvites/" + targetUid + "/" + inviteId
      ] = invite;
      updates[
          "socialState/userInvites/" + uid + "/" + inviteId
      ] = targetUid;

      await db.ref().update(updates);

      return {
        ok: true,
        inviteId: inviteId,
        expiresAt: invite.expiresAt,
      };
    },
);

exports.acceptFriendMatchInvite = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const inviteId = lbSocialTargetUid(
          request.data,
          "inviteId",
      );
      const db = getDatabase();

      const loaded = await lbSocialLoadInvite(
          db,
          uid,
          inviteId,
      );
      const invite = loaded.invite;
      const senderUid = String(
          invite.senderUid || "",
      );

      if (!senderUid ||
          Number(invite.expiresAt || 0) <= Date.now()) {
        const updates = {};
        updates[
            "matchInvites/" + uid + "/" + inviteId
        ] = null;

        if (senderUid) {
          updates[
              "socialState/userInvites/" +
            senderUid +
            "/" +
            inviteId
          ] = null;
        }

        await db.ref().update(updates);

        throw new httpsV2.HttpsError(
            "deadline-exceeded",
            "Friend match invite expired.",
        );
      }

      await lbSocialRequireFriends(
          db,
          uid,
          senderUid,
      );

      const senderProfile = await lbSocialSyncPublicProfile(
          db,
          senderUid,
      );

      if (!senderProfile) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Inviter profile is unavailable.",
        );
      }

      await lbSocialValidateInviteRoom(
          db,
          senderUid,
          String(invite.mode || ""),
          String(invite.roomCode || ""),
          senderProfile,
      );

      const updates = {};
      updates[
          "matchInvites/" + uid + "/" + inviteId
      ] = null;
      updates[
          "socialState/userInvites/" +
        senderUid +
        "/" +
        inviteId
      ] = null;

      await db.ref().update(updates);

      return {
        ok: true,
        invite: invite,
      };
    },
);

exports.declineFriendMatchInvite = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const inviteId = lbSocialTargetUid(
          request.data,
          "inviteId",
      );
      const db = getDatabase();

      const loaded = await lbSocialLoadInvite(
          db,
          uid,
          inviteId,
      );
      const senderUid = String(
          loaded.invite.senderUid || "",
      );

      const updates = {};
      updates[
          "matchInvites/" + uid + "/" + inviteId
      ] = null;

      if (senderUid) {
        updates[
            "socialState/userInvites/" +
          senderUid +
          "/" +
          inviteId
        ] = null;
      }

      await db.ref().update(updates);

      return {
        ok: true,
      };
    },
);

// LINKBALL_16_4D_FRIEND_MATCH_INVITES_END

// LINKBALL_16_11B_SOCIAL_SAFETY_FOUNDATION_START

const LB_SAFETY_REPORT_CATEGORIES = new Set([
  "harassment",
  "hate_speech",
  "cheating",
  "inappropriate_name",
  "spam",
  "other",
]);
const LB_SAFETY_REPORT_STATUSES = new Set([
  "open",
  "reviewing",
  "actioned",
  "closed",
]);
const LB_SAFETY_REPORT_SOURCES = new Set([
  "profile",
  "friends",
  "match_invite",
  "match",
  "other",
]);
const LB_SAFETY_REPORT_WINDOW_MS = 15 * 60 * 1000;
const LB_SAFETY_REPORT_WINDOW_LIMIT = 5;
const LB_SAFETY_REPORT_DAILY_LIMIT = 15;
const LB_SAFETY_REPORT_TARGET_COOLDOWN_MS = 5 * 60 * 1000;
const LB_SAFETY_REPORT_LIST_LIMIT = 30;
const LB_SAFETY_FRIEND_REQUEST_WINDOW_MS = 15 * 60 * 1000;
const LB_SAFETY_FRIEND_REQUEST_WINDOW_LIMIT = 10;
const LB_SAFETY_FRIEND_REQUEST_PAIR_COOLDOWN_MS = 60 * 1000;
const LB_SAFETY_INVITE_WINDOW_MS = 5 * 60 * 1000;
const LB_SAFETY_INVITE_WINDOW_LIMIT = 10;
const LB_SAFETY_INVITE_PAIR_COOLDOWN_MS = 30 * 1000;

/**
 * @param {string} value
 * @param {boolean} allowWhitespace
 * @return {boolean}
 */
function lbSafetyHasControlChars(value, allowWhitespace) {
  for (let i = 0; i < value.length; i += 1) {
    const code = value.charCodeAt(i);

    if (code === 0x7F) return true;
    if (code >= 0x20) continue;

    if (allowWhitespace &&
        (code === 0x09 || code === 0x0A || code === 0x0D)) {
      continue;
    }

    return true;
  }

  return false;
}

/**
 * @param {Object} data
 * @param {string} field
 * @param {number} maxLength
 * @param {boolean} allowWhitespace
 * @return {string|null}
 */
function lbSafetyOptionalText(
    data,
    field,
    maxLength,
    allowWhitespace,
) {
  const value = String((data || {})[field] || "").trim();
  if (!value) return null;

  if (lbTextLength(value) > maxLength ||
      lbSafetyHasControlChars(value, allowWhitespace)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid " + field + ".",
    );
  }

  return value;
}

/**
 * @param {Object} data
 * @return {string}
 */
function lbSafetyReportCategory(data) {
  const category = String((data || {}).category || "").trim();

  if (!LB_SAFETY_REPORT_CATEGORIES.has(category)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unsupported player report category.",
    );
  }

  return category;
}

/**
 * @param {Object} data
 * @return {string}
 */
function lbSafetyReportSource(data) {
  const source = String(
      (data || {}).sourceContext || "other",
  ).trim();

  if (!LB_SAFETY_REPORT_SOURCES.has(source)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unsupported player report source.",
    );
  }

  return source;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} action
 * @param {number} now
 * @param {number} windowMs
 * @param {number} maximum
 * @return {Promise<void>}
 */
async function lbSafetyConsumeActionLimit(
    db,
    uid,
    action,
    now,
    windowMs,
    maximum,
) {
  const ref = db.ref(
      "safetyState/actionLimits/" + uid + "/" + action,
  );
  let blocked = false;

  const tx = await ref.transaction((raw) => {
    const state = raw && typeof raw === "object" ? {...raw} : {};
    let windowStart = Number(state.windowStart || 0);
    let count = Number(state.count || 0);

    if (!Number.isFinite(windowStart) ||
        !Number.isFinite(count) ||
        now < windowStart ||
        now - windowStart >= windowMs) {
      windowStart = now;
      count = 0;
    }

    if (count >= maximum) {
      blocked = true;
      return;
    }

    return {
      windowStart: windowStart,
      count: count + 1,
      lastActionAt: now,
    };
  });

  if (!tx.committed || blocked) {
    throw new httpsV2.HttpsError(
        "resource-exhausted",
        "Too many social actions. Please try again later.",
    );
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} action
 * @param {string} targetUid
 * @param {number} now
 * @param {number} cooldownMs
 * @return {Promise<void>}
 */
async function lbSafetyConsumePairCooldown(
    db,
    uid,
    action,
    targetUid,
    now,
    cooldownMs,
) {
  const ref = db.ref(
      "safetyState/pairCooldowns/" +
      uid + "/" + action + "/" + targetUid,
  );
  let blocked = false;

  const tx = await ref.transaction((raw) => {
    const lastAt = raw && typeof raw === "object" ?
      Number(raw.lastAt || 0) : 0;

    if (Number.isFinite(lastAt) &&
        lastAt > 0 &&
        now >= lastAt &&
        now - lastAt < cooldownMs) {
      blocked = true;
      return;
    }

    return {
      lastAt: now,
    };
  });

  if (!tx.committed || blocked) {
    throw new httpsV2.HttpsError(
        "resource-exhausted",
        "Please wait before repeating this action.",
    );
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {number} now
 * @return {Promise<void>}
 */
async function lbSafetyConsumeReportLimit(db, uid, now) {
  const ref = db.ref("safetyState/reportLimits/" + uid);
  const dayKey = new Date(now).toISOString().slice(0, 10);
  let blocked = false;

  const tx = await ref.transaction((raw) => {
    const state = raw && typeof raw === "object" ? {...raw} : {};
    let windowStart = Number(state.windowStart || 0);
    let windowCount = Number(state.windowCount || 0);

    if (!Number.isFinite(windowStart) ||
        !Number.isFinite(windowCount) ||
        now < windowStart ||
        now - windowStart >= LB_SAFETY_REPORT_WINDOW_MS) {
      windowStart = now;
      windowCount = 0;
    }

    let dailyCount = state.dayKey === dayKey ?
      Number(state.dailyCount || 0) : 0;

    if (!Number.isFinite(dailyCount)) dailyCount = 0;

    if (windowCount >= LB_SAFETY_REPORT_WINDOW_LIMIT ||
        dailyCount >= LB_SAFETY_REPORT_DAILY_LIMIT) {
      blocked = true;
      return;
    }

    return {
      windowStart: windowStart,
      windowCount: windowCount + 1,
      dayKey: dayKey,
      dailyCount: dailyCount + 1,
      lastReportAt: now,
    };
  });

  if (!tx.committed || blocked) {
    throw new httpsV2.HttpsError(
        "resource-exhausted",
        "Too many player reports. Please try again later.",
    );
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} targetUid
 * @return {Promise<void>}
 */
async function lbSafetyPurgePairInvites(db, uid, targetUid) {
  const updates = {};

  for (const pair of [
    [uid, targetUid],
    [targetUid, uid],
  ]) {
    const senderUid = pair[0];
    const receiverUid = pair[1];
    const snap = await db.ref(
        "socialState/userInvites/" + senderUid,
    ).get();

    if (!snap.exists() || !snap.val()) continue;

    for (const [inviteId, rawTarget] of Object.entries(snap.val())) {
      if (String(rawTarget || "") !== receiverUid) continue;

      updates[
          "socialState/userInvites/" + senderUid + "/" + inviteId
      ] = null;
      updates[
          "matchInvites/" + receiverUid + "/" + inviteId
      ] = null;
    }
  }

  if (Object.keys(updates).length > 0) {
    await db.ref().update(updates);
  }
}

/**
 * @param {Object} report
 * @return {Object}
 */
function lbSafetyReportProjection(report) {
  return {
    reportId: report.reportId,
    targetUid: report.targetUid,
    targetDisplayName: report.targetDisplayName,
    targetAvatarId: report.targetAvatarId,
    category: report.category,
    sourceContext: report.sourceContext,
    modeId: report.modeId,
    status: report.status,
    createdAt: report.createdAt,
    updatedAt: report.updatedAt,
  };
}

exports.reportPlayer = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const targetUid = lbSocialTargetUid(
          request.data,
          "targetUid",
      );

      if (uid === targetUid) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "You cannot report yourself.",
        );
      }

      const category = lbSafetyReportCategory(request.data);
      const sourceContext = lbSafetyReportSource(request.data);
      const description = lbSafetyOptionalText(
          request.data,
          "description",
          500,
          true,
      );
      const modeId = lbSafetyOptionalText(
          request.data,
          "modeId",
          64,
          false,
      );

      const db = getDatabase();
      const targetProfile = await lbSocialSyncPublicProfile(
          db,
          targetUid,
      );

      if (!targetProfile) {
        throw new httpsV2.HttpsError(
            "not-found",
            "Linkball player was not found.",
        );
      }

      const now = Date.now();
      await lbSafetyConsumePairCooldown(
          db,
          uid,
          "player_report",
          targetUid,
          now,
          LB_SAFETY_REPORT_TARGET_COOLDOWN_MS,
      );
      await lbSafetyConsumeReportLimit(db, uid, now);

      const reportRef = db.ref("safetyReports").push();
      const reportId = reportRef.key;

      if (!reportId) {
        throw new httpsV2.HttpsError(
            "internal",
            "Could not create player report.",
        );
      }

      const report = {
        reportId: reportId,
        reporterUid: uid,
        targetUid: targetUid,
        targetDisplayName: targetProfile.displayName,
        targetAvatarId: targetProfile.avatarId,
        category: category,
        description: description,
        sourceContext: sourceContext,
        modeId: modeId,
        status: "open",
        createdAt: now,
        updatedAt: now,
        schemaVersion: 1,
      };
      const projection = lbSafetyReportProjection(report);
      const updates = {};

      updates["safetyReports/" + reportId] = report;
      updates[
          "safetyReportIndex/" + uid + "/" + reportId
      ] = projection;
      updates[
          "safetyReportsByTarget/" + targetUid + "/" + reportId
      ] = true;

      await db.ref().update(updates);

      return {
        ok: true,
        report: projection,
      };
    },
);

exports.getMyPlayerReports = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const snap = await db.ref(
          "safetyReportIndex/" + uid,
      ).get();

      if (!snap.exists() || !snap.val()) {
        return {
          ok: true,
          reports: [],
        };
      }

      const reports = Object.values(snap.val())
          .filter((item) => item && typeof item === "object")
          .filter((item) =>
            LB_SAFETY_REPORT_CATEGORIES.has(
                String(item.category || ""),
            ) &&
            LB_SAFETY_REPORT_STATUSES.has(
                String(item.status || ""),
            ),
          )
          .sort((a, b) =>
            Number(b.createdAt || 0) - Number(a.createdAt || 0),
          )
          .slice(0, LB_SAFETY_REPORT_LIST_LIMIT);

      return {
        ok: true,
        reports: reports,
      };
    },
);

// LINKBALL_16_11B_SOCIAL_SAFETY_FOUNDATION_END

// LINKBALL_16_11C_NICKNAME_AUTHORITY_START

const LB_NICKNAME_MIN_LENGTH = 3;
const LB_NICKNAME_MAX_LENGTH = 16;
const LB_NICKNAME_CHANGE_COOLDOWN_MS = 24 * 60 * 60 * 1000;
const LB_NICKNAME_LOCK_MS = 30 * 1000;

const LB_NICKNAME_RESERVED = new Set([
  "admin",
  "administrator",
  "moderator",
  "mod",
  "support",
  "official",
  "system",
  "linkball",
  "linkballteam",
  "developer",
  "owner",
  "firebase",
  "googleplay",
  "playstore",
]);

const LB_NICKNAME_BLOCKED_EXACT = new Set([
  "amk",
  "aq",
  "oc",
  "pic",
  "sik",
  "ibne",
  "kahpe",
  "fuck",
  "fck",
  "shit",
  "bitch",
  "cunt",
  "nigga",
  "nigger",
  "faggot",
  "retard",
]);

const LB_NICKNAME_BLOCKED_PARTS = [
  "orospu",
  "yarrak",
  "gotveren",
  "pezevenk",
  "siktir",
  "sikik",
  "sikeyim",
  "sikerim",
  "amcik",
  "fuck",
  "shit",
  "bitch",
  "cunt",
  "nigga",
  "nigger",
  "faggot",
];

/**
 * @param {Object} request
 * @return {string}
 */
function lbNicknameRequireAuth(request) {
  if (!request.auth || !request.auth.uid) {
    throw new httpsV2.HttpsError(
        "unauthenticated",
        "Authentication is required.",
        {reason: "signed_out"},
    );
  }

  return request.auth.uid;
}

/**
 * @param {string} code
 * @param {string} message
 * @param {string} reason
 * @param {Object=} extra
 */
function lbNicknameFail(code, message, reason, extra) {
  throw new httpsV2.HttpsError(
      code,
      message,
      {
        reason: reason,
        ...(extra || {}),
      },
  );
}

/**
 * @param {string} raw
 * @return {string}
 */
function lbNicknameSafetyKey(raw) {
  let text = lbSocialNormalizeNickname(raw);

  const replacements = {
    "0": "o",
    "1": "i",
    "2": "z",
    "3": "e",
    "4": "a",
    "5": "s",
    "7": "t",
    "8": "b",
    "9": "g",
  };

  for (const [from, to] of Object.entries(replacements)) {
    text = text.split(from).join(to);
  }

  text = text.split("_").join("");
  return text.replace(/(.)\1+/g, "$1");
}

/**
 * @param {string} raw
 * @return {{displayName: string, normalizedName: string}}
 */
function lbNicknameValidateDisplay(raw) {
  const displayName = String(raw || "").trim();

  if (displayName.length < LB_NICKNAME_MIN_LENGTH ||
      displayName.length > LB_NICKNAME_MAX_LENGTH) {
    lbNicknameFail(
        "invalid-argument",
        "Takma ad 3–16 karakter olmalı.",
        "invalid_length",
    );
  }

  const pattern =
    /^[A-Za-z0-9ÇĞİÖŞÜçğıöşü][A-Za-z0-9_ÇĞİÖŞÜçğıöşü]{2,15}$/u;

  if (!pattern.test(displayName)) {
    lbNicknameFail(
        "invalid-argument",
        "Takma ad yalnız harf, rakam ve alt çizgi içerebilir.",
        "invalid_characters",
    );
  }

  const normalizedName = lbSocialNormalizeNickname(displayName);
  const safetyKey = lbNicknameSafetyKey(displayName);

  if (LB_NICKNAME_RESERVED.has(normalizedName) ||
      LB_NICKNAME_RESERVED.has(safetyKey)) {
    lbNicknameFail(
        "failed-precondition",
        "Bu takma ad Linkball tarafından ayrılmış.",
        "reserved",
    );
  }

  const blockedExact =
    LB_NICKNAME_BLOCKED_EXACT.has(normalizedName) ||
    LB_NICKNAME_BLOCKED_EXACT.has(safetyKey);
  const blockedPart = LB_NICKNAME_BLOCKED_PARTS.some(
      (part) => safetyKey.includes(part),
  );

  if (blockedExact || blockedPart) {
    lbNicknameFail(
        "failed-precondition",
        "Bu takma ad kullanılamaz.",
        "inappropriate",
    );
  }

  return {
    displayName: displayName,
    normalizedName: normalizedName,
  };
}

/**
 * @param {string} uid
 * @return {string}
 */
function lbNicknameGenerated(uid) {
  const clean = String(uid || "")
      .replace(/[^A-Za-z0-9]/g, "")
      .slice(0, 5);
  const suffix = clean || "user";
  return "Oyuncu_" + suffix;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {number} now
 * @return {Promise<Object>}
 */
async function lbNicknameAcquireLock(db, uid, now) {
  const ref = db.ref("safetyState/nicknameLocks/" + uid);
  const token = crypto.randomUUID();
  let blocked = false;

  const tx = await ref.transaction((raw) => {
    const state = raw && typeof raw === "object" ? raw : {};
    const lockedUntil = Number(state.lockedUntil || 0);

    if (Number.isFinite(lockedUntil) && lockedUntil > now) {
      blocked = true;
      return;
    }

    return {
      token: token,
      lockedUntil: now + LB_NICKNAME_LOCK_MS,
    };
  });

  if (!tx.committed || blocked) {
    lbNicknameFail(
        "resource-exhausted",
        "Takma ad işlemi sürüyor. Lütfen tekrar dene.",
        "busy",
    );
  }

  return {
    ref: ref,
    token: token,
  };
}

/**
 * @param {Object} lock
 * @return {Promise<void>}
 */
async function lbNicknameReleaseLock(lock) {
  try {
    await lock.ref.transaction((raw) => {
      if (!raw || typeof raw !== "object") return null;
      if (raw.token === lock.token) return null;
      return;
    });
  } catch (error) {
    logger.warn("Nickname lock release failed", {
      error: String(error),
    });
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} normalizedName
 * @return {Promise<{newlyClaimed: boolean}>}
 */
async function lbNicknameClaimIndex(db, uid, normalizedName) {
  const ref = db.ref("usernames/" + normalizedName);
  const before = await ref.get();

  if (before.exists() && before.val() !== uid) {
    lbNicknameFail(
        "already-exists",
        "Bu takma ad başka bir oyuncu tarafından kullanılıyor.",
        "taken",
    );
  }

  const newlyClaimed = !before.exists();
  let taken = false;

  const tx = await ref.transaction((current) => {
    if (current === null || current === uid) {
      return uid;
    }

    taken = true;
    return;
  });

  if (!tx.committed || taken || tx.snapshot.val() !== uid) {
    lbNicknameFail(
        "already-exists",
        "Bu takma ad başka bir oyuncu tarafından kullanılıyor.",
        "taken",
    );
  }

  return {
    newlyClaimed: newlyClaimed,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} normalizedName
 * @return {Promise<void>}
 */
async function lbNicknameRollbackClaim(db, uid, normalizedName) {
  try {
    const ref = db.ref("usernames/" + normalizedName);
    await ref.transaction((current) => {
      if (current === uid) return null;
      return;
    });
  } catch (error) {
    logger.warn("Nickname claim rollback failed", {
      error: String(error),
    });
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} normalizedName
 * @param {Object} updates
 * @return {Promise<void>}
 */
async function lbNicknameReleaseOldIndex(
    db,
    uid,
    normalizedName,
    updates,
) {
  if (!normalizedName) return;

  const snap = await db.ref(
      "usernames/" + normalizedName,
  ).get();

  if (snap.exists() && snap.val() === uid) {
    updates["usernames/" + normalizedName] = null;
  }
}

/**
 * @param {string} uid
 * @param {string} displayName
 * @return {Promise<void>}
 */
async function lbNicknameSyncAuthDisplayName(uid, displayName) {
  try {
    await getAuth().updateUser(uid, {
      displayName: displayName,
    });
  } catch (error) {
    if (!error || error.code !== "auth/user-not-found") {
      logger.warn("Firebase Auth nickname sync failed", {
        error: String(error),
      });
    }
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} profile
 * @param {number} now
 * @return {Promise<Object>}
 */
async function lbNicknameApplySetupFallback(
    db,
    uid,
    profile,
    now,
) {
  const fallback = lbNicknameGenerated(uid);
  const oldNormalized = lbSocialNormalizeNickname(
      profile.normalizedName || "",
  );
  const updates = {};

  await lbNicknameReleaseOldIndex(
      db,
      uid,
      oldNormalized,
      updates,
  );

  updates["users/" + uid + "/displayName"] = fallback;
  updates["users/" + uid + "/normalizedName"] = null;
  updates["users/" + uid + "/nicknameNeedsSetup"] = true;
  updates["users/" + uid + "/updatedAt"] = now;
  updates["publicProfiles/" + uid] = null;

  await db.ref().update(updates);
  await lbNicknameSyncAuthDisplayName(uid, fallback);

  return {
    ok: true,
    displayName: fallback,
    normalizedName: null,
    nicknameNeedsSetup: true,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} profile
 * @param {number} now
 * @return {Promise<Object>}
 */
async function lbNicknameSyncProfile(db, uid, profile, now) {
  const fallback = lbNicknameGenerated(uid);
  const storedDisplayName = String(
      profile.displayName || "",
  ).trim();
  const storedNormalized = lbSocialNormalizeNickname(
      profile.normalizedName || "",
  );

  if (profile.nicknameNeedsSetup === true &&
      storedDisplayName === fallback &&
      !storedNormalized) {
    await db.ref("publicProfiles/" + uid).remove();
    await lbNicknameSyncAuthDisplayName(uid, fallback);

    return {
      ok: true,
      displayName: fallback,
      normalizedName: null,
      nicknameNeedsSetup: true,
    };
  }

  let nickname;
  try {
    nickname = lbNicknameValidateDisplay(storedDisplayName);
  } catch {
    return lbNicknameApplySetupFallback(
        db,
        uid,
        profile,
        now,
    );
  }

  let claim;
  try {
    claim = await lbNicknameClaimIndex(
        db,
        uid,
        nickname.normalizedName,
    );
  } catch (error) {
    if (error &&
        error.details &&
        error.details.reason === "taken") {
      return lbNicknameApplySetupFallback(
          db,
          uid,
          profile,
          now,
      );
    }
    throw error;
  }

  const updates = {};
  const oldNormalized = storedNormalized;

  if (oldNormalized &&
      oldNormalized !== nickname.normalizedName) {
    await lbNicknameReleaseOldIndex(
        db,
        uid,
        oldNormalized,
        updates,
    );
  }

  updates[
      "users/" + uid + "/displayName"
  ] = nickname.displayName;
  updates[
      "users/" + uid + "/normalizedName"
  ] = nickname.normalizedName;
  updates[
      "users/" + uid + "/nicknameNeedsSetup"
  ] = false;
  updates["users/" + uid + "/updatedAt"] = now;
  updates[
      "usernames/" + nickname.normalizedName
  ] = uid;

  try {
    await db.ref().update(updates);
  } catch (error) {
    if (claim.newlyClaimed &&
        oldNormalized !== nickname.normalizedName) {
      await lbNicknameRollbackClaim(
          db,
          uid,
          nickname.normalizedName,
      );
    }
    throw error;
  }

  await lbNicknameSyncAuthDisplayName(
      uid,
      nickname.displayName,
  );
  await lbSocialSyncPublicProfile(db, uid);

  return {
    ok: true,
    displayName: nickname.displayName,
    normalizedName: nickname.normalizedName,
    nicknameNeedsSetup: false,
  };
}

exports.checkNicknameAvailability = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      const uid = lbNicknameRequireAuth(request);
      const nickname = lbNicknameValidateDisplay(
          (request.data || {}).nickname,
      );
      const db = getDatabase();
      const snap = await db.ref(
          "usernames/" + nickname.normalizedName,
      ).get();

      return {
        ok: true,
        available: !snap.exists() || snap.val() === uid,
        normalizedName: nickname.normalizedName,
      };
    },
);

exports.syncMyNickname = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      const uid = lbNicknameRequireAuth(request);
      const db = getDatabase();
      const now = Date.now();
      const lock = await lbNicknameAcquireLock(
          db,
          uid,
          now,
      );

      try {
        const snap = await db.ref("users/" + uid).get();

        if (!snap.exists() || !snap.val()) {
          lbNicknameFail(
              "failed-precondition",
              "Linkball profili henüz hazır değil.",
              "profile_missing",
          );
        }

        const profile = snap.val();
        const result = await lbNicknameSyncProfile(
            db,
            uid,
            profile,
            now,
        );
        return result;
      } finally {
        await lbNicknameReleaseLock(lock);
      }
    },
);

exports.setMyNickname = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 30,
    },
    async (request) => {
      const uid = lbNicknameRequireAuth(request);
      const nickname = lbNicknameValidateDisplay(
          (request.data || {}).nickname,
      );
      const db = getDatabase();
      const now = Date.now();
      const lock = await lbNicknameAcquireLock(
          db,
          uid,
          now,
      );

      try {
        const userSnap = await db.ref("users/" + uid).get();

        if (!userSnap.exists() || !userSnap.val()) {
          lbNicknameFail(
              "failed-precondition",
              "Linkball profili henüz hazır değil.",
              "profile_missing",
          );
        }

        const profile = userSnap.val();
        const currentDisplayName = String(
            profile.displayName || "",
        ).trim();
        const oldNormalized = lbSocialNormalizeNickname(
            profile.normalizedName || "",
        );

        if (currentDisplayName === nickname.displayName &&
            oldNormalized === nickname.normalizedName) {
          await lbNicknameClaimIndex(
              db,
              uid,
              nickname.normalizedName,
          );

          if (profile.nicknameNeedsSetup === true) {
            await db.ref("users/" + uid).update({
              nicknameNeedsSetup: false,
              updatedAt: now,
            });
          }

          await lbNicknameSyncAuthDisplayName(
              uid,
              nickname.displayName,
          );
          await lbSocialSyncPublicProfile(db, uid);

          return {
            ok: true,
            alreadyCurrent: true,
            displayName: nickname.displayName,
            normalizedName: nickname.normalizedName,
            nicknameNeedsSetup: false,
          };
        }

        const stateSnap = await db.ref(
            "safetyState/nicknameChanges/" + uid,
        ).get();
        const state = stateSnap.exists() && stateSnap.val() ?
          stateSnap.val() : {};
        const lastChangedAt = Number(
            state.lastChangedAt || 0,
        );
        const bypassCooldown =
          profile.nicknameNeedsSetup === true ||
          !Number.isFinite(lastChangedAt) ||
          lastChangedAt <= 0;

        if (!bypassCooldown &&
            now >= lastChangedAt &&
            now - lastChangedAt <
            LB_NICKNAME_CHANGE_COOLDOWN_MS) {
          const nextChangeAt =
            lastChangedAt + LB_NICKNAME_CHANGE_COOLDOWN_MS;

          lbNicknameFail(
              "resource-exhausted",
              "Takma adını 24 saatte bir değiştirebilirsin.",
              "cooldown",
              {nextChangeAt: nextChangeAt},
          );
        }

        const claim = await lbNicknameClaimIndex(
            db,
            uid,
            nickname.normalizedName,
        );
        const updates = {};

        if (oldNormalized &&
            oldNormalized !== nickname.normalizedName) {
          await lbNicknameReleaseOldIndex(
              db,
              uid,
              oldNormalized,
              updates,
          );
        }

        updates[
            "users/" + uid + "/displayName"
        ] = nickname.displayName;
        updates[
            "users/" + uid + "/normalizedName"
        ] = nickname.normalizedName;
        updates[
            "users/" + uid + "/nicknameNeedsSetup"
        ] = false;
        updates["users/" + uid + "/updatedAt"] = now;
        updates[
            "usernames/" + nickname.normalizedName
        ] = uid;
        updates[
            "safetyState/nicknameChanges/" + uid
        ] = {
          lastChangedAt: now,
          nextChangeAt:
            now + LB_NICKNAME_CHANGE_COOLDOWN_MS,
          lastNormalizedName: nickname.normalizedName,
        };

        try {
          await db.ref().update(updates);
        } catch (error) {
          if (claim.newlyClaimed &&
              oldNormalized !== nickname.normalizedName) {
            await lbNicknameRollbackClaim(
                db,
                uid,
                nickname.normalizedName,
            );
          }
          throw error;
        }

        await lbNicknameSyncAuthDisplayName(
            uid,
            nickname.displayName,
        );
        await lbSocialSyncPublicProfile(db, uid);

        return {
          ok: true,
          alreadyCurrent: false,
          displayName: nickname.displayName,
          normalizedName: nickname.normalizedName,
          nicknameNeedsSetup: false,
          nextChangeAt:
            now + LB_NICKNAME_CHANGE_COOLDOWN_MS,
        };
      } finally {
        await lbNicknameReleaseLock(lock);
      }
    },
);

// LINKBALL_16_11C_NICKNAME_AUTHORITY_END


// LINKBALL_16_5B_ACHIEVEMENTS_FOUNDATION_START

const LB_ACHIEVEMENT_CATALOG_VERSION = 3;
const LB_ACHIEVEMENT_DEFINITIONS = [
  ...require("./config/achievement_expansion.json"),
  {
    id: "first_whistle",
    signal: "ranked_played",
    target: 1,
  },
  {
    id: "first_victory",
    signal: "ranked_wins",
    target: 1,
  },
  {
    id: "challenger_10",
    signal: "ranked_played",
    target: 10,
  },
  {
    id: "loyal_rival_50",
    signal: "ranked_played",
    target: 50,
  },
  {
    id: "centurion_100",
    signal: "ranked_played",
    target: 100,
  },
  {
    id: "winner_10",
    signal: "ranked_wins",
    target: 10,
  },
  {
    id: "winner_50",
    signal: "ranked_wins",
    target: 50,
  },
  {
    id: "winner_100",
    signal: "ranked_wins",
    target: 100,
  },
  {
    id: "streak_3",
    signal: "best_win_streak",
    target: 3,
  },
  {
    id: "streak_5",
    signal: "best_win_streak",
    target: 5,
  },
  {
    id: "streak_10",
    signal: "best_win_streak",
    target: 10,
  },
  {
    id: "elo_1100",
    signal: "peak_elo",
    target: 1100,
  },
  {
    id: "elo_1250",
    signal: "peak_elo",
    target: 1250,
  },
  {
    id: "elo_1400",
    signal: "peak_elo",
    target: 1400,
  },
  {
    id: "elo_1600",
    signal: "peak_elo",
    target: 1600,
  },
  {
    id: "shared_xi_master",
    signal: "ranked_shared_xi_wins",
    target: 10,
  },
  {
    id: "grid_master",
    signal: "ranked_grid_wins",
    target: 10,
  },
  {
    id: "cinko_master",
    signal: "ranked_cinko_wins",
    target: 10,
  },
  {
    id: "five_master",
    signal: "ranked_five_wins",
    target: 10,
  },
  {
    id: "daily_first",
    signal: "daily_days",
    target: 1,
  },
  {
    id: "daily_7",
    signal: "daily_days",
    target: 7,
  },
  {
    id: "daily_30",
    signal: "daily_days",
    target: 30,
  },
  {
    id: "daily_streak_7",
    signal: "best_daily_streak",
    target: 7,
  },
  {
    id: "daily_perfect",
    signal: "perfect_daily_count",
    target: 1,
  },
  {
    id: "weekly_5",
    signal: "weekly_days",
    target: 5,
  },
  {
    id: "first_friend",
    signal: "friend_count_peak",
    target: 1,
  },
  {
    id: "friends_5",
    signal: "friend_count_peak",
    target: 5,
  },
  {
    id: "friends_25",
    signal: "friend_count_peak",
    target: 25,
  },
];

/**
 * @param {*} value
 * @return {number}
 */
function lbAchievementNumber(value) {
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
}

/**
 * @param {Object|null|undefined} raw
 * @return {Object}
 */
function lbAchievementState(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  const signals = data.signals && typeof data.signals === "object" ?
    {...data.signals} : {};
  const unlocks = data.unlocks && typeof data.unlocks === "object" ?
    {...data.unlocks} : {};
  const dailyDates = data.dailyDates &&
      typeof data.dailyDates === "object" ?
    {...data.dailyDates} : {};

  return {
    signals: signals,
    unlocks: unlocks,
    dailyDates: dailyDates,
    backfillVersion: lbAchievementNumber(data.backfillVersion),
    backfilledAt: lbAchievementNumber(data.backfilledAt),
    updatedAt: lbAchievementNumber(data.updatedAt),
  };
}

/**
 * @param {Object} state
 * @param {string} source
 * @param {number} now
 * @return {Object}
 */
function lbAchievementEvaluate(state, source, now) {
  for (const definition of LB_ACHIEVEMENT_DEFINITIONS) {
    const value = lbAchievementNumber(
        state.signals[definition.signal],
    );

    if (value < definition.target || state.unlocks[definition.id]) {
      continue;
    }

    state.unlocks[definition.id] = {
      unlockedAt: now,
      source: source,
      catalogVersion: LB_ACHIEVEMENT_CATALOG_VERSION,
    };
  }

  state.updatedAt = now;
  return state;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<boolean>}
 */
async function lbAchievementEligible(db, uid) {
  const userSnap = await db.ref("users/" + uid).get();

  if (!userSnap.exists() || !userSnap.val()) {
    return false;
  }

  return lbSocialHasGoogleProvider(uid);
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} state
 * @return {Promise<void>}
 */
async function lbAchievementProject(db, uid, state) {
  const updates = {};

  for (const definition of LB_ACHIEVEMENT_DEFINITIONS) {
    const unlock = state.unlocks[definition.id] || null;
    const value = lbAchievementNumber(
        state.signals[definition.signal],
    );
    const progressPath =
      "achievementProgress/" + uid + "/" + definition.id;

    updates[progressPath] = {
      value: Math.min(value, definition.target),
      rawValue: value,
      target: definition.target,
      unlocked: unlock != null,
      unlockedAt: unlock ? unlock.unlockedAt : null,
      updatedAt: state.updatedAt,
      catalogVersion: LB_ACHIEVEMENT_CATALOG_VERSION,
    };

    if (unlock) {
      const unlockPath =
        "userAchievements/" + uid + "/" + definition.id;

      updates[unlockPath] = {
        unlockedAt: unlock.unlockedAt,
        source: unlock.source,
        catalogVersion: LB_ACHIEVEMENT_CATALOG_VERSION,
      };
    }
  }

  await db.ref().update(updates);
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} signalUpdates
 * @param {string} source
 * @return {Promise<Object>}
 */
async function lbAchievementMergeSignals(
    db,
    uid,
    signalUpdates,
    source,
) {
  const ref = db.ref("achievementState/" + uid);
  const now = Date.now();

  const tx = await ref.transaction((current) => {
    const state = lbAchievementState(current);

    for (const [signal, rawValue] of Object.entries(signalUpdates)) {
      const incoming = lbAchievementNumber(rawValue);
      const previous = lbAchievementNumber(state.signals[signal]);
      state.signals[signal] = Math.max(previous, incoming);
    }

    return lbAchievementEvaluate(state, source, now);
  });

  const state = lbAchievementState(tx.snapshot.val());
  await lbAchievementProject(db, uid, state);
  return state;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} dateKey
 * @param {Object} row
 * @return {Promise<Object>}
 */
async function lbAchievementRecordDaily(db, uid, dateKey, row) {
  const ref = db.ref("achievementState/" + uid);
  const now = Date.now();

  const tx = await ref.transaction((current) => {
    const state = lbAchievementState(current);
    const successRate = lbAchievementNumber(row.successRate);
    const previousDay = lbAchievementNumber(state.dailyDates[dateKey]);

    state.dailyDates[dateKey] =
      Math.max(previousDay, successRate >= 0.999 ? 2 : 1);

    const dailyValues = Object.values(state.dailyDates);
    const perfectCount = dailyValues.filter(
        (value) => lbAchievementNumber(value) >= 2,
    ).length;

    state.signals.daily_days = dailyValues.length;
    state.signals.perfect_daily_count = perfectCount;
    state.signals.best_daily_streak = Math.max(
        lbAchievementNumber(state.signals.best_daily_streak),
        lbAchievementNumber(row.streak),
    );

    return lbAchievementEvaluate(
        state,
        "daily",
        now,
    );
  });

  const state = lbAchievementState(tx.snapshot.val());
  await lbAchievementProject(db, uid, state);
  return state;
}

// Badge families of ranked modes: legacy stat keys and today's PvP mode ids.
const LB_ACHIEVEMENT_MODE_FAMILIES = {
  shared_xi: ["shared_xi", "club_club"],
  club_country: ["club_country"],
  grid: ["grid", "grid_classic", "grid_random", "grid_reverse"],
  cinko: ["cinko"],
  five: ["five", "random_five"],
  loto: ["loto"],
  club_manager: ["club_manager"],
  letter_duel: ["letter_duel"],
  player_auction: ["player_auction"],
  career_race: ["career_race"],
  transfer_duel: ["transfer_duel"],
  mystery_duel: ["mystery_duel"],
  fake_club_duel: ["fake_club_duel"],
};

/**
 * @param {Object} profile
 * @return {Object}
 */
function lbAchievementRankedSignals(profile) {
  const ranked = lbRankedProfile(profile);
  const modes = lbRankedModeStats(ranked.modeStats);

  // Current PvP rooms record stats under their own mode ids (club_club,
  // grid_classic, random_five…); the older badge families read the legacy
  // keys, so each family sums both.
  const wins = (...keys) => keys.reduce((n, k) => n + (modes[k]?.wins || 0), 0);
  const families = Object.fromEntries(Object.entries(LB_ACHIEVEMENT_MODE_FAMILIES)
      .map(([family, keys]) => [family, wins(...keys)]));
  return {
    ranked_played: ranked.wins + ranked.losses + ranked.draws,
    ranked_wins: ranked.wins,
    best_win_streak: ranked.bestWinStreak,
    peak_elo: ranked.peakElo,
    ...Object.fromEntries(Object.entries(families).map(([family, n]) => ["ranked_" + family + "_wins", n])),
    ranked_modes_won: Object.values(families).filter((n) => n > 0).length,
  };
}

exports.syncRankedAchievements = onValueWritten(
    {
      ref: "/rankedState/profiles/{uid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      if (!event.data.after.exists()) return;

      const uid = event.params.uid;
      const db = getDatabase();

      if (!await lbAchievementEligible(db, uid)) return;

      await lbAchievementMergeSignals(
          db,
          uid,
          lbAchievementRankedSignals(event.data.after.val()),
          "ranked",
      );
    },
);

exports.syncDailyAchievements = onValueWritten(
    {
      ref: "/dailyLeaderboard/{dateKey}/{uid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      if (!event.data.after.exists()) return;

      const uid = event.params.uid;
      const dateKey = event.params.dateKey;
      const row = event.data.after.val() || {};

      if (row.serverValidated !== true) return;

      const db = getDatabase();
      if (!await lbAchievementEligible(db, uid)) return;

      await lbAchievementRecordDaily(
          db,
          uid,
          dateKey,
          row,
      );
    },
);

exports.syncWeeklyAchievements = onValueWritten(
    {
      ref: "/weeklyLeaderboard/{weekKey}/{uid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      if (!event.data.after.exists()) return;

      const uid = event.params.uid;
      const row = event.data.after.val() || {};

      if (row.serverValidated !== true) return;

      const db = getDatabase();
      if (!await lbAchievementEligible(db, uid)) return;

      await lbAchievementMergeSignals(
          db,
          uid,
          {
            weekly_days: lbAchievementNumber(row.daysPlayed),
          },
          "weekly",
      );
    },
);

exports.syncFriendAchievements = onValueWritten(
    {
      ref: "/friends/{uid}/{friendUid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      const uid = event.params.uid;
      const db = getDatabase();

      if (!await lbAchievementEligible(db, uid)) return;

      const friendsSnap = await db.ref("friends/" + uid).get();
      const friends = friendsSnap.exists() && friendsSnap.val() ?
        friendsSnap.val() : {};
      const count = friends && typeof friends === "object" ?
        Object.keys(friends).length : 0;

      await lbAchievementMergeSignals(
          db,
          uid,
          {
            friend_count_peak: count,
          },
          "social",
      );
    },
);

const LB_ACHIEVEMENT_BACKFILL_VERSION = 2;
const LB_ACHIEVEMENT_HISTORY_BATCH = 24;
const LB_ACHIEVEMENT_MAX_HISTORY_WEEKS = 520;
const LB_ACHIEVEMENT_MAX_HISTORY_DAYS = 3660;

/**
 * @param {Object} db
 * @param {Array<string>} paths
 * @return {Promise<Array<Object>>}
 */
async function lbAchievementReadPaths(db, paths) {
  const snapshots = [];

  for (
    let offset = 0;
    offset < paths.length;
    offset += LB_ACHIEVEMENT_HISTORY_BATCH
  ) {
    const batch = paths.slice(
        offset,
        offset + LB_ACHIEVEMENT_HISTORY_BATCH,
    );
    const rows = await Promise.all(
        batch.map((path) => db.ref(path).get()),
    );
    snapshots.push(...rows);
  }

  return snapshots;
}

/**
 * @param {Object} base
 * @param {Object} historical
 * @return {Object}
 */
function lbAchievementMergeModeStats(base, historical) {
  const merged = lbRankedModeStats(base);

  for (const mode of Object.keys(LB_RANKED_MODES)) {
    const current = lbRankedModeStat(merged[mode]);
    const old = lbRankedModeStat(historical[mode]);

    merged[mode] = {
      wins: Math.max(current.wins, old.wins),
      losses: Math.max(current.losses, old.losses),
      draws: Math.max(current.draws, old.draws),
    };
  }

  return merged;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} rawProfile
 * @return {Promise<Object>}
 */
async function lbAchievementRankedHistory(db, uid, rawProfile) {
  const profile = lbRankedProfile(rawProfile);
  const modeStats = lbRankedModeStats(null);
  const rows = [];
  const settlementsSnap = await db.ref(
      "rankedState/settlements",
  ).get();

  if (settlementsSnap.exists() && settlementsSnap.val()) {
    for (const [mode, rawMatches] of Object.entries(
        settlementsSnap.val(),
    )) {
      if (!rawMatches || typeof rawMatches !== "object") continue;

      for (const [matchId, rawSettlement] of Object.entries(
          rawMatches,
      )) {
        if (!rawSettlement ||
            typeof rawSettlement !== "object" ||
            rawSettlement.serverValidated !== true) {
          continue;
        }

        const isPlayer1 = rawSettlement.player1Uid === uid;
        const isPlayer2 = rawSettlement.player2Uid === uid;

        if (!isPlayer1 && !isPlayer2) continue;

        const result = String(
            rawSettlement[
                isPlayer1 ? "player1Result" : "player2Result"
            ] || "draw",
        );
        const eloAfter = lbAchievementNumber(
            rawSettlement[
                isPlayer1 ? "player1EloAfter" : "player2EloAfter"
            ],
        );

        rows.push({
          matchId: matchId,
          mode: mode,
          result: result,
          eloAfter: eloAfter,
          settledAt: lbAchievementNumber(rawSettlement.settledAt),
        });
      }
    }
  }

  rows.sort((a, b) => {
    const timeCompare = a.settledAt - b.settledAt;
    if (timeCompare !== 0) return timeCompare;

    const modeCompare = a.mode.localeCompare(b.mode);
    if (modeCompare !== 0) return modeCompare;

    return a.matchId.localeCompare(b.matchId);
  });

  let currentWinStreak = 0;
  let bestWinStreak = profile.bestWinStreak;
  let peakElo = profile.peakElo;

  for (const row of rows) {
    if (Object.prototype.hasOwnProperty.call(modeStats, row.mode)) {
      const stat = lbRankedModeStat(modeStats[row.mode]);
      stat.wins += row.result === "win" ? 1 : 0;
      stat.losses += row.result === "loss" ? 1 : 0;
      stat.draws += row.result === "draw" ? 1 : 0;
      modeStats[row.mode] = stat;
    }

    currentWinStreak =
      row.result === "win" ? currentWinStreak + 1 : 0;
    bestWinStreak = Math.max(
        bestWinStreak,
        currentWinStreak,
    );
    peakElo = Math.max(peakElo, row.eloAfter);
  }

  return {
    modeStats: lbAchievementMergeModeStats(
        profile.modeStats,
        modeStats,
    ),
    currentWinStreak: rows.length > 0 ?
      currentWinStreak : profile.currentWinStreak,
    bestWinStreak: bestWinStreak,
    peakElo: peakElo,
    historyMatches: rows.length,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbAchievementDailyHistory(db, uid) {
  const weeklyIndexSnap = await db.ref(
      "leaderboardState/weeklyUserIndex/" + uid,
  ).get();
  const rawIndex = weeklyIndexSnap.exists() && weeklyIndexSnap.val() ?
    weeklyIndexSnap.val() : {};
  const allWeekKeys = rawIndex && typeof rawIndex === "object" ?
    Object.keys(rawIndex).sort() : [];
  const weekKeys = allWeekKeys.slice(
      -LB_ACHIEVEMENT_MAX_HISTORY_WEEKS,
  );
  const weeklyPaths = weekKeys.map(
      (weekKey) => "weeklyLeaderboard/" + weekKey + "/" + uid,
  );
  const weeklySnapshots = await lbAchievementReadPaths(
      db,
      weeklyPaths,
  );

  let weeklyDays = 0;
  const dateKeys = new Set();

  for (let i = 0; i < weeklySnapshots.length; i += 1) {
    const snap = weeklySnapshots[i];

    if (!snap.exists() || !snap.val()) continue;

    const row = snap.val();

    if (row.serverValidated !== true) continue;

    weeklyDays = Math.max(
        weeklyDays,
        lbAchievementNumber(row.daysPlayed),
    );

    const dailyScores = row.dailyScores &&
        typeof row.dailyScores === "object" ?
      row.dailyScores : {};

    for (const dateKey of Object.keys(dailyScores)) {
      dateKeys.add(dateKey);
    }
  }

  const dates = [...dateKeys]
      .sort()
      .slice(-LB_ACHIEVEMENT_MAX_HISTORY_DAYS);
  const dailyPaths = dates.map(
      (dateKey) => "dailyLeaderboard/" + dateKey + "/" + uid,
  );
  const dailySnapshots = await lbAchievementReadPaths(
      db,
      dailyPaths,
  );

  const dailyDates = {};
  let bestDailyStreak = 0;
  let perfectDailyCount = 0;

  for (let i = 0; i < dailySnapshots.length; i += 1) {
    const snap = dailySnapshots[i];

    if (!snap.exists() || !snap.val()) continue;

    const row = snap.val();

    if (row.serverValidated !== true) continue;

    const dateKey = dates[i];
    const perfect =
      lbAchievementNumber(row.successRate) >= 0.999;

    dailyDates[dateKey] = perfect ? 2 : 1;

    if (perfect) {
      perfectDailyCount += 1;
    }

    bestDailyStreak = Math.max(
        bestDailyStreak,
        lbAchievementNumber(row.streak),
    );
  }

  return {
    dailyDates: dailyDates,
    signals: {
      daily_days: Object.keys(dailyDates).length,
      perfect_daily_count: perfectDailyCount,
      best_daily_streak: bestDailyStreak,
      weekly_days: weeklyDays,
    },
    historyWeeks: weekKeys.length,
    historyDays: Object.keys(dailyDates).length,
    weeksTruncated:
      allWeekKeys.length > LB_ACHIEVEMENT_MAX_HISTORY_WEEKS,
    daysTruncated:
      dateKeys.size > LB_ACHIEVEMENT_MAX_HISTORY_DAYS,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} rawProfile
 * @return {Promise<Object>}
 */
async function lbAchievementBackfillHistory(
    db,
    uid,
    rawProfile,
) {
  const currentStateSnap = await db.ref(
      "achievementState/" + uid,
  ).get();
  const currentState = lbAchievementState(
      currentStateSnap.exists() ?
        currentStateSnap.val() : null,
  );

  if (
    currentState.backfillVersion >=
    LB_ACHIEVEMENT_BACKFILL_VERSION
  ) {
    return {
      applied: false,
      state: currentState,
      rankedProfile: lbRankedProfile(rawProfile),
      historyMatches: 0,
      historyWeeks: 0,
      historyDays: 0,
    };
  }

  const histories = await Promise.all([
    lbAchievementRankedHistory(db, uid, rawProfile),
    lbAchievementDailyHistory(db, uid),
  ]);
  const rankedHistory = histories[0];
  const dailyHistory = histories[1];

  const profileRef = db.ref(
      "rankedState/profiles/" + uid,
  );
  const profileTx = await profileRef.transaction((current) => {
    const raw = current && typeof current === "object" ?
      {...current} : {};
    const profile = lbRankedProfile(raw);

    return {
      ...raw,
      peakElo: Math.max(
          profile.peakElo,
          rankedHistory.peakElo,
      ),
      currentWinStreak: rankedHistory.currentWinStreak,
      bestWinStreak: Math.max(
          profile.bestWinStreak,
          rankedHistory.bestWinStreak,
      ),
      modeStats: lbAchievementMergeModeStats(
          profile.modeStats,
          rankedHistory.modeStats,
      ),
    };
  });
  const rankedProfile = lbRankedProfile(
      profileTx.snapshot.val(),
  );
  const rankedSignals = lbAchievementRankedSignals(
      rankedProfile,
  );
  const now = Date.now();
  const stateRef = db.ref("achievementState/" + uid);

  const stateTx = await stateRef.transaction((current) => {
    const state = lbAchievementState(current);

    for (const [dateKey, marker] of Object.entries(
        dailyHistory.dailyDates,
    )) {
      const previous = lbAchievementNumber(
          state.dailyDates[dateKey],
      );
      state.dailyDates[dateKey] = Math.max(previous, marker);
    }

    const signals = {
      ...rankedSignals,
      ...dailyHistory.signals,
    };

    for (const [signal, rawValue] of Object.entries(signals)) {
      const incoming = lbAchievementNumber(rawValue);
      const previous = lbAchievementNumber(
          state.signals[signal],
      );
      state.signals[signal] = Math.max(previous, incoming);
    }

    state.backfillVersion = LB_ACHIEVEMENT_BACKFILL_VERSION;
    state.backfilledAt = now;

    return lbAchievementEvaluate(
        state,
        "history_backfill",
        now,
    );
  });

  const state = lbAchievementState(stateTx.snapshot.val());
  await lbAchievementProject(db, uid, state);

  logger.info("Achievement history backfill", {
    uid: uid,
    version: LB_ACHIEVEMENT_BACKFILL_VERSION,
    rankedMatches: rankedHistory.historyMatches,
    weeklyRows: dailyHistory.historyWeeks,
    dailyRows: dailyHistory.historyDays,
    weeksTruncated: dailyHistory.weeksTruncated,
    daysTruncated: dailyHistory.daysTruncated,
  });

  return {
    applied: true,
    state: state,
    rankedProfile: rankedProfile,
    historyMatches: rankedHistory.historyMatches,
    historyWeeks: dailyHistory.historyWeeks,
    historyDays: dailyHistory.historyDays,
  };
}

exports.syncMyAchievements = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 10,
      timeoutSeconds: 120,
      memory: "512MiB",
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();

      const snapshots = await Promise.all([
        db.ref("rankedState/profiles/" + uid).get(),
        db.ref("friends/" + uid).get(),
      ]);

      const ranked = snapshots[0].exists() && snapshots[0].val() ?
        snapshots[0].val() : {};
      const friends = snapshots[1].exists() && snapshots[1].val() ?
        snapshots[1].val() : {};
      const friendCount = friends && typeof friends === "object" ?
        Object.keys(friends).length : 0;

      const backfill = await lbAchievementBackfillHistory(
          db,
          uid,
          ranked,
      );
      const signals = {
        ...lbAchievementRankedSignals(backfill.rankedProfile),
        friend_count_peak: friendCount,
      };

      const state = await lbAchievementMergeSignals(
          db,
          uid,
          signals,
          "manual_sync",
      );

      return {
        ok: true,
        unlockedCount: Object.keys(state.unlocks).length,
        catalogVersion: LB_ACHIEVEMENT_CATALOG_VERSION,
        backfillVersion: LB_ACHIEVEMENT_BACKFILL_VERSION,
        historyBackfilled: backfill.applied,
        historyMatches: backfill.historyMatches,
        historyWeeks: backfill.historyWeeks,
        historyDays: backfill.historyDays,
      };
    },
);

// LINKBALL_16_5B_ACHIEVEMENTS_FOUNDATION_END

// LINKBALL_16_6B_ECONOMY_FOUNDATION_START

const LB_ECONOMY_VERSION = 3;
const LB_ACHIEVEMENT_COIN_REWARDS = economyConfig.achievementRewards(economyConfig.defaults);

// LINKBALL_16_7B_COIN_STORE_FOUNDATION_START

const LB_STORE_CATALOG_VERSION = 2;
const LB_STORE_COIN_OFFERS = economyConfig.defaults.sinks.cosmetics.offers;

/**
 * @param {*} value
 * @param {number} maxLength
 * @return {string}
 */
function lbStoreText(value, maxLength) {
  return String(value || "").trim().slice(0, maxLength);
}

/**
 * @param {Object} raw
 * @param {string} offerId
 * @return {Object|null}
 */
function lbStoreOffer(raw, offerId) {
  const economy = lbEconomyOffer(raw, offerId);

  if (!economy) return null;

  const data = raw && typeof raw === "object" ? raw : {};
  const title = lbStoreText(data.title, 48);
  const subtitle = lbStoreText(data.subtitle, 120);
  const badge = lbStoreText(data.badge, 24);
  const sortOrder = lbEconomyNumber(data.sortOrder);

  if (!title) return null;

  return {
    ...economy,
    title: title,
    subtitle: subtitle,
    badge: badge,
    sortOrder: sortOrder,
  };
}

/**
 * @param {Object} offer
 * @return {Object}
 */
function lbStoreOfferProjection(offer) {
  return {
    offerId: offer.offerId,
    title: offer.title,
    subtitle: offer.subtitle,
    badge: offer.badge,
    priceCoins: offer.priceCoins,
    itemId: offer.itemId,
    itemType: offer.itemType,
    oneTime: true,
    sortOrder: offer.sortOrder,
    version: LB_STORE_CATALOG_VERSION,
  };
}

/**
 * @param {Object} db
 * @return {Promise<Array<Object>>}
 */
async function lbStoreCatalog(db, config) {
  config = config || await lbGetEconomyConfig();
  return Object.entries(config.sinks.cosmetics.offers)
      .filter(([id]) => !Object.hasOwn(storeCollection.offers, id))
      .map(([id, raw]) => lbStoreOffer(raw, id)).filter(Boolean)
      .map((offer) => ({...lbStoreOfferProjection(offer), economyConfigId: config.configId}))
      .sort((a, b) => a.sortOrder - b.sortOrder || a.offerId.localeCompare(b.offerId));
}

// LINKBALL_16_7B_COIN_STORE_FOUNDATION_END

// LINKBALL_16_7F_PREMIUM_ENTITLEMENT_FOUNDATION_START

const LB_PREMIUM_VERSION = 2;
const LB_PREMIUM_PLANS = new Set([
  "monthly",
  "yearly",
  "lifetime",
]);

/**
 * @param {*} value
 * @return {number}
 */
function lbPremiumNumber(value) {
  const parsed = Number(value);

  if (!Number.isFinite(parsed) || parsed <= 0) {
    return 0;
  }

  return Math.floor(parsed);
}

/**
 * @param {*} value
 * @param {number} maxLength
 * @return {string}
 */
function lbPremiumText(value, maxLength) {
  return String(value || "").trim().slice(0, maxLength);
}

/**
 * Normalizes the server-private premium record.
 *
 * A record only becomes active when a future trusted verifier writes
 * verified=true. Client code never writes premiumState.
 *
 * @param {Object|null|undefined} raw
 * @param {number=} now
 * @return {Object}
 */
function lbPremiumState(raw, now) {
  const data = raw && typeof raw === "object" ? raw : {};
  const currentTime = lbPremiumNumber(now) || Date.now();
  const rawPlan = lbPremiumText(data.plan, 24);
  const plan = LB_PREMIUM_PLANS.has(rawPlan) ? rawPlan : "none";
  const verified = data.verified === true;
  // Legacy verified records predate the explicit entitled flag. Preserve their
  // old behavior, while every D Play refresh writes an authoritative boolean.
  const entitled = data.entitled !== false;
  const startedAt = lbPremiumNumber(data.startedAt);
  const expiresAt = lbPremiumNumber(data.expiresAt);
  const lifetime = plan === "lifetime";
  const subscriptionActive =
    (plan === "monthly" || plan === "yearly") &&
    expiresAt > currentTime;
  const active =
    verified && entitled && (lifetime || subscriptionActive);

  return {
    version: LB_PREMIUM_VERSION,
    active: active,
    plan: active ? plan : "none",
    provider: active ? lbPremiumText(data.provider, 32) : "",
    productId: active ? lbPremiumText(data.productId, 120) : "",
    startedAt: active ? startedAt : 0,
    expiresAt: active && !lifetime ? expiresAt : 0,
    autoRenewing: active && !lifetime && data.autoRenewing === true,
    subscriptionState: lbPremiumText(data.purchaseState, 80),
    verificationRevision: lbPremiumNumber(data.verificationRevision),
    verified: verified,
    updatedAt: lbPremiumNumber(data.updatedAt),
  };
}

/**
 * Non-competitive premium benefits.
 *
 * These flags intentionally contain no match strength, Elo, matchmaking,
 * answer, or gameplay-stat advantage. Retention systems may consume the
 * reward/streak fields later in Phase 16.10.
 *
 * @param {boolean} active
 * @return {Object}
 */
function lbPremiumBenefits(active) {
  return {
    adFree: active,
    premiumCosmetics: active,
    // Monetization D keeps progression rewards identical for Free and Pro.
    // Rewarded-ad value is delivered through the dedicated no-ad Pro bonus.
    dailyRewardMultiplier: 1,
    streakProtection: false,
  };
}

/**
 * @param {Object} state
 * @return {Object}
 */
function lbPremiumProjection(state) {
  return {
    active: state.active,
    plan: state.plan,
    provider: state.provider,
    productId: state.productId,
    startedAt: state.startedAt,
    expiresAt: state.expiresAt,
    autoRenewing: state.autoRenewing,
    subscriptionState: state.subscriptionState,
    verificationRevision: state.verificationRevision,
    benefits: lbPremiumBenefits(state.active),
    updatedAt: state.updatedAt,
    version: LB_PREMIUM_VERSION,
  };
}

/**
 * Repairs the owner-readable premium projection.
 *
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbPremiumEnsureProjection(db, uid) {
  const snap = await db.ref("premiumState/" + uid).get();
  const state = lbPremiumState(
      snap.exists() ? snap.val() : null,
      Date.now(),
  );
  const projection = lbPremiumProjection(state);

  return lbPremiumWriteProjection(db, uid, projection);
}

async function lbPremiumWriteProjection(db, uid, projection) {
  const tx = await db.ref("premiumEntitlements/" + uid).transaction((current) => {
    // A slower earlier verification must not overwrite a newer projection.
    if (lbPremiumNumber(current && current.verificationRevision) > projection.verificationRevision) return current;
    return projection;
  });
  return tx.snapshot.val();
}

exports.getMyPremiumStatus = httpsV2.onCall(
    {
      region: "europe-west1",
      maxInstances: 20,
      enforceAppCheck: true,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const entitlement = await lbPremiumRefreshFromPlay(
          getDatabase(),
          uid,
      );

      let salesEnabled = false;
      try {
        const template = await getRemoteConfig().getServerTemplate({
          defaultConfig: {linkball_pro_sales_enabled: "false"},
        });
        salesEnabled =
          template.evaluate().getString("linkball_pro_sales_enabled") ===
          "true";
      } catch (error) {
        logger.warn("Linkball Pro sales config unavailable; keeping sales off", {
          reason: String(error && error.message || error),
        });
      }

      return {
        ok: true,
        entitlement: entitlement,
        accountId: lbPlayAccountId(uid),
        salesEnabled: salesEnabled,
        version: LB_PREMIUM_VERSION,
      };
    },
);

// LINKBALL_16_7F_PREMIUM_ENTITLEMENT_FOUNDATION_END

// LINKBALL_16_7I_PLAY_PURCHASE_VERIFICATION_START

const LB_PLAY_PACKAGE_NAME = "com.burakozturk.linkball";
const LB_PLAY_ANDROID_PUBLISHER_SCOPE =
  "https://www.googleapis.com/auth/androidpublisher";
const LB_PLAY_PREMIUM_PRODUCTS = new Map([
  ["linkball_pro_monthly", "monthly"],
  ["linkball_pro_yearly", "yearly"],
]);
const LB_PLAY_ACTIVE_SUBSCRIPTION_STATES = new Set([
  "SUBSCRIPTION_STATE_ACTIVE",
  "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
  "SUBSCRIPTION_STATE_CANCELED",
]);
let lbPlayGoogleAuth = null;

/**
 * @param {*} value
 * @return {string}
 */
function lbPlayText(value) {
  return String(value || "").trim();
}

/**
 * @param {*} value
 * @return {number}
 */
function lbPlayTimestamp(value) {
  const parsed = Date.parse(lbPlayText(value));
  return Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
}

/**
 * @param {string} productId
 * @return {string}
 */
function lbPlayPremiumPlan(productId) {
  const plan = LB_PLAY_PREMIUM_PRODUCTS.get(productId);
  if (!plan) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unknown Google Play Premium product.",
    );
  }
  return plan;
}

/**
 * @param {string} token
 * @return {string}
 */
function lbPlayPurchaseTokenHash(token) {
  return crypto.createHash("sha256").update(token).digest("hex");
}

/**
 * Stable opaque Play account binding shared with coin purchases.
 *
 * @param {string} uid
 * @return {string}
 */
function lbPlayAccountId(uid) {
  return crypto.createHash("sha256")
      .update("linkball-play:" + uid)
      .digest("hex");
}

/**
 * @return {GoogleAuth}
 */
function lbPlayAuth() {
  if (!lbPlayGoogleAuth) {
    lbPlayGoogleAuth = new GoogleAuth({
      scopes: [LB_PLAY_ANDROID_PUBLISHER_SCOPE],
    });
  }
  return lbPlayGoogleAuth;
}

/**
 * @param {string} url
 * @return {Promise<Object>}
 */
async function lbPlayAuthorizedGet(url) {
  const auth = lbPlayAuth();
  const client = await auth.getClient();
  const response = await client.request({
    url: url,
    method: "GET",
  });
  return response.data && typeof response.data === "object" ?
    response.data :
    {};
}

/**
 * Acknowledges a newly granted Google Play subscription on the trusted
 * backend. This closes the window where the app could lose connectivity after
 * entitlement was granted but before the client completes the purchase.
 *
 * @param {string} productId
 * @param {string} purchaseToken
 * @param {string} accountId
 * @return {Promise<void>}
 */
async function lbPlayAcknowledgeSubscription(
    productId,
    purchaseToken,
    accountId,
) {
  const client = await lbPlayAuth().getClient();
  const packageName = encodeURIComponent(LB_PLAY_PACKAGE_NAME);
  const subscriptionId = encodeURIComponent(productId);
  const token = encodeURIComponent(purchaseToken);
  const url =
    "https://androidpublisher.googleapis.com/androidpublisher/v3/" +
    "applications/" + packageName +
    "/purchases/subscriptions/" + subscriptionId +
    "/tokens/" + token + ":acknowledge";

  await client.request({
    method: "POST",
    url: url,
    data: {
      externalAccountIds: {
        obfuscatedAccountId: accountId,
      },
    },
  });
}

/**
 * @param {Object} purchase
 * @param {string} productId
 * @param {number=} now
 * @return {Object}
 */
function lbPlayNormalizeSubscription(purchase, productId, now) {
  const data = purchase && typeof purchase === "object" ? purchase : {};
  const lineItems = Array.isArray(data.lineItems) ? data.lineItems : [];
  const matchingItems = lineItems.filter((item) => {
    return item && item.productId === productId;
  });

  if (matchingItems.length === 0) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Google Play subscription product does not match.",
    );
  }

  let expiresAt = 0;
  let autoRenewing = false;

  for (const item of matchingItems) {
    expiresAt = Math.max(expiresAt, lbPlayTimestamp(item.expiryTime));
    if (
      item.autoRenewingPlan &&
      item.autoRenewingPlan.autoRenewEnabled === true
    ) {
      autoRenewing = true;
    }
  }

  const currentTime = lbPremiumNumber(now) || Date.now();
  const state = lbPlayText(data.subscriptionState);
  const entitled =
    LB_PLAY_ACTIVE_SUBSCRIPTION_STATES.has(state) &&
    expiresAt > currentTime;

  return {
    entitled: entitled,
    startedAt: lbPlayTimestamp(data.startTime),
    expiresAt: expiresAt,
    autoRenewing: autoRenewing,
    orderId: lbPlayText(data.latestOrderId).slice(0, 160),
    purchaseState: state,
    acknowledgementState: lbPlayText(data.acknowledgementState),
    accountId: lbPlayText(
        data.externalAccountIdentifiers &&
        data.externalAccountIdentifiers.obfuscatedExternalAccountId,
    ),
    testPurchase: Boolean(data.testPurchase),
  };
}

/**
 * @param {string} productId
 * @param {string} purchaseToken
 * @return {Promise<Object>}
 */
async function lbPlayVerifyWithGoogle(productId, purchaseToken) {
  const plan = lbPlayPremiumPlan(productId);
  const packageName = encodeURIComponent(LB_PLAY_PACKAGE_NAME);
  const token = encodeURIComponent(purchaseToken);
  const url =
    "https://androidpublisher.googleapis.com/androidpublisher/v3/" +
    "applications/" + packageName +
    "/purchases/subscriptionsv2/tokens/" + token;
  const purchase = await lbPlayAuthorizedGet(url);

  return {
    plan: plan,
    result: lbPlayNormalizeSubscription(
        purchase,
        productId,
        Date.now(),
    ),
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} tokenHash
 * @param {string} productId
 * @return {Promise<void>}
 */
async function lbPlayClaimPurchaseToken(
    db,
    uid,
    tokenHash,
    productId,
    purchaseToken,
) {
  const ref = db.ref("premiumPurchaseOwners/" + tokenHash);
  const result = await ref.transaction((current) => {
    if (
      current &&
      typeof current === "object" &&
      current.uid &&
      (current.uid !== uid || current.productId !== productId)
    ) {
      return;
    }

    return {
      uid: uid,
      productId: productId,
      purchaseToken: purchaseToken,
      provider: "google_play",
      updatedAt: Date.now(),
      version: 2,
    };
  });

  const owner = result.snapshot && result.snapshot.exists() ?
    result.snapshot.val() :
    null;

  if (
    !result.committed ||
    !owner ||
    owner.uid !== uid ||
    owner.productId !== productId
  ) {
    throw new httpsV2.HttpsError(
        "already-exists",
        "This Google Play purchase is linked to another Linkball account.",
    );
  }

  await db.ref(
      "premiumPurchaseClaimsByUser/" + uid + "/" + tokenHash,
  ).set(true);
}

/**
 * Writes a fresh Google Play subscription result to canonical private state and
 * the owner-readable projection. Expired/revoked subscriptions remain verified
 * records but project inactive.
 *
 * @param {Object} db
 * @param {string} uid
 * @param {string} productId
 * @param {string} tokenHash
 * @param {Object} verified
 * @return {Promise<Object>}
 */
async function lbPremiumApplyPlayVerification(
    db,
    uid,
    productId,
    tokenHash,
    verified,
) {
  const now = Date.now();
  const expectedAccountId = lbPlayAccountId(uid);
  const accountMismatch = verified.result.accountId !== expectedAccountId;
  const ref = db.ref("premiumState/" + uid);
  const tx = await ref.transaction((raw) => {
    const previous = raw && typeof raw === "object" ? raw : {};
    const state = {
      version: LB_PREMIUM_VERSION,
      plan: verified.plan,
      provider: "google_play",
      productId: productId,
      startedAt: verified.result.startedAt ||
        lbPremiumNumber(previous.startedAt) || now,
      expiresAt: verified.result.expiresAt,
      autoRenewing: verified.result.autoRenewing,
      verified: true,
      entitled: verified.result.entitled === true,
      purchaseTokenHash: tokenHash,
      orderId: verified.result.orderId,
      purchaseState: verified.result.purchaseState,
      acknowledgementState: verified.result.acknowledgementState,
      testPurchase: verified.result.testPurchase,
      verificationRevision: lbPremiumNumber(previous.verificationRevision) + 1,
      updatedAt: now,
    };
    if (accountMismatch) {
      state.verified = false;
      state.entitled = false;
    }
    const current = lbPremiumState(previous, now);
    const incoming = lbPremiumState(state, now);
    const differentToken = previous.purchaseTokenHash && previous.purchaseTokenHash !== tokenHash;
    // Old receipts are still reconciled, but must never revoke a different
    // subscription. Concurrent workers make this choice on canonical state.
    // For two entitled tokens keep the longer coverage, independent of order.
    if (differentToken && (!incoming.active ||
        (current.active && (current.plan === "lifetime" || current.expiresAt >= incoming.expiresAt)))) {
      return previous;
    }
    return state;
  });
  const entitlement = await lbPremiumWriteProjection(
      db, uid, lbPremiumProjection(lbPremiumState(tx.snapshot.val(), now)),
  );
  if (accountMismatch) {
    throw new httpsV2.HttpsError(
        "permission-denied",
        "Google Play purchase is linked to another Linkball account.",
    );
  }
  return entitlement;
}

/**
 * Grants/revokes from the verified Play state, then acknowledges any newly
 * granted subscription on the backend. A failed acknowledgement is retryable:
 * the canonical entitlement remains server-verified and the next status
 * refresh or scheduled reconciliation attempts acknowledgement again.
 *
 * @param {Object} db
 * @param {string} uid
 * @param {string} productId
 * @param {string} tokenHash
 * @param {string} purchaseToken
 * @param {Object} verified
 * @return {Promise<Object>}
 */
async function lbPremiumApplyAndAcknowledge(
    db,
    uid,
    productId,
    tokenHash,
    purchaseToken,
    verified,
) {
  const acknowledgementState = lbPlayText(
      verified.result.acknowledgementState,
  );

  if (verified.result.entitled &&
      acknowledgementState !== "ACKNOWLEDGEMENT_STATE_PENDING" &&
      acknowledgementState !== "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED") {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Google Play acknowledgement state is invalid.",
    );
  }

  let entitlement = await lbPremiumApplyPlayVerification(
      db,
      uid,
      productId,
      tokenHash,
      verified,
  );

  if (!verified.result.entitled ||
      acknowledgementState === "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED") {
    return entitlement;
  }

  await lbPlayAcknowledgeSubscription(
      productId,
      purchaseToken,
      lbPlayAccountId(uid),
  );

  verified.result.acknowledgementState =
    "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED";
  entitlement = await lbPremiumApplyPlayVerification(
      db,
      uid,
      productId,
      tokenHash,
      verified,
  );
  return entitlement;
}

/**
 * Refreshes one account from subscriptionsv2. Transient Play API errors retain
 * the last verified state; they never manufacture or revoke entitlement.
 *
 * @param {Object} db
 * @param {string} uid
 * @param {boolean=} strict
 * @return {Promise<Object>}
 */
async function lbPremiumRefreshFromPlay(db, uid, strict = false) {
  const stateSnap = await db.ref("premiumState/" + uid).get();
  const raw = stateSnap.exists() && stateSnap.val() &&
      typeof stateSnap.val() === "object" ? stateSnap.val() : {};
  const tokenHash = lbPlayText(raw.purchaseTokenHash);
  const productId = lbPlayText(raw.productId);

  if (raw.provider !== "google_play" ||
      !/^[a-f0-9]{64}$/.test(tokenHash) ||
      !LB_PLAY_PREMIUM_PRODUCTS.has(productId)) {
    return lbPremiumEnsureProjection(db, uid);
  }

  const ownerSnap = await db.ref(
      "premiumPurchaseOwners/" + tokenHash,
  ).get();
  const owner = ownerSnap.exists() && ownerSnap.val() &&
      typeof ownerSnap.val() === "object" ? ownerSnap.val() : {};
  const purchaseToken = lbPlayText(owner.purchaseToken);

  if (owner.uid !== uid ||
      owner.productId !== productId ||
      purchaseToken.length < 16 ||
      purchaseToken.length > 4096) {
    logger.warn("Linkball Pro purchase owner record is incomplete", {
      uid: uid,
      tokenHash: tokenHash,
    });
    return lbPremiumEnsureProjection(db, uid);
  }

  try {
    const verified = await lbPlayVerifyWithGoogle(
        productId,
        purchaseToken,
    );
    return await lbPremiumApplyAndAcknowledge(
        db,
        uid,
        productId,
        tokenHash,
        purchaseToken,
        verified,
    );
  } catch (error) {
    if (error instanceof httpsV2.HttpsError &&
        error.code === "permission-denied") {
      throw error;
    }
    logger.warn("Linkball Pro lifecycle refresh deferred", {
      uid: uid,
      productId: productId,
      reason: String(error && error.message || error),
    });
    if (strict) lbPlayThrowVerificationError(error);
    return lbPremiumEnsureProjection(db, uid);
  }
}

/**
 * @param {Object} error
 * @return {never}
 */
function lbPlayThrowVerificationError(error) {
  if (error instanceof httpsV2.HttpsError) {
    throw error;
  }

  const status = Number(
      error && (error.code || (error.response && error.response.status)),
  );

  logger.error("Google Play Premium verification failed", {
    status: Number.isFinite(status) ? status : 0,
    message: String(error && error.message || error),
  });

  if (status === 401 || status === 403) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Google Play Developer API access is not configured yet.",
    );
  }

  if (status === 404 || status === 410) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Google Play purchase could not be verified.",
    );
  }

  throw new httpsV2.HttpsError(
      "internal",
      "Premium purchase verification failed.",
  );
}

exports.reconcilePremiumSubscriptions = onSchedule(
    {
      schedule: "every 30 minutes",
      region: "europe-west1",
      timeZone: "Europe/Istanbul",
      maxInstances: 1,
      timeoutSeconds: 540,
    },
    async () => {
      const db = getDatabase();
      const cursorRef = db.ref("premiumReconciliation/cursor");
      const cursor = (await cursorRef.get()).val();
      let query = db.ref("premiumPurchaseOwners").orderByKey();
      if (typeof cursor === "string" && cursor) query = query.startAfter(cursor);
      const ownersSnap = await query.limitToFirst(500).get();
      const owners = ownersSnap.exists() && ownersSnap.val() &&
          typeof ownersSnap.val() === "object" ? ownersSnap.val() : {};
      let checked = 0;
      let refreshed = 0;

      const keys = Object.keys(owners).sort();
      const scanStartedAt = Date.now();
      let lastKey = "";
      for (const tokenHash of keys) {
        if (Date.now() - scanStartedAt >= 480000) break;
        lastKey = tokenHash;
        const raw = owners[tokenHash];
        const owner = raw && typeof raw === "object" ? raw : {};
        const uid = lbPlayText(owner.uid);
        const productId = lbPlayText(owner.productId);
        const purchaseToken = lbPlayText(owner.purchaseToken);
        if (!uid ||
            !LB_PLAY_PREMIUM_PRODUCTS.has(productId) ||
            purchaseToken.length < 16 ||
            purchaseToken.length > 4096) {
          continue;
        }
        checked += 1;
        try {
          const verified = await lbPlayVerifyWithGoogle(
              productId,
              purchaseToken,
          );
          const canonicalHash = lbPlayPurchaseTokenHash(
              purchaseToken,
          );
          if (canonicalHash !== tokenHash) {
            logger.warn("Linkball Pro token hash mismatch", {
              uid: uid,
              productId: productId,
            });
            continue;
          }
          await lbPremiumApplyAndAcknowledge(
              db,
              uid,
              productId,
              tokenHash,
              purchaseToken,
              verified,
          );
        } catch (error) {
          logger.warn("Linkball Pro scheduled reconciliation deferred", {
            uid: uid,
            productId: productId,
            reason: String(error && error.message || error),
          });
          continue;
        }
        refreshed += 1;
      }

      // Advance even past invalid/temporarily failing receipts. They are
      // retried on the next full sweep; a bad token cannot starve later pages.
      const more = keys.length === 500 || (keys.length > 0 && lastKey !== keys.at(-1));
      await cursorRef.set(more ? lastKey : "");
      logger.info("Linkball Pro reconciliation complete", {
        checked: checked,
        refreshed: refreshed,
      });
    },
);

exports.verifyPremiumPurchase = httpsV2.onCall(
    {
      region: "europe-west1",
      maxInstances: 20,
      enforceAppCheck: true,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const data = request.data && typeof request.data === "object" ?
        request.data :
        {};
      const productId = lbPlayText(data.productId).slice(0, 160);
      const purchaseToken = lbPlayText(data.purchaseToken);

      lbPlayPremiumPlan(productId);

      if (
        purchaseToken.length < 16 ||
        purchaseToken.length > 4096
      ) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid Google Play purchase token.",
        );
      }

      try {
        const verified = await lbPlayVerifyWithGoogle(
            productId,
            purchaseToken,
        );

        if (!verified.result.entitled) {
          throw new httpsV2.HttpsError(
              "failed-precondition",
              "Google Play purchase is not currently entitled.",
          );
        }

        const expectedAccountId = lbPlayAccountId(uid);
        if (verified.result.accountId !== expectedAccountId) {
          throw new httpsV2.HttpsError(
              "permission-denied",
              "Google Play purchase is linked to another Linkball account.",
          );
        }

        const db = getDatabase();
        const tokenHash = lbPlayPurchaseTokenHash(purchaseToken);

        await lbPlayClaimPurchaseToken(
            db,
            uid,
            tokenHash,
            productId,
            purchaseToken,
        );

        const entitlement = await lbPremiumApplyAndAcknowledge(
            db,
            uid,
            productId,
            tokenHash,
            purchaseToken,
            verified,
        );

        return {
          ok: true,
          entitlement: entitlement,
          productId: productId,
          provider: "google_play",
        };
      } catch (error) {
        lbPlayThrowVerificationError(error);
      }
    },
);

// LINKBALL_16_7I_PLAY_PURCHASE_VERIFICATION_END


/**
 * @param {*} value
 * @return {number}
 */
function lbEconomyNumber(value) {
  const parsed = Number(value);

  if (!Number.isFinite(parsed) || parsed <= 0) {
    return 0;
  }

  return Math.floor(parsed);
}

/**
 * @param {Object|null|undefined} raw
 * @return {Object}
 */
function lbEconomyState(raw) {
  const data = raw && typeof raw === "object" ? raw : {};
  const balances = data.balances && typeof data.balances === "object" ?
    data.balances : {};
  const claims = data.claims && typeof data.claims === "object" ?
    {...data.claims} : {};
  const purchases = data.purchases && typeof data.purchases === "object" ?
    {...data.purchases} : {};
  const inventory = data.inventory && typeof data.inventory === "object" ?
    {...data.inventory} : {};

  return {
    version: LB_ECONOMY_VERSION,
    balances: {
      // Refunds can create a deficit; subsequent grants repay it.
      coins: Number.isSafeInteger(balances.coins) ? balances.coins : 0,
    },
    lifetimeEarned: lbEconomyNumber(data.lifetimeEarned),
    lifetimeSpent: lbEconomyNumber(data.lifetimeSpent),
    claims: claims,
    purchases: purchases,
    inventory: inventory,
    choice: data.choice && typeof data.choice === "object" ? data.choice : {},
    dailyWords: data.dailyWords && typeof data.dailyWords === "object" ? data.dailyWords : {},
    gridSupport: data.gridSupport && typeof data.gridSupport === "object" ? data.gridSupport : {},
    botSupport: data.botSupport && typeof data.botSupport === "object" ? data.botSupport : {},
    dailyFootballer: data.dailyFootballer && typeof data.dailyFootballer === "object" ? data.dailyFootballer : {},
    anagramPractice: data.anagramPractice && typeof data.anagramPractice === "object" ? data.anagramPractice : {},
    storyStates: data.storyStates && typeof data.storyStates === "object" ? data.storyStates : {},
    arcade: data.arcade && typeof data.arcade === "object" ? data.arcade : {},
    fakeClub: data.fakeClub && typeof data.fakeClub === "object" ? data.fakeClub : {},
    mysteryChain: data.mysteryChain && typeof data.mysteryChain === "object" ? data.mysteryChain : {},
    careerTransfer: data.careerTransfer && typeof data.careerTransfer === "object" ? data.careerTransfer : {},
    threeModes: data.threeModes && typeof data.threeModes === "object" ? data.threeModes : {},
    energy: data.energy && typeof data.energy === "object" ? data.energy : {},
    storeUses: data.storeUses && typeof data.storeUses === "object" ? {...data.storeUses} : {},
    ...(data.hintsVersion === 2 ? {hintsVersion: 2} : {}),
    freeRewards: data.freeRewards && typeof data.freeRewards === "object" ? data.freeRewards : {},
    metaBoosts: data.metaBoosts && typeof data.metaBoosts === "object" ? data.metaBoosts : {},
    squadChallenge: data.squadChallenge && typeof data.squadChallenge === "object" ?
      data.squadChallenge : {},
    createdAt: lbEconomyNumber(data.createdAt),
    updatedAt: lbEconomyNumber(data.updatedAt),
  };
}

/**
 * @param {Object} state
 * @return {Object}
 */
function lbEconomyWalletProjection(state) {
  return {
    coins: state.balances.coins,
    lifetimeEarned: state.lifetimeEarned,
    lifetimeSpent: state.lifetimeSpent,
    updatedAt: state.updatedAt,
    version: LB_ECONOMY_VERSION,
  };
}

/**
 * @param {Object} claim
 * @return {Object}
 */
function lbEconomyLedgerProjection(claim) {
  return {
    txId: claim.txId,
    type: claim.sourceType === "google_play_refund" ? "refund" : "grant",
    currency: "coin",
    amount: claim.amount,
    balanceAfter: claim.balanceAfter,
    balanceBefore: claim.balanceBefore ?? claim.balanceAfter - claim.amount,
    idempotencyKey: claim.txId,
    economyConfigId: claim.economyConfigId || "legacy",
    sourceType: claim.sourceType,
    sourceId: claim.sourceId,
    createdAt: claim.claimedAt,
    version: LB_ECONOMY_VERSION,
  };
}

/**
 * @param {Object} purchase
 * @return {Object}
 */
function lbEconomySpendLedgerProjection(purchase) {
  return {
    txId: purchase.txId,
    type: "spend",
    currency: "coin",
    amount: -purchase.priceCoins,
    balanceAfter: purchase.balanceAfter,
    balanceBefore: purchase.balanceBefore ?? purchase.balanceAfter + purchase.priceCoins,
    idempotencyKey: purchase.txId,
    economyConfigId: purchase.economyConfigId || "legacy",
    sourceType: purchase.sourceType || "offer",
    sourceId: purchase.sourceId || purchase.offerId,
    itemId: purchase.itemId,
    createdAt: purchase.purchasedAt,
    version: LB_ECONOMY_VERSION,
  };
}

/**
 * @param {Object} claim
 * @return {Object}
 */
function lbEconomyClaimProjection(claim) {
  return {
    txId: claim.txId,
    sourceType: claim.sourceType,
    sourceId: claim.sourceId,
    amount: claim.amount,
    claimedAt: claim.claimedAt,
    version: LB_ECONOMY_VERSION,
  };
}

/**
 * @param {Object} item
 * @return {Object}
 */
function lbEconomyInventoryProjection(item) {
  return {
    itemId: item.itemId,
    itemType: item.itemType,
    sourceType: item.sourceType,
    sourceId: item.sourceId,
    acquiredAt: item.acquiredAt,
    quantity: Number.isSafeInteger(item.quantity) ? item.quantity : 1,
    version: LB_ECONOMY_VERSION,
  };
}

/**
 * Repairs owner-readable projections from private canonical state.
 *
 * @param {Object} db
 * @param {string} uid
 * @param {Object} state
 * @return {Promise<void>}
 */
async function lbEconomyProject(db, uid, state) {
  const updates = {
    ["walletBalances/" + uid]: lbEconomyWalletProjection(state),
    ["metaBoosts/" + uid]: require("./meta_boosts").projection(state, Date.now()),
  };

  for (const [claimId, claim] of Object.entries(state.claims)) {
    if (!claim || typeof claim !== "object" || !claim.txId) {
      continue;
    }

    updates[
        "rewardClaims/" + uid + "/" + claimId
    ] = lbEconomyClaimProjection(claim);
    updates[
        "economyLedger/" + uid + "/" + claim.txId
    ] = lbEconomyLedgerProjection(claim);
  }

  for (const purchase of Object.values(state.purchases)) {
    if (!purchase || typeof purchase !== "object" || !purchase.txId) {
      continue;
    }

    updates[
        "economyLedger/" + uid + "/" + purchase.txId
    ] = lbEconomySpendLedgerProjection(purchase);
  }

  for (const [itemId, item] of Object.entries(state.inventory)) {
    if (!item || typeof item !== "object") {
      continue;
    }

    updates[
        "inventory/" + uid + "/" + itemId
    ] = lbEconomyInventoryProjection(item);

    if (item.itemType === "avatar" &&
        LB_SOCIAL_AVATAR_IDS.has(itemId)) {
      updates[
          "users/" + uid + "/ownedAvatars/" + itemId
      ] = true;
    }
  }

  await db.ref().update(updates);
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbEconomyEnsure(db, uid) {
  const ref = db.ref("economyState/" + uid);
  const now = Date.now();

  const tx = await ref.transaction((current) => {
    const state = lbEconomyState(current);

    if (state.createdAt <= 0) {
      state.createdAt = now;
    }

    if (state.updatedAt <= 0) {
      state.updatedAt = now;
    }

    return state;
  });

  const state = lbEconomyState(tx.snapshot.val());
  await lbEconomyProject(db, uid, state);
  return state;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} achievementId
 * @param {number} amount
 * @return {Promise<Object>}
 */
async function lbEconomyClaimAchievement(db, uid, achievementId, amount, config) {
  const claimId = "achievement__" + achievementId;
  const now = Date.now();
  const nonce = crypto.randomUUID();
  const tx = await db.ref("economyState/" + uid).transaction((current) => {
    const state = lbEconomyState(current);
    if (state.claims[claimId]) return;
    if (!config.sources.achievement.enabled) return current;
    const balanceBefore = state.balances.coins;
    const balanceAfter = balanceBefore + amount;
    if (!Number.isSafeInteger(balanceAfter)) throw new httpsV2.HttpsError("out-of-range", "Balance overflow");
    state.balances.coins = balanceAfter;
    state.lifetimeEarned += amount;
    state.claims[claimId] = {
      txId: claimId, sourceType: "achievement", sourceId: achievementId,
      amount, balanceBefore, balanceAfter, claimedAt: now, nonce, economyConfigId: config.configId,
    };
    state.createdAt = state.createdAt || now;
    state.updatedAt = now;
    return state;
  });
  const state = lbEconomyState(tx.snapshot.val());
  const claim = state.claims[claimId];
  if (!claim) throw new httpsV2.HttpsError("failed-precondition", "Achievement rewards are paused.");
  await lbEconomyProject(db, uid, state);
  return {granted: claim.nonce === nonce, state, claim};
}

// LINKBALL_16_6C_ECONOMY_TRANSACTIONS_START

/**
 * @param {*} raw
 * @param {string} offerId
 * @return {Object|null}
 */
function lbEconomyOffer(raw, offerId) {
  const data = raw && typeof raw === "object" ? raw : {};
  const priceCoins = lbEconomyNumber(data.priceCoins);
  const itemId = String(data.itemId || "").trim();
  const itemType = String(data.itemType || "").trim();

  if (data.enabled !== true ||
      data.oneTime !== true ||
      priceCoins <= 0 ||
      !/^[a-z0-9_:-]{2,80}$/.test(itemId) ||
      !["avatar", "cosmetic"].includes(itemType)) {
    return null;
  }

  return {
    offerId: offerId,
    priceCoins: priceCoins,
    itemId: itemId,
    itemType: itemType,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} offer
 * @return {Promise<Object>}
 */
async function lbEconomyPurchaseOffer(db, uid, offer) {
  const now = Date.now();
  const nonce = crypto.randomUUID();
  const txId = "purchase__" + offer.itemId;
  const tx = await db.ref("economyState/" + uid).transaction((current) => {
    const state = lbEconomyState(current);
    if (state.inventory[offer.itemId]) return;
    // Do not abort on a cold null cache; let RTDB retry on current server data.
    if (!offer.enabled || offer.expectedPriceCoins !== offer.priceCoins ||
        state.balances.coins < offer.priceCoins) return current;
    const balanceBefore = state.balances.coins;
    const balanceAfter = balanceBefore - offer.priceCoins;
    state.balances.coins = balanceAfter;
    state.lifetimeSpent += offer.priceCoins;
    state.purchases[offer.itemId] = {
      txId, offerId: offer.offerId, itemId: offer.itemId, itemType: offer.itemType,
      priceCoins: offer.priceCoins, balanceBefore, balanceAfter, purchasedAt: now,
      nonce, economyConfigId: offer.economyConfigId,
    };
    state.inventory[offer.itemId] = {
      itemId: offer.itemId, itemType: offer.itemType,
      sourceType: "purchase", sourceId: offer.offerId, acquiredAt: now,
    };
    state.createdAt = state.createdAt || now;
    state.updatedAt = now;
    return state;
  });
  const state = lbEconomyState(tx.snapshot.val());
  const item = state.inventory[offer.itemId];
  const purchase = state.purchases[offer.itemId];
  if (!item) {
    if (!offer.enabled) throw new httpsV2.HttpsError("failed-precondition", "Offer is unavailable.");
    if (offer.expectedPriceCoins !== offer.priceCoins) {
      throw new httpsV2.HttpsError("failed-precondition", "Fiyat güncellendi. Mağazayı yenileyip tekrar dene.");
    }
    throw new httpsV2.HttpsError("failed-precondition", "Insufficient coin balance.");
  }
  await lbEconomyProject(db, uid, state);
  const purchased = !!purchase && purchase.nonce === nonce;
  return {purchased, alreadyOwned: !purchased, state, item, priceCoins: purchase ? purchase.priceCoins : 0};
}

// LINKBALL_16_6C_ECONOMY_TRANSACTIONS_END

exports.getEconomyContract = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return {ok: true, economy: economyConfig.publicContract(await lbGetEconomyConfig())};
});

exports.syncMyWallet = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      await lbRewardedService().settle(uid);
      const state = await lbEconomyEnsure(db, uid);

      return {
        ok: true,
        wallet: lbEconomyWalletProjection(state),
        version: LB_ECONOMY_VERSION,
      };
    },
);

exports.claimAchievementReward = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const achievementId = String(
          (request.data || {}).achievementId || "",
      ).trim();
      const config = await lbGetEconomyConfig();
      const amount = economyConfig.achievementRewards(config)[achievementId];

      if (!achievementId ||
          !Object.prototype.hasOwnProperty.call(
              LB_ACHIEVEMENT_COIN_REWARDS,
              achievementId,
          ) ||
          !Number.isInteger(amount) ||
          amount <= 0) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Unknown achievement reward.",
        );
      }

      const achievementSnap = await getDatabase().ref(
          "userAchievements/" + uid + "/" + achievementId,
      ).get();

      if (!achievementSnap.exists() || !achievementSnap.val()) {
        throw new httpsV2.HttpsError(
            "failed-precondition",
            "Achievement is not unlocked.",
        );
      }

      const result = await lbEconomyClaimAchievement(
          getDatabase(),
          uid,
          achievementId,
          amount,
          config,
      );

      return {
        ok: true,
        granted: result.granted,
        alreadyClaimed: !result.granted,
        amount: result.claim.amount,
        coins: result.state.balances.coins,
        claim: lbEconomyClaimProjection(result.claim),
        version: LB_ECONOMY_VERSION,
      };
    },
);

exports.getStoreCatalog = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      let state = await lbEconomyEnsure(db, uid);
      const config = await lbGetEconomyConfig();
      const boostPolicy = await require("./boosts").policyFor(db, uid, true);
      if (boostPolicy?.version === 2) return lbHintStoreCatalog(db, uid, config, boostPolicy);
      // Classic letter packs only for accounts outside typed supports; typed accounts
      // get their leftover letter stock converted on store open (same price, one to one).
      const offers = [...await lbStoreCatalog(db, config),
        ...storeCollection.catalog.offers.filter((o) => o.enabled && (!o.legacyOnly || !boostPolicy))
            .map((o) => boostPolicy ? storeCollection.typedOffer(o, boostPolicy) : o).filter(Boolean)];
      let legacyConverted = null;
      if (boostPolicy && ["boost_last_letter", "boost_anagram"].some((id) => state.inventory[id]?.quantity > 0)) {
        const converted = await lbStoreCollectionService().convertLegacy(uid);
        if (converted.added > 0) legacyConverted = converted.gained;
        state = await lbEconomyEnsure(db, uid);
      }
      if (boostPolicy) {
        const prices = await lbGetPrices();
        offers.push(...require("./boosts").offers.filter((o) =>
          o.modes.some((m) => boostPolicy.readyModes?.[m] === true))
            .map((o) => ({...o, priceCoins: priceConfig.offerPrice(o, prices),
              modes: o.modes.filter((m) => boostPolicy.readyModes?.[m] === true)})));
      }
      // Game guide: which support works in which open game and what it does there.
      const boostGuide = boostPolicy ? require("./boost_guide").forModes(boostPolicy.readyModes) : [];
      const profile = (await db.ref("users/" + uid).get()).val() || {};

      return {
        ok: true,
        catalogVersion: Math.max(LB_STORE_CATALOG_VERSION, storeCollection.catalog.version),
        wallet: lbEconomyWalletProjection(state),
        offers: offers,
        inventory: state.inventory,
        selectedAvatarId: profile.avatarId || "starter_ball",
        selectedKitId: profile.kitId || "",
        selectedFrameId: cosmeticsStore.isValidFrameId(profile.frameId)
          ? profile.frameId
          : cosmeticsStore.starterFrameId,
        selectedVsCardId: cosmeticsStore.isValidVsCardId(profile.vsCardId)
          ? profile.vsCardId
          : cosmeticsStore.starterVsCardId,
        selectedStageId: cosmeticsStore.isValidStageId(profile.stageId)
          ? profile.stageId
          : cosmeticsStore.starterStageId,
        selectedVictoryId: cosmeticsStore.isValidVictoryId(profile.victoryId)
          ? profile.victoryId
          : cosmeticsStore.starterVictoryId,
        selectedEmotes: cosmeticsStore.normalizeEmoteLoadout(profile.emoteLoadout, state),
        cosmetics: cosmeticsStore.catalogFor(state, Date.now()),
        economy: economyConfig.publicContract(config),
        boostGuide,
        legacyConverted,
      };
    },
);

// İpucu v2 store: hint packs, the v2 game guide and a one-time conversion of old support stock.
async function lbHintStoreCatalog(db, uid, config, policy) {
  const H = require("./hints"); const HI = require("./hints/index");
  let legacyConverted = null;
  const tx = await db.ref("economyState/" + uid).transaction((raw) => {
    const e = lbEconomyState(raw); legacyConverted = null;
    const r = H.convertLegacy(e, Date.now());
    if (r.added) legacyConverted = r.gained;
    return e;
  });
  const state = lbEconomyState(tx.snapshot.val());
  await lbEconomyProject(db, uid, state);
  const prices = priceConfig.hintPrices(await lbGetPrices());
  const profile = (await db.ref("users/" + uid).get()).val() || {};
  return {
    ok: true,
    catalogVersion: Math.max(LB_STORE_CATALOG_VERSION, storeCollection.catalog.version),
    wallet: lbEconomyWalletProjection(state),
    offers: [...await lbStoreCatalog(db, config),
      ...storeCollection.catalog.offers.filter((o) => o.enabled && o.itemType !== "boost"),
      ...HI.offers(policy, prices)],
    inventory: state.inventory,
    selectedAvatarId: profile.avatarId || "starter_ball",
    selectedKitId: profile.kitId || "",
    selectedFrameId: cosmeticsStore.isValidFrameId(profile.frameId)
      ? profile.frameId
      : cosmeticsStore.starterFrameId,
    selectedVsCardId: cosmeticsStore.isValidVsCardId(profile.vsCardId)
      ? profile.vsCardId
      : cosmeticsStore.starterVsCardId,
    selectedStageId: cosmeticsStore.isValidStageId(profile.stageId)
      ? profile.stageId
      : cosmeticsStore.starterStageId,
    selectedVictoryId: cosmeticsStore.isValidVictoryId(profile.victoryId)
      ? profile.victoryId
      : cosmeticsStore.starterVictoryId,
    selectedEmotes: cosmeticsStore.normalizeEmoteLoadout(profile.emoteLoadout, state),
    cosmetics: cosmeticsStore.catalogFor(state, Date.now()),
    economy: economyConfig.publicContract(config),
    boostGuide: HI.guide(policy.readyModes),
    hintsVersion: 2,
    legacyConverted,
  };
}

exports.purchaseEconomyOffer = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const offerId = String(
          (request.data || {}).offerId || "",
      ).trim();

      if (!/^[a-z0-9_:-]{2,80}$/.test(offerId)) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid economy offer.",
        );
      }

      const db = getDatabase();
      if (Object.hasOwn(storeCollection.offers, offerId) || offerId.startsWith("hint_")) {
        return lbStoreCollectionService().purchase(uid, request.data || {});
      }
      const config = await lbGetEconomyConfig();
      const raw = Object.hasOwn(config.sinks.cosmetics.offers, offerId) ? config.sinks.cosmetics.offers[offerId] : null;
      if (!raw) throw new httpsV2.HttpsError("not-found", "Unknown offer.");
      const offer = {
        ...raw, offerId, economyConfigId: config.configId,
        // Legacy clients may only buy at the original published price.
        expectedPriceCoins: (request.data || {}).expectedPriceCoins ?? LB_STORE_COIN_OFFERS[offerId].priceCoins,
      };
      const result = await lbEconomyPurchaseOffer(
          db,
          uid,
          offer,
      );

      return {
        ok: true,
        purchased: result.purchased,
        alreadyOwned: result.alreadyOwned,
        priceCoins: result.priceCoins,
        coins: result.state.balances.coins,
        item: lbEconomyInventoryProjection(result.item),
        version: LB_ECONOMY_VERSION,
      };
    },
);

// LINKBALL_16_6B_ECONOMY_FOUNDATION_END

// LINKBALL_16_8B_COMMUNITY_FOUNDATION_START

const LB_COMMUNITY_CATEGORIES = new Set([
  "suggestion",
  "bug_report",
  "help",
  "matchmaking_issue",
  "feedback",
]);
const LB_COMMUNITY_STATUSES = new Set([
  "open",
  "reviewing",
  "resolved",
  "closed",
]);
const LB_COMMUNITY_WINDOW_MS = 15 * 60 * 1000;
const LB_COMMUNITY_WINDOW_LIMIT = 5;
const LB_COMMUNITY_DAILY_LIMIT = 20;
const LB_COMMUNITY_LIST_LIMIT = 30;

/**
 * @param {Object} request
 * @return {string}
 */
function lbCommunityRequireAuth(request) {
  if (!request.auth || !request.auth.uid) {
    throw new httpsV2.HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }
  return request.auth.uid;
}

/**
 * @param {Object} request
 * @return {string}
 */
function lbCommunityAccountType(request) {
  const firebase =
    request.auth && request.auth.token ?
      request.auth.token.firebase : null;
  const identities =
    firebase && firebase.identities ?
      firebase.identities : null;

  if (identities && identities["google.com"] != null) {
    return "google";
  }
  return "anonymous";
}

/**
 * @param {Object} data
 * @return {string}
 */
function lbCommunityCategory(data) {
  const category = String((data || {}).category || "").trim();

  if (!LB_COMMUNITY_CATEGORIES.has(category)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Unsupported community request category.",
    );
  }
  return category;
}

/**
 * @param {string} value
 * @param {boolean} allowWhitespaceControls
 * @return {boolean}
 */
function lbCommunityHasDisallowedControlChars(
    value,
    allowWhitespaceControls,
) {
  for (let i = 0; i < value.length; i += 1) {
    const code = value.charCodeAt(i);

    if (code === 0x7F) {
      return true;
    }

    if (code >= 0x20) {
      continue;
    }

    if (allowWhitespaceControls &&
        (code === 0x09 || code === 0x0A || code === 0x0D)) {
      continue;
    }

    return true;
  }

  return false;
}

/**
 * @param {Object} data
 * @param {string} field
 * @param {number} minLength
 * @param {number} maxLength
 * @return {string}
 */
const lbGraphemes = typeof Intl !== "undefined" && Intl.Segmenter ?
  new Intl.Segmenter("tr", {granularity: "grapheme"}) : null;
/**
 * Characters as the app's text fields count them: an emoji or a flag is one.
 * @param {string} value
 * @return {number}
 */
function lbTextLength(value) {
  if (!lbGraphemes) return [...value].length;
  let n = 0;
  for (const _ of lbGraphemes.segment(value)) n++; // eslint-disable-line no-unused-vars
  return n;
}

function lbCommunityRequiredText(data, field, minLength, maxLength) {
  const value = String((data || {})[field] || "").trim();
  const length = lbTextLength(value);

  if (length < minLength || length > maxLength) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid " + field + " length.",
    );
  }

  if (lbCommunityHasDisallowedControlChars(value, true)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid control characters.",
    );
  }

  return value;
}

/**
 * @param {Object} data
 * @param {string} field
 * @param {number} maxLength
 * @return {string|null}
 */
function lbCommunityOptionalText(data, field, maxLength) {
  const value = String((data || {})[field] || "").trim();
  if (!value) return null;

  if (lbTextLength(value) > maxLength ||
      lbCommunityHasDisallowedControlChars(value, false)) {
    throw new httpsV2.HttpsError(
        "invalid-argument",
        "Invalid " + field + ".",
    );
  }

  return value;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {number} now
 * @return {Promise<void>}
 */
async function lbCommunityConsumeRateLimit(db, uid, now) {
  const ref = db.ref("communityState/rateLimits/" + uid);
  const dayKey = new Date(now).toISOString().slice(0, 10);
  let blocked = false;

  const tx = await ref.transaction((raw) => {
    const state = raw && typeof raw === "object" ? {...raw} : {};

    let windowStart = Number(state.windowStart || 0);
    let windowCount = Number(state.windowCount || 0);

    if (!Number.isFinite(windowStart) ||
        now - windowStart >= LB_COMMUNITY_WINDOW_MS ||
        now < windowStart) {
      windowStart = now;
      windowCount = 0;
    }

    let dailyCount =
      state.dayKey === dayKey ?
        Number(state.dailyCount || 0) : 0;

    if (!Number.isFinite(windowCount)) windowCount = 0;
    if (!Number.isFinite(dailyCount)) dailyCount = 0;

    if (windowCount >= LB_COMMUNITY_WINDOW_LIMIT ||
        dailyCount >= LB_COMMUNITY_DAILY_LIMIT) {
      blocked = true;
      return;
    }

    return {
      windowStart: windowStart,
      windowCount: windowCount + 1,
      dayKey: dayKey,
      dailyCount: dailyCount + 1,
      lastSubmittedAt: now,
    };
  });

  if (!tx.committed || blocked) {
    throw new httpsV2.HttpsError(
        "resource-exhausted",
        "Too many community requests. Please try again later.",
    );
  }
}

/**
 * @param {Object} record
 * @return {Object}
 */
function lbCommunityProjection(record) {
  return {
    submissionId: record.submissionId,
    category: record.category,
    subject: record.subject,
    status: record.status,
    contextTag: record.contextTag,
    modeId: record.modeId,
    createdAt: record.createdAt,
    updatedAt: record.updatedAt,
  };
}

exports.submitCommunityRequest = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 10,
    },
    async (request) => {
      const uid = lbCommunityRequireAuth(request);
      const data = request.data || {};
      const category = lbCommunityCategory(data);
      const subject = lbCommunityRequiredText(
          data,
          "subject",
          4,
          80,
      );
      const message = lbCommunityRequiredText(
          data,
          "message",
          10,
          2000,
      );
      const contextTag = lbCommunityOptionalText(
          data,
          "contextTag",
          64,
      );
      const modeId = lbCommunityOptionalText(
          data,
          "modeId",
          64,
      );

      const db = getDatabase();
      const now = Date.now();

      await lbCommunityConsumeRateLimit(db, uid, now);

      const submissionRef = db.ref("communitySubmissions").push();
      const submissionId = submissionRef.key;

      if (!submissionId) {
        throw new httpsV2.HttpsError(
            "internal",
            "Could not create community request.",
        );
      }

      const record = {
        submissionId: submissionId,
        uid: uid,
        accountType: lbCommunityAccountType(request),
        category: category,
        subject: subject,
        message: message,
        contextTag: contextTag,
        modeId: modeId,
        status: "open",
        createdAt: now,
        updatedAt: now,
        schemaVersion: 1,
      };

      const projection = lbCommunityProjection(record);
      const updates = {};

      updates[
          "communitySubmissions/" + submissionId
      ] = record;
      updates[
          "communitySubmissionIndex/" + uid + "/" + submissionId
      ] = projection;

      await db.ref().update(updates);

      return {
        ok: true,
        submission: projection,
      };
    },
);

exports.getMyCommunityRequests = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 10,
    },
    async (request) => {
      const uid = lbCommunityRequireAuth(request);
      const db = getDatabase();

      const indexSnap =
        await db.ref("communitySubmissionIndex/" + uid).get();

      if (!indexSnap.exists() || !indexSnap.val()) {
        return {
          ok: true,
          submissions: [],
        };
      }

      const indexed = Object.values(indexSnap.val())
          .filter((item) => item && typeof item === "object")
          .filter((item) =>
            LB_COMMUNITY_CATEGORIES.has(String(item.category || "")) &&
            LB_COMMUNITY_STATUSES.has(String(item.status || "")),
          )
          .sort((a, b) =>
            Number(b.createdAt || 0) - Number(a.createdAt || 0),
          )
          .slice(0, LB_COMMUNITY_LIST_LIMIT);

      const submissions = [];

      for (const summary of indexed) {
        const submissionId =
          String(summary.submissionId || "").trim();
        if (!submissionId) continue;

        const recordSnap = await db.ref(
            "communitySubmissions/" + submissionId,
        ).get();

        if (!recordSnap.exists() || !recordSnap.val()) continue;

        const record = recordSnap.val();
        if (!record || typeof record !== "object") continue;
        if (record.uid !== uid) continue;

        submissions.push({
          submissionId: submissionId,
          category: record.category,
          subject: record.subject,
          message: record.message,
          contextTag: record.contextTag || null,
          modeId: record.modeId || null,
          status: record.status,
          createdAt: record.createdAt,
          updatedAt: record.updatedAt,
        });
      }

      return {
        ok: true,
        submissions: submissions,
      };
    },
);

// LINKBALL_16_8B_COMMUNITY_FOUNDATION_END

// LINKBALL_16_10B_PROGRESSION_FOUNDATION_START

// A durable outbox connects private progress and wallet transactions. If a
// request stops between them, the next read/claim settles the original receipt
// even after midnight or a Remote Config price change.
function lbPendingReward(sourceType, sourceId, amount, configId) {
  return {sourceType, sourceId, amount, economyConfigId: configId || "legacy"};
}
async function lbSettlePendingRewards(db, uid, statePath) {
  const pending = (await db.ref(statePath + "/pendingRewards").get()).val() || {};
  for (const [claimId, job] of Object.entries(pending)) {
    await lbProgressionGrantCoins(db, uid, claimId, job.sourceType, job.sourceId, job.amount, job.economyConfigId);
    await db.ref(statePath + "/pendingRewards/" + claimId).set(null);
  }
  return lbEconomyEnsure(db, uid);
}

const LB_PROGRESSION_VERSION = 2;
const LB_PROGRESSION_TIME_ZONE = "Europe/Istanbul";
const LB_PROGRESSION_LEVEL_CAP = 100;
const LB_PROGRESSION_SEASON_LEVEL_CAP = 50;

/**
 * @param {*} value
 * @return {number}
 */
function lbProgressionNumber(value) {
  const parsed = Number(value);

  if (!Number.isFinite(parsed) || parsed <= 0) {
    return 0;
  }

  return Math.floor(parsed);
}

/**
 * @param {*} value
 * @param {number} maxLength
 * @return {string}
 */
function lbProgressionText(value, maxLength) {
  return String(value || "").trim().slice(0, maxLength);
}

/**
 * Resolves the canonical retention day using server time only.
 *
 * @param {number=} now
 * @return {string}
 */
function lbProgressionDateKey(now) {
  const date = new Date(lbProgressionNumber(now) || Date.now());
  const formatter = new Intl.DateTimeFormat("en-CA", {
    timeZone: LB_PROGRESSION_TIME_ZONE,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  });
  const parts = formatter.formatToParts(date);
  const values = {};

  for (const part of parts) {
    if (part.type === "literal") continue;
    values[part.type] = part.value;
  }

  return [
    values.year,
    values.month,
    values.day,
  ].join("-");
}

/**
 * @param {string} fromDay
 * @param {string} toDay
 * @return {number}
 */
function lbProgressionDayDiff(fromDay, toDay) {
  const from = Date.parse(fromDay + "T00:00:00Z");
  const to = Date.parse(toDay + "T00:00:00Z");

  if (!Number.isFinite(from) || !Number.isFinite(to)) {
    return 0;
  }

  return Math.round((to - from) / 86400000);
}

/**
 * Uses the July -> June football season boundary.
 *
 * @param {string} dayKey
 * @return {Object}
 */
function lbProgressionSeason(dayKey) {
  const parts = dayKey.split("-");
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const startYear = month >= 7 ? year : year - 1;
  const endYear = startYear + 1;

  return {
    id: startYear + "-" + endYear,
    title: startYear + "-" + endYear + " Sezonu",
    startsOn: startYear + "-07-01",
    endsOn: endYear + "-06-30",
  };
}

/**
 * @param {number} xp
 * @param {number} cap
 * @return {Object}
 */
function lbProgressionLevel(xp, cap) {
  let remaining = lbProgressionNumber(xp);
  let level = 1;

  while (level < cap) {
    const required = 100 + ((level - 1) * 25);

    if (remaining < required) {
      return {
        level: level,
        currentXp: remaining,
        nextLevelXp: required,
      };
    }

    remaining -= required;
    level += 1;
  }

  return {
    level: cap,
    currentXp: 0,
    nextLevelXp: 0,
  };
}

/**
 * @param {Object|null|undefined} raw
 * @param {number=} now
 * @return {Object}
 */
function lbProgressionState(raw, now) {
  const currentTime = Math.max(lbProgressionNumber(now) || Date.now(), lbProgressionNumber(raw && raw.updatedAt));
  const dayKey = lbProgressionDateKey(currentTime);
  const currentSeason = lbProgressionSeason(dayKey);
  const data = raw && typeof raw === "object" ? raw : {};
  const rawSeason = data.season && typeof data.season === "object" ?
    data.season : {};
  const rawDaily = data.daily && typeof data.daily === "object" ?
    data.daily : {};
  const rawLastClaim = rawDaily.lastClaim &&
      typeof rawDaily.lastClaim === "object" ?
    rawDaily.lastClaim : {};
  const sameSeason =
    lbProgressionText(rawSeason.id, 32) === currentSeason.id;

  const pendingRewards = {...(data.pendingRewards || {})};
  if (Number(data.version || 0) < 2 && rawLastClaim.dateKey && rawLastClaim.coins > 0) {
    pendingRewards["daily_reward__" + rawLastClaim.dateKey] = lbPendingReward(
        "daily_reward", rawLastClaim.dateKey, rawLastClaim.coins, rawLastClaim.economyConfigId,
    );
  }
  return {
    pendingRewards,
    journeyClaims: {...(data.journeyClaims || {})},
    version: LB_PROGRESSION_VERSION,
    lifetimeXp: lbProgressionNumber(data.lifetimeXp),
    season: {
      id: currentSeason.id,
      title: currentSeason.title,
      startsOn: currentSeason.startsOn,
      endsOn: currentSeason.endsOn,
      xp: sameSeason ? lbProgressionNumber(rawSeason.xp) : 0,
    },
    daily: {
      lastClaimDay: lbProgressionText(rawDaily.lastClaimDay, 10),
      lastProtectedDay: lbProgressionText(rawDaily.lastProtectedDay, 10),
      currentStreak: lbProgressionNumber(rawDaily.currentStreak),
      bestStreak: lbProgressionNumber(rawDaily.bestStreak),
      lastClaim: {
        dateKey: lbProgressionText(rawLastClaim.dateKey, 10),
        dayIndex: lbProgressionNumber(rawLastClaim.dayIndex),
        baseCoins: lbProgressionNumber(rawLastClaim.baseCoins),
        multiplier: lbProgressionNumber(rawLastClaim.multiplier) || 1,
        coins: lbProgressionNumber(rawLastClaim.coins),
        xp: lbProgressionNumber(rawLastClaim.xp),
        streakProtected: rawLastClaim.streakProtected === true,
        freeProtection: rawLastClaim.freeProtection === true,
        supportItemId: lbProgressionText(rawLastClaim.supportItemId, 40),
        claimedAt: lbProgressionNumber(rawLastClaim.claimedAt),
        nonce: lbProgressionText(rawLastClaim.nonce, 80),
        economyConfigId: rawLastClaim.economyConfigId || "legacy",
      },
    },
    createdAt: lbProgressionNumber(data.createdAt),
    updatedAt: lbProgressionNumber(data.updatedAt),
  };
}

/**
 * @param {Object} state
 * @param {string} dayKey
 * @param {Object} benefits
 * @return {Object}
 */
function lbProgressionNextDaily(state, dayKey, benefits, config = economyConfig.DEFAULT_CONFIG) {
  const source = config.sources.daily_reward;
  const lastDay = state.daily.lastClaimDay;
  const alreadyClaimed = lastDay === dayKey;
  const gap = lastDay ? lbProgressionDayDiff(lastDay, dayKey) : 0;
  const returnPolicy = benefits.dailyReturn || dailyReturn.OFF;
  const paidProtection = !alreadyClaimed && gap === 2 && benefits.streakProtection === true;
  // Faz 2: everyone may cover one missed day once in seven days.
  const freeProtection = !alreadyClaimed && !paidProtection &&
    dailyReturn.freeProtection(state.daily, dayKey, returnPolicy);
  const streakProtected = paidProtection || freeProtection;
  const nextStreak = alreadyClaimed ? state.daily.currentStreak :
    (gap === 1 || streakProtected ? Math.max(1, state.daily.currentStreak + 1) : 1);
  const dayIndex = ((Math.max(1, nextStreak) - 1) % 7) + 1;
  const multiplier = Math.min(2, Math.max(1, lbProgressionNumber(benefits.dailyRewardMultiplier)));
  const receipt = state.daily.lastClaim;
  return {
    canClaim: source.enabled && (!lastDay || lastDay < dayKey),
    nextStreak, dayIndex,
    baseCoins: alreadyClaimed ? receipt.baseCoins : source.coinsByDay[dayIndex - 1],
    multiplier: alreadyClaimed ? receipt.multiplier : multiplier,
    coins: alreadyClaimed ? receipt.coins : source.coinsByDay[dayIndex - 1] * multiplier,
    xp: alreadyClaimed ? receipt.xp : source.xp,
    streakProtected: alreadyClaimed ? receipt.streakProtected : streakProtected,
    freeProtection: alreadyClaimed ? receipt.freeProtection : freeProtection,
    supportItemId: alreadyClaimed ? receipt.supportItemId : dailyReturn.loopSupport(dayIndex, returnPolicy) || "",
  };
}

/**
 * @param {Object} state
 * @param {Object} benefits
 * @param {number=} now
 * @return {Object}
 */
function lbProgressionProjection(state, benefits, now, config = economyConfig.DEFAULT_CONFIG) {
  const currentTime = lbProgressionNumber(now) || Date.now();
  const dayKey = lbProgressionDateKey(currentTime);
  const next = lbProgressionNextDaily(state, dayKey, benefits, config);
  const lifetimeLevel = lbProgressionLevel(
      state.lifetimeXp,
      LB_PROGRESSION_LEVEL_CAP,
  );
  const seasonLevel = lbProgressionLevel(
      state.season.xp,
      LB_PROGRESSION_SEASON_LEVEL_CAP,
  );

  return {
    lifetimeXp: state.lifetimeXp,
    level: {
      level: lifetimeLevel.level,
      currentXp: lifetimeLevel.currentXp,
      nextLevelXp: lifetimeLevel.nextLevelXp,
      cap: LB_PROGRESSION_LEVEL_CAP,
    },
    season: {
      id: state.season.id,
      title: state.season.title,
      startsOn: state.season.startsOn,
      endsOn: state.season.endsOn,
      xp: state.season.xp,
      level: seasonLevel.level,
      currentXp: seasonLevel.currentXp,
      nextLevelXp: seasonLevel.nextLevelXp,
      levelCap: LB_PROGRESSION_SEASON_LEVEL_CAP,
    },
    dailyReward: {
      enabled: config.sources.daily_reward.enabled,
      resetTimeZone: config.resetTimeZone,
      economyConfigId: config.configId,
      scheduleCoins: config.sources.daily_reward.coinsByDay.map((coins, i) =>
        state.daily.lastClaimDay === dayKey && i + 1 === next.dayIndex ? next.coins :
          coins * Math.min(2, Math.max(1, lbProgressionNumber(benefits.dailyRewardMultiplier)))),
      dateKey: dayKey,
      canClaim: next.canClaim,
      currentStreak: state.daily.currentStreak,
      bestStreak: state.daily.bestStreak,
      nextStreak: next.nextStreak,
      nextDayIndex: next.dayIndex,
      baseCoins: next.baseCoins,
      multiplier: next.multiplier,
      rewardCoins: next.coins,
      xpReward: next.xp,
      streakProtectionAvailable: benefits.streakProtection === true,
      wouldUseStreakProtection: next.streakProtected,
      scheduleSupports: dailyReturn.loopSchedule(benefits.dailyReturn || dailyReturn.OFF),
      rewardSupport: next.supportItemId,
      freeProtectionEnabled: (benefits.dailyReturn || dailyReturn.OFF).streakProtection,
      freeProtectionReadyOn: dailyReturn.protectionReadyOn(state.daily),
      lastClaimedAt: state.daily.lastClaim.claimedAt,
    },
    updatedAt: state.updatedAt,
    version: LB_PROGRESSION_VERSION,
  };
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbProgressionPremiumBenefits(db, uid) {
  const premiumSnap = await db.ref("premiumState/" + uid).get();
  const premium = lbPremiumState(
      premiumSnap.exists() ? premiumSnap.val() : null,
      Date.now(),
  );

  const returnPolicy = dailyReturn.policy((await db.ref("runtimeConfig/dailyReturn").get()).val(),
      !!await require("./boosts").policyFor(db, uid, true));
  return {...lbPremiumBenefits(premium.active), dailyReturn: returnPolicy};
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} state
 * @param {Object} benefits
 * @param {number=} now
 * @return {Promise<Object>}
 */
async function lbProgressionProject(db, uid, state, benefits, now, config) {
  config = config || await lbGetEconomyConfig();
  const projection = lbProgressionProjection(
      state,
      benefits,
      now,
      config,
  );

  await db.ref("progressionProfiles/" + uid).set(projection);
  return projection;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbProgressionEnsure(db, uid) {
  const ref = db.ref("progressionState/" + uid);
  const now = Date.now();

  const tx = await ref.transaction((current) => {
    const state = lbProgressionState(current, now);

    if (state.createdAt <= 0) {
      state.createdAt = now;
    }

    if (state.updatedAt <= 0) {
      state.updatedAt = now;
    }

    return state;
  });

  return lbProgressionState(tx.snapshot.val(), now);
}

/**
 * Idempotently credits a server-defined progression reward through the
 * canonical Phase 16.6 wallet/ledger.
 *
 * @param {Object} db
 * @param {string} uid
 * @param {string} claimId
 * @param {string} sourceType
 * @param {string} sourceId
 * @param {number} amount
 * @return {Promise<Object>}
 */
async function lbProgressionGrantCoins(
    db,
    uid,
    claimId,
    sourceType,
    sourceId,
    amount,
    configId = "legacy",
) {
  if (!Number.isSafeInteger(amount) || amount <= 0) {
    throw new httpsV2.HttpsError(
        "internal",
        "Progression reward amount is invalid.",
    );
  }

  const ref = db.ref("economyState/" + uid);
  const now = Date.now();

  const tx = await ref.transaction((current) => {
    const state = lbEconomyState(current);

    if (state.claims[claimId]) {
      return;
    }

    const MB = require("./meta_boosts");
    const coinMult = MB.coinMultiplierFor(state, sourceType, now);
    const seasonXpMult = MB.seasonXpMultiplierFor(state, now);
    const finalAmount = amount * coinMult;
    const balanceAfter = state.balances.coins + finalAmount;

    if (!Number.isSafeInteger(balanceAfter)) throw new httpsV2.HttpsError("out-of-range", "Balance overflow");
    const balanceBefore = state.balances.coins;
    state.balances.coins = balanceAfter;
    state.lifetimeEarned += finalAmount;
    state.claims[claimId] = {
      txId: claimId,
      sourceType: sourceType,
      sourceId: sourceId,
      amount: finalAmount,
      ...(coinMult > 1 ? {baseAmount: amount, coinMultiplier: coinMult} : {}),
      ...(seasonXpMult > 1 ? {seasonXpMultiplier: seasonXpMult} : {}),
      balanceBefore,
      economyConfigId: configId,
      balanceAfter: balanceAfter,
      claimedAt: now,
    };
    require("./free_rewards").recordMatchPiggy(state, sourceType, finalAmount, now);
    state.createdAt = state.createdAt > 0 ? state.createdAt : now;
    state.updatedAt = now;

    return state;
  });

  const state = lbEconomyState(tx.snapshot.val());
  const claim = state.claims[claimId];

  if (!claim || typeof claim !== "object") {
    throw new httpsV2.HttpsError(
        "internal",
        "Progression reward could not be resolved.",
    );
  }

  await lbEconomyProject(db, uid, state);

  return {
    granted: tx.committed === true,
    state: state,
    claim: claim,
  };
}

// Faz 2: the support a check-in day added. Idempotent per day (receipt in
// economyState.storeUses), so a retry or a later read settles a lost write.
async function lbHintsLive(db, uid) {
  return (await require("./boosts").policyFor(db, uid, true))?.version === 2;
}
async function lbSettleDailySupport(db, uid, state, onlyMissing = false) {
  const claim = state.daily.lastClaim;
  if (!claim.supportItemId || !claim.dateKey) return null;
  // Reads only repair a lost write: with the receipt in place there is nothing to do.
  if (onlyMissing && (await db.ref(`economyState/${uid}/storeUses/daily_reward__${claim.dateKey}`).get()).exists()) {
    return null;
  }
  let result = null; const live = await lbHintsLive(db, uid);
  const tx = await db.ref("economyState/" + uid).transaction((raw) => {
    const e = lbEconomyState(raw); require("./hints").markWallet(e, live);
    result = dailyReturn.grantSupport(e, "daily_reward__" + claim.dateKey, claim.supportItemId, "daily_reward",
        claim.dateKey, Date.now());
    return e;
  });
  await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
  return {itemId: claim.supportItemId, granted: result.granted, full: result.receipt.full === true,
    coins: result.receipt.coins || 0};
}

// Faz 2: one Temel bilgi when all daily missions of the day are claimed, in the
// legacy and the v3 mission paths alike (same receipt id, at most two a week).
async function lbGrantAllMissionsBonus(db, uid, dayKey) {
  const policy = dailyReturn.policy((await db.ref("runtimeConfig/dailyReturn").get()).val(),
      !!await require("./boosts").policyFor(db, uid, true));
  if (!policy.allMissionsBonus) return null;
  let result = null; const live = await lbHintsLive(db, uid);
  const tx = await db.ref("economyState/" + uid).transaction((raw) => {
    const e = lbEconomyState(raw); require("./hints").markWallet(e, live);
    result = dailyReturn.grantAllMissionsBonus(e, dayKey, Date.now(), policy);
    return e;
  });
  if (!result) return {itemId: dailyReturn.BONUS_ITEM, granted: false, weeklyLimit: true};
  await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
  return {itemId: dailyReturn.BONUS_ITEM, granted: result.granted, full: result.receipt.full === true,
    coins: result.receipt.coins || 0};
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} benefits
 * @return {Promise<Object>}
 */
async function lbProgressionClaimDaily(db, uid, benefits) {
  const config = await lbGetEconomyConfig();
  await lbProgressionEnsure(db, uid);
  const ref = db.ref("progressionState/" + uid);
  const now = Date.now();
  const dayKey = lbProgressionDateKey(now);
  const nonce = crypto.randomUUID();

  const tx = await ref.transaction((current) => {
    const state = lbProgressionState(current, now);

    if (state.daily.lastClaimDay >= dayKey) {
      return;
    }

    const next = lbProgressionNextDaily(
        state,
        dayKey,
        benefits,
        config,
    );
    if (!next.canClaim) return current;

    state.lifetimeXp += next.xp;
    state.season.xp += next.xp;
    state.daily.lastClaimDay = dayKey;
    state.daily.currentStreak = next.nextStreak;
    state.daily.bestStreak = Math.max(
        state.daily.bestStreak,
        next.nextStreak,
    );
    state.daily.lastClaim = {
      dateKey: dayKey,
      dayIndex: next.dayIndex,
      baseCoins: next.baseCoins,
      multiplier: next.multiplier,
      coins: next.coins,
      xp: next.xp,
      streakProtected: next.streakProtected,
      freeProtection: next.freeProtection,
      supportItemId: next.supportItemId,
      claimedAt: now,
      nonce: nonce,
      economyConfigId: config.configId,
    };
    if (next.freeProtection) state.daily.lastProtectedDay = dayKey;
    state.pendingRewards["daily_reward__" + dayKey] = lbPendingReward(
        "daily_reward", dayKey, next.coins, config.configId,
    );
    state.createdAt = state.createdAt > 0 ? state.createdAt : now;
    state.updatedAt = now;

    return state;
  });

  const state = lbProgressionState(tx.snapshot.val(), now);
  const claim = state.daily.lastClaim;

  if (claim.dateKey !== dayKey || claim.coins <= 0) {
    throw new httpsV2.HttpsError(
        "failed-precondition",
        "Daily reward is unavailable. Refresh and try again.",
    );
  }

  const economy = await lbSettlePendingRewards(db, uid, "progressionState/" + uid);
  const support = await lbSettleDailySupport(db, uid, state);
  const profile = await lbProgressionProject(
      db,
      uid,
      state,
      benefits,
      now,
      config,
  );

  return {
    support,
    granted: claim.nonce === nonce,
    alreadyClaimed: claim.nonce !== nonce,
    amount: claim.coins,
    xp: claim.xp,
    dayIndex: claim.dayIndex,
    multiplier: claim.multiplier,
    streakProtected: claim.streakProtected,
    walletCoins: economy.balances.coins,
    profile: profile,
  };
}

exports.getMyProgression = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const state = await lbProgressionEnsure(db, uid);
      await lbSettlePendingRewards(db, uid, "progressionState/" + uid);
      await lbSettleDailySupport(db, uid, state, true);
      const benefits = await lbProgressionPremiumBenefits(db, uid);
      const profile = await lbProgressionProject(
          db,
          uid,
          state,
          benefits,
          Date.now(),
      );

      return {
        ok: true,
        profile: profile,
        version: LB_PROGRESSION_VERSION,
      };
    },
);

exports.claimDailyReward = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const benefits = await lbProgressionPremiumBenefits(db, uid);
      const result = await lbProgressionClaimDaily(
          db,
          uid,
          benefits,
      );

      return {
        ok: true,
        granted: result.granted,
        alreadyClaimed: result.alreadyClaimed,
        amount: result.amount,
        xp: result.xp,
        dayIndex: result.dayIndex,
        multiplier: result.multiplier,
        streakProtected: result.streakProtected,
        support: result.support,
        walletCoins: result.walletCoins,
        profile: result.profile,
        version: LB_PROGRESSION_VERSION,
      };
    },
);

// LINKBALL_16_10B_PROGRESSION_FOUNDATION_END

// LINKBALL_16_10C_MISSION_ENGINE_START

const missionV3 = require("./missions_v3");
const missionEvents = require("./mission_events");
const LB_MISSION_VERSION = 2;
const LB_MISSION_DAILY_DEFINITIONS = Object.freeze([
  Object.freeze({
    id: "daily_ranked_play_3",
    title: "Bugün 3 sıralamalı maç oyna",
    description: "Güvenilir sıralamalı maç sonuçlarından ilerler.",
    metric: "rankedPlayed",
    target: 3,
    rewardCoins: economyConfig.defaults.sources.daily_mission.amount,
  }),
  Object.freeze({
    id: "daily_ranked_win_1",
    title: "Bugün 1 sıralamalı maç kazan",
    description: "Sunucuda doğrulanmış bir sıralamalı galibiyet kazan.",
    metric: "rankedWins",
    target: 1,
    rewardCoins: economyConfig.defaults.sources.daily_mission.amount,
  }),
  Object.freeze({
    id: "daily_challenge_1",
    title: "Günlük Mücadeleyi tamamla",
    description: "Sunucuda doğrulanmış Günlük Mücadeleyi bitir.",
    metric: "dailyChallenge",
    target: 1,
    rewardCoins: economyConfig.defaults.sources.daily_mission.amount,
  }),
]);

const LB_MISSION_GENERAL_CHAINS = Object.freeze([
  Object.freeze({
    id: "ranked_played",
    metric: "rankedPlayed",
    stages: Object.freeze([
      Object.freeze({
        id: "general_ranked_play_5",
        title: "5 sıralamalı maç oyna",
        target: 5,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_play_5,
      }),
      Object.freeze({
        id: "general_ranked_play_25",
        title: "25 sıralamalı maç oyna",
        target: 25,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_play_25,
      }),
      Object.freeze({
        id: "general_ranked_play_100",
        title: "100 sıralamalı maç oyna",
        target: 100,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_play_100,
      }),
      Object.freeze({
        id: "general_ranked_play_250",
        title: "250 sıralamalı maç oyna",
        target: 250,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_play_250,
      }),
    ]),
  }),
  Object.freeze({
    id: "ranked_wins",
    metric: "rankedWins",
    stages: Object.freeze([
      Object.freeze({
        id: "general_ranked_wins_3",
        title: "3 sıralamalı maç kazan",
        target: 3,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_wins_3,
      }),
      Object.freeze({
        id: "general_ranked_wins_10",
        title: "10 sıralamalı maç kazan",
        target: 10,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_wins_10,
      }),
      Object.freeze({
        id: "general_ranked_wins_50",
        title: "50 sıralamalı maç kazan",
        target: 50,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_wins_50,
      }),
      Object.freeze({
        id: "general_ranked_wins_100",
        title: "100 sıralamalı maç kazan",
        target: 100,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_ranked_wins_100,
      }),
    ]),
  }),
  Object.freeze({
    id: "daily_days",
    metric: "dailyDays",
    stages: Object.freeze([
      Object.freeze({
        id: "general_daily_days_3",
        title: "3 Günlük Mücadele tamamla",
        target: 3,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_daily_days_3,
      }),
      Object.freeze({
        id: "general_daily_days_7",
        title: "7 Günlük Mücadele tamamla",
        target: 7,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_daily_days_7,
      }),
      Object.freeze({
        id: "general_daily_days_30",
        title: "30 Günlük Mücadele tamamla",
        target: 30,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_daily_days_30,
      }),
      Object.freeze({
        id: "general_daily_days_100",
        title: "100 Günlük Mücadele tamamla",
        target: 100,
        rewardCoins: economyConfig.defaults.sources.general_mission.rewards.general_daily_days_100,
      }),
    ]),
  }),
]);

/**
 * @param {Object|null|undefined} raw
 * @param {number=} now
 * @return {Object}
 */
function lbMissionState(raw, now) {
  const currentTime = lbProgressionNumber(now) || Date.now();
  let dayKey = lbProgressionDateKey(currentTime);
  const data = raw && typeof raw === "object" ? raw : {};
  const rawDaily = data.daily && typeof data.daily === "object" ?
    data.daily : {};
  if (String(rawDaily.dateKey || "") > dayKey) dayKey = rawDaily.dateKey;
  const sameDay = String(rawDaily.dateKey || "") === dayKey;
  const rawCounters = sameDay &&
      rawDaily.counters &&
      typeof rawDaily.counters === "object" ?
    rawDaily.counters : {};
  const rawProcessed = sameDay &&
      rawDaily.processed &&
      typeof rawDaily.processed === "object" ?
    rawDaily.processed : {};
  const rawClaims = sameDay &&
      rawDaily.claims &&
      typeof rawDaily.claims === "object" ?
    rawDaily.claims : {};
  const rawGeneralClaims =
    data.generalClaims && typeof data.generalClaims === "object" ?
      data.generalClaims : {};

  const pendingRewards = {...(data.pendingRewards || {})};
  if (Number(data.version || 0) < 2) {
    for (const [period, claims] of [[rawDaily.dateKey, rawDaily.claims], ["general", rawGeneralClaims]]) {
      if (!period || !claims) continue;
      for (const [id, claim] of Object.entries(claims)) {
        if (!claim || !Number.isSafeInteger(claim.rewardCoins) || claim.rewardCoins <= 0) continue;
        const sourceId = period + "__" + id;
        pendingRewards["mission_reward__" + sourceId] = lbPendingReward(
            "mission_reward", sourceId, claim.rewardCoins, claim.economyConfigId,
        );
      }
    }
  }
  return missionV3.decorate({
    pendingRewards,
    version: LB_MISSION_VERSION,
    daily: {
      dateKey: dayKey,
      counters: {
        rankedPlayed: lbProgressionNumber(rawCounters.rankedPlayed),
        rankedWins: lbProgressionNumber(rawCounters.rankedWins),
        dailyChallenge: Math.min(
            1,
            lbProgressionNumber(rawCounters.dailyChallenge),
        ),
      },
      processed: {...rawProcessed},
      claims: {...rawClaims},
    },
    externalDailyClaims: {...(data.externalDailyClaims || {})},
    generalClaims: {...rawGeneralClaims},
    createdAt: lbProgressionNumber(data.createdAt),
    updatedAt: lbProgressionNumber(data.updatedAt),
  }, data, currentTime);
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbMissionTrustedTotals(db, uid) {
  const snapshots = await Promise.all([
    db.ref("rankedState/profiles/" + uid).get(),
    db.ref("achievementState/" + uid).get(),
  ]);
  const ranked = lbRankedProfile(
      snapshots[0].exists() ? snapshots[0].val() : null,
  );
  const achievement = snapshots[1].exists() && snapshots[1].val() ?
    snapshots[1].val() : {};
  const signals = achievement.signals &&
      typeof achievement.signals === "object" ?
    achievement.signals : {};

  return {
    rankedPlayed: ranked.wins + ranked.losses + ranked.draws,
    rankedWins: ranked.wins,
    dailyDays: lbAchievementNumber(signals.daily_days),
  };
}

/**
 * @param {Object} definition
 * @param {Object} state
 * @param {Object} totals
 * @param {string} kind
 * @param {Object|null=} chain
 * @param {number=} stageIndex
 * @return {Object}
 */
function lbMissionRewardDefinition(definition, kind, config) {
  const source = config.sources[kind === "daily" ? "daily_mission" : "general_mission"];
  return {...definition, enabled: source.enabled,
    rewardCoins: kind === "daily" ? source.amount : source.rewards[definition.id]};
}

function lbMissionProjectionItem(
    definition,
    state,
    totals,
    kind,
    chain,
    stageIndex,
    config = economyConfig.DEFAULT_CONFIG,
) {
  definition = lbMissionRewardDefinition(definition, kind, config);
  const isDaily = kind === "daily";
  const progress = isDaily ?
    lbProgressionNumber(
        state.daily.counters[definition.metric],
    ) :
    lbProgressionNumber(totals[definition.metric]);
  const claim = isDaily ?
    state.daily.claims[definition.id] :
    state.generalClaims[definition.id];
  const claimed = claim != null;
  const target = lbProgressionNumber(definition.target);

  return {
    id: definition.id,
    routeKey: definition.metric === "dailyChallenge" || definition.metric === "dailyDays" ?
      "daily_matches" : "online_ranked",
    rewardSp: kind === "daily" ? 30 : 50,
    kind: kind,
    title: definition.title,
    description: String(definition.description || ""),
    progress: Math.min(progress, target),
    rawProgress: progress,
    target: target,
    rewardCoins: claimed ? lbProgressionNumber(claim.rewardCoins) : definition.rewardCoins,
    enabled: definition.enabled,
    limitReached: isDaily && !claimed &&
      Object.keys(state.daily.claims).length >= config.sources.daily_mission.dailyLimit,
    claimable: !claimed && definition.enabled && progress >= target &&
      (!isDaily || Object.keys(state.daily.claims).length < config.sources.daily_mission.dailyLimit),
    claimed: claimed,
    claimedAt: claim && typeof claim === "object" ?
      lbProgressionNumber(claim.claimedAt) : 0,
    chainId: chain ? chain.id : "",
    stage: chain ? (lbProgressionNumber(stageIndex) + 1) : 0,
    stageCount: chain ? chain.stages.length : 0,
  };
}

/**
 * @param {Object} chain
 * @param {Object} state
 * @param {Object} totals
 * @return {Object}
 */
function lbMissionGeneralProjection(chain, state, totals, config) {
  let selectedIndex = chain.stages.length - 1;

  for (let i = 0; i < chain.stages.length; i += 1) {
    if (!state.generalClaims[chain.stages[i].id]) {
      selectedIndex = i;
      break;
    }
  }

  return lbMissionProjectionItem(
      {...chain.stages[selectedIndex], metric: chain.metric},
      state,
      totals,
      "general",
      chain,
      selectedIndex,
      config,
  );
}

/**
 * @param {Object} state
 * @param {Object} totals
 * @return {Object}
 */
function lbMissionProjection(state, totals, config = economyConfig.DEFAULT_CONFIG, policy = {}) {
  const daily = LB_MISSION_DAILY_DEFINITIONS.map(
      (definition) => lbMissionProjectionItem(
          definition,
          state,
          totals,
          "daily", null, 0, config,
      ),
  );
  const general = LB_MISSION_GENERAL_CHAINS.map(
      (chain) => lbMissionGeneralProjection(chain, state, totals, config),
  );

  return {
    dateKey: state.daily.dateKey,
    economyConfigId: config.configId,
    dailyClaimLimit: state.schemaVersion === 3 ? missionV3.rewards(policy).dailyLimit :
      config.sources.daily_mission.dailyLimit,
    daily: state.schemaVersion === 3 && state.daily.assigned.length ? missionV3.items(state, policy).daily : daily,
    general: [...general, ...(state.schemaVersion === 3 ? missionV3.items(state, policy).general : [])],
    weekly: state.schemaVersion === 3 ? missionV3.items(state, policy).weekly : [],
    weeklyEnabled: policy.weeklyEnabled === true,
    weekKey: state.weekly.weekKey,
    weeklyClaimLimit: missionV3.rewards(policy).weeklyLimit,
    // Bonus claims are not missions; the counters stay within the limit.
    weeklyCompletedCount: Object.keys(state.weekly.claims || {}).filter((id) => !id.endsWith("_bonus")).length,
    availabilityNotice: state.availabilityNotice || "",
    dailyCompletedCount: Object.keys(state.daily.claims).filter((id) => !id.endsWith("_bonus")).length,
    generalCompletedCount: Object.keys(
        state.generalClaims,
    ).length,
    updatedAt: state.updatedAt,
    version: state.schemaVersion,
  };
}

async function lbMissionEnsure(db, uid) {
  const now = Date.now();
  const policy = await lbMissionV3Policy(db, uid, true, now);
  const ref = db.ref("missionState/" + uid);

  const tx = await ref.transaction((current) => {
    const state = lbMissionState(current, now);

    state.createdAt = state.createdAt > 0 ? state.createdAt : now;
    state.updatedAt = now;
    for (const event of policy.events || []) missionV3.record(state, event, now);
    missionV3.assign(state, uid, policy.readyModes || {}, policy, now);

    return state;
  });

  return lbMissionState(tx.snapshot.val(), now);
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {Object} state
 * @return {Promise<Object>}
 */
async function lbMissionProject(db, uid, state, config) {
  config = config || await lbGetEconomyConfig();
  const totals = await lbMissionTrustedTotals(db, uid);
  const policy = await lbMissionV3Policy(db, uid);
  const projection = lbMissionProjection(state, totals, config, policy);

  await db.ref("missionProfiles/" + uid).set(projection);
  return projection;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} mode
 * @param {string} matchId
 * @param {string} result
 * @param {number} settledAt
 * @return {Promise<void>}
 */
async function lbMissionRecordRanked(
    db,
    uid,
    mode,
    matchId,
    result,
    settledAt,
    source = "ranked_settlement",
) {
  const now = Date.now();
  const currentDay = lbProgressionDateKey(now);
  const eventDay = lbProgressionDateKey(settledAt);

  const ref = db.ref("missionState/" + uid);
  const eventKey = "ranked__" + mode + "__" + matchId;
  const tx = await ref.transaction((current) => {
    const state = lbMissionState(current, now);
    if (state.daily.dateKey !== currentDay) return current;

    if (eventDay === currentDay && state.daily.processed[eventKey]) return;
    const modeId = ({shared_xi: "club_club", grid: "grid_classic", five: "random_five"})[mode] || mode;
    const changed = missionV3.record(state, {uid, modeId,
      eventId: matchId,
      source, result, serverFinishedAtMs: settledAt,
      serverValidated: true, verificationVersion: 1}, now);
    if (!changed) return;
    if (eventDay === currentDay) state.daily.processed[eventKey] = true;

    state.createdAt = state.createdAt > 0 ?
      state.createdAt : now;
    state.updatedAt = now;
    return state;
  });

  if (!tx.committed) return;

  await lbMissionProject(
      db,
      uid,
      lbMissionState(tx.snapshot.val(), now),
  );
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} dateKey
 * @return {Promise<void>}
 */
async function lbMissionRecordDailyChallenge(db, uid, dateKey) {
  const now = Date.now();

  if (dateKey !== lbProgressionDateKey(now)) return;

  const ref = db.ref("missionState/" + uid);
  const eventKey = "daily_challenge__" + dateKey;
  const tx = await ref.transaction((current) => {
    const state = lbMissionState(current, now);
    if (state.daily.dateKey !== dateKey) return current;

    if (state.daily.processed[eventKey]) {
      return;
    }

    state.daily.processed[eventKey] = true;
    state.daily.counters.dailyChallenge = 1;
    state.createdAt = state.createdAt > 0 ?
      state.createdAt : now;
    state.updatedAt = now;
    return state;
  });

  if (!tx.committed) return;

  await lbMissionProject(
      db,
      uid,
      lbMissionState(tx.snapshot.val(), now),
  );
}

/**
 * @param {string} missionId
 * @return {Object|null}
 */
function lbMissionDefinition(missionId, config = economyConfig.DEFAULT_CONFIG) {
  for (const definition of LB_MISSION_DAILY_DEFINITIONS) {
    if (definition.id === missionId) {
      return {
        kind: "daily",
        definition: lbMissionRewardDefinition(definition, "daily", config),
        chain: null,
        stageIndex: -1,
      };
    }
  }

  for (const chain of LB_MISSION_GENERAL_CHAINS) {
    for (let i = 0; i < chain.stages.length; i += 1) {
      if (chain.stages[i].id === missionId) {
        return {
          kind: "general",
          definition: lbMissionRewardDefinition({...chain.stages[i], metric: chain.metric}, "general", config),
          chain: chain,
          stageIndex: i,
        };
      }
    }
  }

  return null;
}

/**
 * @param {Object} resolved
 * @param {Object} state
 * @param {Object} totals
 * @return {number}
 */
function lbMissionProgress(resolved, state, totals) {
  if (resolved.kind === "daily") {
    return lbProgressionNumber(
        state.daily.counters[resolved.definition.metric],
    );
  }

  return lbProgressionNumber(
      totals[resolved.definition.metric],
  );
}

/**
 * @param {Object} resolved
 * @param {Object} state
 * @return {void}
 */
function lbMissionRequirePreviousStages(resolved, state) {
  if (resolved.kind !== "general" ||
      !resolved.chain ||
      resolved.stageIndex <= 0) {
    return;
  }

  for (let i = 0; i < resolved.stageIndex; i += 1) {
    const previousId = resolved.chain.stages[i].id;

    if (!state.generalClaims[previousId]) {
      throw new httpsV2.HttpsError(
          "failed-precondition",
          "Complete the previous mission stage first.",
      );
    }
  }
}

/**
 * @param {Object} db
 * @param {string} uid
 * @param {string} missionId
 * @return {Promise<Object>}
 */
async function lbMissionClaim(db, uid, missionId, expectedPeriodKey) {
  const config = await lbGetEconomyConfig();
  const resolved = lbMissionDefinition(missionId, config);
  const initial = await lbMissionEnsure(db, uid);
  if (!resolved || initial.schemaVersion === 3 && resolved.kind === "daily") {
    return lbMissionV3Claim(db, uid, missionId, config, expectedPeriodKey);
  }
  await lbSettlePendingRewards(db, uid, "missionState/" + uid);
  const now = Date.now();
  const dayKey = lbProgressionDateKey(now);
  const periodKey = resolved.kind === "daily" ? dayKey : "general";
  const sourceId = periodKey + "__" + missionId;
  const totals = await lbMissionTrustedTotals(db, uid);
  const nonce = crypto.randomUUID();
  const tx = await db.ref("missionState/" + uid).transaction((current) => {
    const state = lbMissionState(current, now);
    if (state.daily.dateKey !== dayKey) return current;
    const claims = resolved.kind === "daily" ? state.daily.claims : state.generalClaims;
    if (claims[missionId]) return;
    if (!resolved.definition.enabled || (resolved.kind === "daily" &&
        Object.keys(claims).length >= config.sources.daily_mission.dailyLimit)) return current;
    try {
      lbMissionRequirePreviousStages(resolved, state);
    } catch (error) {
      return current;
    }
    if (lbMissionProgress(resolved, state, totals) < resolved.definition.target) return current;
    claims[missionId] = {
      claimedAt: now, rewardCoins: resolved.definition.rewardCoins, nonce, economyConfigId: config.configId,
    };
    state.pendingRewards["mission_reward__" + sourceId] = lbPendingReward(
        "mission_reward", sourceId, resolved.definition.rewardCoins, config.configId,
    );
    state.createdAt = state.createdAt || now;
    state.updatedAt = now;
    return state;
  });
  const state = lbMissionState(tx.snapshot.val(), now);
  const claims = resolved.kind === "daily" ? state.daily.claims : state.generalClaims;
  const claim = claims[missionId];
  if (state.daily.dateKey !== dayKey || !claim) {
    throw new httpsV2.HttpsError("failed-precondition", "Görev henüz tamamlanmadı veya günlük limit doldu. Yenile.");
  }
  const economy = await lbSettlePendingRewards(db, uid, "missionState/" + uid);
  const allDone = resolved.kind === "daily" &&
    Object.keys(state.daily.claims).length >= config.sources.daily_mission.dailyLimit;
  const supportBonus = allDone ? await lbGrantAllMissionsBonus(db, uid, dayKey) : null;
  const profile = await lbMissionProject(db, uid, state, config);
  const settledAmount = economy.claims["mission_reward__" + sourceId]?.amount || claim.rewardCoins;
  return {
    granted: claim.nonce === nonce, alreadyClaimed: claim.nonce !== nonce,
    amount: settledAmount, walletCoins: economy.balances.coins, profile, missionId, periodKey, supportBonus,
  };
}

exports.syncRankedMissions = onValueWritten(
    {
      ref: "/rankedState/settlements/{mode}/{matchId}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      if (event.data.before.exists() ||
          !event.data.after.exists()) {
        return;
      }

      const settlement = event.data.after.val() || {};

      if (settlement.serverValidated !== true || settlement.forfeit === true ||
          settlement.rankedEligible === false) return;

      const db = getDatabase();
      const mode = String(event.params.mode || "");
      const matchId = String(event.params.matchId || "");
      const settledAt = lbProgressionNumber(
          settlement.settledAt,
      );
      const participants = [
        {
          uid: String(settlement.player1Uid || ""),
          result: String(settlement.player1Result ||
            settlement.rewards?.[settlement.player1Uid]?.result || ""),
        },
        {
          uid: String(settlement.player2Uid || ""),
          result: String(settlement.player2Result ||
            settlement.rewards?.[settlement.player2Uid]?.result || ""),
        },
      ];

      for (const participant of participants) {
        if (!participant.uid || settlement.participants?.[participant.uid] === false ||
            !["win", "draw", "loss"].includes(participant.result)) continue;
        if (!await lbAchievementEligible(
            db,
            participant.uid,
        )) {
          continue;
        }

        await lbMissionRecordRanked(
            db,
            participant.uid,
            mode,
            matchId,
            participant.result,
            settledAt,
        );
      }
    },
);

exports.syncDailyMissions = onValueWritten(
    {
      ref: "/dailyLeaderboard/{dateKey}/{uid}",
      instance: "sharedix-default-rtdb",
      region: "europe-west1",
    },
    async (event) => {
      if (!event.data.after.exists()) return;

      const row = event.data.after.val() || {};

      if (row.serverValidated !== true) return;

      const uid = String(event.params.uid || "");
      const dateKey = String(event.params.dateKey || "");
      const db = getDatabase();

      if (!uid || !await lbAchievementEligible(db, uid)) {
        return;
      }

      await lbMissionRecordDailyChallenge(
          db,
          uid,
          dateKey,
      );
    },
);

exports.getMyMissions = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const db = getDatabase();
      const state = await lbMissionEnsure(db, uid);
      await lbSettlePendingRewards(db, uid, "missionState/" + uid);
      const profile = await lbMissionProject(
          db,
          uid,
          state,
      );

      return {
        ok: true,
        profile: profile,
        version: LB_MISSION_VERSION,
      };
    },
);

exports.claimMissionReward = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 20,
    },
    async (request) => {
      lbRequireGoogleLinked(request);

      const uid = request.auth.uid;
      const missionId = String(
          (request.data || {}).missionId || "",
      ).trim();

      if (!/^[a-z0-9_]{3,80}$/.test(missionId)) {
        throw new httpsV2.HttpsError(
            "invalid-argument",
            "Invalid mission id.",
        );
      }

      const result = await lbMissionClaim(
          getDatabase(), uid, missionId, request.data?.periodKey,
      );

      return {
        ok: true,
        ...result,
        version: LB_MISSION_VERSION,
      };
    },
);


// Admin-owned pilot configuration. Missing mode/content readiness fails closed.
exports.refreshMissionServiceHealth = onSchedule({region: "europe-west1", schedule: "every 5 minutes",
  maxInstances: 1, timeoutSeconds: 60}, async () => {
  const db = getDatabase();
  const policy = (await db.ref("runtimeConfig/missionsV3").get()).val();
  if (policy?.enabled !== true || !(policy.readyModes?.online || policy.readyModes?.friends)) return;
  const health = await require("./mission_health").collect();
  await db.ref("runtimeConfig/missionsV3/serviceHealth").transaction((previous) =>
    previous?.checkedAt > health.checkedAt ? previous : health);
});
async function lbMissionV3Policy(db, uid, checkReadiness = false, time = Date.now()) {
  const runtime = (await db.ref("runtimeConfig").get()).val() || {};
  const raw = runtime.missionsV3 || {};
  const enabled = raw.enabled === true && (raw.public === true || raw.betaUids?.[uid] === true);
  const health = checkReadiness && enabled ? await require("./mission_readiness").resolve(
      db, uid, raw.readyModes, runtime, time,
      economyConfig.squadPolicy(await lbGetEconomyConfig()).enabled) : {};
  return {...raw, ...health, enabled, weeklyEnabled: enabled && raw.weeklyEnabled === true,
    careerEnabled: enabled && raw.careerEnabled === true};
}
// XP granted once per id (journeyClaims doubles as the idempotency record).
async function lbProgressionGrantOnce(db, uid, id, xp) {
  const now = Date.now();
  const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
    const s = lbProgressionState(raw, now);
    if (!s.journeyClaims[id]) {
      s.lifetimeXp += xp; s.season.xp += xp;
      s.journeyClaims[id] = {xp, claimedAt: now}; s.updatedAt = now;
    }
    return s;
  });
  await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
      await lbProgressionPremiumBenefits(db, uid), now);
}
async function lbMissionV3Claim(db, uid, missionId, config, periodKey) {
  const policy = await lbMissionV3Policy(db, uid);
  const now = Date.now(); const nonce = crypto.randomUUID();
  let outcome; let failure;
  const tx = await db.ref("missionState/" + uid).transaction((raw) => {
    outcome = null; failure = null;
    const state = lbMissionState(raw, now);
    try {
      const projected = missionV3.items(state, policy);
      const card = [...projected.daily, ...projected.weekly, ...projected.general].find((d) => d.id === missionId);
      if (card && periodKey !== card.periodKey) {
        throw new httpsV2.HttpsError("failed-precondition", "Görev dönemi değişti. Ekranı yenile.");
      }
      outcome = missionV3.claim(state, missionId, policy, now, nonce);
    } catch (e) {
      failure = e; return state;
    }
    if (!outcome) return state;
    const key = "mission_reward__" + outcome.sourceId;
    if (outcome.claim.nonce === nonce) {
      state.pendingRewards[key] = lbPendingReward(
          "mission_reward", outcome.sourceId, outcome.claim.rewardCoins, "missions-v3");
    }
    state.updatedAt = now; return state;
  });
  if (failure) {
    // A coded rejection reaches the app as it is; anything else is a bug: logged with
    // its stack, and answered with a readable message instead of "Unknown error code".
    if (failure.code) throw new httpsV2.HttpsError(failure.code, failure.message);
    logger.error("mission claim failed", {uid, missionId, error: String(failure?.stack || failure)});
    throw new httpsV2.HttpsError("internal", "Görev ödülü şu anda alınamadı. Biraz sonra yeniden dene.");
  }
  if (!outcome) throw new httpsV2.HttpsError("invalid-argument", "Bilinmeyen görev. Ekranı yenile.");
  // Mission XP: once per reward receipt, also when a retry finds the claim already made.
  if (outcome.claim.rewardXp > 0) {
    await lbProgressionGrantOnce(db, uid, "mission__" + outcome.sourceId, outcome.claim.rewardXp);
  }
  const economy = await lbSettlePendingRewards(db, uid, "missionState/" + uid);
  const supportBonus = outcome.item.id === "daily_bonus" ?
    await lbGrantAllMissionsBonus(db, uid, outcome.periodKey) : null;
  const awardedCrate = outcome.item.id === "daily_bonus" ?
    await lbMatchCratesService().grantMatchCrate(
        uid,
        "mission_daily_bonus__" + outcome.periodKey,
        "daily_mission",
        outcome.periodKey,
    ) : null;
  const profile = await lbMissionProject(db, uid, lbMissionState(tx.snapshot.val(), now), config);
  const settledAmount = economy.claims["mission_reward__" + outcome.sourceId]?.amount || outcome.claim.rewardCoins;
  return {granted: outcome.claim.nonce === nonce, alreadyClaimed: outcome.claim.nonce !== nonce,
    amount: settledAmount, walletCoins: economy.balances.coins, profile,
    missionId, periodKey: outcome.periodKey, supportBonus,
    ...(awardedCrate ? {awardedCrate} : {})};
}
async function lbMissionRecordEvents(db, uid, events) {
  if (!events.length || !await lbAchievementEligible(db, uid)) return;
  const now = Date.now();
  const tx = await db.ref("missionState/" + uid).transaction((raw) => {
    const state = lbMissionState(raw, now);
    for (const event of events) if (event.uid === uid) missionV3.record(state, event, now);
    state.updatedAt = now; state.createdAt ||= now; return state;
  });
  await lbMissionProject(db, uid, lbMissionState(tx.snapshot.val(), now));
}
exports.syncSoloMissions = onValueWritten({ref: "/economyState/{uid}/{family}",
  instance: "sharedix-default-rtdb", region: "europe-west1"}, async (event) => {
  const {uid, family} = event.params;
  const events = missionEvents.changedRuns(uid, family, event.data.before.val(), event.data.after.val());
  await lbMissionRecordEvents(getDatabase(), uid, events);
});
exports.syncWordMissions = onValueWritten({ref: "/dailyWordState/{uid}",
  instance: "sharedix-default-rtdb", region: "europe-west1"}, async (event) => {
  const {uid} = event.params;
  await lbMissionRecordEvents(getDatabase(), uid,
      missionEvents.changedWords(uid, event.data.before.val(), event.data.after.val()));
});
async function lbMissionFriendResult(family, event) {
  const {mode, roomId} = event.params;
  const events = missionEvents.changedFriends(family, mode, roomId,
      event.data.before.val(), event.data.after.val());
  for (const result of events) await lbMissionRecordEvents(getDatabase(), result.uid, [result]);
}
exports.syncPvpFriendMissions = onValueWritten({ref: "/pvpV1/{mode}/rooms/{roomId}",
  instance: "sharedix-default-rtdb", region: "europe-west1"}, async (event) => {
  await lbMissionFriendResult("pvpV1", event);
});
exports.syncDuelFriendMissions = onValueWritten({ref: "/careerTransferOnline/{mode}/rooms/{roomId}",
  instance: "sharedix-default-rtdb", region: "europe-west1"}, async (event) => {
  await lbMissionFriendResult("careerTransferOnline", event);
});
for (const [family] of require("./mission_story_events").definitions) {
  exports["syncMission_" + family] = onValueWritten({ref: "/" + family + "/{uid}",
    instance: "sharedix-default-rtdb", region: "europe-west1"}, async (event) => {
    const {uid} = event.params;
    await lbMissionRecordEvents(getDatabase(), uid, require("./mission_story_events")
        .changed(uid, family, event.data.before.val(), event.data.after.val()));
  });
}

// LINKBALL_16_10C_MISSION_ENGINE_END


// LINKBALL_08B_ACCOUNT_DELETION_START

const LB_ACCOUNT_SHARED_COLLECTIONS = [
  "matches",
  "rooms",
  "gridMatches",
  "cinkoMatches",
  "fiveMatches",
];

const LB_ACCOUNT_QUEUE_PATHS = [
  "matchmaking/queue",
  "matchmaking/gridQueue",
  "matchmaking/cinkoQueue",
  "matchmaking/fiveQueue",
  "matchmaking/lotoQueue",
];

/**
 * @param {*} value
 * @param {string} uid
 * @return {boolean}
 */
function lbAccountContainsUid(value, uid) {
  if (value === uid) return true;
  if (Array.isArray(value)) {
    return value.some((item) => lbAccountContainsUid(item, uid));
  }
  if (!value || typeof value !== "object") return false;
  if (Object.prototype.hasOwnProperty.call(value, uid)) return true;
  return Object.values(value).some(
      (item) => lbAccountContainsUid(item, uid),
  );
}

/**
 * @param {*} value
 * @param {string} uid
 * @return {*}
 */
function lbAccountScrubUid(value, uid) {
  if (Array.isArray(value)) {
    return value.map((item) => {
      if (item === uid) return "";
      return lbAccountScrubUid(item, uid);
    });
  }

  if (!value || typeof value !== "object") {
    return value === uid ? null : value;
  }

  const out = {};
  for (const [key, child] of Object.entries(value)) {
    if (key === uid) continue;
    out[key] = lbAccountScrubUid(child, uid);
  }

  const identityPairs = [
    ["player1Uid", "player1Name"],
    ["player2Uid", "player2Name"],
    ["hostUid", "hostName"],
    ["ownerUid", "ownerName"],
    ["uid", "displayName"],
  ];

  for (const pair of identityPairs) {
    const uidField = pair[0];
    const nameField = pair[1];
    if (value[uidField] !== uid) continue;
    out[uidField] = null;
    if (Object.prototype.hasOwnProperty.call(out, nameField)) {
      out[nameField] = "Silinmiş oyuncu";
    }
  }

  return out;
}

/**
 * @param {Object} db
 * @param {string} uid
 * @return {Promise<Object>}
 */
async function lbBuildAccountDeletionUpdates(db, uid) {
  const updates = {};
  const affectedMatchIds = new Set();
  let leaderboardEntriesRemoved = 0;
  let sharedRecordsScrubbed = 0;

  const profileSnap = await db.ref("users/" + uid).get();
  if (profileSnap.exists() && profileSnap.val()) {
    const profile = profileSnap.val();
    let normalizedName = "";

    if (typeof profile.normalizedName === "string") {
      normalizedName = profile.normalizedName.trim();
    }

    if (/^[a-z0-9_]{3,16}$/.test(normalizedName)) {
      const nicknameSnap =
        await db.ref("usernames/" + normalizedName).get();

      if (nicknameSnap.exists() && nicknameSnap.val() === uid) {
        updates["usernames/" + normalizedName] = null;
      }
    }
  }

  updates["users/" + uid] = null;
  updates["dailyScoreSessions/" + uid] = null;
  updates["globalLeaderboard/" + uid] = null;
  updates["rankedState/profiles/" + uid] = null;

  updates["achievementState/" + uid] = null;
  updates["achievementProgress/" + uid] = null;
  updates["userAchievements/" + uid] = null;

  // Retain an anonymous token tombstone to prevent replay after deletion.
  const coinClaims = await db.ref("coinPurchaseByUser/" + uid).get();
  for (const key of Object.keys(coinClaims.val() || {})) {
    updates["coinPurchaseTokens/" + key] = {deleted: true};
    updates["coinPurchaseWork/" + key] = null;
  }
  updates["coinPurchaseByUser/" + uid] = null;
  updates["coinPurchaseRate/" + uid] = null;

  updates["economyState/" + uid] = null;
  updates["dailyQuestionState/" + uid] = null;
  updates["dailyWordState/" + uid] = null;
  updates["rewardedAdState/" + uid] = null;
  updates["dailyMatchState/" + uid] = null;
  updates["journeyRewardState/" + uid] = null;
  updates["whatIfState/" + uid] = null;
  updates["uclMomentsState/" + uid] = null;
  updates["internationalGloryState/" + uid] = null;
  updates["dynastiesState/" + uid] = null;
  updates["footballDocuState/" + uid] = null;
  updates["derbyDayState/" + uid] = null;
  updates["nostalgiaState/" + uid] = null;
  updates["walletBalances/" + uid] = null;
  updates["economyLedger/" + uid] = null;
  updates["rewardClaims/" + uid] = null;
  updates["inventory/" + uid] = null;
  updates["metaBoosts/" + uid] = null;
  updates["matchCrateState/" + uid] = null;
  updates["premiumState/" + uid] = null;
  updates["premiumEntitlements/" + uid] = null;

  const premiumClaimsSnap =
    await db.ref("premiumPurchaseClaimsByUser/" + uid).get();

  if (premiumClaimsSnap.exists() && premiumClaimsSnap.val()) {
    for (const tokenHash of Object.keys(premiumClaimsSnap.val())) {
      updates["premiumPurchaseOwners/" + tokenHash] = null;
    }
  }

  updates["premiumPurchaseClaimsByUser/" + uid] = null;

  const communityIndexSnap =
    await db.ref("communitySubmissionIndex/" + uid).get();

  if (communityIndexSnap.exists() && communityIndexSnap.val()) {
    for (const submissionId of Object.keys(communityIndexSnap.val())) {
      updates["communitySubmissions/" + submissionId] = null;
    }
  }

  updates["communitySubmissionIndex/" + uid] = null;
  updates["communityState/rateLimits/" + uid] = null;

  updates["progressionState/" + uid] = null;
  updates["progressionProfiles/" + uid] = null;
  updates["missionState/" + uid] = null;
  updates["missionProfiles/" + uid] = null;

  const safetyReporterIndexSnap =
    await db.ref("safetyReportIndex/" + uid).get();

  if (safetyReporterIndexSnap.exists() &&
      safetyReporterIndexSnap.val()) {
    for (const reportId of Object.keys(
        safetyReporterIndexSnap.val(),
    )) {
      const reportSnap = await db.ref(
          "safetyReports/" + reportId,
      ).get();
      const report = reportSnap.exists() && reportSnap.val() ?
        reportSnap.val() : null;
      const targetUid = report && report.targetUid ?
        String(report.targetUid) : "";

      updates["safetyReports/" + reportId] = null;
      updates[
          "safetyReportIndex/" + uid + "/" + reportId
      ] = null;

      if (targetUid) {
        updates[
            "safetyReportsByTarget/" + targetUid + "/" + reportId
        ] = null;
      }
    }
  }

  const safetyTargetIndexSnap =
    await db.ref("safetyReportsByTarget/" + uid).get();

  if (safetyTargetIndexSnap.exists() &&
      safetyTargetIndexSnap.val()) {
    for (const reportId of Object.keys(
        safetyTargetIndexSnap.val(),
    )) {
      const reportSnap = await db.ref(
          "safetyReports/" + reportId,
      ).get();
      const report = reportSnap.exists() && reportSnap.val() ?
        reportSnap.val() : null;
      const reporterUid = report && report.reporterUid ?
        String(report.reporterUid) : "";

      updates["safetyReports/" + reportId] = null;
      updates[
          "safetyReportsByTarget/" + uid + "/" + reportId
      ] = null;

      if (reporterUid) {
        updates[
            "safetyReportIndex/" + reporterUid + "/" + reportId
        ] = null;
      }
    }
  }

  updates["safetyReportIndex/" + uid] = null;
  updates["safetyReportsByTarget/" + uid] = null;
  updates["safetyState/actionLimits/" + uid] = null;
  updates["safetyState/pairCooldowns/" + uid] = null;
  updates["safetyState/reportLimits/" + uid] = null;
  updates["safetyState/nicknameChanges/" + uid] = null;
  updates["safetyState/nicknameLocks/" + uid] = null;

  updates["publicProfiles/" + uid] = null;
  updates["friendRequestsIncoming/" + uid] = null;
  updates["friendRequestsOutgoing/" + uid] = null;
  updates["friends/" + uid] = null;
  // Online rooms carry the player's nickname and history: the duels and the
  // ten pvp modes alike lose every room, pointer, request and pair record.
  const onlineRoots = [
    ...["career_race", "transfer_duel", "mystery_duel", "fake_club_duel"].map((m) => `careerTransferOnline/${m}`),
    ...require("./pvp_engine").MODES.map((m) => `pvpV1/${m}`),
  ];
  for (const root of onlineRoots) {
    const online = (await db.ref(root).get()).val() || {};
    updates[`${root}/active/${uid}`] = null;
    updates[`${root}/queue/${uid}`] = null;
    const removed = new Set();
    for (const [id, room] of Object.entries(online.rooms || {})) {
      if ([room.host, room.guest].includes(uid)) {
        updates[`${root}/rooms/${id}`] = null;
        updates[`${root}/open/${id}`] = null;
        removed.add(id);
      }
    }
    for (const [key, request] of Object.entries(online.requests || {})) {
      if (key.startsWith(uid + "__") || removed.has(request.id)) updates[`${root}/requests/${key}`] = null;
    }
    for (const [other, id] of Object.entries(online.active || {})) {
      if (removed.has(id)) updates[`${root}/active/${other}`] = null;
    }
    if (online.rate?.[uid]) updates[`${root}/rate/${uid}`] = null;
    for (const key of Object.keys(online.pairs || {})) {
      if (key.split("__").includes(uid)) updates[`${root}/pairs/${key}`] = null;
    }
  }
  updates["blocks/" + uid] = null;

  const socialPairIndexSnap =
    await db.ref("socialState/userPairs/" + uid).get();

  if (socialPairIndexSnap.exists() && socialPairIndexSnap.val()) {
    for (const pairKey of Object.keys(socialPairIndexSnap.val())) {
      const pairSnap =
        await db.ref("socialState/pairs/" + pairKey).get();
      const pair = pairSnap.exists() && pairSnap.val() ?
        pairSnap.val() : null;

      const otherUid = lbSocialOtherUid(pair, uid);

      updates["socialState/pairs/" + pairKey] = null;
      updates[
          "socialState/userPairs/" + uid + "/" + pairKey
      ] = null;

      if (!otherUid) continue;

      updates[
          "socialState/userPairs/" + otherUid + "/" + pairKey
      ] = null;
      updates[
          "friendRequestsIncoming/" + otherUid + "/" + uid
      ] = null;
      updates[
          "friendRequestsOutgoing/" + otherUid + "/" + uid
      ] = null;
      updates["friends/" + otherUid + "/" + uid] = null;
      updates["blocks/" + otherUid + "/" + uid] = null;
    }
  }

  updates["socialState/userPairs/" + uid] = null;

  updates["matchInvites/" + uid] = null;

  const sentInvitesSnap =
    await db.ref("socialState/userInvites/" + uid).get();

  if (sentInvitesSnap.exists() && sentInvitesSnap.val()) {
    for (const [inviteId, targetUid] of Object.entries(
        sentInvitesSnap.val(),
    )) {
      updates[
          "matchInvites/" + targetUid + "/" + inviteId
      ] = null;
    }
  }

  updates["socialState/userInvites/" + uid] = null;

  const weeklyIndexSnap =
    await db.ref("leaderboardState/weeklyUserIndex/" + uid).get();

  if (weeklyIndexSnap.exists() && weeklyIndexSnap.val()) {
    for (const weekKey of Object.keys(weeklyIndexSnap.val())) {
      updates["weeklyLeaderboard/" + weekKey + "/" + uid] = null;
      leaderboardEntriesRemoved += 1;
    }
  }

  updates["leaderboardState/weeklyUserIndex/" + uid] = null;

  const rankedSettlementsSnap =
    await db.ref("rankedState/settlements").get();

  if (rankedSettlementsSnap.exists() && rankedSettlementsSnap.val()) {
    const modes = rankedSettlementsSnap.val();

    for (const [mode, rawMatches] of Object.entries(modes)) {
      if (!rawMatches || typeof rawMatches !== "object") continue;

      for (const [matchId, rawSettlement] of Object.entries(rawMatches)) {
        if (!rawSettlement || typeof rawSettlement !== "object") continue;

        const settlement = {...rawSettlement};
        let changed = false;

        if (settlement.player1Uid === uid) {
          settlement.player1Uid = null;
          changed = true;
        }
        if (settlement.player2Uid === uid) {
          settlement.player2Uid = null;
          changed = true;
        }
        if (settlement.winnerUid === uid) {
          settlement.winnerUid = null;
          changed = true;
        }

        if (changed) {
          updates[
              "rankedState/settlements/" + mode + "/" + matchId
          ] = settlement;
        }
      }
    }
  }

  // Ranked fallback bot: a bot match only ever has this person as its player.
  updates["rankedState/botDaily/" + uid] = null;
  const botSettlements = (await db.ref("rankedState/botSettlements").get()).val() || {};
  for (const [mode, rows] of Object.entries(botSettlements)) {
    for (const [matchId, row] of Object.entries(rows || {})) {
      if (row?.player1Uid === uid) updates["rankedState/botSettlements/" + mode + "/" + matchId] = null;
    }
  }

  const rankedAttestationsSnap =
    await db.ref("rankedState/attestations").get();

  if (rankedAttestationsSnap.exists() && rankedAttestationsSnap.val()) {
    const modes = rankedAttestationsSnap.val();

    for (const [mode, rawMatches] of Object.entries(modes)) {
      if (!rawMatches || typeof rawMatches !== "object") continue;

      for (const [matchId, rawByUid] of Object.entries(rawMatches)) {
        if (!rawByUid || typeof rawByUid !== "object") continue;
        if (!Object.prototype.hasOwnProperty.call(rawByUid, uid)) continue;

        updates[
            "rankedState/attestations/" + mode + "/" + matchId + "/" + uid
        ] = null;
      }
    }
  }

  for (const queuePath of LB_ACCOUNT_QUEUE_PATHS) {
    const snap = await db.ref(queuePath).get();
    if (!snap.exists() || !snap.val()) continue;
    const raw = snap.val();
    if (!lbAccountContainsUid(raw, uid)) continue;

    const scrubbed = lbAccountScrubUid(raw, uid);
    updates[queuePath] = scrubbed;
  }

  const leaderboardSnap = await db.ref("dailyLeaderboard").get();
  if (leaderboardSnap.exists() && leaderboardSnap.val()) {
    const days = leaderboardSnap.val();
    for (const dateKey of Object.keys(days)) {
      const day = days[dateKey];
      if (!day || typeof day !== "object") continue;
      if (!Object.prototype.hasOwnProperty.call(day, uid)) continue;
      updates["dailyLeaderboard/" + dateKey + "/" + uid] = null;
      leaderboardEntriesRemoved += 1;
    }
  }

  for (const collection of LB_ACCOUNT_SHARED_COLLECTIONS) {
    const snap = await db.ref(collection).get();
    if (!snap.exists() || !snap.val()) continue;
    const records = snap.val();

    for (const [recordId, record] of Object.entries(records)) {
      if (!lbAccountContainsUid(record, uid)) continue;
      affectedMatchIds.add(recordId);
      updates[collection + "/" + recordId] =
        lbAccountScrubUid(record, uid);
      sharedRecordsScrubbed += 1;
    }
  }

  if (affectedMatchIds.size > 0) {
    const usersSnap = await db.ref("users").get();
    if (usersSnap.exists() && usersSnap.val()) {
      const users = usersSnap.val();

      for (const [otherUid, profile] of Object.entries(users)) {
        if (otherUid === uid) continue;
        if (!profile || typeof profile !== "object") continue;
        const history = profile.matchHistory;

        if (!history || typeof history !== "object") continue;
        for (const matchId of affectedMatchIds) {
          if (!Object.prototype.hasOwnProperty.call(history, matchId)) {
            continue;
          }
          updates[
              "users/" + otherUid + "/matchHistory/" +
              matchId + "/opponentName"
          ] = "Silinmiş oyuncu";
        }
      }
    }
  }

  return {
    updates: updates,
    leaderboardEntriesRemoved: leaderboardEntriesRemoved,
    sharedRecordsScrubbed: sharedRecordsScrubbed,
  };
}

exports.deleteMyAccount = lbGuardedOnCall(
    {
      region: "europe-west1",
      maxInstances: 10,
    },
    async (request) => {
      if (!request.auth || !request.auth.uid) {
        throw new httpsV2.HttpsError(
            "unauthenticated",
            "Authentication is required.",
        );
      }

      const uid = request.auth.uid;
      const db = getDatabase();

      try {
        const plan = await lbBuildAccountDeletionUpdates(db, uid);
        await db.ref().update(plan.updates);

        try {
          await getAuth().deleteUser(uid);
        } catch (error) {
          if (error && error.code !== "auth/user-not-found") {
            throw error;
          }
        }

        logger.info("Linkball account deletion completed", {
          leaderboardEntriesRemoved: plan.leaderboardEntriesRemoved,
          sharedRecordsScrubbed: plan.sharedRecordsScrubbed,
        });

        return {
          ok: true,
          leaderboardEntriesRemoved: plan.leaderboardEntriesRemoved,
          sharedRecordsScrubbed: plan.sharedRecordsScrubbed,
        };
      } catch (error) {
        logger.error("Linkball account deletion failed", {
          error: String(error),
        });
        throw new httpsV2.HttpsError(
            "internal",
            "Account deletion could not be completed.",
        );
      }
    },
);

// LINKBALL_08B_ACCOUNT_DELETION_END

// Squad Challenge shares the private canonical wallet. Keeping attempts,
// receipts and currency in the same transaction prevents partial purchases.
function squadCallable(action) {
  return httpsV2.onCall({
    region: "europe-west1",
    maxInstances: 10,
    enforceAppCheck: true,
  }, async (request) => {
    // Keep the 580 KB Squad catalog out of Firebase CLI's global discovery
    // phase. It is loaded once, on the first Squad Challenge request.
    const engine = require("./squad_challenge");
    lbRequireGoogleLinked(request);
    // Isınma: the catalog is loaded above; nothing is read or written.
    if (request.data?.warm === true) return {warm: true};
    const input = request.data || {};
    if (input.catalogVersion !== engine.catalog.version) {
      throw new httpsV2.HttpsError("failed-precondition", "Görevler güncellendi. Uygulamanı güncelle.");
    }
    const uid = request.auth.uid;
    const db = getDatabase();
    const now = Date.now();
    const premiumSnap = await db.ref("premiumState/" + uid).get();
    const premium = lbPremiumState(premiumSnap.val(), now).active;
    const policy = economyConfig.squadPolicy(await lbGetEconomyConfig());
    let response;
    let rejection;
    try {
      const tx = await db.ref("economyState/" + uid).transaction((current) => {
        rejection = null;
        response = null;
        try {
          const state = lbEconomyState(current);
          response = engine.apply(state, action, input, now, premium, policy);
          return state;
        } catch (error) {
          if (!(error instanceof engine.SquadError)) throw error;
          // An RTDB transaction may first see an empty local cache. Returning
          // that unchanged value lets it retry against the real server state;
          // throwing/aborting here would reject a valid existing run.
          rejection = error;
          return current;
        }
      });
      if (!tx.committed) {
        throw new httpsV2.HttpsError("aborted", "İşlem tamamlanamadı. Yeniden dene.");
      }
      if (rejection) throw rejection;
      await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
      return response;
    } catch (error) {
      if (error instanceof engine.SquadError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}

exports.getMySquadChallenge = squadCallable("status");
exports.startSquadChallenge = squadCallable("start");
exports.finishSquadChallenge = squadCallable("finish");
exports.abandonSquadChallenge = squadCallable("abandon");

let lbSquadSupportInstance;
function lbSquadSupportService() {
  if (!lbSquadSupportInstance) {
    lbSquadSupportInstance = require("./squad_support").createService({
      db: getDatabase(), normalize: lbEconomyState, project: lbEconomyProject, now: () => Date.now(),
      isLinked: async (uid) => {
        const user = await getAuth().getUser(uid);
        return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
      },
    });
  }
  return lbSquadSupportInstance;
}
function lbSquadSupportCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    try {
      return await lbSquadSupportService()[action](request.auth.uid, request.data || {});
    } catch (e) {
      if (e instanceof require("./rewarded_ads").RewardError || e instanceof require("./squad_challenge").SquadError) {
        throw new httpsV2.HttpsError(e.code, e.message);
      }
      throw e;
    }
  });
}
exports.getSquadSupport = lbSquadSupportCallable("get");
exports.useSquadSupport = lbSquadSupportCallable("use");
exports.finishSquadPractice = lbSquadSupportCallable("finishPractice");

// Monetization B: optional rewarded ads. No network IO during discovery.
let lbRewardedInstance;
let lbAdmobKeys;
function lbRewardedService() {
  if (!lbRewardedInstance) {
    const db = getDatabase();
    lbRewardedInstance = require("./rewarded_ads").createService({
      db, getConfig: lbGetEconomyConfig,
      prepareEnergyReward: (uid) => lbEnergyService().prepareReward(uid),
      settleEnergyReward: (uid, receipt) => lbEnergyService().settleReward(uid, receipt),
      prepareThreeReward: (uid, placement, context) => placement === "bot_support_hint" ?
        lbBotSupportService().prepareHint(uid, placement, context) : placement === "grid_support_hint" ?
        lbGridSupportService().prepareHint(uid, placement, context) : placement === "daily_footballer_hint" ?
        lbDailyFootballerService().prepareHint(uid, placement, context) : placement === "anagram_practice_hint" ?
        lbAnagramPracticeService().prepareHint(uid, placement, context) : placement === "daily_match_hint" ?
        lbDailyMatchesService().prepareHint(uid, placement, context) : placement === "squad_support_hint" ?
        lbSquadSupportService().prepareHint(uid, placement, context) : placement === "daily_question_hint" ?
        lbDailyQuestionService().prepareBoostHint(uid, placement, context) : placement === "choice_training_hint" ?
        lbChoiceService().prepareHint(uid, placement, context) : placement === "story_support_hint" ?
        lbStorySupportService().prepareHint(uid, placement, context) : placement === "daily_words_hint" ?
        lbDailyWordsService().prepareHint(uid, placement, context) : placement === "burst_survival_hint" ?
        lbArcadeService().prepareHint(uid, placement, context) : placement === "fake_club_hint" ?
        lbFakeClubService().prepareHint(uid, placement, context) : ["mystery_hint", "chain_hint"].includes(placement) ?
        lbMysteryChainService().prepareHint(uid, placement, context) :
          ["career_hint", "transfer_hint"].includes(placement) ?
        lbCareerTransferService().prepareHint(uid, placement, context) :
          lbThreeModesService().prepareHint(uid, placement, context),
      settleThreeReward: (uid, receipt) => receipt.placement === "bot_support_hint" ?
        lbBotSupportService().settleHint(uid, receipt) : receipt.placement === "grid_support_hint" ?
        lbGridSupportService().settleHint(uid, receipt) : receipt.placement === "daily_footballer_hint" ?
        lbDailyFootballerService().settleHint(uid, receipt) : receipt.placement === "anagram_practice_hint" ?
        lbAnagramPracticeService().settleHint(uid, receipt) : receipt.placement === "daily_match_hint" ?
        lbDailyMatchesService().settleHint(uid, receipt) : receipt.placement === "squad_support_hint" ?
        lbSquadSupportService().settleHint(uid, receipt) : receipt.placement === "daily_question_hint" ?
        lbDailyQuestionService().settleBoostHint(uid, receipt) : receipt.placement === "choice_training_hint" ?
        lbChoiceService().settleHint(uid, receipt) : receipt.placement === "story_support_hint" ?
        lbStorySupportService().settleHint(uid, receipt) : receipt.placement === "daily_words_hint" ?
        lbDailyWordsService().settleHint(uid, receipt) : receipt.placement === "burst_survival_hint" ?
        lbArcadeService().settleHint(uid, receipt) : receipt.placement === "fake_club_hint" ?
        lbFakeClubService().settleHint(uid, receipt) : ["mystery_hint", "chain_hint"].includes(receipt.placement) ?
        lbMysteryChainService().settleHint(uid, receipt) :
          ["career_hint", "transfer_hint"].includes(receipt.placement) ?
        lbCareerTransferService().settleHint(uid, receipt) : lbThreeModesService().settleHint(uid, receipt),
      prepareQuizReward: (uid) => lbDailyQuestionService().prepareHint(uid),
      settleQuizReward: (uid, receipt) => lbDailyQuestionService().settleHint(uid, receipt),
      prepareWhatIfReward: (uid, placement, context) => lbWhatIfService().prepareReward(uid, placement, context),
      settleWhatIfReward: (uid, receipt) => lbWhatIfService().settleReward(uid, receipt),
      prepareStoryReward: (uid, placement, context) => lbJourneyService().prepareReward(uid, placement, context),
      settleStoryReward: (uid, receipt) => lbJourneyService().settleReward(uid, receipt),
      prepareDailyReward: (uid, placement, context) => placement === "daily_streak" ?
        lbDailyStreakService().prepareRepair(uid) : lbDailyMatchesService().prepareReward(uid, placement, context),
      settleDailyReward: (uid, receipt) => receipt.placement === "daily_streak" ?
        lbDailyStreakService().settleRepair(uid, receipt) : lbDailyMatchesService().settleReward(uid, receipt),
      prepareFreeReward: (uid, placement) => lbFreeRewardsService().prepareReward(uid, placement),
      settleFreeReward: (uid, receipt) => lbFreeRewardsService().settleReward(uid, receipt),
      prepareCrateReward: (uid, context) => lbMatchCratesService().prepareAdSpeedup(uid, context),
      settleCrateReward: (uid, receipt) => lbMatchCratesService().settleAdSpeedup(uid, receipt),
      units: require("./config/admob.units.json"),
      now: () => Date.now(),
      grantCoins: (uid, id, source, placement, amount, configId) =>
        lbProgressionGrantCoins(db, uid, id, source, placement, amount, configId),
      isLinked: async (uid) => {
        try {
          const user = await getAuth().getUser(uid);
          return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
        } catch (error) {
          if (error.code === "auth/user-not-found") return false;
          throw error;
        }
      },
      isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
    });
  }
  return lbRewardedInstance;
}
function lbRewardedCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    const {RewardError} = require("./rewarded_ads");
    const input = request.data || {};
    const uid = request.auth.uid;
    const service = lbRewardedService();
    try {
      if (action === "prepare") {
        if (input.placement === "story_hint") {
          await lbEnergyService().requireStory(uid, "journey", input.context?.journeyId, input.energyClientVersion);
        } else if (input.placement === "what_if_hint") {
          await lbEnergyService().requireStory(uid, "what_if", input.context?.scenarioId, input.energyClientVersion);
        }
        return await service.prepare(uid, input.platform, input.placement, input.requestId, input.context);
      }
      if (action === "cancel") return await service.cancel(uid, input.ticketId);
      if (!["android", "ios"].includes(input.platform)) {
        throw new httpsV2.HttpsError("invalid-argument", "Desteklenmeyen platform.");
      }
      return await service.status(uid, input.platform, input.ticketId);
    } catch (error) {
      if (error instanceof RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getRewardedAdStatus = lbRewardedCallable("status");
exports.prepareRewardedAd = lbRewardedCallable("prepare");
exports.cancelRewardedAd = lbRewardedCallable("cancel");
exports.admobRewardCallback = httpsV2.onRequest({
  region: "europe-west1", maxInstances: 10, timeoutSeconds: 30, cors: false, invoker: "public",
}, async (request, response) => {
  if (request.method !== "GET") return response.status(405).send("Method not allowed");
  response.set("Cache-Control", "no-store");
  const ssv = require("./admob_ssv");
  const {RewardError} = require("./rewarded_ads");
  try {
    lbAdmobKeys ||= ssv.createKeyProvider();
    const original = request.originalUrl || request.url || "";
    const query = original.includes("?") ? original.slice(original.indexOf("?") + 1) : "";
    if (ssv.isProbe(query)) return response.status(200).send("OK");
    const event = await ssv.verify(query, lbAdmobKeys);
    const user = await getAuth().getUser(event.user_id);
    if (user.disabled) return response.status(403).send("Account unavailable");
    await lbRewardedService().accept(event);
    return response.status(200).send("OK");
  } catch (error) {
    if (error instanceof ssv.VerificationError) return response.status(400).send("Invalid verification");
    if (error instanceof RewardError || error.code === "auth/user-not-found") {
      logger.warn("Rewarded event rejected", {code: error.code});
      return response.status(200).send("Ineligible");
    }
    logger.error("Rewarded verification temporarily unavailable", {code: error.code || "unavailable"});
    return response.status(503).send("Retry later");
  }
});

// MONETIZATION_C_COIN_PURCHASES_START
const coinPurchases = require("./coin_purchases");
const lbCoinPlayBase = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" +
  encodeURIComponent(LB_PLAY_PACKAGE_NAME) + "/purchases/";
const lbCoinPlayV2Base = lbCoinPlayBase + "productsv2/tokens/";
function lbNormalizeCoinPurchaseV2(data) {
  const items = Array.isArray(data?.productLineItem) ? data.productLineItem : [];
  const item = items.length === 1 ? items[0] : null;
  const offer = item?.productOfferDetails || {};
  const state = data?.purchaseStateContext?.purchaseState;
  const consumption = offer.consumptionState;
  return {
    purchaseState: state === "PURCHASED" ? 0 :
      state === "CANCELLED" ? 1 :
      state === "PENDING" ? 2 : -1,
    consumptionState: consumption === "CONSUMPTION_STATE_CONSUMED" ? 1 :
      consumption === "CONSUMPTION_STATE_YET_TO_BE_CONSUMED" ? 0 : -1,
    obfuscatedExternalAccountId: data?.obfuscatedExternalAccountId,
    productId: item?.productId,
    quantity: items.length === 1 ? (offer.quantity ?? 1) : items.length,
    purchaseType: data?.testPurchaseContext?.fopType === "TEST" ? 0 : undefined,
  };
}
const lbCoinPlay = {
  get: async (_productId, token) => lbNormalizeCoinPurchaseV2(
      await lbPlayAuthorizedGet(lbCoinPlayV2Base + encodeURIComponent(token))),
  consume: async (productId, token) => {
    const client = await lbPlayAuth().getClient();
    await client.request({method: "POST", url: lbCoinPlayBase + "products/" +
      encodeURIComponent(productId) + "/tokens/" + encodeURIComponent(token) + ":consume"});
  },
};
function lbCoinService() {
  return coinPurchases.createService({db: getDatabase(), play: lbCoinPlay,
    normalize: lbEconomyState, project: lbEconomyProject, ErrorType: httpsV2.HttpsError});
}
exports.getCoinPurchaseCatalog = httpsV2.onCall(
    {region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
      lbRequireGoogleLinked(request);
      // Explicit launch switch; unavailable configuration keeps new purchases off
      // (like Linkball Pro) instead of failing the store page.
      let enabled = false;
      try {
        const template = await getRemoteConfig().getServerTemplate({
          defaultConfig: {linkball_coin_sales_enabled: "false"},
        });
        enabled = template.evaluate().getString("linkball_coin_sales_enabled") === "true";
      } catch (error) {
        logger.warn("Coin sales config unavailable; keeping sales off", {
          reason: String(error && error.message || error),
        });
      }
      return {ok: true, enabled, accountId: coinPurchases.accountId(request.auth.uid),
        products: Object.entries(coinPurchases.PRODUCTS).map(([productId, coins]) => ({productId, coins}))};
    });
exports.verifyCoinPurchase = httpsV2.onCall(
    {region: "europe-west1", maxInstances: 20, enforceAppCheck: true}, async (request) => {
      lbRequireGoogleLinked(request);
      try {
        return await lbCoinService().verify(request.auth.uid, request.data?.productId, request.data?.purchaseToken);
      } catch (error) {
        if (error instanceof httpsV2.HttpsError) throw error;
        // Never log Gaxios errors: their URL/config can include the purchase token.
        logger.error("Coin purchase verification unavailable", {status: Number(error.response?.status) || 0});
        throw new httpsV2.HttpsError("unavailable", "Satın alma doğrulaması bekliyor. Tekrar kontrol et.");
      }
    });
async function lbReconcileCoinPurchases() {
  const db = getDatabase();
  const service = lbCoinService();
  // Rotate through pending work so a failing receipt cannot starve newer ones.
  const cursor = (await db.ref("coinPurchaseWorker/cursor").get()).val();
  let query = db.ref("coinPurchaseWork").orderByKey();
  if (typeof cursor === "string" && cursor) query = query.startAfter(cursor);
  const work = await query.limitToFirst(200).get();
  const keys = Object.keys(work.val() || {}).sort();
  let failures = 0;
  for (const key of keys) {
    try {
      await service.retry(key);
    } catch (_) {
      failures++;
    }
  }
  await db.ref("coinPurchaseWorker/cursor").set(keys.length === 200 ? keys.at(-1) : "");
  if (failures) logger.error("Coin fulfillment requires retry", {count: failures});
  // Rescan the Play retention window; never checkpoint past a failed refund.
  let pageToken = "";
  let pages = 0;
  do {
    const url = lbCoinPlayBase + "voidedpurchases?type=0&maxResults=1000" +
      "&startTime=" + (Date.now() - 30 * 86400000 + 60000) +
      (pageToken ? "&token=" + encodeURIComponent(pageToken) : "");
    const response = await lbPlayAuthorizedGet(url);
    for (const purchase of response.voidedPurchases || []) {
      if (!purchase.purchaseToken) continue;
      const key = coinPurchases.hash(purchase.purchaseToken);
      // Other products have no coin record. Late canceled tokens fail Play verification.
      if ((await db.ref("coinPurchaseTokens/" + key).get()).exists()) await service.revoke(key);
    }
    pageToken = response.tokenPagination?.nextPageToken || "";
    if (++pages >= 100 && pageToken) throw new Error("Coin refund pagination exceeds budget.");
  } while (pageToken);
  await db.ref("coinPurchaseWorker/lastSuccessfulScanAt").set(Date.now());
}
exports.reconcileCoinPurchases = onSchedule({region: "europe-west1", schedule: "every 30 minutes",
  timeoutSeconds: 540, maxInstances: 1}, async () => {
  try {
    await lbReconcileCoinPurchases();
  } catch (error) {
    // Do not let transport errors log receipt-bearing URLs or request headers:
    // only the HTTP status (403 no Play Console access, 404 unknown app) and Play's reason word.
    const status = Number(error?.response?.status) || 0;
    const reason = String(error?.response?.data?.error?.status || "").replace(/[^A-Z_]/g, "").slice(0, 40);
    logger.error("Coin reconciliation failed; check Play API access and worker health.", {status, reason});
    throw new Error("Coin reconciliation failed (HTTP " + status + (reason ? " " + reason : "") + ").");
  }
});
// MONETIZATION_C_COIN_PURCHASES_END

// Server-owned collection inventory; no client writes can mint or spend items.
function lbStoreCollectionService() {
  return storeCollection.createStore({db: getDatabase(), normalize: lbEconomyState,
    project: lbEconomyProject, HttpsError: httpsV2.HttpsError, now: () => Date.now(), getPrices: lbGetPrices});
}
// Wallet-writing Kasa and conversion calls require App Check, like the Sezon callables.
const LB_WALLET_APP_CHECK = {region: "europe-west1", maxInstances: 20, enforceAppCheck: true};
exports.convertLegacyBoosts = httpsV2.onCall(LB_WALLET_APP_CHECK, async (request) => {
  lbRequireGoogleLinked(request);
  return lbStoreCollectionService().convertLegacy(request.auth.uid);
});
exports.consumeStoreBoost = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbStoreCollectionService().consume(request.auth.uid, request.data || {});
});
exports.equipStoreItem = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  const uid = request.auth.uid;
  const res = await lbStoreCollectionService().equip(uid, request.data || {});
  const db = getDatabase();
  await lbSocialSyncPublicProfile(db, uid).catch(() => {});
  const lbRef = db.ref("globalLeaderboard/" + uid);
  const lbSnap = await lbRef.get().catch(() => null);
  if (lbSnap?.exists() && lbSnap.val()) {
    const user = (await db.ref("users/" + uid).get()).val() || {};
    await lbRef.update({
      avatarId: lbSocialAvatarId(user.avatarId),
      frameId: cosmeticsStore.isValidFrameId(user.frameId) ? user.frameId : "",
      kitId: typeof user.kitId === "string" ? user.kitId.trim().slice(0, 64) : "",
    }).catch(() => {});
  }
  return res;
});

function lbCosmeticsStoreService() {
  return cosmeticsStore.createCosmeticsStore({
    db: getDatabase(),
    normalize: lbEconomyState,
    project: lbEconomyProject,
    HttpsError: httpsV2.HttpsError,
    now: () => Date.now(),
  });
}

exports.purchaseCosmeticItem = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbCosmeticsStoreService().purchaseCosmetic(request.auth.uid, request.data || {});
});

exports.purchaseStoreBundle = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbCosmeticsStoreService().purchaseBundle(request.auth.uid, request.data || {});
});

exports.openStoreCrate = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbCosmeticsStoreService().openCrate(request.auth.uid, request.data || {});
});

// Server-owned daily fixture sessions; clients never submit coin amounts or answer counts.
let lbDailyMatchesInstance;
function lbDailyMatchesService() {
  if (!lbDailyMatchesInstance) {
    const db = getDatabase();
    lbDailyMatchesInstance = require("./daily_matches").createService({
      db, documentRef: lbStoryDocumentRef(db, "dailyMatchState", "daily_match"), now: () => Date.now(),
      recordWin: async (uid, day, result) => {
        await lbAchievementRecordDaily(db, uid, day, result);
        await lbMissionRecordDailyChallenge(db, uid, day);
      },
      grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
      onPlayed: (...args) => lbDailyStreakService().mark(...args),
      isLinked: async (uid) => {
        const user = await getAuth().getUser(uid);
        return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
      },
    });
  }
  return lbDailyMatchesInstance;
}
function lbDailyMatchesCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    const uid = request.auth.uid;
    const input = request.data || {};
    try {
      const service = lbDailyMatchesService();
      if (action === "start") return await service.start(uid, input.fixtureId);
      if (action === "play") return await service.play(uid, input);
      // Recover late SSV benefits when the player returns to the mode.
      const bonus = await lbRewardedService().status(uid, input.platform);
      // The page shows (and repairs) the shared play streak, not a per-mode one.
      const shared = await lbDailyStreakService().status(uid);
      return {...await service.status(uid), playStreak: shared.streak, repairStreak: shared.repairStreak,
        bonus: {pro: bonus.pro, enabled: bonus.enabled,
          testingOnly: bonus.testingOnly, remaining: bonus.remaining}};
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getDailyMatches = lbDailyMatchesCallable("status");
exports.startDailyMatch = lbDailyMatchesCallable("start");
exports.playDailyMatch = lbDailyMatchesCallable("play");

// Monthly season rewards reuse the canonical wallet: its atomic claim IDs also
// recover an interrupted projection without granting a second reward.
function lbSeasonService() {
  const db = getDatabase();
  return require("./season_pass").createService({db, now: () => Date.now(),
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    avatarsEnabled: async (uid) => {
      const raw = (await db.ref("runtimeConfig/seasonAvatars").get()).val() || {};
      return raw.enabled === true && (raw.public === true || raw.betaUids?.[uid] === true ||
        raw.public === undefined && raw.betaUids === undefined);
    },
    grantAvatar: (uid, id, tier) => lbProDraw(db, uid, (e, now) =>
      require("./pro_crate").drawAvatar(e, id, uid, tier, "season_pass", now)),
    // Support steps: one receipt per unit; past the 99 cap they pay half the store price.
    grantSupports: async (uid, id, items) => {
      const live = await lbHintsLive(db, uid);
      const units = require("./hints/index").seasonSupports(items, live);
      return lbProDraw(db, uid, (e, now) => {
        if (e.storeUses[id]) return e.storeUses[id];
        require("./hints").markWallet(e, live);
        const supports = {}; let overflowCoins = 0;
        for (const [itemId, count] of Object.entries(units)) {
          for (let i = 1; i <= count; i++) {
            const r = dailyReturn.grantSupport(e, `${id}__${itemId}__${i}`, itemId, "season_pass", id, now).receipt;
            supports[itemId] = (supports[itemId] || 0) + (r.full ? 0 : 1); overflowCoins += r.coins || 0;
          }
        }
        e.storeUses[id] = {kind: "supports", supports, overflowCoins, usedAt: now};
        return e.storeUses[id];
      });
    },
    grantCosmetic: (uid, id, cosmetic) => lbProDraw(db, uid, (e, now) => {
      e.inventory ||= {};
      if (!e.inventory[cosmetic.itemId]) {
        e.inventory[cosmetic.itemId] = {
          itemId: cosmetic.itemId,
          itemType: cosmetic.itemType,
          quantity: 1,
          sourceType: "season_pass",
          sourceId: id,
          acquiredAt: now,
        };
        e.createdAt ||= now;
        e.updatedAt = now;
        return {granted: true, ...cosmetic};
      }
      return {granted: false, ...cosmetic};
    })});
}
// Faz 4: one wallet transaction for a Pro draw (Sezon avatar or the monthly Kasa).
async function lbProDraw(db, uid, run) {
  let result = null;
  const tx = await db.ref("economyState/" + uid).transaction((raw) => {
    const e = lbEconomyState(raw);
    result = run(e, Date.now());
    return e;
  });
  await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
  return result;
}
async function lbProCrateStatus(db, uid) {
  const now = Date.now(); const day = lbProgressionDateKey(now);
  const crate = require("./pro_crate");
  const raw = (await db.ref("runtimeConfig/proCrate").get()).val() || {};
  const enabled = raw.enabled === true && (raw.public === true || raw.betaUids?.[uid] === true);
  // Fresh entitlement on every read and claim (never a cached flag).
  const premium = lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), now);
  const e = lbEconomyState((await db.ref("economyState/" + uid).get()).val());
  const {month, endsOn, daysLeft} = crate.monthOf(day);
  const receipt = e.storeUses["pro_crate__" + month] || null;
  // The 48 h wait guards a new purchase; a continuing subscriber (last month's Kasa opened)
  // is never delayed, even if Play reported the renewal date as the start.
  const openAt = e.storeUses["pro_crate__" + crate.previousMonth(month)] ? 0 : crate.openableAt(premium);
  return {ok: true, enabled, pro: premium.active, proUntil: premium.expiresAt, month, endsOn, daysLeft,
    remind: !receipt && daysLeft <= 3,
    opened: !!receipt, receipt, openableAt: openAt, canOpen: enabled && premium.active && !receipt && now >= openAt,
    contents: {...crate.CRATE, avatarTier: crate.CRATE_TIER, metaBoosts: crate.CRATE_META_BOOSTS},
    odds: crate.odds(e, "crate")};
}
exports.getProCrate = httpsV2.onCall(LB_WALLET_APP_CHECK, async (request) => {
  lbRequireGoogleLinked(request);
  return lbProCrateStatus(getDatabase(), request.auth.uid);
});
exports.claimProCrate = httpsV2.onCall(LB_WALLET_APP_CHECK, async (request) => {
  lbRequireGoogleLinked(request);
  const db = getDatabase(); const uid = request.auth.uid;
  const status = await lbProCrateStatus(db, uid);
  if (status.opened) return {...status, granted: false};
  if (!status.enabled) throw new httpsV2.HttpsError("failed-precondition", "Pro Kasası henüz açık değil.");
  if (!status.pro) throw new httpsV2.HttpsError("permission-denied", "Etkin Pro üyeliği gerekli.");
  if (Date.now() < status.openableAt) {
    throw new httpsV2.HttpsError("failed-precondition", "Kasa, üyeliğin başladıktan 48 saat sonra açılır.");
  }
  const day = lbProgressionDateKey(Date.now()); const live = await lbHintsLive(db, uid);
  // Re-checked at commit time: a subscription ending in between does not open the Kasa.
  const result = await lbProDraw(db, uid, (e, now) => {
    if (status.proUntil && now >= status.proUntil) return null;
    require("./hints").markWallet(e, live);
    return require("./pro_crate").openCrate(e, day, uid, now);
  });
  if (!result) throw new httpsV2.HttpsError("permission-denied", "Etkin Pro üyeliği gerekli.");
  return {...await lbProCrateStatus(db, uid), granted: result.opened};
});
function lbSeasonCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    lbRequireGoogleLinked(request);
    try {
      const service = lbSeasonService();
      return action === "claim" ? await service.claim(request.auth.uid, request.data || {}) :
        await service.status(request.auth.uid);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getSeasonPass = lbSeasonCallable("status");
exports.claimSeasonReward = lbSeasonCallable("claim");


// Player Journey uses server-reviewed answers and durable milestone receipts.
function lbStoryDocumentRef(db, collection, supportMode) {
  const reference = require("./economy_document").create({db, normalize: lbEconomyState, project: lbEconomyProject,
    collection, now: () => Date.now(), shouldMigrate: async (uid) => {
      const mode = supportMode || require("./mission_story_events").definitions.find((d) => d[0] === collection)?.[1];
      const policy = (await db.ref("runtimeConfig/boosts").get()).val();
      if (!require("./boosts").enabled(policy, uid) || policy.readyModes?.[mode] !== true) return false;
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    }});
  const mode = supportMode || require("./mission_story_events").definitions.find((d) => d[0] === collection)?.[1];
  reference.guardHint = (uid, targetId) => lbStorySupportService().guardLegacy(uid, mode, targetId);
  return reference;
}
function lbStorySupportService() {
  const db = getDatabase();
  return require("./story_support").create({db, documentRef: (collection) => lbStoryDocumentRef(db, collection),
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    premium: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()),
    now: () => Date.now()});
}
function lbStorySupportCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    try {
      const input = request.data || {};
      const modes = {player_journey: "journey", what_if: "what_if", ucl_moments: "ucl", nostalgia: "nostalgia",
        international_glory: "international", dynasties: "dynasties", football_docu: "docu", derby_day: "derby"};
      const target = require("./story_support").content(input.mode).targets[input.targetId];
      if (!target) throw new httpsV2.HttpsError("invalid-argument", "Geçersiz hikâye görevi.");
      if (action === "use") {
        const unit = input.mode === "player_journey" ? target.section : input.mode === "what_if" ?
          target.section.split("__")[0] : input.targetId;
        await lbEnergyService().requireStory(request.auth.uid, modes[input.mode], unit, input.energyClientVersion);
      } else await lbRewardedService().settle(request.auth.uid);
      return await lbStorySupportService()[action](request.auth.uid, input);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getStorySupport = lbStorySupportCallable("ensure");
exports.useStorySupport = lbStorySupportCallable("use");

function lbJourneyService() {
  const db = getDatabase();
  return require("./player_journey").createService({db, documentRef: lbStoryDocumentRef(db, "journeyRewardState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "journey_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "journey_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "journey-v1"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 10 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    projectBadges: async (uid, counts) => {
      const signals = {journey_total: counts.reduce((a, b) => a + b, 0)};
      counts.forEach((n, i) => {
        signals["journey_chapter_" + (i + 1)] = n;
      });
      await lbAchievementMergeSignals(db, uid, signals, "player_journey");
    },
  });
}
function lbJourneyCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    lbRequireGoogleLinked(request);
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "journey", request.data?.journeyId,
            request.data?.energyClientVersion);
      }
      const uid = request.auth.uid;
      const service = lbJourneyService();
      if (action === "status") {
        await lbRewardedService().settle(uid);
        return {...await service.status(uid),
          pro: lbPremiumState((await getDatabase().ref("premiumState/" + uid).get()).val(), Date.now()).active};
      }
      return await service[action](uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getPlayerJourney = lbJourneyCallable("status");
exports.submitPlayerJourney = lbJourneyCallable("submit");
exports.buyPlayerJourneyHint = lbJourneyCallable("hint");
exports.setJourneyShowcase = lbJourneyCallable("favorites");

// What If has an isolated catalog, progress and receipt namespace.
function lbWhatIfService() {
  const db = getDatabase();
  return require("./what_if").createService({db, documentRef: lbStoryDocumentRef(db, "whatIfState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "what_if_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "what_if_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "what-if-v1"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 10 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    projectBadges: (uid, signals) => lbAchievementMergeSignals(db, uid, signals, "what_if"),
  });
}
function lbWhatIfCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    lbRequireGoogleLinked(request);
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "what_if", request.data?.scenarioId,
            request.data?.energyClientVersion);
      }
      const uid = request.auth.uid;
      const service = lbWhatIfService();
      if (action === "status") {
        await lbRewardedService().settle(uid);
        return {...await service.status(uid),
          pro: lbPremiumState((await getDatabase().ref("premiumState/" + uid).get()).val(), Date.now()).active};
      }
      return await service[action](uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getWhatIf = lbWhatIfCallable("status");
exports.submitWhatIf = lbWhatIfCallable("submit");
exports.buyWhatIfHint = lbWhatIfCallable("hint");
exports.setWhatIfShowcase = lbWhatIfCallable("favorites");

// UCL answers and post-match disclosures are server-owned; no client reward amounts.
function lbUclMomentsService() {
  const db = getDatabase();
  return require("./ucl_moments").createService({db, documentRef: lbStoryDocumentRef(db, "uclMomentsState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
  });
}
function lbUclCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "ucl", request.data?.matchId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbUclMomentsService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        await service.submit(request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getUclMoments = lbUclCallable("status");
exports.submitUclMoment = lbUclCallable("submit");

// Nostalji V2 has separate progress, hint, coin and XP receipt IDs.
function lbNostalgiaService() {
  const db = getDatabase();
  return require("./nostalgia").createService({db, documentRef: lbStoryDocumentRef(db, "nostalgiaState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "nostalgia_v2_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "nostalgia_v2_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "nostalgia-v2"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 6 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}

function lbNostalgiaCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "nostalgia", request.data?.taskId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbNostalgiaService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        await service[action](request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getTurkishNostalgia = lbNostalgiaCallable("status");
exports.submitTurkishNostalgia = lbNostalgiaCallable("submit");
exports.buyTurkishNostalgiaHint = lbNostalgiaCallable("hint");

// International Glory uses isolated receipts and state.
function lbInternationalGloryService() {
  const db = getDatabase();
  return require("./international_glory").createService({db,
    documentRef: lbStoryDocumentRef(db, "internationalGloryState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, matchId, price) => {
      const key = "international_v2_hint__" + matchId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "international_v2_hint", itemId: matchId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "international-v2"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 6 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}
function lbInternationalCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "international", request.data?.matchId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbInternationalGloryService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        action === "hint" ? await service.hint(request.auth.uid, request.data || {}, eligible) :
        await service.submit(request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getInternationalGlory = lbInternationalCallable("status");
exports.submitInternationalGlory = lbInternationalCallable("submit");


exports.buyInternationalGloryHint = lbInternationalCallable("hint");

// Dynasties uses isolated receipts and state.
function lbDynastiesService() {
  const db = getDatabase();
  return require("./dynasties").createService({db, documentRef: lbStoryDocumentRef(db, "dynastiesState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "dynasties_v2_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "dynasties_v2_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "dynasties-v2"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 6 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}
function lbDynastiesCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "dynasties", request.data?.taskId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbDynastiesService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        action === "hint" ? await service.hint(request.auth.uid, request.data || {}, eligible) :
        await service.submit(request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getDynasties = lbDynastiesCallable("status");
exports.submitDynasties = lbDynastiesCallable("submit");


exports.buyDynastiesHint = lbDynastiesCallable("hint");


// FootballDocu uses isolated receipts and state.
function lbFootballDocuService() {
  const db = getDatabase();
  return require("./football_docu").createService({db, documentRef: lbStoryDocumentRef(db, "footballDocuState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "football_docu_v2_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "football_docu_v2_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "football_docu-v2"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 6 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}
function lbFootballDocuCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "docu", request.data?.taskId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbFootballDocuService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        action === "hint" ? await service.hint(request.auth.uid, request.data || {}, eligible) :
        await service.submit(request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getFootballDocu = lbFootballDocuCallable("status");
exports.submitFootballDocu = lbFootballDocuCallable("submit");


exports.buyFootballDocuHint = lbFootballDocuCallable("hint");


// DerbyDay uses isolated receipts and state.
function lbDerbyDayService() {
  const db = getDatabase();
  return require("./derby_day").createService({db, documentRef: lbStoryDocumentRef(db, "derbyDayState"),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp;
          s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now};
          s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    chargeHint: async (uid, taskId, price) => {
      const key = "derby_day_v2_hint__" + taskId;
      const tx = await db.ref("economyState/" + uid).transaction((raw) => {
        const s = lbEconomyState(raw);
        if (!s.purchases[key] && s.balances.coins >= price) {
          const before = s.balances.coins;
          s.balances.coins -= price;
          s.lifetimeSpent += price;
          s.purchases[key] = {txId: key, offerId: "derby_day_v2_hint", itemId: taskId,
            itemType: "hint", priceCoins: price, balanceBefore: before, balanceAfter: s.balances.coins,
            purchasedAt: Date.now(), economyConfigId: "derby_day-v2"};
          s.updatedAt = Date.now();
        }
        return s;
      });
      const s = lbEconomyState(tx.snapshot.val());
      if (!s.purchases[key]) {
        throw new (require("./rewarded_ads").RewardError)(
            "failed-precondition", "Bu yardım için 6 coin gerekli.");
      }
      await lbEconomyProject(db, uid, s);
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}
function lbDerbyDayCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth) throw new httpsV2.HttpsError("unauthenticated", "Oturum gerekli.");
    let eligible = true;
    try {
      if (action === "submit" || action === "hint") {
        await lbEnergyService().requireStory(request.auth.uid, "derby", request.data?.taskId,
            request.data?.energyClientVersion);
      }
      lbRequireGoogleLinked(request);
    } catch (_) {
      eligible = false;
    }
    try {
      const service = lbDerbyDayService();
      return action === "status" ? await service.status(request.auth.uid, eligible) :
        action === "hint" ? await service.hint(request.auth.uid, request.data || {}, eligible) :
        await service.submit(request.auth.uid, request.data || {}, eligible);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getDerbyDay = lbDerbyDayCallable("status");
exports.submitDerbyDay = lbDerbyDayCallable("submit");


exports.buyDerbyDayHint = lbDerbyDayCallable("hint");

// ENERGY_V1: disabled by default; an Admin-owned rollout enables selected users.
function lbEnergyService() {
  const db = getDatabase();
  return require("./energy").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(),
    getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
  });
}
function lbEnergyCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (action === "purchase") lbRequireGoogleLinked(request);
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      return await lbEnergyService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code,
            error.message);
      }
      throw error;
    }
  });
}
exports.getEnergyStatus = lbEnergyCallable("status");
exports.startEnergySession = lbEnergyCallable("start");
exports.confirmEnergySession = lbEnergyCallable("confirm");
exports.resumeEnergySession = lbEnergyCallable("resume");
exports.cancelEnergySession = lbEnergyCallable("cancel");
exports.purchaseEnergy = lbEnergyCallable("purchase");
exports.claimProEnergyBonus = lbEnergyCallable("proBonus");

function lbDailyQuestionService() {
  const db = getDatabase();
  return require("./daily_question").createService({db,
    documentRef: lbStoryDocumentRef(db, "dailyQuestionState", "daily_question"), now: () => Date.now(),
    enabled: async () => (await db.ref("runtimeConfig/dailyQuestion/enabled").get()).val() === true,
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp; s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now}; s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
    projectBadges: (uid, total) => lbAchievementMergeSignals(db, uid, {daily_question_days: total}, "daily_question"),
    onPlayed: (...args) => lbDailyStreakService().mark(...args),
    ownStreakBonus: async () => (await db.ref("runtimeConfig/dailyStreak/rewardsEnabled").get()).val() !== true,
  });
}
function lbDailyQuestionCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      const result = await lbDailyQuestionService()[action](request.auth.uid, request.data || {});
      return ["status", "submit"].includes(action) ? await lbWithPlayStreak(request.auth.uid, result) : result;
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code,
            error.message);
      }
      throw error;
    }
  });
}
exports.getDailyQuestion = lbDailyQuestionCallable("status");
exports.submitDailyQuestion = lbDailyQuestionCallable("submit");
exports.useDailyQuestionHint = lbDailyQuestionCallable("useHint");
// Preflight only. An actual elimination always requires a verified SSV/Pro ticket.
exports.prepareDailyQuestionHint = lbDailyQuestionCallable("prepareHint");


function lbThreeModesService() {
  const db = getDatabase();
  return require("./three_modes").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(),
    getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp; s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now}; s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
  });
}
function lbThreeModesCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbThreeModesService)) return {warm: true};
    try {
      if (["status", "resume"].includes(action)) await lbRewardedService().settle(request.auth.uid);
      return await lbThreeModesService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getThreeMode = lbThreeModesCallable("status");
exports.startThreeMode = lbThreeModesCallable("start");
exports.actThreeMode = lbThreeModesCallable("act");
exports.searchThreeMode = lbThreeModesCallable("search");
exports.resumeThreeMode = lbThreeModesCallable("resume");

function lbCareerTransferService() {
  const db = getDatabase();
  return require("./career_transfer").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(),
    getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    grantXp: async (uid, id, xp) => {
      const now = Date.now();
      const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
        const s = lbProgressionState(raw, now);
        if (!s.journeyClaims[id]) {
          s.lifetimeXp += xp; s.season.xp += xp;
          s.journeyClaims[id] = {xp, claimedAt: now}; s.updatedAt = now;
        }
        return s;
      });
      await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), now),
          await lbProgressionPremiumBenefits(db, uid), now);
    },
  });
}
function lbCareerTransferCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbCareerTransferService)) return {warm: true};
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      return await lbCareerTransferService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getCareerTransfer = lbCareerTransferCallable("status");
exports.startCareerTransfer = lbCareerTransferCallable("start");
exports.actCareerTransfer = lbCareerTransferCallable("act");
exports.searchCareerTransfer = lbCareerTransferCallable("search");

// The online referee is the only writer of these rooms and settlements.
// Both new modes share the existing ranked profiles and the first-five counter.
function lbRankedRewardCount(state, uid, time) {
  const day = require("./rewarded_ads").dayKey(time);
  return Object.values(state.settlements || {}).flatMap((m) => Object.values(m || {}))
      .filter((s) => s.serverValidated === true && s.forfeit !== true &&
        [s.player1Uid, s.player2Uid].includes(uid) && s.participants?.[uid] !== false &&
        require("./rewarded_ads").dayKey(s.settledAt) === day).length;
}
async function lbCareerTransferGrantXp(uid, id, xp) {
  const db = getDatabase(); const time = Date.now();
  const tx = await db.ref("progressionState/" + uid).transaction((raw) => {
    const s = lbProgressionState(raw, time);
    if (!s.journeyClaims[id]) {
      s.lifetimeXp += xp; s.season.xp += xp; s.journeyClaims[id] = {xp, claimedAt: time}; s.updatedAt = time;
    }
    return s;
  });
  await lbProgressionProject(db, uid, lbProgressionState(tx.snapshot.val(), time),
      await lbProgressionPremiumBenefits(db, uid), time);
}
async function lbSettleCareerTransferRanked(room) {
  if (room.bot) {
    if (room.settled || !["finished", "forfeit"].includes(room.status)) return;
    await lbSettleBotMatch(room, "duel", true);
    await getDatabase().ref(`careerTransferOnline/${room.mode}`).update({
      [`rooms/${room.id}/settled`]: true,
      [`open/${room.id}`]: null,
    });
    return;
  }
  if (room.settled || !(room.status === "finished" || room.mode === "fake_club_duel" && room.status === "forfeit") ||
    !room.ranked || !room.guest || room.host === room.guest) return;
  const db = getDatabase(); const time = Date.now(); const mode = room.mode;
  const userSnaps = await Promise.all([db.ref("users/" + room.host).get(), db.ref("users/" + room.guest).get()]);
  const tx = await db.ref("rankedState").transaction((raw) => {
    const s = {...raw}; s.profiles ||= {}; s.settlements ||= {}; s.settlements[mode] ||= {};
    if (s.settlements[mode][room.id]) return s;
    const a = lbRankedProfile(s.profiles[room.host]); const b = lbRankedProfile(s.profiles[room.guest]);
    const ar = lbRankedResultName(room.host, room.winner); const br = lbRankedResultName(room.guest, room.winner);
    const ae = lbRankedNextElo(a.elo, b.elo, lbRankedResultScore(ar));
    const be = lbRankedNextElo(b.elo, a.elo, lbRankedResultScore(br));
    // No answer in the whole duel: no ranked reward (Elo still settles the result).
    const participated = (uid) => Object.keys(room.answers?.[uid] || {}).length > 0;
    const rewardEligible = {[room.host]: room.status === "finished" && participated(room.host) &&
      lbRankedRewardCount(s, room.host, room.finishedAt) < 5,
    [room.guest]: room.status === "finished" &&
      participated(room.guest) && lbRankedRewardCount(s, room.guest, room.finishedAt) < 5};
    s.profiles[room.host] = lbRankedNextProfile(a, ar, mode, ae, time);
    s.profiles[room.guest] = lbRankedNextProfile(b, br, mode, be, time);
    s.settlements[mode][room.id] = {matchId: room.id, mode, player1Uid: room.host, player2Uid: room.guest,
      winnerUid: room.winner || null, player1Result: ar, player2Result: br, player1EloBefore: a.elo,
      player2EloBefore: b.elo, player1EloAfter: ae, player2EloAfter: be, player1EloDelta: ae - a.elo,
      player2EloDelta: be - b.elo, serverValidated: true, validationVersion: 2,
      settledAt: room.finishedAt, rewardEligible, forfeit: room.status === "forfeit",
      participants: {[room.host]: participated(room.host), [room.guest]: participated(room.guest)}};
    return s;
  });
  const s = tx.snapshot.val(); const settlement = s.settlements[mode][room.id];
  const totals = require("./career_transfer_online").totals;
  const rewards = {win: [3, 8], draw: [2, 6], loss: [1, 4]};
  for (const [i, uid] of [room.host, room.guest].entries()) {
    const other = i === 0 ? room.guest : room.host; const side = i === 0 ? "player1" : "player2";
    const user = userSnaps[i].val() || {}; const result = settlement[side + "Result"];
    const profile = lbRankedProfile(s.profiles[uid]);
    const mirror = lbRankedUserMirror(user, profile, {matchId: room.id, result,
      opponentName: (userSnaps[1 - i].val() || {}).displayName || "Oyuncu", myScore: totals(room, uid).score,
      opponentScore: totals(room, other).score, now: time,
      eloBefore: settlement[side + "EloBefore"], eloAfter: settlement[side + "EloAfter"]});
    const updates = {};
    for (const [key, value] of Object.entries(mirror)) updates[`users/${uid}/${key}`] = value;
    updates[`globalLeaderboard/${uid}`] = lbRankedLeaderboardProjection(user, profile, time);
    await db.ref().update(updates);
    if (settlement.rewardEligible?.[uid]) {
      const [coins, xp] = rewards[result]; const key = `ct_ranked__${mode}__${room.id}`;
      await lbProgressionGrantCoins(db, uid, key, "ranked_match", room.id, coins, "ct-ranked-v1");
      await lbCareerTransferGrantXp(uid, key, xp);
    }
  }
  // Mark only after both players' mirrors and idempotent payments succeeded.
  await db.ref(`careerTransferOnline/${mode}`).update({
    [`rooms/${room.id}/settled`]: true,
    [`open/${room.id}`]: null,
  });
}
function lbCareerTransferOnlineService() {
  const db = getDatabase();
  return require("./career_transfer_online").createService({db, now: () => Date.now(),
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    blocked: async (uid) => new Set(Object.keys((await db.ref("blocks/" + uid).get()).val() || {})),
    getFakePolicy: async () => (await db.ref("runtimeConfig/fakeClub").get()).val() || {},
    settleRanked: lbSettleCareerTransferRanked,
    profile: async (uid) => (await db.ref("users/" + uid).get()).val() || {},
    getBotEnabled: lbDuelBotEnabled});
}
// Duel bot switch (runtimeConfig/careerTransferOnline/botEnabled), read at most once a
// minute: every duel poll asks for it.
let lbDuelBot = {at: 0, on: true};
async function lbDuelBotEnabled() {
  if (Date.now() - lbDuelBot.at > 60000) {
    const on = (await getDatabase().ref("runtimeConfig/careerTransferOnline/botEnabled").get()).val() !== false;
    lbDuelBot = {at: Date.now(), on};
  }
  return lbDuelBot.on;
}
function lbCareerTransferOnlineCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, memory: "512MiB",
    enforceAppCheck: true}, async (request) => {
    lbRequireGoogleLinked(request);
    if (lbWarm(request, lbCareerTransferOnlineService)) return {warm: true};
    try {
      return require("./finite_response").finiteResponse(
          await lbCareerTransferOnlineService()[action](request.auth.uid, request.data || {}), "duel." + action);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.enterCareerTransferOnline = lbCareerTransferOnlineCallable("enter");
exports.actCareerTransferOnline = lbCareerTransferOnlineCallable("act");

exports.reconcileCareerTransferOnline = onSchedule({region: "europe-west1", schedule: "every 1 minutes",
  timeZone: "Europe/Istanbul", memory: "512MiB"}, async () => lbCareerTransferOnlineService().sweep());

function lbMysteryChainService() {
  const db = getDatabase();
  return require("./mystery_chain").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(),
    getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    getPolicy: async () => (await db.ref("runtimeConfig/mysteryChain").get()).val() || {},
    isLinked: async (uid) => {
      const u = await getAuth().getUser(uid);
      return !u.disabled && u.providerData.some((p) => p.providerId === "google.com");
    },
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp,
  });
}
function lbMysteryChainCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbMysteryChainService)) return {warm: true};
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      return await lbMysteryChainService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getMysteryChain = lbMysteryChainCallable("status");
exports.startMysteryChain = lbMysteryChainCallable("start");
exports.actMysteryChain = lbMysteryChainCallable("act");
exports.searchMysteryChain = lbMysteryChainCallable("search");


// Shares the exact missionState transaction/claim limit with existing daily missions.
// A durable reservation survives midnight and wallet/XP failures; guest claims cannot
// be replayed on a different account or moved into a fresh day's budget.
async function lbFakeClubDailyClaim(uid, day) {
  const db = getDatabase(); const time = Date.now(); const config = await lbGetEconomyConfig();
  const id = `fc_daily__${day}`;
  const tx = await db.ref("missionState/" + uid).transaction((raw) => {
    const s = lbMissionState(raw, time);
    if (s.externalDailyClaims[id]) return s;
    if (s.schemaVersion === 3) return s;
    if (s.daily.dateKey !== day || !config.sources.daily_mission.enabled ||
      Object.keys(s.daily.claims).length >= config.sources.daily_mission.dailyLimit) return s;
    s.daily.claims.daily_fake_club = {claimedAt: time, rewardCoins: 2, economyConfigId: config.configId};
    s.externalDailyClaims[id] = {day, coins: 2, xp: 4, at: time, configId: config.configId};
    s.updatedAt = time; return s;
  });
  const state = lbMissionState(tx.snapshot.val(), time); const claim = state.externalDailyClaims[id];
  if (!claim) return day !== lbProgressionDateKey(time) ? "expired" : "pending";
  await lbProgressionGrantCoins(db, uid, id, "mission_reward", day + "__daily_fake_club", 2, claim.configId);
  await lbCareerTransferGrantXp(uid, id, 4);
  if (Object.keys(state.daily.claims).length >= config.sources.daily_mission.dailyLimit) {
    await lbGrantAllMissionsBonus(db, uid, day);
  }
  await lbMissionProject(db, uid, state, config);
  return "paid";
}
function lbFakeClubService() {
  const db = getDatabase();
  return require("./fake_club").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(),
    getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    getPolicy: async () => (await db.ref("runtimeConfig/fakeClub").get()).val() || {},
    isLinked: async (uid) => {
      const u = await getAuth().getUser(uid);
      return !u.disabled && u.providerData.some((p) => p.providerId === "google.com");
    },
    dailyClaim: lbFakeClubDailyClaim,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp,
  });
}
function lbFakeClubCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbFakeClubService)) return {warm: true};
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      return await lbFakeClubService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getFakeClub = lbFakeClubCallable("status");
exports.startFakeClub = lbFakeClubCallable("start");
exports.actFakeClub = lbFakeClubCallable("act");

// Official daily word games share one account transaction and a durable reward outbox.
function lbGridSupportService() {
  const db = getDatabase();
  return require("./grid_support").createService({db, now: () => Date.now(), normalize: lbEconomyState,
    project: lbEconomyProject, isLinked: lbPvpIsLinked, searchLinked: lbFastSearchLinked});
}
// Isınma: the app wakes a cold game function ahead of play. Loading the service opens its
// module and catalog; no account data is read or written.
function lbWarm(request, load) {
  if (request.data?.warm !== true) return false;
  load(); return true;
}
function lbGridSupportCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, memory: "512MiB",
    enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbGridSupportService)) return {warm: true};
    try {
      return await lbGridSupportService()[action](request.auth.uid, request.data || {});
    } catch (e) {
      if (e instanceof require("./rewarded_ads").RewardError) throw new httpsV2.HttpsError(e.code, e.message);
      throw e;
    }
  });
}
exports.getGridSupport = lbGridSupportCallable("status");
exports.actGridSupport = lbGridSupportCallable("act");

exports.searchGridSupport = lbGridSupportCallable("search");

// Loto, Team Race, Çinko and Random Five bot sessions share one account-owned state.
function lbBotSupportService() {
  const db = getDatabase();
  return require("./bot_support").createService({db, now: () => Date.now(), normalize: lbEconomyState,
    project: lbEconomyProject, isLinked: lbPvpIsLinked, searchLinked: lbFastSearchLinked});
}
function lbBotSupportCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, memory: "512MiB",
    enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbBotSupportService)) return {warm: true};
    try {
      return await lbBotSupportService()[action](request.auth.uid, request.data || {});
    } catch (e) {
      if (e instanceof require("./rewarded_ads").RewardError) throw new httpsV2.HttpsError(e.code, e.message);
      throw e;
    }
  });
}
exports.getBotSupport = lbBotSupportCallable("status");
exports.actBotSupport = lbBotSupportCallable("act");
exports.searchBotSupport = lbBotSupportCallable("search");

function lbDailyFootballerService() {
  const db = getDatabase();
  return require("./daily_footballer").createService({db, now: () => Date.now(), normalize: lbEconomyState,
    project: lbEconomyProject, isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    getPolicy: async () => (await db.ref("runtimeConfig/dailyFootballer").get()).val() || {},
    onPlayed: (...args) => lbDailyStreakService().mark(...args),
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp});
}
function lbDailyFootballerCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    try {
      return await lbDailyFootballerService()[action](request.auth.uid, request.data || {});
    } catch (e) {
      if (e instanceof require("./rewarded_ads").RewardError) throw new httpsV2.HttpsError(e.code, e.message);
      throw e;
    }
  });
}
exports.getDailyFootballer = lbDailyFootballerCallable("status");
exports.actDailyFootballer = lbDailyFootballerCallable("act");

function lbAnagramPracticeService() {
  const db = getDatabase();
  return require("./anagram_practice").createService({db, now: () => Date.now(), normalize: lbEconomyState,
    project: lbEconomyProject, getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    }});
}
function lbAnagramPracticeCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbAnagramPracticeService)) return {warm: true};
    try {
      return await lbAnagramPracticeService()[action](request.auth.uid, request.data || {});
    } catch (e) {
      if (e instanceof require("./rewarded_ads").RewardError) throw new httpsV2.HttpsError(e.code, e.message);
      throw e;
    }
  });
}
exports.getAnagramPractice = lbAnagramPracticeCallable("status");
exports.actAnagramPractice = lbAnagramPracticeCallable("act");

function lbDailyWordsService() {
  const db = getDatabase();
  return require("./daily_words").createService({db, now: () => Date.now(), normalize: lbEconomyState,
    project: lbEconomyProject,
    getPolicy: async () => (await db.ref("runtimeConfig/dailyWords").get()).val() || {},
    onPlayed: (...args) => lbDailyStreakService().mark(...args),
    isLinked: async (uid) => {
      const user = await getAuth().getUser(uid);
      return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
    },
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp});
}
function lbDailyStreakService() {
  const db = getDatabase();
  const legacy = (collection, mode) => lbStoryDocumentRef(db, collection, mode);
  return require("./daily_streak").createService({db, now: () => Date.now(), isLinked: async (uid) => {
    const user = await getAuth().getUser(uid);
    return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
  },
  getPolicy: async () => (await db.ref("runtimeConfig/dailyStreak").get()).val() || {},
  recordBest: (uid, best) => lbAchievementMergeSignals(db, uid, {best_daily_streak: best}, "daily"),
  legacy: async (uid) => {
    const question = (await legacy("dailyQuestionState", "daily_question")(uid).get()).val() || {};
    const matches = (await legacy("dailyMatchState", "daily_match")(uid).get()).val() || {};
    return [{streak: question.streak, lastDay: question.lastDay || ""},
      {streak: matches.streak, lastDay: matches.lastWin || ""}, await lbDailyWordsService().streakSeed(uid)];
  },
  grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp,
  // The first streak week leaves one basic support in the bag (idempotent per claim).
  grantBoost: async (uid, id) => {
    const now = Date.now(); const key = "daily_streak_boost__" + id; const live = await lbHintsLive(db, uid);
    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const e = lbEconomyState(raw);
      if (e.storeUses[key]) return;
      require("./hints").markWallet(e, live);
      dailyReturn.grantSupport(e, key, "boost_basic", "daily_streak", id, now);
      return e;
    });
    await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
  },
  grantCrate: async (uid, id, reward) =>
    lbMatchCratesService().grantMatchCrate(uid, "streak_crate__" + id, "streak_milestone", reward?.day || id),
  consumeStreakShield: async (uid, missedDay) => {
    const MB = require("./meta_boosts");
    let result = {consumed: false, replayed: false};
    const tx = await db.ref("economyState/" + uid).transaction((raw) => {
      const e = lbEconomyState(raw);
      result = MB.consumeStreakShieldInWallet(e, missedDay, Date.now());
      return result.consumed && !result.replayed ? e : raw;
    });
    if (result.consumed && !result.replayed) {
      await lbEconomyProject(db, uid, lbEconomyState(tx.snapshot.val()));
    }
    return result;
  }});
}
// Daily pages show the shared play streak beside their own state.
async function lbWithPlayStreak(uid, result) {
  return {...result, playStreak: (await lbDailyStreakService().status(uid)).streak};
}
exports.getDailyStreak = httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true},
    async (request) => {
      if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
      return await lbDailyStreakService().status(request.auth.uid);
    });

function lbDailyWordsCallable(action, mode) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbDailyWordsService)) return {warm: true};
    try {
      const result = await lbDailyWordsService()[action](request.auth.uid,
          {...request.data, ...(mode ? {mode} : {})});
      return action === "history" ? result : await lbWithPlayStreak(request.auth.uid, result);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getDailyWords = lbDailyWordsCallable("status");
exports.actDailyWords = lbDailyWordsCallable("act");
exports.getDailyWordsHistory = lbDailyWordsCallable("history");
exports.getDailyLingo = lbDailyWordsCallable("status", "daily_lingo");
exports.submitDailyLingo = lbDailyWordsCallable("act", "daily_lingo");
exports.getDailyPassaparola = lbDailyWordsCallable("status", "passa_daily");
exports.submitDailyPassaparola = lbDailyWordsCallable("act", "passa_daily");
exports.getWeeklyPassaparola = lbDailyWordsCallable("status", "passa_weekly");
exports.submitWeeklyPassaparola = lbDailyWordsCallable("act", "passa_weekly");
exports.getDailyAnagram = lbDailyWordsCallable("status", "daily_anagram");
exports.submitDailyAnagram = lbDailyWordsCallable("act", "daily_anagram");

// Burst daily and the shared Pyramid/Matching mission use the central daily cap.
async function lbArcadeDailyClaim(uid, day, group) {
  if (!["burst", "logic", "choice"].includes(group)) throw new Error("Unknown arcade mission");
  const db = getDatabase(); const time = Date.now(); const config = await lbGetEconomyConfig();
  const id = `arcade_daily__${group}__${day}`; const mission = `daily_arcade_${group}`;
  const tx = await db.ref("missionState/" + uid).transaction((raw) => {
    const s = lbMissionState(raw, time);
    if (s.externalDailyClaims[id]) return s;
    if (s.schemaVersion === 3) return s;
    if (s.daily.dateKey !== day || !config.sources.daily_mission.enabled ||
      Object.keys(s.daily.claims).length >= config.sources.daily_mission.dailyLimit) return s;
    s.daily.claims[mission] = {claimedAt: time, rewardCoins: 2, economyConfigId: config.configId};
    s.externalDailyClaims[id] = {day, coins: 2, xp: 4, at: time, configId: config.configId};
    s.updatedAt = time; return s;
  });
  const s = lbMissionState(tx.snapshot.val(), time); const claim = s.externalDailyClaims[id];
  if (!claim) return day !== lbProgressionDateKey(time) ? "expired" : "pending";
  await lbProgressionGrantCoins(db, uid, id, "mission_reward", day + "__" + mission, 2, claim.configId);
  await lbCareerTransferGrantXp(uid, id, 4);
  if (Object.keys(s.daily.claims).length >= config.sources.daily_mission.dailyLimit) {
    await lbGrantAllMissionsBonus(db, uid, day);
  }
  await lbMissionProject(db, uid, s, config); return "paid";
}
function lbArcadeService() {
  const db = getDatabase();
  return require("./arcade").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(), getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    getPolicy: async () => (await db.ref("runtimeConfig/arcade").get()).val() || {},
    isLinked: async (uid) => {
      const u = await getAuth().getUser(uid);
      return !u.disabled && u.providerData.some((p) => p.providerId === "google.com");
    }, dailyClaim: lbArcadeDailyClaim,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp});
}
function lbArcadeCallable(action) {
  // 512MiB: the Arcade catalog is large; at 256MiB prepareArcade ran out of memory in production.
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, memory: "512MiB",
    enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbArcadeService)) return {warm: true};
    try {
      if (action === "status") await lbRewardedService().settle(request.auth.uid);
      return await lbArcadeService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code,
            error.message);
      }
      throw error;
    }
  });
}
exports.getArcade = lbArcadeCallable("status");
exports.prepareArcade = lbArcadeCallable("prepare");
exports.actArcade = lbArcadeCallable("act");
exports.searchArcade = lbArcadeCallable("search");

exports.replayArcade = lbArcadeCallable("replay");

function lbChoiceService() {
  const db = getDatabase();
  return require("./choice").createService({db, normalize: lbEconomyState, project: lbEconomyProject,
    now: () => Date.now(), getRollout: async () => (await db.ref("runtimeConfig/energy").get()).val() || {},
    getPolicy: async () => (await db.ref("runtimeConfig/choice").get()).val() || {},
    isLinked: async (uid) => {
      const u = await getAuth().getUser(uid);
      return !u.disabled && u.providerData.some((p) => p.providerId === "google.com");
    }, dailyClaim: lbArcadeDailyClaim,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args), grantXp: lbCareerTransferGrantXp});
}
function lbChoiceCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 10, enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, lbChoiceService)) return {warm: true};
    try {
      return await lbChoiceService()[action](request.auth.uid, request.data || {});
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(error.code,
            error.message);
      }
      throw error;
    }
  });
}

exports.getChoice = lbChoiceCallable("status");
exports.prepareChoice = lbChoiceCallable("prepare");
exports.actChoice = lbChoiceCallable("act");
exports.replayChoice = lbChoiceCallable("replay");

// Sum reserved, idempotent awards across both server-authoritative ranked generations.
function lbPvpDailyAwards(state, uid, day) {
  let coins = 0; let xp = 0;
  for (const row of Object.values(state.settlements || {}).flatMap((m) => Object.values(m || {}))) {
    if (!row.serverValidated || require("./rewarded_ads").dayKey(row.settledAt) !== day) continue;
    const reward = row.rewards?.[uid];
    if (reward) {
      coins += reward.coins || 0; xp += reward.xp || 0;
    } else if (row.rewardEligible?.[uid]) {
      const result = row[row.player1Uid === uid ? "player1Result" : "player2Result"];
      const old = {win: [3, 8], draw: [2, 6], loss: [1, 4]}[result] || [0, 0];
      coins += old[0]; xp += old[1];
    }
  }
  return {coins, xp};
}
// Multiplayer V1: server-only rooms; no legacy client attestation grants.
// Ranked fallback bot match: no Elo; half the ranked reward, at most three rewarded bot
// matches a day across every ranked mode (its own cap). It is kept in its own collection,
// rankedState/botSettlements, so ranked history, streaks and daily ranked caps only ever
// see games between people; it counts for a mode's online missions, never for ranked
// games or wins (missions_v3 bot_settlement).
const LB_BOT_REWARDS = {pvp: {win: [2, 3], draw: [1, 2], loss: [0, 1]},
  duel: {win: [2, 4], draw: [1, 3], loss: [0, 2]}};
async function lbSettleBotMatch(room, kind, rewarded) {
  const db = getDatabase(); const human = room.host; const mode = room.mode;
  const winner = kind === "pvp" ? room.winnerUid : room.winner;
  const finished = room.status === "finished";
  const participated = kind === "pvp" ? Object.values(room.audit || {}).some((e) => e.uid === human &&
    ["answer", "squad", "pick", "plan", "pass", "bid"].includes(e.input?.action)) :
    Object.keys(room.answers?.[human] || {}).length > 0;
  const result = lbRankedResultName(human, winner || null);
  const day = require("./rewarded_ads").dayKey(room.finishedAt || Date.now());
  let created = false;
  const tx = await db.ref("rankedState").transaction((raw) => {
    const s = {...raw}; s.botSettlements ||= {}; s.botSettlements[mode] ||= {}; s.botDaily ||= {};
    created = false;
    if (s.botSettlements[mode][room.id]) return s;
    created = true;
    const d = (s.botDaily[human] ||= {})[day] ||= {count: 0};
    const pay = rewarded && finished && participated && d.count < 3;
    if (pay) d.count++;
    const [coins, xp] = pay ? LB_BOT_REWARDS[kind][result] : [0, 0];
    s.botSettlements[mode][room.id] = {matchId: room.id, mode, bot: true, player1Uid: human,
      player2Uid: room.guest, winnerUid: winner || null, player1Result: result, serverValidated: finished,
      validationVersion: 1, settledAt: room.finishedAt || Date.now(), forfeit: room.status === "forfeit",
      participants: {[human]: participated}, rewards: {[human]: {status: pay ? "verified" : "none", coins, xp,
        eloDelta: 0, result, bot: true}}};
    return s;
  });
  const settlement = tx.snapshot.val().botSettlements[mode][room.id];
  const reward = settlement.rewards[human];
  const id = `bot__${mode}__${room.id}__${human}`;
  await Promise.all([
    reward.coins > 0 && lbProgressionGrantCoins(db, human, id, "ranked_match", room.id, reward.coins, "bot-v1"),
    reward.xp > 0 && lbCareerTransferGrantXp(human, id, reward.xp),
  ]);
  // The mode's online missions, once (the mission event key is the match id).
  if (created && finished && participated && await lbAchievementEligible(db, human)) {
    await lbMissionRecordRanked(db, human, mode, room.id, result, settlement.settledAt, "bot_settlement");
  }
  let awardedCrate = null;
  if (finished && participated && result === "win" && await lbAchievementEligible(db, human)) {
    awardedCrate = await lbMatchCratesService().grantMatchCrate(
        human,
        `bot_crate__${mode}__${room.id}__${human}`,
        "pvp_win",
        room.id,
    );
  }
  return {
    [human]: {...reward, ...(awardedCrate ? {awardedCrate} : {})},
    [room.guest]: {status: "none", coins: 0, xp: 0, eloDelta: 0, bot: true},
  };
}
async function lbSettlePvp(room, policy) {
  if (room.bot) {
    return lbSettleBotMatch(room, "pvp", policy.rankedEnabled === true && room.rewardPolicy?.rewardsEnabled === true &&
      policy.rewardsEnabled === true);
  }
  const db = getDatabase(); const time = Date.now(); const E = require("./pvp_engine");
  const users = [room.host, room.guest];
  const valid = room.status === "finished" && room.rankedEligible && room.playKind === "ranked" &&
    users.every(Boolean) && users[0] !== users[1] && room.ruleVersion === E.RULE;
  if (!valid) {
    return Object.fromEntries(users.filter(Boolean).map((u) => [u, {status: "none", coins: 0,
      xp: 0, eloDelta: 0}]));
  }
  const authUsers = await Promise.all(users.map((uid) => getAuth().getUser(uid)));
  if (authUsers.some((u) => u.disabled || !u.providerData.some((p) => p.providerId === "google.com"))) {
    return Object.fromEntries(users.map((u) => [u, {status: "none", coins: 0, xp: 0, eloDelta: 0}]));
  }
  const mode = room.mode; const day = require("./rewarded_ads").dayKey(room.finishedAt);
  const eligible = policy.rankedEnabled === true && room.rewardPolicy?.eloEnabled === true &&
      policy.eloEnabled === true;
  const rewarded = policy.rankedEnabled === true && room.rewardPolicy?.rewardsEnabled === true &&
      policy.rewardsEnabled === true;
  const tx = await db.ref("rankedState").transaction((raw) => {
    const s = {...raw}; s.profiles ||= {}; s.settlements ||= {}; s.settlements[mode] ||= {}; s.pvpDaily ||= {};
    if (s.settlements[mode][room.id]) return s;
    const profiles = users.map((u) => lbRankedProfile(s.profiles[u])); const rewards = {};
    for (let i = 0; i < users.length; i++) {
      const uid = users[i]; const result = lbRankedResultName(uid, room.winnerUid);
      const after = eligible ? lbRankedNextElo(profiles[i].elo, profiles[1 - i].elo,
          lbRankedResultScore(result)) : profiles[i].elo;
      if (eligible) s.profiles[uid] = lbRankedNextProfile(profiles[i], result, mode, after, time);
      const d = (s.pvpDaily[uid] ||= {})[day] ||= {count: 0, coins: 0, xp: 0};
      const participated = Object.values(room.audit || {}).some((e) => e.uid === uid && ["answer",
        "squad", "pick", "plan", "pass", "bid"].includes(e.input?.action));
      const [coins, xp] = result === "win" ? [3, 6] : result === "draw" ? [1, 3] : [0, 1];
      const spent = lbPvpDailyAwards(s, uid, day);
      const canReward = rewarded && participated && lbRankedRewardCount(s, uid, room.finishedAt) < 3 && d.count < 3;
      const paidCoins = canReward ? Math.max(0, Math.min(coins, Math.min(9,
          policy.dailyCoinCap ?? 9) - spent.coins)) : 0;
      const paidXp = canReward ? Math.max(0, Math.min(xp, Math.min(18, policy.dailyXpCap ?? 18) - spent.xp)) : 0;
      if (canReward) {
        d.count++; d.coins += paidCoins; d.xp += paidXp;
      }
      rewards[uid] = {status: canReward || eligible ? "verified" : "none", coins: paidCoins, xp: paidXp,
        eloDelta: after - profiles[i].elo, eloBefore: profiles[i].elo, eloAfter: after, result};
    }
    s.settlements[mode][room.id] = {matchId: room.id, mode, player1Uid: room.host, player2Uid: room.guest,
      winnerUid: room.winnerUid, serverValidated: true, validationVersion: 3, ruleVersion: room.ruleVersion,
      player1Result: rewards[room.host].result, player2Result: rewards[room.guest].result,
      dataRevision: room.dataRevision, stateSignature: room.resultHash, settledAt: room.finishedAt, rewards,
      participants: Object.fromEntries(users.map((u) => [u, Object.values(room.audit || {}).some((e) =>
        e.uid === u && ["answer", "squad", "pick", "plan", "pass"].includes(e.input?.action))]))};
    return s;
  });
  const s = tx.snapshot.val(); const result = s.settlements[mode][room.id].rewards;
  const enriched = {};
  for (const uid of users) {
    const reward = result[uid]; const id = `pvp__${mode}__${room.id}__${uid}`;
    if (reward.coins > 0) await lbProgressionGrantCoins(db, uid, id, "ranked_match", room.id, reward.coins, "pvp-v1");
    if (reward.xp > 0) await lbCareerTransferGrantXp(uid, id, reward.xp);
    let awardedCrate = null;
    if (reward.result === "win" && s.settlements[mode][room.id]?.participants?.[uid] !== false) {
      awardedCrate = await lbMatchCratesService().grantMatchCrate(
          uid,
          `pvp_crate__${mode}__${room.id}__${uid}`,
          "pvp_win",
          room.id,
      );
    }
    enriched[uid] = {...reward, ...(awardedCrate ? {awardedCrate} : {})};
    if (s.profiles?.[uid]) {
      const user = (await db.ref("users/" + uid).get()).val() || {};
      const latest = lbRankedProfile((await db.ref("rankedState/profiles/" + uid).get()).val());
      const other = uid === room.host ? room.guest : room.host;
      const mirror = lbRankedUserMirror(user, latest, {matchId: room.id, result: reward.result,
        opponentName: room.names[other], myScore: room.scores[uid], opponentScore: room.scores[other], now: time,
        eloBefore: reward.eloBefore, eloAfter: reward.eloAfter});
      const updates = {};
      for (const [key, value] of Object.entries(mirror)) updates[`users/${uid}/${key}`] = value;
      updates[`globalLeaderboard/${uid}`] = lbRankedLeaderboardProjection(user, latest, time);
      await db.ref().update(updates);
    }
  }
  return enriched;
}
// Name search trusts a link for a minute (a search only lists names), so each
// keystroke skips the Auth lookup; moves always check the link live.
const lbPvpLinked = new Map();
async function lbPvpIsLinked(uid) {
  const u = await getAuth().getUser(uid);
  const linked = !u.disabled && u.providerData.some((p) => p.providerId === "google.com");
  if (linked) lbPvpLinked.set(uid, Date.now() + 60000); else lbPvpLinked.delete(uid);
  return linked;
}
function lbFastSearchLinked(uid) {
  return (lbPvpLinked.get(uid) || 0) > Date.now() ? Promise.resolve(true) : lbPvpIsLinked(uid);
}
let lbPvpPolicyCache = {value: null, expires: 0};
async function lbGetPvpPolicy(db) {
  const now = Date.now();
  if (now < lbPvpPolicyCache.expires && lbPvpPolicyCache.value) return lbPvpPolicyCache.value;
  const val = (await db.ref("runtimeConfig/pvp").get()).val() || {};
  lbPvpPolicyCache = {value: val, expires: now + 30000};
  return val;
}
function lbPvpService() {
  const db = getDatabase();
  return require("./pvp").createService({db, now: () => Date.now(), isLinked: lbPvpIsLinked,
    searchLinked: lbFastSearchLinked,
    blocked: async (uid) => new Set(Object.keys((await db.ref("blocks/" + uid).get()).val() || {})),
    profile: async (uid) => (await db.ref("users/" + uid).get()).val() || {},
    getPolicy: () => lbGetPvpPolicy(db), settle: lbSettlePvp});
}
function lbPvpCallable(action) {
  return httpsV2.onCall({region: "europe-west1", maxInstances: 20, memory: "512MiB",
    enforceAppCheck: true}, async (request) => {
    if (!request.auth?.uid) throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    if (lbWarm(request, () => require("./pvp").warm())) return {warm: true};
    try {
      return require("./finite_response").finiteResponse(
          await lbPvpService()[action](request.auth.uid, request.data || {}), "pvp." + action);
    } catch (error) {
      if (error instanceof require("./rewarded_ads").RewardError) {
        throw new httpsV2.HttpsError(
            error.code, error.message);
      }
      throw error;
    }
  });
}
exports.getPvp = lbPvpCallable("status");
exports.enterPvp = lbPvpCallable("enter");
exports.actPvp = lbPvpCallable("act");
exports.searchPvp = lbPvpCallable("search");
exports.reconcilePvp = onSchedule({region: "europe-west1", schedule: "every 1 minutes", maxInstances: 1,
  memory: "512MiB"},
async () => lbPvpService().sweep());

function lbFreeRewardsService() {
  const db = getDatabase();
  const rewarded = lbRewardedService();
  return require("./free_rewards").createService({
    db,
    normalize: lbEconomyState,
    project: lbEconomyProject,
    grantCoins: (...args) => lbProgressionGrantCoins(db, ...args),
    isLinked: async (uid) => {
      try {
        const user = await getAuth().getUser(uid);
        return !user.disabled && user.providerData.some((p) => p.providerId === "google.com");
      } catch (error) {
        if (error.code === "auth/user-not-found") return false;
        throw error;
      }
    },
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
    hintsLive: (uid) => lbHintsLive(db, uid),
    rewardedStatus: (uid, platform) => rewarded.status(uid, platform),
    hasPendingTicket: (uid, placement) => rewarded.hasPending(uid, placement),
    now: () => Date.now(),
  });
}

function lbFreeRewardsCallable(handler, {requireLinked = true} = {}) {
  return lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
    if (!request.auth?.uid) {
      throw new httpsV2.HttpsError("unauthenticated", "Giriş gerekli.");
    }
    if (requireLinked) lbRequireGoogleLinked(request);
    const {RewardError} = require("./rewarded_ads");
    const platform = request.data?.platform === "ios" ? "ios" : "android";
    try {
      return await handler(lbFreeRewardsService(), request.auth.uid, platform);
    } catch (error) {
      if (error instanceof RewardError) {
        throw new httpsV2.HttpsError(error.code, error.message);
      }
      throw error;
    }
  });
}

exports.getFreeRewardsStatus = lbFreeRewardsCallable(
    (svc, uid, platform) => svc.status(uid, platform),
    {requireLinked: false},
);
exports.claimPiggyBank = lbFreeRewardsCallable(
    (svc, uid, platform) => svc.claimPiggy(uid, platform),
);
exports.spinDailyWheel = lbFreeRewardsCallable(
    (svc, uid, platform) => svc.spinWheel(uid, platform),
);

function lbMatchCratesService() {
  const db = getDatabase();
  return require("./match_crates").createService({
    db,
    normalizeWallet: lbEconomyState,
    project: lbEconomyProject,
    settlePendingAds: (uid) => lbRewardedService().settle(uid),
    HttpsError: httpsV2.HttpsError,
    now: () => Date.now(),
  });
}

function lbMetaBoostsService() {
  const db = getDatabase();
  return require("./meta_boosts").createService({
    db,
    normalize: lbEconomyState,
    project: lbEconomyProject,
    isPro: async (uid) => lbPremiumState((await db.ref("premiumState/" + uid).get()).val(), Date.now()).active,
    HttpsError: httpsV2.HttpsError,
    seasonPass: require("./season_pass"),
    matchCrates: lbMatchCratesService(),
    now: () => Date.now(),
  });
}

exports.getMetaBoosts = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMetaBoostsService().getMetaBoosts(request.auth.uid);
});

exports.activateMetaBoost = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMetaBoostsService().activateMetaBoost(request.auth.uid, request.data || {});
});

exports.getMatchCrates = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMatchCratesService().getMatchCrates(request.auth.uid);
});

exports.startMatchCrateUnlock = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMatchCratesService().startMatchCrateUnlock(request.auth.uid, request.data || {});
});

exports.openMatchCrate = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMatchCratesService().openMatchCrate(request.auth.uid, request.data || {});
});

exports.instantOpenMatchCrate = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMatchCratesService().instantOpenMatchCrate(request.auth.uid, request.data || {});
});

exports.speedupMatchCrateWithAd = lbGuardedOnCall({region: "europe-west1", maxInstances: 20}, async (request) => {
  lbRequireGoogleLinked(request);
  return lbMatchCratesService().speedupMatchCrateWithAd(request.auth.uid, request.data || {});
});
