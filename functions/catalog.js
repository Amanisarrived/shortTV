// ShortTV catalogue: movies/categories Firestore mein, wahi JSON jo purana
// backend deta tha (/movies, /categories), aur roz YouTube se nayi videos
// apne aap jodne wala job.
const { onRequest } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const logger = require("firebase-functions/logger");
const { getFirestore } = require("firebase-admin/firestore");
const { GoogleAuth } = require("google-auth-library");

// ───────────────────────── Config ─────────────────────────

// Project shared hai — sab kuch shorttv_ prefix ke saath
const MOVIES = "shorttv_movies";
const CATS = "shorttv_categories";
const STATE = "shorttv_catalog/state";
const SNAP_MOVIES = "shorttv_catalog/snap_movies";
const SNAP_CATS = "shorttv_catalog/snap_categories";

// Purana backend — sirf pehli baar ka import yahan se hota hai
const LEGACY_URL = "https://cricket.kritishmovie.xyz/api";

const CACHE_MS = 60 * 1000;
// JSON ka format/order badle toh yeh badhao — purana stored snapshot khud dobara banega
const SNAP_VERSION = 2;
const LOCK_MS = 8 * 60 * 1000;
const TRENDING_COUNT = 6;
// Ek run mein itne se zyada "dead" nikle toh kuch gadbad hai — kuch mat hatao
const MAX_DEAD_SHARE = 0.35;

const isShortsCategory = (c) => /^\s*shorts?\s*$/i.test(c.name || "");

// Trailer / gaane / reaction — movie nahi hain
const JUNK_TITLE = /\btrailer\b|\bteaser\b|\bpromo\b|\bsongs?\b|lyrical|jukebox|\breaction\b|\breview\b|behind the scenes|\bbts\b|\bmaking of\b/i;

// Har category ka default "recipe". Firestore ke category doc ke `auto`
// field mein copy hota hai — wahan badlo toh agla run wahi use karega.
const BASE_RECIPE = {
  enabled: false,
  channels: [], // YouTube handles — inke naye uploads
  queries: [], // search phrases — har run mein ek (baari baari)
  duration: "medium", // search filter: short (<4m) | medium (4–20m) | long (>20m) | any
  minSec: 240,
  maxSec: 3 * 3600,
  perRun: 2, // ek run mein max itni nayi videos
  maxItems: 120, // category mein max; purani auto videos hat jaati hain
  lang: "hi", // search language hint; "" = koi nahi
  rank: "views", // views | new
  minViews: 2000, // sirf search se mili videos pe
  recentDays: 60, // search: itne din ke andar upload hui
  titleMust: "", // regex — title mein hona zaroori
  // searchMust: [regex, …] — search se mili video ke title mein SAB hone chahiye
  // (views ke hisaab se search viral vlogs bhi le aata hai). Channel ki videos pe nahi.
};

const searchRules = (recipe) => (recipe.searchMust || []).map((r) => new RegExp(r, "i"));

