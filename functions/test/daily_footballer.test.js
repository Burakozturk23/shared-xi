"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {catalog, clues} = require("../daily_footballer");
const {COUNTRIES_TR, countryTr} = require("../countries_tr");

test("daily footballer clues return Turkish country names for every catalog player", () => {
  const target = catalog.players[0];
  for (const player of catalog.players) {
    assert.ok(COUNTRIES_TR[player.country], `Missing Turkish translation for ${player.country}`);
    const row = clues(target, player, "2026-12-28").find((c) => c.label === "Ülke");
    assert.equal(row.value, countryTr(player.country));
    assert.equal(row.match, target.country === player.country ? "same" : "different");
  }
  assert.equal(countryTr("Ivory Coast"), "Fildişi Sahili");
  assert.equal(countryTr("Germany"), "Almanya");
  assert.equal(countryTr("Brazil"), "Brezilya");
  assert.equal(countryTr("Spain"), "İspanya");
});

test("Turkish player names use Turkish diacritics while keeping ASCII aliases", () => {
  const expected = {
    "espn:211923": ["İrfan Can Kahveci", "Irfan Can Kahveci"],
    "espn:305629": ["İsmail Yüksek", "Ismail Yüksek"],
    "espn:170785": ["Hakan Çalhanoğlu", "Hakan Çalhanoglu"],
    "espn:322538": ["Barış Alper Yılmaz", "Baris Alper Yilmaz"],
    "espn:222922": ["Uğurcan Çakır", "Ugurcan Çakir"],
    "espn:306789": ["Kerem Aktürkoğlu", "Kerem Aktürkoglu"],
    "espn:366509": ["Kenan Yıldız", "Kenan Yildiz"],
  };
  for (const [id, [name, ascii]] of Object.entries(expected)) {
    const p = catalog.players.find((x) => x.id === id);
    assert.ok(p, id);
    assert.equal(p.name, name);
    assert.ok(p.aliases.includes(ascii), `${id} missing ASCII alias ${ascii}`);
  }
});
