"use strict";
const P = require("./pvp_engine");

// Shared player search ranking & Turkish/English country localization helpers
// for the seven server-supported Botla Oyna modes.
const tokenize = (s) => String(s || "").split(/[\s\-/]+/).map(P.norm).filter(Boolean);

const searchIndexCache = new WeakMap();

function buildPlayerSearchIndex(players) {
  return Object.values(players)
      .sort((a, b) => (a.rank - b.rank) || a.id.localeCompare(b.id))
      .map((p) => {
        const raw = [p.name, ...(p.aliases || [])];
        const normNames = [...new Set(raw.map(P.norm).filter(Boolean))];
        const seen = new Set();
        const tokenLists = [];
        for (const s of raw) {
          const tl = tokenize(s);
          const key = tl.join(" ");
          if (tl.length && !seen.has(key)) {
            seen.add(key);
            tokenLists.push(tl);
          }
        }
        return {id: p.id, name: p.name, rank: p.rank, normNames, tokenLists};
      });
}

function getPlayerSearchIndex(players) {
  let cached = searchIndexCache.get(players);
  if (!cached) {
    cached = buildPlayerSearchIndex(players);
    searchIndexCache.set(players, cached);
  }
  return cached;
}

function searchPlayers(index, query, used = {}, limit = 20) {
  const nq = P.norm(query);
  if (nq.length < 2) return [];
  const qt = tokenize(query);
  const single = qt.length <= 1;
  const q0 = single ? (qt[0] || nq) : null;
  const exact = [];
  const tokenExact = [];
  const tokenPrefix = [];
  const substring = [];

  for (const p of index) {
    if (used && used[p.id]) continue;
    if (single) {
      if (!p.normNames.some((n) => n.includes(nq))) continue;
    } else if (!p.normNames.some((n) => qt.every((t) => n.includes(t)))) {
      continue;
    }

    if (exact.length < limit && p.normNames.includes(nq)) {
      exact.push(p);
      if (exact.length >= limit) break;
      continue;
    }
    if (exact.length + tokenExact.length < limit) {
      const hit = single
        ? p.tokenLists.some((tl) => tl.includes(q0))
        : p.tokenLists.some((tl) => qt.every((t) => tl.includes(t)));
      if (hit) {
        tokenExact.push(p);
        continue;
      }
    }
    if (exact.length + tokenExact.length + tokenPrefix.length < limit) {
      const hit = single
        ? p.tokenLists.some((tl) => tl.some((w) => w.startsWith(q0)))
        : p.tokenLists.some((tl) => qt.every((t) => tl.some((w) => w.startsWith(t))));
      if (hit) {
        tokenPrefix.push(p);
        continue;
      }
    }
    if (exact.length + tokenExact.length + tokenPrefix.length + substring.length < limit) {
      if (p.normNames.some((n) => n.includes(nq))) substring.push(p);
    }
  }
  return [...exact, ...tokenExact, ...tokenPrefix, ...substring]
      .slice(0, limit)
      .map((p) => ({id: p.id, name: p.name}));
}