const RECIPES = {
  46: {
    // Horror Short Movies
    enabled: true,
    channels: ["@KahaanikaarFilms"],
    queries: ["hindi horror short film", "horror short film award winning", "डरावनी शॉर्ट फिल्म"],
    searchMust: ["short\\s*film|short\\s*movie|शॉर्ट", "horror|haunted|ghost|डरावनी|भूत"],
    minSec: 300,
    maxSec: 2400,
  },
  47: {
    // Romance
    enabled: true,
    channels: ["@pocketfilms", "@shortedindia", "@crankypandas"],
    queries: ["hindi romantic short film", "love story short film hindi"],
    searchMust: ["short\\s*film|short\\s*movie|शॉर्ट|web\\s*series", "love|romantic|romance|ishq|pyaar|प्यार"],
    // Bold cheezein 18+ category mein jaati hain, yahan nahi
    titleBlock: "bhabhi|🥵|💦|\\bbed\\b|\\bhot\\b|\\bbold\\b|18\\s*\\+|masti",
    minSec: 300,
    maxSec: 2400,
  },
  48: {
    // 18+
    enabled: true,
    channels: ["@TheShortKuts", "@BeSafeBySIT", "@UltraMovieWorld"],
    queries: ["bold hindi short film", "hindi web series full episode", "relationship drama short film hindi"],
    searchMust: ["short\\s*film|short\\s*movie|शॉर्ट|web\\s*series"],
    minSec: 300,
    maxSec: 3600,
    duration: "any",
  },
  49: {
    // Sci-Fi
    enabled: true,
    channels: ["@watchdust"],
    queries: ["sci-fi short film", "science fiction short film"],
    searchMust: ["short\\s*film|short\\s*movie|शॉर्ट", "sci-?fi|science fiction|dystopi|alien|robot|space|future"],
    lang: "",
    minSec: 300,
    maxSec: 2400,
  },
  50: {
    // Thriller
    enabled: true,
    channels: ["@TheShortKuts", "@harno0r"],
    queries: ["hindi thriller short film", "suspense short film hindi"],
    searchMust: ["short\\s*film|short\\s*movie|शॉर्ट", "thriller|suspense|mystery|crime"],
    minSec: 300,
    maxSec: 2400,
  },
  51: {
    // BollyWood — poori movies: sirf official channels, search nahi
    enabled: true,
    channels: [
      "@GoldminesBollywood", "@ErosUniverseCineplex", "@saregamamovies", "@Venus_Movies",
      "@shemaroomovies", "@GrandMasterMoviesOfficial", "@RevereRecords",
    ],
    minSec: 80 * 60,
    maxSec: 4 * 3600,
    rank: "new",
  },
  52: {
    // South HIts — poori movies: sirf official channels
    enabled: true,
    channels: [
      "@GoldminesTelefilms", "@GoldminesCineplex", "@rkddigital",
      "@shemaroosouthhindidubbed", "@DRJRecordsaction", "@CineMahalMotionPictures",
    ],
    minSec: 80 * 60,
    maxSec: 4 * 3600,
    rank: "new",
  },
  54: {
    // Cricket — official highlights
    enabled: true,
    channels: ["@officialenglandcricket", "@FanCode", "@AsianCricketCouncilTV"],
    titleMust: "highlights",
    minSec: 120,
    maxSec: 1800,
    rank: "new",
    maxItems: 40,
  },
  55: {
    // Anime Action
    enabled: true,
    channels: ["@MuseIndiaChannel"],
    queries: ["anime hindi dubbed full episode", "anime hindi dub action"],
    searchMust: ["anime|donghua|एनीमे", "hindi|हिंदी"],
    duration: "any",
    minSec: 600,
    maxSec: 3 * 3600,
  },
  56: {
    // Shorts
    enabled: true,
    queries: [
      "#shorts hindi movie scene", "#shorts love story hindi", "#shorts funny hindi",
      "#shorts horror story hindi", "#shorts south movie scene hindi",
    ],
    duration: "short",
    minSec: 8,
    maxSec: 90,
    perRun: 8,
    maxItems: 250,
    minViews: 20000,
    recentDays: 30,
  },
};

const recipeFor = (cat) => ({ ...BASE_RECIPE, ...(RECIPES[cat.id] || {}), ...(cat.auto || {}) });

// ───────────────────────── Helpers ─────────────────────────

function videoId(url) {
  const m = String(url || "").match(
    /(?:youtu\.be\/|[?&]v=|\/shorts\/|\/embed\/|\/live\/)([A-Za-z0-9_-]{11})/
  );
  return m ? m[1] : "";
}

async function getJson(url, timeoutMs = 30000) {
  const res = await fetch(url, {
    headers: { Accept: "application/json" },
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!res.ok) throw new Error(`GET ${url} failed: ${res.status}`);
  return res.json();
}

const chunk = (arr, n) => {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
};

/** "PT1H2M3S" → seconds */
function isoSeconds(iso) {
  const m = String(iso || "").match(/^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/);
  if (!m) return 0;
  return (+m[1] || 0) * 86400 + (+m[2] || 0) * 3600 + (+m[3] || 0) * 60 + (+m[4] || 0);
}

const titleKey = (name) =>
  String(name || "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "").slice(0, 40);

// ───────────────────────── YouTube Data API ─────────────────────────

let auth;
let units = 0; // is run mein kharch hua quota

// YOUTUBE_API_KEY (functions/.env) ho toh wahi, warna function ka apna
// service account. Dono ke liye project mein "YouTube Data API v3" on hona chahiye.
async function yt(path, params, cost) {
  const url = new URL(`https://www.googleapis.com/youtube/v3/${path}`);
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== null && v !== "") url.searchParams.set(k, String(v));
  }
  const headers = { Accept: "application/json" };
  if (process.env.YOUTUBE_API_KEY) {
    url.searchParams.set("key", process.env.YOUTUBE_API_KEY);
  } else {
    auth = auth || new GoogleAuth({ scopes: ["https://www.googleapis.com/auth/youtube.readonly"] });
    headers.Authorization = `Bearer ${await auth.getAccessToken()}`;
  }
  const res = await fetch(url, { headers, signal: AbortSignal.timeout(20000) });
  const body = await res.json().catch(() => ({}));
  units += cost;
  if (!res.ok) {
    const err = (body.error && body.error.errors && body.error.errors[0]) || {};
    const e = new Error(`YouTube ${path}: ${(body.error && body.error.message) || res.status}`);
    e.status = res.status;
    e.reason = err.reason || "";
    // Quota / API band / permission — poora run rok do, har category pe wahi hoga
    e.fatal = res.status === 401 || (res.status === 403 && e.reason !== "playlistItemsNotAccessible") ||
      res.status === 429;
    throw e;
  }
  return body;
}

