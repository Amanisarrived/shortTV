const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const logger = require("firebase-functions/logger");
const crypto = require("crypto");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getRemoteConfig } = require("firebase-admin/remote-config");

initializeApp();

// Region ka CPU quota chhota hai (deploy "Quota exceeded for total allowable CPU"
// se fail hua tha) — har function ke max instances kam rakho.
require("firebase-functions/v2").setGlobalOptions({ maxInstances: 3 });

// Catalogue (movies/categories Firestore mein) + roz ka auto-finder
const catalog = require("./catalog");
exports.api = catalog.api;
exports.autoCatalog = catalog.autoCatalog;

// ───────────────────────── Config ─────────────────────────

// Admin login: Firestore `admins` collection. Har doc = ek admin.
// Doc ID ya `id`/`username` field = username, `password` field = password.
// Pehle login pe plain password hash ho jaata hai aur field delete.
const ADMINS = "admins";
const SESSIONS = "shorttv_admin_sessions";
const LOGIN_ATTEMPTS = "shorttv_admin_login_attempts";
const SESSION_MS = 12 * 60 * 60 * 1000; // 12 ghante
const MAX_FAILS = 5;
const LOCKOUT_MS = 15 * 60 * 1000;

const TOPICS = { all: "all", debug: "debug_devices" }; // app inhe subscribe karta hai
const SHORTS_CATEGORY_ID = 53; // purani shorts category
// Category ka naam exactly "Short"/"Shorts" ho (case-insensitive)
const isShortsCategory = (c) =>
  c.id === SHORTS_CATEGORY_ID || /^\s*shorts?\s*$/i.test(c.name || "");
const STATE_DOC = "notifier/newMovies";
const PUSHES = "shorttv_pushes"; // push history (shared project — prefix)
const MAX_INDIVIDUAL_PUSHES = 3; // more than this → one summary push
const LOCK_MS = 2 * 60 * 1000; // ek waqt pe ek hi notifier run

// Remote Config keys jo panel badal sakta hai. Project shared hai —
// sirf yahi keys chhoote hain, baaki parameters waise hi rehte hain.
const CONFIG_KEYS = {
  base_url: {
    type: "url",
    valueType: "STRING",
    description: "ShortTV movie backend API base URL",
  },
  shorts_ad_every: {
    type: "int",
    min: 0,
    max: 50,
    def: 6,
    valueType: "NUMBER",
    description: "ShortTV: full-screen ad after every N shorts (0 = off)",
  },
  home_ad_every_rows: {
    type: "int",
    min: 0,
    max: 20,
    def: 3,
    valueType: "NUMBER",
    description: "ShortTV: in-feed ad after every N category rows (0 = off)",
  },
  movie_interstitial_enabled: {
    type: "bool",
    def: true,
    valueType: "BOOLEAN",
    description: "ShortTV: full-screen ad when a movie page opens",
  },

  reminders_enabled: {
    type: "bool",
    def: true,
    valueType: "BOOLEAN",
    description: "ShortTV: on-phone 'your usual time' daily reminder",
  },
  streak_enabled: {
    type: "bool",
    def: true,
    valueType: "BOOLEAN",
    description: "ShortTV: daily streak fire animation on first open of the day",
  },

  // ── Rate popup ──
  rate_prompt_enabled: {
    type: "bool",
    def: false,
    valueType: "BOOLEAN",
    description: "ShortTV: show the 'Rate us' popup",
  },
  // Har naya number = ek naya "trigger"; har user ko har campaign max 1 baar
  rate_prompt_campaign: {
    type: "int",
    min: 0,
    max: 1000000,
    def: 0,
    valueType: "NUMBER",
    description: "ShortTV: rate popup campaign — bump to show again",
  },
  rate_prompt_min_opens: {
    type: "int",
    min: 1,
    max: 50,
    def: 3,
    valueType: "NUMBER",
    description: "ShortTV: show rate popup only after N app opens",
  },
  rate_prompt_title: {
    type: "text",
    maxLength: 60,
    def: "",
    valueType: "STRING",
    description: "ShortTV: rate popup title (empty = app default)",
  },
  rate_prompt_message: {
    type: "text",
    maxLength: 200,
    def: "",
    valueType: "STRING",
    description: "ShortTV: rate popup message (empty = app default)",
  },
};

// ───────────────────────── Helpers ─────────────────────────

const sha256 = (v) => crypto.createHash("sha256").update(v).digest("hex");

// scrypt — salt per admin. Format: scrypt$<salt b64>$<hash b64>
function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = crypto.scryptSync(password, salt, 64);
  return `scrypt$${salt.toString("base64")}$${hash.toString("base64")}`;
}

function verifyHash(password, stored) {
  const [algo, saltB64, hashB64] = String(stored || "").split("$");
  if (algo !== "scrypt" || !saltB64 || !hashB64) return false;
  const expected = Buffer.from(hashB64, "base64");
  const actual = crypto.scryptSync(password, Buffer.from(saltB64, "base64"), expected.length);
  return crypto.timingSafeEqual(actual, expected);
}

function safeEqual(a, b) {
  const x = Buffer.from(sha256(String(a)));
  const y = Buffer.from(sha256(String(b)));
  return crypto.timingSafeEqual(x, y);
}

// Username se admin doc: doc ID, ya `id` / `username` field
async function findAdminDoc(username) {
  const col = getFirestore().collection(ADMINS);
  if (!username.includes("/")) {
    const byId = await col.doc(username).get();
    if (byId.exists) return byId;
  }
  for (const field of ["id", "username"]) {
    const q = await col.where(field, "==", username).limit(1).get();
    if (!q.empty) return q.docs[0];
  }
  return null;
}