const EN_COUNTRY_TO_TR = {
  "Afghanistan": "Afganistan",
  "Albania": "Arnavutluk",
  "Algeria": "Cezayir",
  "Argentina": "Arjantin",
  "Armenia": "Ermenistan",
  "Australia": "Avustralya",
  "Austria": "Avusturya",
  "Azerbaijan": "Azerbaycan",
  "Bahrain": "Bahreyn",
  "Bangladesh": "Bangladeş",
  "Belarus": "Belarus",
  "Belgium": "Belçika",
  "Bolivia": "Bolivya",
  "Bosnia and Herzegovina": "Bosna Hersek",
  "Brazil": "Brezilya",
  "Bulgaria": "Bulgaristan",
  "Cameroon": "Kamerun",
  "Canada": "Kanada",
  "Cape Verde": "Yeşil Burun Adaları",
  "Cape Verde Islands": "Yeşil Burun Adaları",
  "Central African Republic": "Orta Afrika Cumhuriyeti",
  "Chad": "Çad",
  "Chile": "Şili",
  "China": "Çin",
  "Colombia": "Kolombiya",
  "Comoros": "Komorlar",
  "Congo": "Kongo",
  "Costa Rica": "Kosta Rika",
  "Croatia": "Hırvatistan",
  "Cuba": "Küba",
  "Cyprus": "Kıbrıs",
  "Czech Republic": "Çekya",
  "Côte d'Ivoire": "Fildişi Sahili",
  "DR Congo": "Demokratik Kongo Cumhuriyeti",
  "Denmark": "Danimarka",
  "Dominican Republic": "Dominik Cumhuriyeti",
  "Ecuador": "Ekvador",
  "Egypt": "Mısır",
  "England": "İngiltere",
  "Equatorial Guinea": "Ekvator Ginesi",
  "Eritrea": "Eritre",
  "Estonia": "Estonya",
  "Ethiopia": "Etiyopya",
  "Faroe Islands": "Faroe Adaları",
  "Finland": "Finlandiya",
  "France": "Fransa",
  "French Guiana": "Fransız Guyanası",
  "Gambia": "Gambiya",
  "Georgia": "Gürcistan",
  "Germany": "Almanya",
  "Ghana": "Gana",
  "Gibraltar": "Cebelitarık",
  "Greece": "Yunanistan",
  "Greenland": "Grönland",
  "Guinea": "Gine",
  "Guinea-Bissau": "Gine-Bissau",
  "Hungary": "Macaristan",
  "Iceland": "İzlanda",
  "India": "Hindistan",
  "Indonesia": "Endonezya",
  "Iran": "İran",
  "Iraq": "Irak",
  "Ireland": "İrlanda",
  "Israel": "İsrail",
  "Italy": "İtalya",
  "Jamaica": "Jamaika",
  "Japan": "Japonya",
  "Jordan": "Ürdün",
  "Kazakhstan": "Kazakistan",
  "Korea": "Güney Kore",
  "Korea, North": "Kuzey Kore",
  "Kosovo": "Kosova",
  "Kyrgyzstan": "Kırgızistan",
  "Latvia": "Letonya",
  "Lebanon": "Lübnan",
  "Liberia": "Liberya",
  "Liechtenstein": "Lihtenştayn",
  "Lithuania": "Litvanya",
  "Luxembourg": "Lüksemburg",
  "Madagascar": "Madagaskar",
  "Malawi": "Malavi",
  "Malaysia": "Malezya",
  "Mauritania": "Moritanya",
  "Mexico": "Meksika",
  "Montenegro": "Karadağ",
  "Morocco": "Fas",
  "Mozambique": "Mozambik",
  "Namibia": "Namibya",
  "Netherlands": "Hollanda",
  "Neukaledonien": "Yeni Kaledonya",
  "New Caledonia": "Yeni Kaledonya",
  "New Zealand": "Yeni Zelanda",
  "Nicaragua": "Nikaragua",
  "Niger": "Nijer",
  "Nigeria": "Nijerya",
  "North Macedonia": "Kuzey Makedonya",
  "Northern Ireland": "Kuzey İrlanda",
  "Norway": "Norveç",
  "Oman": "Umman",
  "Palestine": "Filistin",
  "Philippines": "Filipinler",
  "Poland": "Polonya",
  "Portugal": "Portekiz",
  "Puerto Rico": "Porto Riko",
  "Qatar": "Katar",
  "Republic of Ireland": "İrlanda",
  "Romania": "Romanya",
  "Russia": "Rusya",
  "Rwanda": "Ruanda",
  "Saudi Arabia": "Suudi Arabistan",
  "Scotland": "İskoçya",
  "Serbia": "Sırbistan",
  "Seychelles": "Seyşeller",
  "Slovakia": "Slovakya",
  "Slovenia": "Slovenya",
  "Somalia": "Somali",
  "South Africa": "Güney Afrika",
  "South Korea": "Güney Kore",
  "Southern Sudan": "Güney Sudan",
  "Spain": "İspanya",
  "Suriname": "Surinam",
  "Sweden": "İsveç",
  "Switzerland": "İsviçre",
  "Syria": "Suriye",
  "Tanzania": "Tanzanya",
  "Thailand": "Tayland",
  "The Gambia": "Gambiya",
  "Trinidad and Tobago": "Trinidad ve Tobago",
  "Tunisia": "Tunus",
  "Turkey": "Türkiye",
  "Turkmenistan": "Türkmenistan",
  "USA": "ABD",
  "Ukraine": "Ukrayna",
  "United Arab Emirates": "Birleşik Arap Emirlikleri",
  "United Kingdom": "Birleşik Krallık",
  "Uzbekistan": "Özbekistan",
  "Wales": "Galler",
  "Zambia": "Zambiya",
  "Zimbabwe": "Zimbabve",
};

const PRIMARY_EN_OVERRIDES = {
  "İrlanda": "Ireland",
  "Güney Kore": "South Korea",
  "Gambiya": "Gambia",
  "Yeşil Burun Adaları": "Cape Verde",
  "Yeni Kaledonya": "New Caledonia",
};