async function resolveChannel(handle, known) {
  if (known[handle]) return known[handle];
  const res = await yt("channels", { part: "id", forHandle: handle }, 1);
  const id = res.items && res.items[0] && res.items[0].id;
  if (id) known[handle] = id;
  return id || null;
}

async function channelUploads(channelId) {
  // "UC…" channel ka uploads playlist "UU…" hota hai
  const res = await yt(
    "playlistItems",
    { part: "contentDetails", playlistId: "UU" + channelId.slice(2), maxResults: 50 },
    1
  );
  return (res.items || []).map((i) => i.contentDetails && i.contentDetails.videoId).filter(Boolean);
}

async function search(q, recipe) {
  const res = await yt(
    "search",
    {
      part: "id",
      type: "video",
      q,
      maxResults: 30,
      order: "viewCount",
      publishedAfter: new Date(Date.now() - recipe.recentDays * 86400000).toISOString(),
      regionCode: "IN",
      relevanceLanguage: recipe.lang,
      videoEmbeddable: "true",
      videoDuration: recipe.duration === "any" ? "" : recipe.duration,
    },
    100
  );
  return (res.items || []).map((i) => i.id && i.id.videoId).filter(Boolean);
}

/** id → video details. Jo YouTube pe nahi mili (delete/private) wo map mein nahi. */
async function videoDetails(ids) {
  const out = new Map();
  for (const part of chunk([...new Set(ids)], 50)) {
    const res = await yt(
      "videos",
      { part: "snippet,contentDetails,status,statistics", id: part.join(","), maxResults: 50 },
      1
    );
    for (const v of res.items || []) out.set(v.id, v);
  }
  return out;
}

/** App ke andar (India mein) chal sakti hai? */
function playable(v) {
  const s = v.status || {};
  const cd = v.contentDetails || {};
  if (s.privacyStatus !== "public" || s.embeddable !== true) return false;
  if (s.uploadStatus && s.uploadStatus !== "processed") return false;
  // Age-restricted videos embedded player mein nahi chalti
  if (cd.contentRating && cd.contentRating.ytRating === "ytAgeRestricted") return false;
  const rr = cd.regionRestriction;
  if (rr && Array.isArray(rr.blocked) && rr.blocked.includes("IN")) return false;
  if (rr && Array.isArray(rr.allowed) && !rr.allowed.includes("IN")) return false;
  return true;
}

function fitsRecipe(v, recipe, isShorts) {
  if (!playable(v)) return false;
  const sn = v.snippet || {};
  if (sn.liveBroadcastContent && sn.liveBroadcastContent !== "none") return false;
  const sec = isoSeconds(v.contentDetails && v.contentDetails.duration);
  if (sec < recipe.minSec || sec > recipe.maxSec) return false;
  const title = sn.title || "";
  if (title.trim().length < 3) return false;
  if (!isShorts && JUNK_TITLE.test(title)) return false;
  if (recipe.titleMust && !new RegExp(recipe.titleMust, "i").test(title)) return false;
  if (recipe.titleBlock && new RegExp(recipe.titleBlock, "iu").test(title)) return false;
  return true;
}

/** Asli vertical Short? /shorts/ID sirf Shorts ke liye 200 deta hai. null = pata nahi */
async function isRealShort(id) {
  try {
    const res = await fetch(`https://www.youtube.com/shorts/${id}`, {
      method: "HEAD",
      redirect: "manual",
      signal: AbortSignal.timeout(8000),
    });
    if (res.status === 200) return true;
    if (res.status >= 300 && res.status < 400) {
      return !/\/watch\?/.test(res.headers.get("location") || "") ? null : false;
    }
    return null;
  } catch (_) {
    return null;
  }
}

