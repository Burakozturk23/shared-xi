"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {harness} = require("./support/economy_harness");

const rootDir = path.join(__dirname, "..", "..");
const indexSource = fs.readFileSync(path.join(rootDir, "functions", "index.js"), "utf8");
const firebaseConfig = JSON.parse(fs.readFileSync(path.join(rootDir, "firebase.json"), "utf8"));
const dbRules = JSON.parse(fs.readFileSync(path.join(rootDir, "database.rules.json"), "utf8"));

test("at most 3 Cloud Scheduler jobs and zero noisy wildcard mission triggers", () => {
  const schedules = [...indexSource.matchAll(/exports\.(\w+)\s*=\s*onSchedule\(/g)].map((m) => m[1]);
  assert.deepEqual(schedules, ["syncDailyFixtures", "reconcileBilling", "reconcileOnlineMatches"]);
  assert.ok(schedules.length <= 3);
  for (const removed of [
    "syncLiveFixtures",
    "refreshMissionServiceHealth",
    "reconcilePremiumSubscriptions",
    "reconcileCoinPurchases",
    "reconcileCareerTransferOnline",
    "reconcilePvp",
    "syncSoloMissions",
    "syncPvpFriendMissions",
    "syncDuelFriendMissions",
  ]) {
    assert.equal(indexSource.includes("exports." + removed + " ="), false, removed + " must be removed");
  }
});

test("firebase.json ignores test and tools files for functions deploys", () => {
  const ignore = firebaseConfig.functions[0].ignore;
  for (const pattern of ["test", "tools", "**/*.test.js"]) {
    assert.ok(ignore.includes(pattern), "missing ignore pattern: " + pattern);
  }
});

test("RTDB rules index dailyLeaderboard by score and matchmaking queues by joinedAt and status", () => {
  assert.deepEqual(dbRules.rules.dailyLeaderboard.$dateKey[".indexOn"], ["score"]);
  for (const q of ["queue", "gridQueue", "cinkoQueue", "fiveQueue", "lotoQueue"]) {
    assert.deepEqual(dbRules.rules.matchmaking[q][".indexOn"], ["joinedAt", "status"]);
  }
});

test("lbEconomyProject incremental mode writes only touched keys while full mode repairs all", async () => {
  const h = harness();
  const project = vm.runInContext("lbEconomyProject", h.context);
  const state = {
    balances: {coins: 500},
    lifetimeEarned: 500,
    lifetimeSpent: 0,
    claims: {},
    purchases: {},
    inventory: {},
  };
  for (let i = 0; i < 50; i++) {
    const cid = "c_" + i;
    state.claims[cid] = {
      txId: "tx_c_" + i,
      sourceType: "daily_reward",
      sourceId: "d_" + i,
      amount: 10,
      balanceBefore: i * 10,
      balanceAfter: (i + 1) * 10,
      claimedAt: h.now,
    };
    const pid = "p_" + i;
    state.purchases[pid] = {
      txId: "tx_p_" + i,
      offerId: "o_" + i,
      itemId: "i_" + i,
      itemType: "hint",
      priceCoins: 5,
      balanceBefore: 100,
      balanceAfter: 95,
      purchasedAt: h.now,
    };
  }
  const updatesSeen = [];
  const origRef = h.db.ref;
  h.db.ref = (p) => {
    const r = origRef(p);
    if (!p) {
      return {
        ...r,
        update: async (u) => {
          updatesSeen.push(Object.keys(u));
          return r.update(u);
        },
      };
    }
    return r;
  };
  await project(h.db, "alice", state, {claimIds: ["c_49"], purchaseIds: ["p_49"]});
  assert.equal(updatesSeen.length, 1);
  assert.deepEqual(updatesSeen[0].sort(), [
    "economyLedger/alice/tx_c_49",
    "economyLedger/alice/tx_p_49",
    "metaBoosts/alice",
    "rewardClaims/alice/c_49",
    "walletBalances/alice",
  ]);
  await project(h.db, "alice", state, {walletOnly: true});
  assert.deepEqual(updatesSeen[1].sort(), ["metaBoosts/alice", "walletBalances/alice"]);
  await project(h.db, "alice", state, {full: true});
  assert.equal(updatesSeen[2].length, 152);
});

test("Remote Config template and flags share a single 20-minute cache", async () => {
  const h = harness();
  h.setRemoteFlag("linkball_pro_sales_enabled", "true");
  const getBool = vm.runInContext("lbGetCachedRemoteConfigBool", h.context);
  const getEconomy = vm.runInContext("lbGetEconomyConfig", h.context);
  const getPrices = vm.runInContext("lbGetPrices", h.context);
  assert.equal(await getBool("linkball_pro_sales_enabled", false), true);
  assert.ok(await getEconomy());
  assert.ok(await getPrices());
  assert.equal(h.remoteConfigCalls(), 1);
  h.setRemoteFlag("linkball_pro_sales_enabled", "false");
  h.setTime(h.now + 19 * 60 * 1000);
  assert.equal(await getBool("linkball_pro_sales_enabled", false), true);
  assert.equal(h.remoteConfigCalls(), 1);
  h.setTime(h.now + 61 * 1000);
  assert.equal(await getBool("linkball_pro_sales_enabled", false), false);
  assert.equal(h.remoteConfigCalls(), 2);
});

test("Round 2 Blaze contracts: narrow transactions, single trigger, gzip catalog, caps, ignore", async () => {
  assert.equal(indexSource.includes("db.ref(\"rankedState\").transaction("), false);
  const pvpSrc = fs.readFileSync(path.join(rootDir, "functions", "pvp.js"), "utf8");
  const ctSrc = fs.readFileSync(path.join(rootDir, "functions", "career_transfer_online.js"), "utf8");
  assert.equal(/db\.ref\(`pvpV1\/\$\{mode\}`\)\.transaction\(/.test(pvpSrc), false);
  assert.equal(/db\.ref\(`careerTransferOnline\/\$\{mode\}`\)\.transaction\(/.test(ctSrc), false);

  const triggers = [...indexSource.matchAll(/onValueWritten\(/g)];
  assert.equal(triggers.length, 1);
  assert.ok(indexSource.includes("exports.syncPublicProfileProjection = onValueWritten("));
  for (const removed of [
    "syncRankedAchievements",
    "syncRankedMissions",
    "syncDailyAchievements",
    "syncDailyMissions",
    "syncWeeklyAchievements",
    "syncFriendAchievements",
    "syncWordMissions",
  ]) {
    assert.equal(indexSource.includes("exports." + removed + " ="), false, removed);
  }
  assert.equal(indexSource.includes("exports[\"syncMission_"), false);

  const maxMatches = [...indexSource.matchAll(/maxInstances:\s*(\d+)/g)].map((m) => Number(m[1]));
  assert.ok(maxMatches.length > 0);
  assert.ok(maxMatches.every((n) => n <= 10), "found maxInstances > 10: " + maxMatches.filter((n) => n > 10));
  assert.match(indexSource, /exports\.reconcileBilling = onSchedule\(\{[^}]*timeoutSeconds:\s*120/);
  assert.match(indexSource, /exports\.reconcileOnlineMatches = onSchedule\(\{[^}]*timeoutSeconds:\s*120/);

  const ignore = firebaseConfig.functions[0].ignore;
  for (const pattern of ["*.test.js", "*.md", "**/*.md"]) {
    assert.ok(ignore.includes(pattern), "missing ignore pattern: " + pattern);
  }

  const catalogPin = require("../catalog_pin");
  const h = harness();
  const sample = {version: "v1", players: [{id: 1, name: "Test"}]};
  await catalogPin.pinCompressedCatalog(h.db, "testCatalogs/v1", sample, "v1", h.now);
  const raw = h.read("testCatalogs/v1");
  assert.equal(raw.encoding, "gzip+base64");
  const decoded1 = await catalogPin.readPinnedCatalog(h.db, "testCatalogs/v1");
  assert.deepEqual(decoded1, sample);
  const decoded2 = await catalogPin.readPinnedCatalog(h.db, "testCatalogs/v1");
  assert.equal(decoded2, decoded1, "second read must hit per-db WeakMap cache");
});

test("lbBuildAccountDeletionUpdates targets dailyLeaderboard and matchHistory without root scans", async () => {
  const h = harness();
  const today = new Date(h.now).toISOString().slice(0, 10);
  h.seed("users/alice", {
    displayName: "Alice",
    normalizedName: "alice",
    matchHistory: {m1: {opponentUid: "bob", opponentName: "Bob"}},
  });
  h.seed("users/bob/matchHistory/m1", {opponentName: "Alice"});
  h.seed(`dailyLeaderboard/${today}/alice`, {score: 42});
  h.seed("matches/m1", {player1Uid: "alice", player1Name: "Alice", player2Uid: "bob", player2Name: "Bob"});
  h.seed("rankedState/botSettlements/club_club/bot1", {player1Uid: "alice"});
  h.seed("rankedState/userBotSettlements/alice/bot1", {mode: "club_club", settledAt: h.now});
  h.seed("rankedState/attestations/club_club/m1/alice", {serverValidated: true});
  h.seed("rankedState/userAttestations/alice/club_club__m1", {mode: "club_club", matchId: "m1", at: h.now});
  const fullScans = [];
  const origRef = h.db.ref;
  h.db.ref = (p) => {
    const r = origRef(p);
    return {
      ...r,
      get: async () => {
        if ([
          "users",
          "dailyLeaderboard",
          "matches",
          "rooms",
          "gridMatches",
          "cinkoMatches",
          "fiveMatches",
          "rankedState/botSettlements",
          "rankedState/attestations",
        ].includes(p)) {
          fullScans.push(p);
        }
        return r.get();
      },
    };
  };
  const build = vm.runInContext("lbBuildAccountDeletionUpdates", h.context);
  const plan = await build(h.db, "alice");
  assert.deepEqual(fullScans, []);
  assert.equal(plan.updates[`dailyLeaderboard/${today}/alice`], null);
  assert.equal(plan.updates["users/bob/matchHistory/m1/opponentName"], "Silinmiş oyuncu");
  assert.equal(plan.updates["matches/m1"].player1Uid, null);
  assert.equal(plan.updates["matches/m1"].player1Name, "Silinmiş oyuncu");
  assert.equal(plan.updates["rankedState/botSettlements/club_club/bot1"], null);
  assert.equal(plan.updates["rankedState/userBotSettlements/alice"], null);
  assert.equal(plan.updates["rankedState/attestations/club_club/m1/alice"], null);
  assert.equal(plan.updates["rankedState/userAttestations/alice"], null);
  assert.equal(plan.leaderboardEntriesRemoved, 1);
  assert.equal(plan.sharedRecordsScrubbed, 1);
});

test("lbRunDailyRetentionCleanup runs once per 24h and removes dailyLeaderboard entries older than 30 days",
    async () => {
      const h = harness();
      const oldDate = "2020-01-01";
      const recentDate = new Date(h.now).toISOString().slice(0, 10);
      h.seed(`dailyLeaderboard/${oldDate}/alice`, {score: 10});
      h.seed(`dailyLeaderboard/${recentDate}/alice`, {score: 20});
      const cleanup = vm.runInContext("lbRunDailyRetentionCleanup", h.context);
      assert.equal(await cleanup(h.db, h.now), true);
      assert.equal(h.read(`dailyLeaderboard/${oldDate}`), null);
      assert.deepEqual(h.read(`dailyLeaderboard/${recentDate}/alice`), {score: 20});
      h.seed(`dailyLeaderboard/${oldDate}/bob`, {score: 5});
      assert.equal(await cleanup(h.db, h.now + 60 * 60 * 1000), false);
      assert.deepEqual(h.read(`dailyLeaderboard/${oldDate}/bob`), {score: 5});
      assert.equal(await cleanup(h.db, h.now + 24 * 60 * 60 * 1000 + 1), true);
      assert.equal(h.read(`dailyLeaderboard/${oldDate}`), null);
    });

test("getHomeBootstrap aggregates Arena telemetry with a single economyState read and handles guests", async () => {
  const h = harness({
    users: {alice: {displayName: "Alice", normalizedName: "alice"}},
    economyState: {alice: {balances: {coins: 120}, energy: {balance: 5, refillAt: 0}}},
  });
  let economyReads = 0;
  const origRef = h.db.ref;
  h.db.ref = (p) => {
    const r = origRef(p);
    return {
      ...r,
      get: async () => {
        if (p === "economyState/alice") economyReads += 1;
        return r.get();
      },
    };
  };
  const auth = {uid: "alice", token: {firebase: {identities: {"google.com": ["alice-google"]}}}};
  const res = await h.context.exports.getHomeBootstrap({auth, data: {}});
  assert.equal(res.ok, true);
  assert.equal(res.linked, true);
  assert.ok(res.energy && res.energy.ok === true);
  assert.ok(res.dailyStreak && res.dailyStreak.ok === true);
  assert.ok(res.missions && res.missions.ok === true);
  assert.ok(res.matchCrates && res.matchCrates.ok === true);
  assert.ok(res.metaBoosts && res.metaBoosts.ok === true);
  assert.ok(res.seasonPass && res.seasonPass.title);
  assert.equal(economyReads, 1, "getHomeBootstrap must read economyState/{uid} exactly once");

  const guestRes = await h.context.exports.getHomeBootstrap({
    auth: {uid: "guest1", token: {firebase: {identities: {}}}},
    data: {},
  });
  assert.equal(guestRes.ok, true);
  assert.equal(guestRes.linked, false);
  assert.ok(guestRes.energy && guestRes.energy.ok === true);
  assert.equal(guestRes.dailyStreak, null);
  assert.equal(guestRes.missions, null);
  assert.equal(guestRes.matchCrates, null);
  assert.equal(guestRes.metaBoosts, null);
  assert.equal(guestRes.seasonPass, null);
});

test("Round 3 TTL cleanup prunes signals/legacy(7d, cap 200), daily private(14d) and daily scores(60d)",
    async () => {
      const h = harness();
      const dayShift = (delta) => new Date(h.now + delta * 86400000).toISOString().slice(0, 10);
      const today = dayShift(0);
      const day10 = dayShift(-10);
      const day20 = dayShift(-20);
      const day40 = dayShift(-40);
      const day70 = dayShift(-70);

      // 7-day pvpSignals
      h.seed("pvpSignals/club_club/old_room", {at: h.now - 8 * 86400000, status: "finished"});
      h.seed("pvpSignals/club_club/fresh_room", {at: h.now - 2 * 86400000, status: "playing"});

      // 7-day legacy matches (seed 210 old + 1 recent to assert 200-delete cap)
      for (let i = 0; i < 210; i++) {
        h.seed(`gridMatches/old_${String(i).padStart(3, "0")}`, {
          status: i % 2 === 0 ? "finished" : "abandoned",
          finishedAt: h.now - 8 * 86400000,
        });
      }
      h.seed("gridMatches/recent_001", {status: "finished", finishedAt: h.now - 2 * 86400000});
      h.seed("matches/old_legacy", {status: "finished", createdAt: h.now - 10 * 86400000});

      // 14-day daily_fixtures, dailyQuestionPrivate, dailyWordPrivate
      h.seed(`daily_fixtures/${day20}`, {matches: []});
      h.seed(`daily_fixtures/${day10}`, {matches: []});
      h.seed(`dailyQuestionPrivate/${day20}`, {id: "q_old"});
      h.seed(`dailyQuestionPrivate/${today}`, {id: "q_today"});
      h.seed(`dailyWordPrivate/daily/${day20}`, {id: "w_old"});
      h.seed(`dailyWordPrivate/daily/${day10}`, {id: "w_fresh"});
      h.seed(`dailyWordPrivate/${day20}`, {id: "w_root_old"});
      h.seed("dailyWordPrivate/weekly/2026-W01", {id: "keep_weekly"});

      // 60-day dailyLeaderboard & dailyScoreSessions (never touch weekly/global)
      h.seed(`dailyLeaderboard/${day70}/alice`, {score: 10});
      h.seed(`dailyLeaderboard/${day40}/alice`, {score: 40});
      h.seed(`dailyScoreSessions/alice/${day70}`, {startedAt: 1});
      h.seed(`dailyScoreSessions/alice/${day40}`, {startedAt: 2});
      h.seed(`dailyScoreSessions/${day70}`, {legacy: true});
      h.seed("weeklyLeaderboard/2026-W01/alice", {score: 100});
      h.seed("globalLeaderboard/alice", {elo: 1200});

      const cleanup = vm.runInContext("lbRunDailyRetentionCleanup", h.context);
      assert.equal(await cleanup(h.db, h.now), true);

      assert.equal(h.read("pvpSignals/club_club/old_room"), null);
      assert.ok(h.read("pvpSignals/club_club/fresh_room"));

      const remainingGrid = Object.keys(h.read("gridMatches") || {});
      assert.equal(h.read("matches/old_legacy"), null, "matches precedes gridMatches in shared collections");
      assert.equal(remainingGrid.length, 12, "11 remaining old + 1 recent after 1 matches + 199 gridMatches = 200 cap");
      assert.ok(h.read("gridMatches/recent_001"));

      assert.equal(h.read(`daily_fixtures/${day20}`), null);
      assert.ok(h.read(`daily_fixtures/${day10}`));
      assert.equal(h.read(`dailyQuestionPrivate/${day20}`), null);
      assert.ok(h.read(`dailyQuestionPrivate/${today}`));
      assert.equal(h.read(`dailyWordPrivate/daily/${day20}`), null);
      assert.ok(h.read(`dailyWordPrivate/daily/${day10}`));
      assert.equal(h.read(`dailyWordPrivate/${day20}`), null);
      assert.ok(h.read("dailyWordPrivate/weekly/2026-W01"));

      assert.equal(h.read(`dailyLeaderboard/${day70}`), null);
      assert.ok(h.read(`dailyLeaderboard/${day40}/alice`));
      assert.equal(h.read(`dailyScoreSessions/alice/${day70}`), null);
      assert.ok(h.read(`dailyScoreSessions/alice/${day40}`));
      assert.equal(h.read(`dailyScoreSessions/${day70}`), null);
      assert.ok(h.read("weeklyLeaderboard/2026-W01/alice"));
      assert.ok(h.read("globalLeaderboard/alice"));
    });
