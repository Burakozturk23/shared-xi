"use strict";

function mapDiff(before, after) {
  const prev = before && typeof before === "object" ? before : {};
  const next = after && typeof after === "object" ? after : {};
  const changed = [];
  for (const [key, value] of Object.entries(next)) {
    if (!Object.prototype.hasOwnProperty.call(prev, key) ||
        JSON.stringify(prev[key]) !== JSON.stringify(value)) {
      changed.push(key);
    }
  }
  return changed;
}

function mergeIds(base, extra) {
  if (!extra || !extra.length) return base;
  const set = new Set(base);
  for (const id of extra) {
    if (typeof id === "string" && id) set.add(id);
  }
  return [...set];
}

function economySnapshot(state) {
  if (!state || typeof state !== "object") return {claims: {}, purchases: {}, inventory: {}};
  return {
    claims: state.claims ? structuredClone(state.claims) : {},
    purchases: state.purchases ? structuredClone(state.purchases) : {},
    inventory: state.inventory ? structuredClone(state.inventory) : {},
  };
}

function economyDiff(before, after, extra = {}) {
  const claimIds = mergeIds(mapDiff(before?.claims, after?.claims), extra.claimIds);
  const purchaseIds = mergeIds(mapDiff(before?.purchases, after?.purchases), extra.purchaseIds);
  const itemIds = mergeIds(mapDiff(before?.inventory, after?.inventory), extra.itemIds);
  if (!claimIds.length && !purchaseIds.length && !itemIds.length) {
    return {walletOnly: true, claimIds: [], purchaseIds: [], itemIds: []};
  }
  return {claimIds, purchaseIds, itemIds};
}

module.exports = {economySnapshot, economyDiff};