// ───────────────────────── Firestore catalogue ─────────────────────────

async function loadAll() {
  const db = getFirestore();
  const [catSnap, movieSnap] = await Promise.all([
    db.collection(CATS).get(),
    db.collection(MOVIES).get(),
  ]);
  return {
    cats: catSnap.docs.map((d) => d.data()).sort((a, b) => (a.order ?? a.id) - (b.order ?? b.id)),
    movies: movieSnap.docs.map((d) => d.data()),
  };
}

/** Wahi JSON jo purana backend deta tha — purani app versions bhi yahi padhti hain. */
function buildPayloads({ cats, movies }) {
  const active = movies.filter((m) => m.active !== false).sort((a, b) => a.id - b.id);
  const moviesOut = active.map((m) => ({
    id: m.id,
    name: m.name,
    url: m.url,
    categories: (m.categoryIds || []).map((id) => ({ id })),
    is_trending: m.isTrending === true,
    created_at: m.createdAt || "",
  }));
  const catsOut = cats
    .filter((c) => c.hidden !== true)
    .map((c) => ({
      id: c.id,
      name: c.name,
      thumbnail: c.thumbnail || "",
      // Purana pehle, naya aakhir mein — bilkul purane backend jaisa. App khud
      // ulta karke (CategoryRow: movies.reversed.take(6)) sabse nayi 6 dikhati hai;
      // yahan naya-pehle bheja toh Home pe sabse PURANI 6 dikhti hain.
      movies: active
        .filter((m) => (m.categoryIds || []).includes(c.id))
        .sort((a, b) => a.id - b.id)
        .map((m) => ({
          id: m.id,
          name: m.name,
          url: m.url,
          created_at: m.createdAt || "",
          is_trending: m.isTrending === true,
        })),
      created_at: c.createdAt || "",
    }))
    // Khali category app mein khali row banati hai
    .filter((c) => c.movies.length > 0);
  return { movies: JSON.stringify({ movies: moviesOut }), categories: JSON.stringify({ categories: catsOut }) };
}

let cache = null; // { at, movies, categories }

async function rebuildSnapshot(data) {
  const payloads = buildPayloads(data || (await loadAll()));
  const db = getFirestore();
  const builtAt = new Date();
  await Promise.all([
    db.doc(SNAP_MOVIES).set({ json: payloads.movies, builtAt, v: SNAP_VERSION }),
    db.doc(SNAP_CATS).set({ json: payloads.categories, builtAt, v: SNAP_VERSION }),
  ]);
  cache = { at: Date.now(), ...payloads };
  return payloads;
}

/** Pehli baar: purane backend se sab kuch Firestore mein, wahi IDs ke saath. */
async function importLegacy() {
  const [moviesRes, catsRes] = await Promise.all([
    getJson(`${LEGACY_URL}/movies`),
    getJson(`${LEGACY_URL}/categories`),
  ]);
  const legacyMovies = moviesRes.movies || [];
  const legacyCats = catsRes.categories || [];
  if (!legacyMovies.length || !legacyCats.length) {
    throw new Error("Legacy backend returned an empty catalogue — import stopped");
  }

  // Movie kis category mein hai: dono taraf se (movie.categories + category.movies)
  const catIds = new Map();
  const addCat = (mid, cid) => {
    if (!catIds.has(mid)) catIds.set(mid, new Set());
    catIds.get(mid).add(cid);
  };
  for (const m of legacyMovies) for (const c of m.categories || []) addCat(m.id, c.id);
  for (const c of legacyCats) for (const m of c.movies || []) addCat(m.id, c.id);

  const db = getFirestore();
  const writes = [];
  legacyCats.forEach((c, i) => {
    writes.push([
      db.collection(CATS).doc(String(c.id)),
      {
        id: c.id,
        name: c.name,
        thumbnail: c.thumbnail || "",
        createdAt: c.created_at || "",
        order: i,
        auto: { ...BASE_RECIPE, ...(RECIPES[c.id] || {}) },
      },
    ]);
  });
  for (const m of legacyMovies) {
    writes.push([
      db.collection(MOVIES).doc(String(m.id)),
      {
        id: m.id,
        name: String(m.name || ""),
        url: String(m.url || ""),
        videoId: videoId(m.url),
        categoryIds: [...(catIds.get(m.id) || [])],
        isTrending: m.is_trending === true,
        createdAt: m.created_at || "",
        source: "legacy",
        active: true,
      },
    ]);
  }
  for (const part of chunk(writes, 400)) {
    const batch = db.batch();
    for (const [ref, data] of part) batch.set(ref, data);
    await batch.commit();
  }

  const nextId = Math.max(...legacyMovies.map((m) => m.id)) + 1;
  await db.doc(STATE).set(
    { nextId, importedAt: new Date(), importedMovies: legacyMovies.length, importingUntil: null },
    { merge: true }
  );
  logger.info(`Catalogue imported: ${legacyMovies.length} movies, ${legacyCats.length} categories, nextId=${nextId}`);
}