/** Session token check — har admin call pe. Username return karta hai. */
async function requireAdmin(request) {
  const token = String((request.data || {}).session || "");
  if (token.length < 20) throw new HttpsError("unauthenticated", "Please log in.");

  const db = getFirestore();
  const sessionRef = db.collection(SESSIONS).doc(sha256(token));
  const sessionSnap = await sessionRef.get();
  if (!sessionSnap.exists) throw new HttpsError("unauthenticated", "Session expired. Please log in again.");
  const sess = sessionSnap.data();

  if (sess.expiresAt.toMillis() < Date.now()) {
    await sessionRef.delete().catch(() => {});
    throw new HttpsError("unauthenticated", "Session expired. Please log in again.");
  }

  // Admin hata diya / disable / password reset hua — purane sessions band
  const adminSnap = await db.collection(ADMINS).doc(sess.adminDocId).get();
  const admin = adminSnap.exists ? adminSnap.data() : null;
  const changedAt = admin && admin.passwordChangedAt ? admin.passwordChangedAt.toMillis() : 0;
  if (!admin || admin.disabled === true || admin.password !== undefined ||
      changedAt > sess.createdAt.toMillis()) {
    await sessionRef.delete().catch(() => {});
    throw new HttpsError("unauthenticated", "Session expired. Please log in again.");
  }
  return sess.username;
}

async function getTemplateValue(key) {
  const template = await getRemoteConfig().getTemplate();
  const p = template.parameters[key];
  return p && p.defaultValue && p.defaultValue.value;
}

// base_url Remote Config se lo — app bhi wahi use karta hai
async function getBaseUrl() {
  const url = await getTemplateValue("base_url");
  if (!url) throw new Error("Remote Config 'base_url' is not set");
  return url.replace(/\/+$/, "");
}

// Kritish backend kabhi kabhi 15s+ leta hai / connect nahi hota (logs mein
// ~30% runs timeout the). Isliye 30s + ek retry. 5xx pe bhi retry.
async function getJson(url, timeoutMs = 30000, retries = 1) {
  for (let attempt = 0; ; attempt++) {
    try {
      const res = await fetch(url, {
        headers: { Accept: "application/json" },
        signal: AbortSignal.timeout(timeoutMs),
      });
      if (res.status >= 500 && attempt < retries) throw new Error(`HTTP ${res.status}`);
      if (!res.ok) throw new Error(`GET ${url} failed: ${res.status}`);
      return await res.json();
    } catch (e) {
      if (attempt >= retries) throw e;
      logger.warn(`GET ${url} attempt ${attempt + 1} failed (${e.message}), retrying`);
      await new Promise((r) => setTimeout(r, 3000));
    }
  }
}

async function fetchNonShortMovies(baseUrl) {
  const [moviesRes, categoriesRes] = await Promise.all([
    getJson(`${baseUrl}/movies`),
    getJson(`${baseUrl}/categories`),
  ]);

  const cats = categoriesRes.categories || [];
  const shortIds = new Set(
    cats.filter(isShortsCategory).flatMap((c) => (c.movies || []).map((m) => m.id))
  );
  // Movies ab apne aap judti hain — 18+ / cricket ka naam push mein kabhi nahi
  const quietIds = new Set(
    cats
      .filter((c) => UNSAFE_CATEGORY.test(c.name || "") || NON_MOVIE_CATEGORY.test(c.name || ""))
      .flatMap((c) => (c.movies || []).map((m) => m.id))
  );

  return (moviesRes.movies || [])
    .filter((m) => !shortIds.has(m.id))
    .map((m) => ({
      ...m,
      quiet: quietIds.has(m.id) || UNSAFE_TITLE.test(m.name || "") || NON_MOVIE_TITLE.test(m.name || ""),
    }));
}

async function findMovie(movieId) {
  const baseUrl = await getBaseUrl();
  const res = await getJson(`${baseUrl}/movies`);
  return (res.movies || []).find((m) => String(m.id) === String(movieId));
}

function movieData(m) {
  return {
    type: "new_movie",
    movie_id: String(m.id),
    url: String(m.url || ""),
    // App offline ho tab bhi detail page sahi naam ke saath khule
    movie_name: String(m.name || "").trim().slice(0, 150),
  };
}

function buildMessage(topic, title, body, data) {
  return {
    topic,
    notification: { title, body },
    data, // FCM data values must be strings
    android: {
      priority: "high",
      notification: { channelId: "shorttv_channel", icon: "ic_launcher" },
    },
    apns: { payload: { aps: { sound: "default" } } },
  };
}

/** Push bhejo aur history mein likho (auto + admin dono). */
async function sendAndRecord({ topicKey, title, body, data, source, sentBy }) {
  const messageId = await getMessaging().send(
    buildMessage(TOPICS[topicKey], title, body, data)
  );
  await getFirestore()
    .collection(PUSHES)
    .add({
      title,
      body,
      target: topicKey,
      movieId: data.movie_id ? Number(data.movie_id) : null,
      movieName: data.movie_name || null,
      source,
      sentBy: sentBy || null,
      messageId,
      sentAt: FieldValue.serverTimestamp(),
    });
  return messageId;
}

// ───────────────────────── Auto notifier ─────────────────────────