const EXTRA_TR_ALIASES = {
  "Çek Cumhuriyeti": "Czech Republic",
  "Bosna-Hersek": "Bosnia and Herzegovina",
  "Amerika": "USA",
  "Amerika Birleşik Devletleri": "USA",
  "Fildişi": "Côte d'Ivoire",
  "Makedonya": "North Macedonia",
  "BAE": "United Arab Emirates",
  "Demokratik Kongo": "DR Congo",
  "Kongo DC": "DR Congo",
  "Beyaz Rusya": "Belarus",
  "Yeşil Burun": "Cape Verde",
  "İrlanda Cumhuriyeti": "Ireland",
  "Büyük Britanya": "United Kingdom",
  "Kıbrıs Rum Kesimi": "Cyprus",
};

const TR_COUNTRY_TO_EN = {};
for (const [en, tr] of Object.entries(EN_COUNTRY_TO_TR)) {
  if (!TR_COUNTRY_TO_EN[tr]) TR_COUNTRY_TO_EN[tr] = PRIMARY_EN_OVERRIDES[tr] || en;
}
Object.assign(TR_COUNTRY_TO_EN, EXTRA_TR_ALIASES);

const BASE_KEY_ALIASES = {
  turkiye: "turkey",
  czechia: "czechrepublic",
  unitedstates: "usa",
  unitedstatesofamerica: "usa",
  korearepublic: "southkorea",
  koreasouth: "southkorea",
  korea: "southkorea",
  ivorycoast: "cotedivoire",
  bosniaherzegovina: "bosniaandherzegovina",
  holland: "netherlands",
  thenetherlands: "netherlands",
  republicofireland: "ireland",
  thegambia: "gambia",
  capeverdeislands: "capeverde",
  neukaledonien: "newcaledonia",
  macedonia: "northmacedonia",
};

const NORM_EN_TO_TR = {};
for (const [en, tr] of Object.entries(EN_COUNTRY_TO_TR)) {
  NORM_EN_TO_TR[P.norm(en)] = tr;
  NORM_EN_TO_TR[P.norm(tr)] = tr;
}
for (const [alias, target] of Object.entries(BASE_KEY_ALIASES)) {
  if (!NORM_EN_TO_TR[alias] && NORM_EN_TO_TR[target]) {
    NORM_EN_TO_TR[alias] = NORM_EN_TO_TR[target];
  }
}

const CANONICAL_KEY_ALIASES = {...BASE_KEY_ALIASES};
const canonicalBase = (raw) => {
  const k = P.norm(String(raw || "").replace(/^country:/i, ""));
  return BASE_KEY_ALIASES[k] || k;
};
for (const [tr, en] of Object.entries(TR_COUNTRY_TO_EN)) {
  CANONICAL_KEY_ALIASES[P.norm(tr)] = canonicalBase(en);
}

function countryKey(value) {
  const raw = String(value || "").replace(/^country:/i, "");
  const k = P.norm(raw);
  return CANONICAL_KEY_ALIASES[k] || k;
}

const SEARCH_TERMS_BY_KEY = {};
const addSearchTerm = (key, value) => {
  const n = P.norm(value);
  if (!n) return;
  SEARCH_TERMS_BY_KEY[key] ||= new Set();
  SEARCH_TERMS_BY_KEY[key].add(n);
};
for (const [en, tr] of Object.entries(EN_COUNTRY_TO_TR)) {
  const key = canonicalBase(en);
  addSearchTerm(key, en);
  addSearchTerm(key, tr);
}
for (const [tr, en] of Object.entries(TR_COUNTRY_TO_EN)) {
  addSearchTerm(canonicalBase(en), tr);
}
for (const [alias, target] of Object.entries(BASE_KEY_ALIASES)) {
  addSearchTerm(target, alias);
}

function countryTr(name) {
  if (!name) return "";
  return NORM_EN_TO_TR[P.norm(name)] || String(name);
}

function countryListTr(countries) {
  return (countries || []).map(countryTr).join(" / ");
}

function countrySearchTerms(rawKeyOrLabel) {
  const key = countryKey(rawKeyOrLabel);
  const terms = SEARCH_TERMS_BY_KEY[key];
  return terms ? [...terms] : [P.norm(rawKeyOrLabel)].filter(Boolean);
}

function localizeCriteria(criteria) {
  const out = {};
  for (const [id, k] of Object.entries(criteria || {})) {
    out[id] = k && k.type === "country" ? {...k, label: countryTr(k.label)} : k;
  }
  return out;
}

module.exports = {
  tokenize,
  buildPlayerSearchIndex,
  getPlayerSearchIndex,
  searchPlayers,
  EN_COUNTRY_TO_TR,
  TR_COUNTRY_TO_EN,
  countryTr,
  countryListTr,
  countryKey,
  countrySearchTerms,
  localizeCriteria,
};