/** Snapshot nahi hai — import (sirf pehli baar) aur snapshot banao. */
async function bootstrap() {
  const db = getFirestore();
  const stateRef = db.doc(STATE);
  const action = await db.runTransaction(async (tx) => {
    const s = (await tx.get(stateRef)).data() || {};
    if (s.importedAt) return "rebuild";
    if (s.importingUntil && s.importingUntil.toMillis() > Date.now()) return "busy";
    tx.set(stateRef, { importingUntil: new Date(Date.now() + 2 * 60 * 1000) }, { merge: true });
    return "import";
  });
  if (action === "busy") {
    const e = new Error("Catalogue is being set up, try again in a minute");
    e.status = 503;
    throw e;
  }
  if (action === "import") await importLegacy();
  return rebuildSnapshot();
}

async function getPayloads() {
  if (cache && Date.now() - cache.at < CACHE_MS) return cache;
  const db = getFirestore();
  const [m, c] = await Promise.all([db.doc(SNAP_MOVIES).get(), db.doc(SNAP_CATS).get()]);
  if (m.exists && c.exists && (m.data().v !== SNAP_VERSION || c.data().v !== SNAP_VERSION)) {
    return rebuildSnapshot();
  }
  if (m.exists && c.exists) {
    cache = { at: Date.now(), movies: m.data().json, categories: c.data().json };
    return cache;
  }
  return bootstrap();
}

// ───────────────────────── Public API ─────────────────────────

// App ka base_url: https://us-central1-<project>.cloudfunctions.net/api
exports.api = onRequest({ cors: true, invoker: "public", maxInstances: 10 }, async (req, res) => {
  const path = req.path.replace(/\/+$/, "");
  const which = path.endsWith("/movies") ? "movies" : path.endsWith("/categories") ? "categories" : null;
  if (req.method !== "GET" || !which) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  try {
    const payloads = await getPayloads();
    res.set("Cache-Control", "public, max-age=60");
    res.type("application/json").send(payloads[which]);
  } catch (e) {
    logger.error("Catalogue API failed", e);
    res.status(e.status || 500).json({ error: "Catalogue unavailable" });
  }
});

// ───────────────────────── Auto catalogue ─────────────────────────

async function allocateIds(count) {
  const db = getFirestore();
  const ref = db.doc(STATE);
  return db.runTransaction(async (tx) => {
    const s = (await tx.get(ref)).data() || {};
    if (!s.nextId) throw new Error("Catalogue not imported yet");
    tx.set(ref, { nextId: s.nextId + count }, { merge: true });
    return s.nextId;
  });
}