/**
 * Nayi movies dhoondo aur push bhejo. Lock se scheduled run aur
 * "Run now" ek saath chal ke double push nahi bhejte.
 */
async function checkAndNotify({ trigger }) {
  const db = getFirestore();
  const stateRef = db.doc(STATE_DOC);

  // Lock lo
  const state = await db.runTransaction(async (tx) => {
    const snap = await tx.get(stateRef);
    const s = snap.exists ? snap.data() : {};
    const lockedUntil = s.lockedUntil ? s.lockedUntil.toMillis() : 0;
    if (lockedUntil > Date.now()) return null;
    tx.set(stateRef, { lockedUntil: new Date(Date.now() + LOCK_MS) }, { merge: true });
    return { exists: snap.exists, ...s };
  });
  if (!state) {
    logger.info(`Notifier already running, skipped (${trigger})`);
    return { skipped: true, reason: "already running" };
  }

  let result;
  try {
    result = await runNotifier(state);
  } catch (e) {
    result = { error: String(e.message || e) };
    logger.error("Notifier failed", e);
  }

  await stateRef.set(
    {
      ...(result.lastMovieId ? { lastMovieId: result.lastMovieId } : {}),
      lockedUntil: null,
      lastRunAt: new Date(),
      lastResult: { ...result, trigger },
      updatedAt: new Date(),
    },
    { merge: true }
  );
  return result;
}

async function runNotifier(state) {
  const baseUrl = await getBaseUrl();
  const movies = await fetchNonShortMovies(baseUrl);
  if (movies.length === 0) return { sent: 0, note: "API returned no movies" };

  const maxId = Math.max(...movies.map((m) => m.id));

  // Pehli baar: sirf current max id save karo, purani movies ka spam nahi
  if (!state.exists || !state.lastMovieId) {
    logger.info(`Initialized lastMovieId=${maxId}, no notifications sent`);
    return { sent: 0, initialized: true, lastMovieId: maxId };
  }

  const allNew = movies.filter((m) => m.id > state.lastMovieId);
  if (allNew.length === 0) return { sent: 0, lastMovieId: state.lastMovieId };
  // "quiet" movies app mein aati hain par announce nahi hoti
  const newMovies = allNew.filter((m) => !m.quiet).sort((a, b) => a.id - b.id);
  if (newMovies.length === 0) {
    // Sirf 18+/cricket aayi — naam nahi, par ek aam push zaroor (paused ho toh nahi)
    if (state.paused) return { sent: 0, skippedWhilePaused: allNew.length, lastMovieId: maxId };
    await sendAndRecord({
      topicKey: "all",
      title: "🎬 New videos added!",
      body: "Fresh movies and videos just landed on ShortTV — watch now",
      data: { type: "new_movies", count: String(allNew.length) },
      source: "auto",
    });
    return { sent: allNew.length, note: "generic push (no titles named)", lastMovieId: maxId };
  }

  // Paused: aage badho par bhejo mat — resume pe flood nahi
  if (state.paused) {
    logger.info(`Paused: skipped ${newMovies.length} movie(s)`);
    return { sent: 0, skippedWhilePaused: newMovies.length, lastMovieId: maxId };
  }

  if (newMovies.length <= MAX_INDIVIDUAL_PUSHES) {
    let lastSent = state.lastMovieId;
    for (const m of newMovies) {
      try {
        await sendAndRecord({
          topicKey: "all",
          title: "🎬 New Movie Added!",
          body: `${m.name} is now streaming on ShortTV`,
          data: movieData(m),
          source: "auto",
        });
        lastSent = m.id;
      } catch (e) {
        // Jo bhej chuke unhe dobara na bhejo — sirf yahan tak aage badho
        logger.error(`Push failed for movie ${m.id}`, e);
        return { sent: newMovies.indexOf(m), error: String(e.message || e), lastMovieId: lastSent };
      }
    }
  } else {
    // Poore YouTube title bahut lambe hote hain — saaf chhota naam
    const names = newMovies.slice(-3).map((m) => shortTitle(m.name) || m.name).join(", ");
    await sendAndRecord({
      topicKey: "all",
      title: `🎬 ${newMovies.length} New Movies Added!`,
      body: `${names} and more — watch now on ShortTV`,
      data: { type: "new_movies", count: String(newMovies.length) },
      source: "auto",
    });
  }

  logger.info(`Notified ${newMovies.length} new movie(s), lastMovieId=${maxId}`);
  return { sent: newMovies.length, lastMovieId: maxId };
}

exports.notifyNewMovies = onSchedule(
  // 120s: backend slow ho toh 30s + retry + 30s ke liye jagah
  { schedule: "every 10 minutes", timeZone: "Asia/Kolkata", retryCount: 0, timeoutSeconds: 120 },
  async () => {
    await checkAndNotify({ trigger: "schedule" });
  }
);

// ───────────────────────── Daily Hindi engagement pushes ─────────────────────────

const ENGAGE_DOC = "notifier/engagement";
const ENGAGE_GAP_MS = 90 * 60 * 1000; // isse kam pehle push gaya ho toh slot skip
const RECENT_MOVIES = 40; // itni movies dobara push nahi
const RECENT_LINES = 3; // har slot ki last N lines dobara nahi

