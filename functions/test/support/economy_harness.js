"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const configModule = require("../../economy_config");
const clone = (v) => v == null ? null : JSON.parse(JSON.stringify(v));
const auth = {uid: "alice", token: {firebase: {identities: {"google.com": ["alice-google"]}}}};

// Runs the actual index.js exports. Only Firebase transport and the clock are
// substituted. Transactions serialize conflicting calls and retry a cold null
// callback against server data; projections remain separate writes.
function harness(initial = {}, {omitEmptyObjects = false} = {}) {
  // Opt-in RTDB persistence semantics: empty maps/null children are not stored.
  function stored(value) {
    if (!omitEmptyObjects || value == null || typeof value !== "object") return clone(value);
    const entries = Object.entries(value).map(([key, child]) => [key, stored(child)])
        .filter(([, child]) => child != null);
    return entries.length ? Object.assign(Array.isArray(value) ? [] : {}, Object.fromEntries(entries)) : null;
  }
  const tree = stored(initial) || {};
  let time = Date.parse("2026-09-20T10:00:00Z");
  let remote = clone(configModule.defaults);
  let prices = null; // linkball_prices_v1; null = the parameter's default value
  let remoteFlags = {};
  let remoteTemplateCalls = 0;
  let queue = Promise.resolve();
  let failPath = null;
  const linkedUsers = {};
  const snap = (value) => ({val: () => stored(value), exists: () => stored(value) != null});
  function get(key = "") {
    return key.split("/").filter(Boolean).reduce((v, p) => v && v[p], tree) ?? null;
  }
  function set(key, value) {
    const parts = key.split("/").filter(Boolean);
    let node = tree;
    for (const p of parts.slice(0, -1)) node = node[p] ||= {};
    const persisted = stored(value);
    if (persisted == null) delete node[parts.at(-1)];
    else node[parts.at(-1)] = persisted;
  }
  function maybeFail(key) {
    if (key === failPath) {
      failPath = null;
      throw new Error("Simulated interrupted write: " + key);
    }
  }
  let pushed = 0;
  const db = {ref: (key = "") => ({
    key: key.split("/").filter(Boolean).at(-1) || null,
    // RTDB push(): a new child with a unique, time-ordered key.
    push: () => db.ref(key + "/-push" + String(++pushed).padStart(8, "0")),
    get: async () => snap(get(key)),
    set: async (v) => {
      maybeFail(key);
      set(key, v);
    },
    update: async (entries) => {
      maybeFail(key);
      for (const [p, v] of Object.entries(entries)) set(key ? key + "/" + p : p, v);
    },
    transaction: (update) => {
      const pending = queue.then(() => {
        maybeFail(key);
        const cold = update(null);
        if (cold === undefined) return {committed: false, snapshot: snap(null)};
        const next = update(clone(get(key)));
        if (next === undefined) return {committed: false, snapshot: snap(get(key))};
        set(key, next);
        return {committed: true, snapshot: snap(get(key))};
      });
      queue = pending.catch(() => {});
      return pending;
    },
    orderByKey: () => {
      let after = null;
      let before = null;
      let limit = Infinity;
      const query = {
        startAfter: (k) => {
          after = k;
          return query;
        },
        endBefore: (k) => {
          before = k;
          return query;
        },
        limitToFirst: (n) => {
          limit = n;
          return query;
        },
        get: async () => {
          const val = get(key);
          if (!val || typeof val !== "object") return snap(null);
          const rows = Object.entries(val).sort(([a], [b]) => a.localeCompare(b))
              .filter(([k]) => (after == null || k > after) && (before == null || k < before))
              .slice(0, limit);
          return snap(rows.length ? Object.fromEntries(rows) : null);
        },
      };
      return query;
    },
  })};
  class Clock extends Date {
    static now() {
      return time;
    }
  }
  class HttpsError extends Error {
    constructor(code, message) {
      super(message);
      this.code = code;
    }
  }
  // Keep the options on the handler so contract tests can check them (App Check, region…).
  const registration = (opts, fn) => typeof fn === "function" ? Object.assign(fn, {options: opts}) : opts;
  const modules = {
    "firebase-functions": {setGlobalOptions: () => {}},
    "firebase-functions/v2/options": {setGlobalOptions: () => {}},
    "firebase-functions/v2/scheduler": {onSchedule: registration},
    "firebase-functions/params": {defineSecret: () => ({value: () => "unused"})},
    "firebase-functions/logger": {warn: () => {}, info: () => {}, error: () => {}},
    "firebase-functions/v2/https": {HttpsError, onCall: registration, onRequest: registration},
    "firebase-functions/v2/database": {onValueWritten: registration},
    "firebase-admin/app": {initializeApp: () => {}},
    "firebase-admin/database": {getDatabase: () => db},
    "firebase-admin/auth": {getAuth: () => ({getUser: async (uid) => ({
      providerData: linkedUsers[uid] === false ? [] : [{providerId: "google.com"}],
    }), deleteUser: async (uid) => {
      linkedUsers[uid] = false;
    }})},
    "firebase-admin/remote-config": {getRemoteConfig: () => ({getServerTemplate: async ({defaultConfig} = {}) => {
      remoteTemplateCalls++;
      return {
        evaluate: () => ({getString: (key) => {
          if (Object.prototype.hasOwnProperty.call(remoteFlags, key)) return String(remoteFlags[key]);
          if (key === "linkball_prices_v1") return prices ? JSON.stringify(prices) : defaultConfig[key];
          if (key === "linkball_economy_v1") return JSON.stringify(remote);
          return defaultConfig?.[key] ?? "";
        }}),
      };
    }})},
    "./economy_config": {...configModule,
      createProvider: (opts) => configModule.createProvider({...opts, now: () => time})},
    "google-auth-library": {GoogleAuth: class {}},
  };
  const context = vm.createContext({
    exports: {}, Date: Clock, Intl, Buffer, console,
    require: (name) => modules[name] || require(name.startsWith(".") ? "../../" + name.slice(2) : name),
  });
  vm.runInContext(fs.readFileSync(path.join(__dirname, "../../index.js"), "utf8"), context);
  return {
    call: (name, data = {}, identity = auth) => context.exports[name]({auth: identity, data}),
    read: (key) => clone(get(key)),
    seed: set,
    db, context,
    failNext: (key) => failPath = key,
    setLinked: (uid, value) => linkedUsers[uid] = value,
    setTime: (v) => time = typeof v === "string" ? Date.parse(v) : v,
    get now() {
      return time;
    },
    setConfig: (edit) => {
      remote = clone(configModule.defaults);
      edit(remote);
      time += 1200001;
    },
    setRemoteFlag: (k, v) => remoteFlags[k] = v,
    remoteConfigCalls: () => remoteTemplateCalls,
    setPrices: (edit) => {
      prices = clone(require("../../config/linkball_prices.defaults.json"));
      edit(prices);
      time += 1200001;
    },
  };
}
module.exports = {harness, clone};
