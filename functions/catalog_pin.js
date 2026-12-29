"use strict";
const crypto = require("node:crypto");
const zlib = require("node:zlib");

// Per-container cache scoped by db instance so test harnesses stay isolated.
const pinnedByDb = new WeakMap();
const decodedByDb = new WeakMap();
const compressedCache = new Map();

function dbSet(map, db) {
  let set = map.get(db);
  if (!set) {
    set = new Set();
    map.set(db, set);
  }
  return set;
}

function dbMap(map, db) {
  let inner = map.get(db);
  if (!inner) {
    inner = new Map();
    map.set(db, inner);
  }
  return inner;
}

async function pinCatalog(db, path, value, marker = "version") {
  const seen = dbSet(pinnedByDb, db);
  if (seen.has(path)) return;
  if ((await db.ref(`${path}/${marker}`).get()).val() != null) {
    seen.add(path);
    return;
  }
  const payload = typeof value === "function" ? value() : value;
  await db.ref(path).transaction((raw) => raw || payload);
  seen.add(path);
}

function compressedEnvelope(cacheKey, catalogObj, version, now = Date.now()) {
  let cached = compressedCache.get(cacheKey);
  if (!cached || cached.version !== version) {
    const body = JSON.stringify(catalogObj);
    const hash = crypto.createHash("sha256").update(body).digest("hex");
    const gzip = zlib.gzipSync(body).toString("base64");
    cached = {version, hash, encoding: "gzip+base64", gzip, pinnedAt: now};
    compressedCache.set(cacheKey, cached);
  }
  return cached;
}

async function pinCompressedCatalog(db, path, catalogObj, version = catalogObj?.version, now = Date.now()) {
  const seen = dbSet(pinnedByDb, db);
  if (seen.has(path)) return;
  const existing = (await db.ref(`${path}/hash`).get()).val();
  if (existing != null) {
    seen.add(path);
    return;
  }
  const existingVersion = (await db.ref(`${path}/version`).get()).val();
  if (existingVersion != null) {
    seen.add(path);
    return;
  }
  const envelope = compressedEnvelope(path, catalogObj, version, now);
  await db.ref(path).transaction((raw) => raw || envelope);
  seen.add(path);
}

async function readPinnedCatalog(db, path) {
  const cache = dbMap(decodedByDb, db);
  if (cache.has(path)) return cache.get(path);
  const raw = (await db.ref(path).get()).val();
  if (!raw) return null;
  let decoded = raw;
  if (raw.encoding === "gzip+base64" && typeof raw.gzip === "string") {
    const text = zlib.gunzipSync(Buffer.from(raw.gzip, "base64")).toString("utf8");
    const digest = crypto.createHash("sha256").update(text).digest("hex");
    if (raw.hash && digest !== raw.hash) {
      throw new Error("Pinned catalog integrity mismatch: " + path);
    }
    decoded = JSON.parse(text);
  }
  cache.set(path, decoded);
  return decoded;
}

module.exports = {pinCatalog, pinCompressedCatalog, readPinnedCatalog};