/** Ek category ke liye nayi videos dhoondo. Return: chuni hui YouTube videos. */
async function findForCategory(cat, recipe, ctx) {
  const shorts = isShortsCategory(cat);
  const fromSearch = new Set();
  const ids = new Set();

  for (const handle of recipe.channels || []) {
    try {
      const channelId = await resolveChannel(handle, ctx.channelIds);
      if (!channelId) {
        ctx.notes.push(`${cat.name}: channel ${handle} not found`);
        continue;
      }
      for (const id of await channelUploads(channelId)) ids.add(id);
    } catch (e) {
      if (e.fatal) throw e;
      ctx.notes.push(`${cat.name}: ${handle} failed (${e.message})`);
    }
  }
  if ((recipe.queries || []).length) {
    const q = recipe.queries[ctx.run % recipe.queries.length];
    for (const id of await search(q, recipe)) {
      if (!ids.has(id)) fromSearch.add(id);
      ids.add(id);
    }
  }

  const fresh = [...ids].filter((id) => !ctx.knownVideoIds.has(id));
  if (!fresh.length) return [];
  const details = await videoDetails(fresh);

  const must = searchRules(recipe);
  let candidates = [...details.values()].filter((v) => {
    if (!fitsRecipe(v, recipe, shorts)) return false;
    if (ctx.knownTitles.has(titleKey(v.snippet.title))) return false;
    v.via = fromSearch.has(v.id) ? "search" : "channel";
    if (v.via === "channel") return true;
    const views = Number((v.statistics || {}).viewCount || 0);
    return views >= recipe.minViews && must.every((r) => r.test(v.snippet.title));
  });

  const views = (v) => Number((v.statistics || {}).viewCount || 0);
  const published = (v) => Date.parse(v.snippet.publishedAt || 0) || 0;
  candidates.sort(recipe.rank === "new" ? (a, b) => published(b) - published(a) : (a, b) => views(b) - views(a));

  if (shorts) {
    // Sirf asli vertical Shorts — upar ke kuch hi check karo
    const real = [];
    for (const v of candidates.slice(0, recipe.perRun * 4)) {
      const r = await isRealShort(v.id);
      const sec = isoSeconds(v.contentDetails.duration);
      if (r === true || (r === null && sec <= 60)) real.push(v);
      if (real.length >= recipe.perRun) break;
    }
    candidates = real;
  }

  // Pehle har channel se ek (variety), phir jagah bache toh baaki
  const picked = [];
  const usedChannels = new Set();
  for (const pass of [1, 2]) {
    for (const v of candidates) {
      if (picked.length >= recipe.perRun) break;
      if (picked.includes(v)) continue;
      const ch = v.snippet.channelId;
      if (usedChannels.has(ch) && (pass === 1 || v.via === "search")) continue; // search: ek channel se ek hi
      usedChannels.add(ch);
      picked.push(v);
    }
  }
  return picked;
}