// Adult / policy-risk content kabhi push nahi (AdMob + Play policy)
const UNSAFE_CATEGORY = /18\s*\+|adult/i;
const UNSAFE_TITLE = /\bhot\b|sexy|kiss|\bbold\b|bed\s*scene|romance\s*scene|18\s*\+|adult|ullu|uncut|\bnude|seduc/i;
// Movie nahi hai (cricket highlights etc.) — "नई मूवी" bol ke push galat lagega
const NON_MOVIE_CATEGORY = /cricket|sport|highlight|news|ipl/i;
const NON_MOVIE_TITLE = /highlights|\binnings\b|\bvs\.?\s|\bt20|\bodi\b|\bipl\b|smashes|wickets?\b/i;

// {movie} = saaf kiya hua movie naam
const SLOTS = {
  morning: {
    scheduled: false, // on-phone reminder aane ke baad band (3 push/din)
    hourIst: 9,
    pick: "none",
    action: "open_shorts",
    lines: [
      ["☀️ सुप्रभात!", "चाय के साथ कुछ मज़ेदार Shorts हो जाएँ? 😄"],
      ["🌅 दिन की शुरुआत मुस्कान से", "2 मिनट निकालिए, नए Shorts आपका इंतज़ार कर रहे हैं!"],
      ["⚡ बस एक स्वाइप!", "आज के सबसे मज़ेदार Shorts देखिए — मूड बन जाएगा 😍"],
      ["☕ चाय तैयार? Shorts भी तैयार!", "सुबह-सुबह थोड़ा मनोरंजन तो बनता है 🎬"],
      ["🔥 आज के टॉप Shorts आ गए", "देखिए और दोस्तों के साथ शेयर कीजिए 😂"],
      ["😄 मूड फ्रेश करना है?", "ShortTV पर नए Shorts — एक के बाद एक, बस स्वाइप करते जाइए!"],
    ],
  },
  lunch: {
    hourIst: 13,
    pick: "trending",
    lines: [
      ["🍱 लंच ब्रेक = मूवी टाइम!", "आज सब देख रहे हैं: {movie} 🔥"],
      ["🔥 अभी ट्रेंडिंग", "{movie} — सब इसी की बात कर रहे हैं। आप कब देखेंगे?"],
      ["😍 ये मूवी मिस मत करना", "{movie} अभी ShortTV पर ट्रेंड कर रही है!"],
      ["📈 सबसे ज़्यादा देखी जा रही", "{movie} — एक टैप में देखिए 🍿"],
      ["🍿 लंच के साथ कुछ धमाकेदार", "{movie} देखिए, ब्रेक यादगार बन जाएगा!"],
    ],
  },
  evening: {
    hourIst: 17,
    pick: "latest",
    lines: [
      ["🆕 नई मूवी आई है!", "{movie} अब ShortTV पर — सबसे पहले देखिए 👀"],
      ["🎬 शाम का प्लान तैयार", "{movie} नई-नई आई है, चाय के साथ देखिए ☕"],
      ["✨ ताज़ा-ताज़ा!", "{movie} अभी-अभी जोड़ी गई है। देखिए अभी!"],
      ["👀 आपने ये देखी क्या?", "नई मूवी {movie} आपका इंतज़ार कर रही है"],
      ["🎉 शाम को बनाइए खास", "{movie} — आज ही ShortTV पर देखिए"],
    ],
  },
  prime: {
    hourIst: 20,
    pick: "any",
    lines: [
      ["🍿 आज रात का प्लान?", "{movie} देखिए — पॉपकॉर्न तैयार रखिए!"],
      ["🎥 प्राइम टाइम = मूवी टाइम", "आज की हमारी पसंद: {movie} 🔥"],
      ["😎 बोर हो रहे हो?", "{movie} चलाइए, मज़ा आ जाएगा!"],
      ["💥 एक्शन, ड्रामा, मज़ा", "आज रात देखिए {movie} — ShortTV पर"],
      ["👨‍👩‍👧 फैमिली के साथ मूवी नाइट?", "{movie} अभी देखिए, बिल्कुल फ्री!"],
    ],
  },
  night: {
    scheduled: false, // on-phone reminder aane ke baad band (3 push/din)
    hourIst: 22,
    pick: "night",
    lines: [
      ["🌙 रात की मूवी तैयार है", "{movie} — अकेले देखने की हिम्मत है? 😱"],
      ["😱 डरना मना है!", "आज रात देखिए {movie} — लाइट बंद करके 👻"],
      ["🌃 सोने से पहले एक मूवी?", "{movie} देखिए, नींद उड़ जाएगी 😉"],
      ["🕵️ सस्पेंस से भरी रात", "{movie} — आखिर तक नज़रें नहीं हटेंगी!"],
      ["🌙 आज की आख़िरी सलाह", "सोने से पहले {movie} ज़रूर देखिए 🍿"],
    ],
  },
};

// Fallback lines — kisi bhi time pe sahi lagein (na "आज रात", na "ट्रेंडिंग")
const NEUTRAL_LINES = [
  ["🎬 आज की खास पसंद", "{movie} — अभी ShortTV पर देखिए 🍿"],
  ["😍 ये मूवी मिस मत करना", "{movie} देखिए, बिल्कुल फ्री!"],
  ["🍿 थोड़ा ब्रेक, थोड़ा मज़ा", "{movie} चलाइए, मज़ा आ जाएगा!"],
  ["✨ आपके लिए चुनी गई", "{movie} — एक टैप में देखिए"],
];

function slotForIstHour(hour) {
  return (
    Object.keys(SLOTS).find(
      (k) => SLOTS[k].hourIst === hour && SLOTS[k].scheduled !== false
    ) || null
  );
}