async function runAutoCatalog() {
  units = 0;
  const db = getFirestore();
  const stateRef = db.doc(STATE);
  const state = (await stateRef.get()).data() || {};
  if (!state.importedAt) await bootstrap();

  const data = await loadAll();
  const run = (state.runCount || 0) + 1;
  const result = { added: {}, addedTotal: 0, removed: 0, pruned: 0, notes: [] };

  // ── 1. Health check: delete / private / embed band / India mein block ──
  const active = data.movies.filter((m) => m.active !== false && m.videoId);
  const details = await videoDetails(active.map((m) => m.videoId));
  const dead = active.filter((m) => !details.has(m.videoId) || !playable(details.get(m.videoId)));
  const now = new Date();
  const updates = new Map(); // movie id → fields
  const patch = (id, fields) => updates.set(id, { ...(updates.get(id) || {}), ...fields });

  if (dead.length > Math.max(40, active.length * MAX_DEAD_SHARE)) {
    result.notes.push(`Health check flagged ${dead.length}/${active.length} videos — skipped removal`);
  } else {
    for (const m of dead) {
      m.active = false;
      patch(m.id, { active: false, removedAt: now, removedReason: "unavailable" });
    }
    result.removed = dead.length;
  }
  for (const m of data.movies) {
    const v = details.get(m.videoId);
    if (v && m.active !== false) {
      m.viewCount = Number((v.statistics || {}).viewCount || 0);
      m.publishedAt = v.snippet.publishedAt || null;
      patch(m.id, { viewCount: m.viewCount, publishedAt: m.publishedAt });
    }
  }

  // Recipe sakht hui ho toh pehle search se aayi galat videos bhi hatao
  const knownChannels = state.channelIds || {};
  result.retired = 0;
  for (const m of data.movies) {
    if (m.active === false || m.source !== "auto") continue;
    const cat = data.cats.find((c) => c.id === (m.categoryIds || [])[0]);
    if (!cat) continue;
    const recipe = recipeFor(cat);
    // Blocked title — chahe channel se aayi ho ya search se
    if (recipe.titleBlock && new RegExp(recipe.titleBlock, "iu").test(m.name)) {
      m.active = false;
      patch(m.id, { active: false, removedAt: now, removedReason: "recipe" });
      result.retired++;
      continue;
    }
    if (m.via === "channel") continue;
    const must = searchRules(recipe);
    if (!must.length) continue;
    if ((recipe.channels || []).some((h) => knownChannels[h] && knownChannels[h] === m.channelId)) continue;
    if (!must.every((r) => r.test(m.name))) {
      m.active = false;
      patch(m.id, { active: false, removedAt: now, removedReason: "recipe" });
      result.retired++;
    }
  }

  // ── 2. Har category ke liye nayi videos ──
  const ctx = {
    run,
    notes: result.notes,
    channelIds: { ...(state.channelIds || {}) },
    knownVideoIds: new Set(data.movies.map((m) => m.videoId).filter(Boolean)),
    knownTitles: new Set(data.movies.filter((m) => m.active !== false).map((m) => titleKey(m.name))),
  };
  const toAdd = []; // { cat, v }
  let fatal = null;
  for (const cat of data.cats) {
    const recipe = recipeFor(cat);
    if (!recipe.enabled || recipe.perRun <= 0) continue;
    try {
      const picked = await findForCategory(cat, recipe, ctx);
      for (const v of picked) {
        ctx.knownVideoIds.add(v.id);
        ctx.knownTitles.add(titleKey(v.snippet.title));
        toAdd.push({ cat, v });
      }
    } catch (e) {
      if (e.fatal) {
        fatal = e;
        break;
      }
      result.notes.push(`${cat.name}: ${e.message}`);
      logger.warn(`Auto catalogue: ${cat.name} failed`, e);
    }
  }

  if (toAdd.length) {
    let id = await allocateIds(toAdd.length);
    for (const { cat, v } of toAdd) {
      const shorts = isShortsCategory(cat);
      const movie = {
        id,
        name: String(v.snippet.title || "").trim().slice(0, 200),
        url: shorts ? `https://youtube.com/shorts/${v.id}` : `https://youtu.be/${v.id}`,
        videoId: v.id,
        categoryIds: [cat.id],
        isTrending: false,
        createdAt: now.toISOString(),
        source: "auto",
        via: v.via || null,
        active: true,
        channelId: v.snippet.channelId || null,
        channelTitle: v.snippet.channelTitle || null,
        durationSec: isoSeconds(v.contentDetails.duration),
        viewCount: Number((v.statistics || {}).viewCount || 0),
        publishedAt: v.snippet.publishedAt || null,
      };
      data.movies.push(movie);
      updates.set(id, movie);
      result.added[cat.name] = (result.added[cat.name] || 0) + 1;
      result.addedTotal++;
      id++;
    }
  }

  // ── 3. Category bhar gayi → sabse purani auto videos hatao ──
  for (const cat of data.cats) {
    const max = recipeFor(cat).maxItems;
    const inCat = data.movies
      .filter((m) => m.active !== false && (m.categoryIds || []).includes(cat.id))
      .sort((a, b) => b.id - a.id);
    for (const m of inCat.slice(max).filter((x) => x.source === "auto")) {
      m.active = false;
      patch(m.id, { active: false, removedAt: now, removedReason: "pruned" });
      result.pruned++;
    }
  }

  // ── 4. Trending: abhi sabse zyada dekhi ja rahi (per category max 2) ──
  const shortCatIds = new Set(data.cats.filter(isShortsCategory).map((c) => c.id));
  const ranked = data.movies
    .filter((m) => m.active !== false && m.viewCount && !(m.categoryIds || []).some((id) => shortCatIds.has(id)))
    .map((m) => {
      const ageDays = Math.max(1, (Date.now() - (Date.parse(m.publishedAt || 0) || 0)) / 86400000);
      return { m, score: m.viewCount / ageDays };
    })
    .sort((a, b) => b.score - a.score);
  const perCat = {};
  const trending = new Set();
  for (const { m } of ranked) {
    if (trending.size >= TRENDING_COUNT) break;
    const c = (m.categoryIds || [])[0];
    if ((perCat[c] || 0) >= 2) continue;
    perCat[c] = (perCat[c] || 0) + 1;
    trending.add(m.id);
  }
  // View counts na mile (API fail) toh purana trending waise hi rehne do
  if (trending.size > 0) {
    for (const m of data.movies) {
      const want = trending.has(m.id);
      if ((m.isTrending === true) !== want) {
        m.isTrending = want;
        patch(m.id, { isTrending: want });
      }
    }
  }

  // ── 5. Save + snapshot ──
  for (const part of chunk([...updates.entries()], 400)) {
    const batch = db.batch();
    for (const [id, fields] of part) batch.set(db.collection(MOVIES).doc(String(id)), fields, { merge: true });
    await batch.commit();
  }
  await rebuildSnapshot(data);
  await stateRef.set({ runCount: run, channelIds: ctx.channelIds }, { merge: true });

  result.units = units;
  result.activeTotal = data.movies.filter((m) => m.active !== false).length;
  result.notes = result.notes.slice(0, 12);
  if (fatal) result.error = fatal.message;
  return result;
}