function istNow() {
  // Asia/Kolkata = UTC+5:30, DST nahi
  return new Date(Date.now() + 5.5 * 60 * 60 * 1000);
}

/** "Peddi (2026) Full Hindi Dubbed Movie | Ram Charan" → "Peddi" */
function shortTitle(name) {
  let t = String(name || "").split("|")[0].trim();
  t = t.replace(/^\[[^\]]*\]\s*/, ""); // "[Hindi Dub] One-Punch Man"
  // Har cut tabhi jab kuch kaam ka bache
  const cut = (re, min) => {
    const head = t.split(re)[0].trim();
    if (head.length >= min) t = head;
  };
  cut(/[([]/, 2); // "Peddi (2026)…"
  cut(/\s+[—–-]\s+/, 4); // "Last King — His Brother…" (Spider-Man jaise safe)
  cut(/\s+(?:19|20)\d\d\b/, 2); // "Paradha 2026 New Release…"
  cut(/\s+(?:full|hindi\s+dubbed|new\s+south|new\s+releas\w*|official)\b/i, 2);
  t = t.replace(/[\s\-–—:,]+$/, "").trim();
  if (t.length > 40) t = t.slice(0, 38).trim() + "…";
  return t;
}

async function loadCatalog() {
  const baseUrl = await getBaseUrl();
  const [moviesRes, categoriesRes] = await Promise.all([
    getJson(`${baseUrl}/movies`),
    getJson(`${baseUrl}/categories`),
  ]);
  const cats = categoriesRes.categories || [];
  const shortIds = new Set();
  const unsafeIds = new Set();
  const nightIds = new Set();
  for (const c of cats) {
    const ids = (c.movies || []).map((m) => m.id);
    if (isShortsCategory(c)) ids.forEach((id) => shortIds.add(id));
    if (UNSAFE_CATEGORY.test(c.name || "") || NON_MOVIE_CATEGORY.test(c.name || "")) {
      ids.forEach((id) => unsafeIds.add(id));
    }
    if (/horror|thriller|suspense|mystery/i.test(c.name || "")) ids.forEach((id) => nightIds.add(id));
  }
  const movies = (moviesRes.movies || []).filter(
    (m) =>
      m && m.id && m.url &&
      !shortIds.has(m.id) &&
      !unsafeIds.has(m.id) &&
      !UNSAFE_TITLE.test(m.name || "") &&
      !NON_MOVIE_TITLE.test(m.name || "") &&
      shortTitle(m.name).length >= 2
  );
  return { movies, nightIds };
}

function randomOf(arr) {
  return arr[Math.floor(Math.random() * arr.length)];
}

function pickMovie(kind, { movies, nightIds }, recentIds) {
  const fresh = movies.filter((m) => !recentIds.includes(m.id));
  const pool = fresh.length ? fresh : movies; // sab push ho chuki — phir se shuru
  let candidates;
  if (kind === "trending") candidates = pool.filter((m) => m.is_trending);
  else if (kind === "latest") candidates = [...pool].sort((a, b) => b.id - a.id).slice(0, 15);
  else if (kind === "night") candidates = pool.filter((m) => nightIds.has(m.id));
  else candidates = pool;
  // matched=false: is slot ki category khali thi, koi bhi movie li gayi
  const matched = candidates.length > 0;
  if (!matched) candidates = pool;
  return candidates.length ? { movie: randomOf(candidates), matched } : null;
}

function pickLine(slotKey, recentLines) {
  const lines = slotKey === "neutral" ? NEUTRAL_LINES : SLOTS[slotKey].lines;
  const used = recentLines[slotKey] || [];
  const options = lines.map((_, i) => i).filter((i) => !used.includes(i));
  return randomOf(options.length ? options : lines.map((_, i) => i));
}

/**
 * Ek slot bhejo. target 'all' (schedule) ya 'debug' (panel test).
 * force = paused/gap/duplicate checks skip (sirf test ke liye).
 */
async function runEngagement(slotKey, { target = "all", force = false, sentBy = null } = {}) {
  const db = getFirestore();
  const ref = db.doc(ENGAGE_DOC);
  const snap = await ref.get();
  const st = snap.exists ? snap.data() : {};
  const runKey = `${istNow().toISOString().slice(0, 10)}-${slotKey}`;

  if (!force) {
    if (st.paused) return { skipped: "paused" };
    // Retry / double trigger — same slot same din dobara nahi
    if (st.lastRunKey === runKey) return { skipped: "already sent" };
    // Abhi abhi koi push gaya (New Movie / admin) — spam mat karo
    const recent = await db
      .collection(PUSHES)
      .where("sentAt", ">", new Date(Date.now() - ENGAGE_GAP_MS))
      .get();
    if (recent.docs.some((d) => d.data().target === "all")) {
      await ref.set({ lastRunKey: runKey, lastResult: { slot: slotKey, skipped: "recent push" }, lastRunAt: new Date() }, { merge: true });
      return { skipped: "recent push" };
    }
  }

  const slot = SLOTS[slotKey];
  const recentIds = st.recentMovieIds || [];
  const recentLines = st.recentLines || {};
  let lineSlot = slotKey; // jis slot ki lines use hui (repeat tracking)
  let lineIdx = pickLine(slotKey, recentLines);
  let [title, body] = slot.lines[lineIdx];
  let data;

  if (slot.pick === "none") {
    data = { type: slot.action || "engage" };
  } else {
    const picked = pickMovie(slot.pick, await loadCatalog(), recentIds);
    const movie = picked && picked.movie;
    // "ट्रेंड कर रही है" / "डरावनी" jaisi lines tabhi jab sach mein aisi movie mili
    if (picked && !picked.matched && slot.pick !== "any" && slot.pick !== "latest") {
      lineSlot = "neutral";
      lineIdx = pickLine("neutral", recentLines);
      [title, body] = NEUTRAL_LINES[lineIdx];
    }
    if (!movie) {
      // Catalog khali / API down — generic Shorts wala bhejo
      lineSlot = "morning";
      lineIdx = pickLine("morning", recentLines);
      [title, body] = SLOTS.morning.lines[lineIdx];
      data = { type: "open_shorts" };
    } else {
      body = body.replace("{movie}", `“${shortTitle(movie.name)}”`);
      data = { ...movieData(movie), type: "engage_movie" };
      recentIds.push(movie.id);
    }
  }

  await sendAndRecord({ topicKey: target, title, body, data, source: "engage", sentBy });

  if (target === "all") {
    await ref.set(
      {
        lastRunKey: runKey,
        lastRunAt: new Date(),
        lastResult: { slot: slotKey, title, movieId: data.movie_id ? Number(data.movie_id) : null },
        recentMovieIds: recentIds.slice(-RECENT_MOVIES),
        recentLines: { ...recentLines, [lineSlot]: [...(recentLines[lineSlot] || []), lineIdx].slice(-RECENT_LINES) },
      },
      { merge: true }
    );
  }
  logger.info(`Engagement push [${slotKey}] → ${target}: ${title} | ${body}`);
  return { sent: true, slot: slotKey, title, body };
}

exports.dailyEngagement = onSchedule(
  // 1:30 PM, 5:30 PM, 8:30 PM IST (pehle 5 the — on-phone reminder ke saath 3 kaafi)
  { schedule: "30 13,17,20 * * *", timeZone: "Asia/Kolkata", retryCount: 0, timeoutSeconds: 120 },
  async () => {
    const slotKey = slotForIstHour(istNow().getUTCHours());
    if (!slotKey) {
      logger.warn(`dailyEngagement: no slot for IST hour ${istNow().getUTCHours()}`);
      return;
    }
    try {
      const r = await runEngagement(slotKey);
      if (r.skipped) logger.info(`Engagement [${slotKey}] skipped: ${r.skipped}`);
    } catch (e) {
      logger.error(`Engagement [${slotKey}] failed`, e);
      await getFirestore().doc(ENGAGE_DOC).set(
        { lastRunAt: new Date(), lastResult: { slot: slotKey, error: String(e.message || e) } },
        { merge: true }
      );
    }
  }
);

// ───────────────────────── Admin API ─────────────────────────

/** Dashboard ke liye sab ek call mein. */
exports.adminOverview = onCall(async (request) => {
  const username = await requireAdmin(request);
  const db = getFirestore();
  const [stateSnap, pushesSnap, template, engageSnap] = await Promise.all([
    db.doc(STATE_DOC).get(),
    db.collection(PUSHES).orderBy("sentAt", "desc").limit(30).get(),
    getRemoteConfig().getTemplate(),
    db.doc(ENGAGE_DOC).get(),
  ]);

  const s = stateSnap.exists ? stateSnap.data() : {};
  const e = engageSnap.exists ? engageSnap.data() : {};
  const ts = (v) => (v && v.toMillis ? v.toMillis() : null);

  const config = {};
  for (const [key, def] of Object.entries(CONFIG_KEYS)) {
    const p = template.parameters[key];
    const raw = p && p.defaultValue ? p.defaultValue.value : undefined;
    config[key] = {
      ...def,
      value: raw === undefined ? null : raw,
      // App update se pehle wale versions yeh key nahi padhte
      isSet: raw !== undefined,
    };
  }

  return {
    notifier: {
      paused: !!s.paused,
      lastMovieId: s.lastMovieId || null,
      lastRunAt: ts(s.lastRunAt),
      lastResult: s.lastResult || null,
      running: ts(s.lockedUntil) > Date.now(),
    },
    engagement: {
      paused: !!e.paused,
      lastRunAt: ts(e.lastRunAt),
      lastResult: e.lastResult || null,
      slots: Object.entries(SLOTS)
        .filter(([, v]) => v.scheduled !== false)
        .map(([key, v]) => ({
        key,
        time: `${String(v.hourIst).padStart(2, "0")}:30`,
        pick: v.pick,
      })),
    },
    catalog: await catalog.overview(),
    pushes: pushesSnap.docs.map((d) => {
      const p = d.data();
      return { id: d.id, ...p, sentAt: ts(p.sentAt) };
    }),
    config,
    templateVersion: template.version ? template.version.versionNumber : null,
    username,
  };
});

/** Admin push. target: 'debug' (test phones) ya 'all'. */
exports.adminSendPush = onCall(async (request) => {
  const email = await requireAdmin(request);
  const { title, body, target, movieId } = request.data || {};

  const t = String(title || "").trim();
  const b = String(body || "").trim();
  if (!t || t.length > 65) {
    throw new HttpsError("invalid-argument", "Title is required (max 65 characters).");
  }
  if (!b || b.length > 240) {
    throw new HttpsError("invalid-argument", "Message is required (max 240 characters).");
  }
  if (!Object.prototype.hasOwnProperty.call(TOPICS, target)) {
    throw new HttpsError("invalid-argument", "Target must be 'debug' or 'all'.");
  }

  let data = { type: "announcement" };
  if (movieId !== undefined && movieId !== null && String(movieId).trim() !== "") {
    if (!/^\d+$/.test(String(movieId).trim())) {
      throw new HttpsError("invalid-argument", "Movie ID must be a number.");
    }
    const m = await findMovie(String(movieId).trim());
    if (!m) throw new HttpsError("not-found", `Movie ${movieId} not found in backend.`);
    data = movieData(m);
  }

  // Double-click / dobara bhejna — same push 60 sec mein dobara nahi
  const recent = await getFirestore()
    .collection(PUSHES)
    .where("sentAt", ">", new Date(Date.now() - 60 * 1000))
    .get();
  if (recent.docs.some((d) => {
    const p = d.data();
    return p.title === t && p.body === b && p.target === target;
  })) {
    throw new HttpsError("already-exists", "Same notification was sent less than a minute ago.");
  }

  const messageId = await sendAndRecord({
    topicKey: target,
    title: t,
    body: b,
    data,
    source: "admin",
    sentBy: email,
  });
  logger.info(`Admin push by ${email} to ${target}: ${t}`);
  return { messageId, movieName: data.movie_name || null };
});

/** Movie ID se naam dikhane ke liye (push form preview). */
exports.adminLookupMovie = onCall(async (request) => {
  await requireAdmin(request);
  const id = String((request.data || {}).movieId || "").trim();
  if (!/^\d+$/.test(id)) throw new HttpsError("invalid-argument", "Movie ID must be a number.");
  const m = await findMovie(id);
  if (!m) throw new HttpsError("not-found", `Movie ${id} not found.`);
  return { id: m.id, name: m.name, url: m.url };
});

/** App settings (Remote Config) save. Sirf CONFIG_KEYS. */
exports.adminSaveConfig = onCall(async (request) => {
  const email = await requireAdmin(request);
  const values = (request.data || {}).values || {};
  const rc = getRemoteConfig();
  const template = await rc.getTemplate();
  const changed = [];

  for (const [key, raw] of Object.entries(values)) {
    const def = CONFIG_KEYS[key];
    if (!def) throw new HttpsError("invalid-argument", `Unknown setting: ${key}`);

    let value;
    if (def.type === "int") {
      const n = Number(raw);
      if (!Number.isInteger(n) || n < def.min || n > def.max) {
        throw new HttpsError("invalid-argument", `${key} must be a whole number ${def.min}–${def.max}.`);
      }
      value = String(n);
    } else if (def.type === "bool") {
      if (raw !== true && raw !== false) {
        throw new HttpsError("invalid-argument", `${key} must be true or false.`);
      }
      value = String(raw);
    } else if (def.type === "text") {
      const t = String(raw === null || raw === undefined ? "" : raw).trim();
      if (t.length > def.maxLength) {
        throw new HttpsError("invalid-argument", `${key} must be at most ${def.maxLength} characters.`);
      }
      value = t; // khali = app ka default text
    } else if (def.type === "url") {
      const url = String(raw || "").trim().replace(/\/+$/, "");
      if (!/^https:\/\/[^\s/]+/i.test(url)) {
        throw new HttpsError("invalid-argument", "Backend URL must start with https://");
      }
      // Galat URL poori app tod deta — save se pehle check karo
      try {
        const res = await getJson(`${url}/movies`, 10000);
        if (!Array.isArray(res.movies)) throw new Error("no 'movies' list");
      } catch (e) {
        throw new HttpsError(
          "failed-precondition",
          `Backend check failed: ${url}/movies did not return movies (${e.message}). Not saved.`
        );
      }
      value = url;
    }

    const existing = template.parameters[key];
    const current = existing && existing.defaultValue ? existing.defaultValue.value : undefined;
    if (current === value) continue;

    // Conditional values (agar hain) waise hi rakho, sirf default badlo
    template.parameters[key] = {
      ...(existing || {}),
      defaultValue: { value },
      valueType: def.valueType,
      description: def.description,
    };
    changed.push({ key, from: current === undefined ? null : current, to: value });
  }

  if (changed.length === 0) return { changed: [] };

  try {
    await rc.validateTemplate(template);
    // etag ke saath publish — beech mein kisi aur ne badla toh fail
    const published = await rc.publishTemplate(template);
    logger.info(`Config changed by ${email}: ${JSON.stringify(changed)}`);
    return { changed, version: published.version ? published.version.versionNumber : null };
  } catch (e) {
    if (String(e.code || e.message).includes("version-mismatch") ||
        String(e.message).includes("etag")) {
      throw new HttpsError("aborted", "Settings were changed elsewhere. Reload and try again.");
    }
    throw new HttpsError("internal", `Could not publish settings: ${e.message}`);
  }
});

/** Notifier: pause / resume / run / resend. */
exports.adminNotifier = onCall({ timeoutSeconds: 540, memory: "512MiB" }, async (request) => {
  const email = await requireAdmin(request);
  const { action, movieId } = request.data || {};
  const stateRef = getFirestore().doc(STATE_DOC);

  switch (action) {
    case "pause":
    case "resume":
      await stateRef.set(
        { paused: action === "pause", pausedBy: email, pausedAt: new Date() },
        { merge: true }
      );
      logger.info(`Notifier ${action}d by ${email}`);
      return { paused: action === "pause" };

    case "run":
      return await checkAndNotify({ trigger: `manual:${email}` });

    case "resend": {
      const id = String(movieId || "").trim();
      if (!/^\d+$/.test(id)) throw new HttpsError("invalid-argument", "Movie ID must be a number.");
      const m = await findMovie(id);
      if (!m) throw new HttpsError("not-found", `Movie ${id} not found.`);
      const messageId = await sendAndRecord({
        topicKey: "all",
        title: "🎬 New Movie Added!",
        body: `${m.name} is now streaming on ShortTV`,
        data: movieData(m),
        source: "admin",
        sentBy: email,
      });
      return { messageId, movieName: m.name };
    }

    case "engage_pause":
    case "engage_resume":
      await getFirestore().doc(ENGAGE_DOC).set(
        { paused: action === "engage_pause", pausedBy: email, pausedAt: new Date() },
        { merge: true }
      );
      logger.info(`Daily pushes ${action === "engage_pause" ? "paused" : "resumed"} by ${email}`);
      return { paused: action === "engage_pause" };

    case "engage_test": {
      // Sirf test devices ko — real users ko kabhi nahi
      const live = Object.keys(SLOTS).filter((k) => SLOTS[k].scheduled !== false);
      const slotKey = live.includes(request.data.slot) ? request.data.slot : randomOf(live);
      return await runEngagement(slotKey, { target: "debug", force: true, sentBy: email });
    }

    case "catalog_pause":
    case "catalog_resume":
      logger.info(`Auto catalogue ${action === "catalog_pause" ? "paused" : "resumed"} by ${email}`);
      return await catalog.setPaused(action === "catalog_pause", email);

    case "catalog_remove": {
      const id = String(movieId || "").trim();
      if (!/^\d+$/.test(id)) throw new HttpsError("invalid-argument", "Video ID must be a number.");
      const removed = await catalog.removeMovie(id, email);
      if (!removed) throw new HttpsError("not-found", `Video ${id} not found.`);
      return removed;
    }

    case "catalog_run":
      return await catalog.checkAndFill({ trigger: `manual:${email}`, force: true });

    default:
      throw new HttpsError("invalid-argument", "Unknown action.");
  }
});

// ───────────────────────── Login ─────────────────────────

const DUMMY_HASH = hashPassword(crypto.randomBytes(16).toString("hex"));

exports.adminLogin = onCall(async (request) => {
  const { username, password } = request.data || {};
  const user = String(username || "").trim();
  const pass = String(password || "");
  if (!user || !pass || user.length > 100 || pass.length > 200) {
    throw new HttpsError("invalid-argument", "Enter username and password.");
  }

  const db = getFirestore();
  // Lockout username pe — chahe admin ho ya na ho (warna pata chalta hai kaun exist karta hai)
  const attemptsRef = db.collection(LOGIN_ATTEMPTS).doc(sha256(user.toLowerCase()));
  const attemptsSnap = await attemptsRef.get();
  const attempts = attemptsSnap.exists ? attemptsSnap.data() : {};
  const lockedUntil = attempts.lockedUntil ? attempts.lockedUntil.toMillis() : 0;
  if (lockedUntil > Date.now()) {
    const mins = Math.ceil((lockedUntil - Date.now()) / 60000);
    throw new HttpsError("resource-exhausted", `Too many wrong attempts. Try again in ${mins} min.`);
  }

  const adminSnap = await findAdminDoc(user);
  const admin = adminSnap ? adminSnap.data() : null;

  let ok = false;
  let migrate = false;
  if (admin && admin.disabled !== true) {
    if (typeof admin.password === "string" && admin.password.length > 0) {
      // Console mein naya/plain password — match ho toh hash karke hatao
      ok = safeEqual(pass, admin.password);
      migrate = ok;
    } else if (admin.passwordHash) {
      ok = verifyHash(pass, admin.passwordHash);
    }
  } else {
    // Admin nahi mila — phir bhi same time lagao (timing se pata na chale)
    verifyHash(pass, DUMMY_HASH);
  }

  if (!ok) {
    const fails = (attempts.fails || 0) + 1;
    await attemptsRef.set(
      fails >= MAX_FAILS
        ? { fails: 0, lockedUntil: new Date(Date.now() + LOCKOUT_MS) }
        : { fails, lockedUntil: null },
      { merge: true }
    );
    logger.warn(`Failed admin login for "${user}" (${fails})`);
    throw new HttpsError("permission-denied", "Wrong username or password.");
  }

  const now = new Date();
  if (migrate) {
    await adminSnap.ref.update({
      passwordHash: hashPassword(pass),
      password: FieldValue.delete(),
      passwordChangedAt: now,
    });
  }
  await attemptsRef.delete().catch(() => {});

  const token = crypto.randomBytes(32).toString("base64url");
  const displayName = String(admin.username || admin.id || adminSnap.id);
  await db.collection(SESSIONS).doc(sha256(token)).set({
    username: displayName,
    adminDocId: adminSnap.id,
    // Password migration ke baad bana session — usse 1ms baad maano
    createdAt: new Date(now.getTime() + 1),
    expiresAt: new Date(now.getTime() + SESSION_MS),
  });
  await adminSnap.ref.update({ lastLoginAt: now });
  logger.info(`Admin login: ${displayName}`);

  return { session: token, username: displayName, expiresAt: now.getTime() + SESSION_MS };
});

exports.adminLogout = onCall(async (request) => {
  const token = String((request.data || {}).session || "");
  if (token) {
    await getFirestore().collection(SESSIONS).doc(sha256(token)).delete().catch(() => {});
  }
  return { ok: true };
});