/** Lock ke saath — schedule aur "Run now" ek saath na chalein. */
async function checkAndFill({ trigger, force = false }) {
  const db = getFirestore();
  const stateRef = db.doc(STATE);
  const got = await db.runTransaction(async (tx) => {
    const s = (await tx.get(stateRef)).data() || {};
    if (s.paused && !force) return "paused";
    if (s.lockedUntil && s.lockedUntil.toMillis() > Date.now()) return "running";
    tx.set(stateRef, { lockedUntil: new Date(Date.now() + LOCK_MS) }, { merge: true });
    return "ok";
  });
  if (got !== "ok") {
    logger.info(`Auto catalogue skipped (${got}, ${trigger})`);
    return { skipped: got };
  }

  let result;
  try {
    result = await runAutoCatalog();
  } catch (e) {
    result = { error: String(e.message || e), units };
    logger.error("Auto catalogue failed", e);
  }
  await stateRef.set(
    { lockedUntil: null, lastRunAt: new Date(), lastResult: { ...result, trigger } },
    { merge: true }
  );
  logger.info(`Auto catalogue (${trigger}): ${JSON.stringify(result)}`);
  return result;
}

// Roz 11:00 IST. Naye movies ka push notifyNewMovies khud bhejta hai.
exports.autoCatalog = onSchedule(
  { schedule: "0 11 * * *", timeZone: "Asia/Kolkata", retryCount: 0, timeoutSeconds: 540, memory: "512MiB" },
  async () => {
    await checkAndFill({ trigger: "schedule" });
  }
);

// ───────────────────────── Admin panel ke liye ─────────────────────────

async function overview() {
  const db = getFirestore();
  const [stateSnap, catsSnap] = await Promise.all([db.doc(STATE).get(), db.doc(SNAP_CATS).get()]);
  const s = stateSnap.exists ? stateSnap.data() : {};
  const ts = (v) => (v && v.toMillis ? v.toMillis() : null);
  let categories = [];
  let recent = [];
  if (catsSnap.exists) {
    const cats = JSON.parse(catsSnap.data().json).categories;
    categories = cats.map((c) => ({ id: c.id, name: c.name, count: c.movies.length }));
    // Sabse nayi videos (panel mein "Remove" ke liye)
    const seen = new Map();
    for (const c of cats) {
      for (const m of c.movies) {
        if (!seen.has(m.id)) seen.set(m.id, { id: m.id, name: m.name, url: m.url, category: c.name });
      }
    }
    recent = [...seen.values()].sort((a, b) => b.id - a.id).slice(0, 60);
  }
  return {
    imported: !!s.importedAt,
    paused: !!s.paused,
    running: ts(s.lockedUntil) > Date.now(),
    lastRunAt: ts(s.lastRunAt),
    lastResult: s.lastResult || null,
    categories,
    recent,
    apiUrl: `https://us-central1-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/api`,
  };
}

async function setPaused(paused, by) {
  await getFirestore().doc(STATE).set({ paused, pausedBy: by, pausedAt: new Date() }, { merge: true });
  return { paused };
}

/**
 * Ek video app se hatao. Doc rehta hai (active: false) — isliye auto-finder
 * usi YouTube video ko dobara nahi jodta. null = aisi ID nahi hai.
 */
async function removeMovie(id, by) {
  const db = getFirestore();
  const ref = db.collection(MOVIES).doc(String(id));
  const snap = await ref.get();
  if (!snap.exists) return null;
  const m = snap.data();
  if (m.active === false) return { id: m.id, name: m.name, already: true };
  await ref.set(
    { active: false, isTrending: false, removedAt: new Date(), removedReason: "admin", removedBy: by },
    { merge: true }
  );
  await rebuildSnapshot();
  logger.info(`Movie ${m.id} removed by ${by}: ${m.name}`);
  return { id: m.id, name: m.name };
}

exports.checkAndFill = checkAndFill;
exports.removeMovie = removeMovie;
exports.overview = overview;
exports.setPaused = setPaused;
// Test ke liye
exports._internal = { videoId, isoSeconds, playable, fitsRecipe, buildPayloads, titleKey, recipeFor, isRealShort };
