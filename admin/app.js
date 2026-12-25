import { initializeApp } from "https://www.gstatic.com/firebasejs/11.0.2/firebase-app.js";
import {
  getFunctions,
  httpsCallable,
} from "https://www.gstatic.com/firebasejs/11.0.2/firebase-functions.js";

// Web config public hota hai — login + har action ka check server pe hota hai
const app = initializeApp({
  apiKey: "AIzaSyCOjO0NqznbDt_m3dGA9HC7_HQxZHyCg_8",
  authDomain: "replog-42534.firebaseapp.com",
  projectId: "replog-42534",
  storageBucket: "replog-42534.firebasestorage.app",
  messagingSenderId: "925532630686",
  appId: "1:925532630686:web:c19bee651b6446bc02558f",
});
const fns = getFunctions(app, "us-central1");

// ── Session (Firestore `admins` login) ──
const SESSION_KEY = "shorttv_admin_session";

function getSession() {
  try {
    const s = JSON.parse(localStorage.getItem(SESSION_KEY) || "null");
    if (s && s.token && s.expiresAt > Date.now()) return s;
  } catch (_) {}
  clearSession();
  return null;
}
function saveSession(s) {
  try { localStorage.setItem(SESSION_KEY, JSON.stringify(s)); } catch (_) {}
}
function clearSession() {
  try { localStorage.removeItem(SESSION_KEY); } catch (_) {}
}

/** Har admin call ke saath session bhejo; expire ho toh login pe wapas */
async function call(name, data = {}, timeout = 70000) {
  const s = getSession();
  try {
    const r = await httpsCallable(fns, name, { timeout })({ ...data, session: s ? s.token : "" });
    return r.data;
  } catch (e) {
    if (e.code === "functions/unauthenticated") {
      clearSession();
      showLogin(e.message);
    }
    throw e;
  }
}

const $ = (id) => document.getElementById(id);
let overview = null;

// ───────────────────────── Views ─────────────────────────

function show(view) {
  for (const v of ["loading", "login", "app"]) {
    $(`view-${v}`).hidden = v !== view;
  }
}

function toast(msg, isError = false) {
  const t = $("toast");
  t.textContent = msg;
  t.classList.toggle("error", isError);
  t.hidden = false;
  clearTimeout(toast._t);
  toast._t = setTimeout(() => (t.hidden = true), isError ? 7000 : 3500);
}

function errMsg(e) {
  // Functions error: "functions/permission-denied" + message
  if (e && e.code === "functions/unavailable") return "Server is unreachable. Check your internet and try again.";
  return (e && e.message) || "Something went wrong.";
}

/** Button ko busy rakho jab tak kaam chal raha hai — double click se double send nahi */
async function busy(btn, fn) {
  if (btn.disabled) return;
  const label = btn.textContent;
  btn.disabled = true;
  btn.textContent = "Working…";
  try {
    return await fn();
  } finally {
    btn.disabled = false;
    btn.textContent = label;
  }
}

function confirmDialog({ title, text, requireType = false, okLabel = "Confirm" }) {
  const d = $("confirm");
  $("confirm-title").textContent = title;
  $("confirm-text").textContent = text;
  $("confirm-ok").textContent = okLabel;
  $("confirm-type-wrap").hidden = !requireType;
  const typed = () => $("confirm-type").value.trim().toUpperCase() === "SEND";
  const input = $("confirm-type");
  const okBtn = $("confirm-ok");
  input.value = "";
  // "SEND" likhne tak Confirm band — pata rahe kya karna hai
  okBtn.disabled = requireType;
  input.oninput = () => (okBtn.disabled = requireType && !typed());
  $("confirm-cancel").onclick = () => d.close("cancel");
  return new Promise((resolve) => {
    d.onclose = () => {
      okBtn.disabled = false;
      resolve(d.returnValue === "ok" && (!requireType || typed()));
    };
    d.returnValue = "";
    d.showModal();
    if (requireType) input.focus();
  });
}

function timeAgo(ms) {
  if (!ms) return "—";
  const s = Math.round((Date.now() - ms) / 1000);
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  return new Date(ms).toLocaleString();
}

// ───────────────────────── Login ─────────────────────────

function showLogin(message) {
  overview = null;
  $("login-error").hidden = !message;
  $("login-error").textContent = message || "";
  $("login-pass").value = "";
  show("login");
}

$("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const btn = $("btn-login");
  await busy(btn, async () => {
    $("login-error").hidden = true;
    const username = $("login-user").value.trim();
    const password = $("login-pass").value;
    if (!username || !password) return;
    try {
      const r = await httpsCallable(fns, "adminLogin")({ username, password });
      saveSession({ token: r.data.session, username: r.data.username, expiresAt: r.data.expiresAt });
      $("login-pass").value = "";
      await openDashboard();
    } catch (err) {
      $("login-error").textContent = errMsg(err);
      $("login-error").hidden = false;
    }
  });
});

document.querySelectorAll(".js-signout").forEach((b) =>
  b.addEventListener("click", async () => {
    const s = getSession();
    clearSession();
    showLogin();
    if (s) httpsCallable(fns, "adminLogout")({ session: s.token }).catch(() => {});
  })
);

async function openDashboard() {
  show("loading");
  try {
    overview = await call("adminOverview");
    const name = overview.username || getSession()?.username || "";
    $("user-email").textContent = name;
    $("user-avatar").textContent = (name[0] || "A").toUpperCase();
    render();
    show("app");
  } catch (e) {
    if (e.code !== "functions/unauthenticated") showLogin(errMsg(e));
  }
}

// Startup: valid session ho toh seedha dashboard
if (getSession()) openDashboard();
else showLogin();

async function refresh() {
  try {
    overview = await call("adminOverview");
    render();
  } catch (e) {
    if (e.code !== "functions/unauthenticated") toast(errMsg(e), true);
  }
}
document.querySelectorAll(".js-refresh").forEach((b) => b.addEventListener("click", refresh));

// ───────────────────────── Sidebar nav ─────────────────────────

const PAGES = {
  push: ["Notifications", "Send push notifications to your users"],
  settings: ["App settings", "Ads and backend, without an app update"],
  notifier: ["Auto notifier", "Automatic “New Movie” pushes"],
  catalog: ["Auto catalogue", "New videos added from YouTube every day"],
};

function setNavOpen(open) {
  $("view-app").classList.toggle("nav-open", open);
}
$("menu-btn").addEventListener("click", () => setNavOpen(true));
$("sb-backdrop").addEventListener("click", () => setNavOpen(false));
document.addEventListener("keydown", (e) => e.key === "Escape" && setNavOpen(false));

document.querySelectorAll(".tab").forEach((tab) =>
  tab.addEventListener("click", () => {
    const key = tab.dataset.tab;
    document.querySelectorAll(".tab").forEach((t) => t.classList.toggle("active", t === tab));
    document.querySelectorAll(".panel").forEach((p) => (p.hidden = p.id !== `tab-${key}`));
    $("page-title").textContent = PAGES[key][0];
    $("page-sub").textContent = PAGES[key][1];
    setNavOpen(false); // phone pe menu band
    window.scrollTo({ top: 0 });
  })
);

function render() {
  renderEngagement();
  renderHistory();
  renderConfig();
  renderNotifier();
  renderCatalog();
}

// ───────────────────────── Push ─────────────────────────

let pushTarget = "debug";
let lookedUpMovie = null; // {id, name} — sirf current input ke liye valid

for (const id of ["push-title", "push-body"]) {
  $(id).addEventListener("input", updatePreview);
}
$("push-movie").addEventListener("input", () => {
  lookedUpMovie = null;
  $("movie-info").textContent = "";
  updatePreview();
});

function updatePreview() {
  const title = $("push-title").value.trim();
  const body = $("push-body").value.trim();
  $("pv-title").textContent = title || "🎬 New Movie Added!";
  $("pv-body").textContent = body || "Peddi is now streaming on ShortTV";
  document.querySelectorAll(".counter").forEach((c) => {
    const el = $(c.dataset.for);
    c.textContent = `${el.value.length}/${el.maxLength}`;
  });
  const mid = $("push-movie").value.trim();
  $("pv-action").textContent = mid
    ? `opens movie ${mid}${lookedUpMovie ? ` — “${lookedUpMovie.name}”` : ""}`
    : "opens the app";
}

$("btn-lookup").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const id = $("push-movie").value.trim();
    if (!/^\d+$/.test(id)) {
      $("movie-info").textContent = "Enter a numeric movie ID.";
      return;
    }
    try {
      lookedUpMovie = await call("adminLookupMovie", { movieId: id });
      $("movie-info").textContent = `✓ ${lookedUpMovie.name}`;
    } catch (err) {
      lookedUpMovie = null;
      $("movie-info").textContent = errMsg(err);
    }
    updatePreview();
  })
);

document.querySelectorAll("#push-target button").forEach((b) =>
  b.addEventListener("click", () => {
    pushTarget = b.dataset.value;
    document.querySelectorAll("#push-target button").forEach((x) => x.classList.toggle("active", x === b));
    $("target-hint").textContent =
      pushTarget === "all"
        ? "Goes to every user who allowed notifications. Can't be undone."
        : "Only phones running a debug build receive this.";
  })
);

$("btn-send").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const title = $("push-title").value.trim();
    const body = $("push-body").value.trim();
    const movieId = $("push-movie").value.trim();
    if (!title || !body) return toast("Title and message are required.", true);
    if (movieId && !/^\d+$/.test(movieId)) return toast("Movie ID must be a number.", true);

    if (pushTarget === "all") {
      const ok = await confirmDialog({
        title: "Send to ALL users?",
        text: `“${title}” will go to every ShortTV user right now. This can't be undone.`,
        requireType: true,
        okLabel: "Send to all",
      });
      if (!ok) return;
    }

    try {
      const res = await call("adminSendPush", { title, body, target: pushTarget, movieId: movieId || null });
      toast(pushTarget === "all" ? "Sent to all users." : "Sent to test devices.");
      if (res.movieName) $("movie-info").textContent = `✓ ${res.movieName}`;
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

function renderHistory() {
  const list = $("push-history");
  list.textContent = "";
  const pushes = overview.pushes || [];
  if (!pushes.length) {
    list.innerHTML = '<div class="empty">No notifications sent yet.</div>';
    return;
  }
  for (const p of pushes) {
    const item = document.createElement("div");
    item.className = "h-item";
    const title = document.createElement("div");
    title.className = "h-title";
    title.textContent = p.title;
    const tgt = document.createElement("span");
    tgt.className = `badge ${p.target}`;
    tgt.textContent = p.target === "all" ? "All users" : "Test";
    title.append(tgt);
    if (p.source === "auto" || p.source === "engage") {
      const a = document.createElement("span");
      a.className = `badge ${p.source}`;
      a.textContent = p.source === "engage" ? "Daily" : "Auto";
      title.append(a);
    }
    const body = document.createElement("div");
    body.className = "h-body";
    body.textContent = p.body + (p.movieId ? ` · movie ${p.movieId}` : "");
    const meta = document.createElement("div");
    meta.className = "h-meta";
    meta.textContent = `${timeAgo(p.sentAt)}${p.sentBy ? `\n${p.sentBy}` : ""}`;
    meta.style.whiteSpace = "pre-line";
    item.append(title, meta, body);
    list.append(item);
  }
}

// ───────────────────────── Settings ─────────────────────────

const AD_FIELDS = ["shorts_ad_every", "home_ad_every_rows", "movie_interstitial_enabled", "streak_enabled", "reminders_enabled", "base_url"];
const RATE_FIELDS = ["rate_prompt_enabled", "rate_prompt_min_opens", "rate_prompt_title", "rate_prompt_message"];
const CFG_FIELDS = [...AD_FIELDS, ...RATE_FIELDS];

function cfgCurrent(key) {
  const c = overview.config[key];
  if (c.type === "bool") return c.isSet ? c.value === "true" : c.def;
  if (c.type === "int") return c.isSet ? Number(c.value) : c.def;
  return c.value || "";
}

function renderConfig(fields = CFG_FIELDS) {
  for (const key of fields) {
    const el = $(`cfg-${key}`);
    const c = overview.config[key];
    if (c.type === "bool") el.checked = cfgCurrent(key);
    else el.value = cfgCurrent(key);
    el.classList.remove("changed");
    if (!c.isSet && (c.type === "int" || c.type === "bool")) {
      el.title = `Not set yet — the app uses its built-in default (${c.def}).`;
    }
  }
  renderRateExtras();
}

function collectChanges(fields = AD_FIELDS) {
  const changes = {};
  for (const key of fields) {
    const el = $(`cfg-${key}`);
    const c = overview.config[key];
    let v;
    if (c.type === "bool") v = el.checked;
    else if (c.type === "int") v = el.value === "" ? NaN : Number(el.value);
    else if (c.type === "url") v = el.value.trim().replace(/\/+$/, "");
    else v = el.value.trim();
    // Set nahi hai toh field default dikhata hai — chhua nahi toh change nahi
    if (String(v) !== String(cfgCurrent(key))) changes[key] = v;
  }
  return changes;
}

for (const key of CFG_FIELDS) {
  const el = $(`cfg-${key}`);
  const group = RATE_FIELDS.includes(key) ? RATE_FIELDS : AD_FIELDS;
  el.addEventListener("input", () => {
    if (!overview) return;
    el.classList.toggle("changed", key in collectChanges(group));
    if (group === RATE_FIELDS) renderRatePreview();
  });
}

$("btn-reset-config").addEventListener("click", () => overview && renderConfig(AD_FIELDS));

$("btn-save-config").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const changes = collectChanges(AD_FIELDS);
    const keys = Object.keys(changes);
    if (!keys.length) return toast("Nothing changed.");
    for (const k of keys) {
      const c = overview.config[k];
      if (c.type === "int" && (!Number.isInteger(changes[k]) || changes[k] < c.min || changes[k] > c.max)) {
        return toast(`${k}: enter a whole number ${c.min}–${c.max}.`, true);
      }
    }
    const ok = await confirmDialog({
      title: "Save app settings?",
      text: keys.map((k) => `${k} → ${changes[k]}`).join("\n") +
        (keys.includes("base_url") ? "\n\nChanging the backend URL affects every user." : ""),
      okLabel: "Save",
    });
    if (!ok) return;
    try {
      const res = await call("adminSaveConfig", { values: changes });
      toast(res.changed.length ? `Saved ${res.changed.length} setting(s).` : "Nothing changed.");
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

// ───────────────────────── Rate popup ─────────────────────────

const RATE_DEFAULT_TITLE = "Enjoying ShortTV?";
const RATE_DEFAULT_BODY =
  "Rate us on the Play Store — it takes 5 seconds and helps us add more movies.";

function renderRatePreview() {
  $("rp-title").textContent = $("cfg-rate_prompt_title").value.trim() || RATE_DEFAULT_TITLE;
  $("rp-body").textContent = $("cfg-rate_prompt_message").value.trim() || RATE_DEFAULT_BODY;
}

function renderRateExtras() {
  const on = cfgCurrent("rate_prompt_enabled");
  const campaign = cfgCurrent("rate_prompt_campaign");
  const pill = $("rate-status");
  pill.textContent = on ? "On" : "Off";
  pill.className = `pill ${on ? "on" : "off"}`;
  $("rate-campaign-hint").textContent = campaign
    ? `Trigger #${campaign} is live. Users who already saw it won't see it again until you press “Show again to everyone”.`
    : "Not triggered yet. Turn it on and save, or press “Show again to everyone”.";
  renderRatePreview();
}

function validateInts(changes) {
  for (const [k, v] of Object.entries(changes)) {
    const c = overview.config[k];
    if (c.type === "int" && (!Number.isInteger(v) || v < c.min || v > c.max)) {
      toast(`${k}: enter a whole number ${c.min}–${c.max}.`, true);
      return false;
    }
  }
  return true;
}

$("btn-save-rate").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const changes = collectChanges(RATE_FIELDS);
    if (!Object.keys(changes).length) return toast("Nothing changed.");
    if (!validateInts(changes)) return;
    // Pehli baar on kiya aur campaign 0 hai — campaign 1 se shuru
    if (changes.rate_prompt_enabled === true && !cfgCurrent("rate_prompt_campaign")) {
      changes.rate_prompt_campaign = 1;
    }
    try {
      const res = await call("adminSaveConfig", { values: changes });
      toast(res.changed.length ? "Rate popup saved." : "Nothing changed.");
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

$("btn-trigger-rate").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    // Unsaved edits bhi saath mein bhejo, warna purana text dikhega
    const changes = collectChanges(RATE_FIELDS);
    if (!validateInts(changes)) return;
    const next = Number(cfgCurrent("rate_prompt_campaign") || 0) + 1;
    const ok = await confirmDialog({
      title: "Show the rate popup again?",
      text:
        "Every user who hasn't rated yet will see it once more, on their next app open after the update reaches them (up to ~1 hour). Users who already tapped “Rate” won't see it.",
      okLabel: "Show again",
    });
    if (!ok) return;
    try {
      await call("adminSaveConfig", {
        values: { ...changes, rate_prompt_enabled: true, rate_prompt_campaign: next },
      });
      toast(`Rate popup triggered (#${next}).`);
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

// ───────────────────────── Daily Hindi pushes ─────────────────────────

const SLOT_LABELS = {
  morning: "☀️ Good morning · Shorts",
  lunch: "🍱 Lunch · trending movie",
  evening: "🆕 Evening · new movie",
  prime: "🍿 Prime time · movie pick",
  night: "🌙 Night · thriller / horror",
};

function to12h(hhmm) {
  const [h, m] = hhmm.split(":").map(Number);
  return `${((h + 11) % 12) + 1}:${String(m).padStart(2, "0")} ${h < 12 ? "AM" : "PM"}`;
}

function renderEngagement() {
  const e = overview.engagement;
  if (!e) return;
  const pill = $("engage-status");
  pill.textContent = e.paused ? "Paused" : "Active";
  pill.className = `pill ${e.paused ? "off" : "on"}`;
  $("btn-toggle-engage").textContent = e.paused ? "Resume" : "Pause";

  const box = $("engage-slots");
  box.textContent = "";
  for (const slot of e.slots || []) {
    const el = document.createElement("div");
    el.className = "slot";
    const t = document.createElement("b");
    t.textContent = to12h(slot.time) + " IST";
    const l = document.createElement("span");
    l.textContent = SLOT_LABELS[slot.key] || slot.key;
    el.append(t, l);
    box.append(el);
  }

  $("e-last-run").textContent = timeAgo(e.lastRunAt);
  const r = e.lastResult;
  $("e-last-result").textContent = !r
    ? "Not run yet"
    : r.error
      ? `Error: ${r.error}`
      : r.skipped
        ? `${r.slot}: skipped (${r.skipped})`
        : `${r.slot}: sent “${r.title}”`;
}

$("btn-toggle-engage").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const pause = !overview.engagement.paused;
    try {
      await call("adminNotifier", { action: pause ? "engage_pause" : "engage_resume" });
      toast(pause ? "Daily notifications paused." : "Daily notifications resumed.");
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

$("btn-test-engage").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    try {
      const r = await call("adminNotifier", { action: "engage_test" });
      toast(`Test sent: ${r.title} — ${r.body}`);
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

// ───────────────────────── Notifier ─────────────────────────

function renderNotifier() {
  const n = overview.notifier;
  const pill = $("notifier-status");
  pill.textContent = n.running ? "Checking…" : n.paused ? "Paused" : "Active";
  pill.className = `pill ${n.paused ? "off" : "on"}`;
  $("btn-toggle-notifier").textContent = n.paused ? "Resume" : "Pause";
  $("pause-hint").hidden = !n.paused;
  $("n-last-id").textContent = n.lastMovieId ?? "—";
  $("n-last-run").textContent = timeAgo(n.lastRunAt);
  $("n-last-result").textContent = describeResult(n.lastResult);
}

function describeResult(r) {
  if (!r) return "—";
  if (r.error) return `Error: ${r.error}`;
  if (r.skipped) return "Skipped (already running)";
  if (r.initialized) return "Started tracking";
  if (r.skippedWhilePaused) return `${r.skippedWhilePaused} new movie(s) not announced (paused)`;
  if (r.sent) return `Announced ${r.sent} new movie(s)`;
  return r.note || "No new movies";
}

$("btn-toggle-notifier").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const pause = !overview.notifier.paused;
    try {
      await call("adminNotifier", { action: pause ? "pause" : "resume" });
      toast(pause ? "Notifier paused." : "Notifier resumed.");
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

$("btn-run-notifier").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    try {
      const r = await call("adminNotifier", { action: "run" });
      toast(describeResult(r), !!r.error);
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

$("btn-resend").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const id = $("resend-movie").value.trim();
    if (!/^\d+$/.test(id)) return toast("Enter a numeric movie ID.", true);
    const ok = await confirmDialog({
      title: "Re-send to ALL users?",
      text: `The "New Movie Added" push for movie ${id} will go to every user.`,
      requireType: true,
      okLabel: "Send to all",
    });
    if (!ok) return;
    try {
      const r = await call("adminNotifier", { action: "resend", movieId: id });
      toast(`Sent: ${r.movieName}`);
      $("resend-movie").value = "";
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

// ───────────────────────── Auto catalogue ─────────────────────────

function describeCatalog(r) {
  if (!r) return "Not run yet";
  if (r.skipped) return `Skipped (${r.skipped})`;
  const parts = [];
  const added = Object.entries(r.added || {}).map(([k, v]) => `${k} +${v}`);
  if (added.length) parts.push(`Added ${r.addedTotal}: ${added.join(", ")}`);
  else if (!r.error) parts.push("Nothing new found");
  if (r.removed) parts.push(`removed ${r.removed} dead`);
  if ((r.pruned || 0) + (r.retired || 0)) parts.push(`retired ${(r.pruned || 0) + (r.retired || 0)}`);
  if (r.error) parts.push(`Error: ${r.error}`);
  return parts.join(" · ");
}

function renderCatalog() {
  const c = overview.catalog;
  if (!c) return;
  const pill = $("catalog-status");
  pill.textContent = c.running ? "Running…" : c.paused ? "Paused" : c.imported ? "Active" : "Not set up";
  pill.className = `pill ${c.paused || !c.imported ? "off" : "on"}`;
  $("btn-toggle-catalog").textContent = c.paused ? "Resume" : "Pause";
  $("c-last-run").textContent = timeAgo(c.lastRunAt);
  $("c-last-result").textContent = describeCatalog(c.lastResult);
  $("c-api-url").textContent = c.apiUrl || "—";
  $("catalog-notes").textContent = ((c.lastResult && c.lastResult.notes) || []).join("\n");

  const box = $("catalog-cats");
  box.textContent = "";
  for (const cat of c.categories || []) {
    const el = document.createElement("div");
    el.className = "slot";
    const n = document.createElement("b");
    n.textContent = cat.count;
    const l = document.createElement("span");
    l.textContent = cat.name;
    el.append(n, l);
    box.append(el);
  }

  // Newest videos, each with its own Remove button
  const list = $("catalog-recent");
  list.textContent = "";
  for (const m of c.recent || []) {
    const item = document.createElement("div");
    item.className = "h-item";
    const title = document.createElement("div");
    title.className = "h-title";
    const link = document.createElement("a");
    link.href = m.url;
    link.target = "_blank";
    link.rel = "noopener noreferrer";
    link.textContent = m.name;
    link.style.color = "inherit";
    title.append(link);
    const body = document.createElement("div");
    body.className = "h-body";
    body.textContent = `ID ${m.id} · ${m.category}`;
    const meta = document.createElement("div");
    meta.className = "h-meta";
    const btn = document.createElement("button");
    btn.className = "btn btn-ghost btn-sm";
    btn.textContent = "Remove";
    btn.addEventListener("click", () => removeVideo(btn, m.id, m.name));
    meta.append(btn);
    item.append(title, meta, body);
    list.append(item);
  }
}

async function removeVideo(btn, id, name) {
  const ok = await confirmDialog({
    title: "Remove this video?",
    text: `${name ? `“${name}”` : `Video ${id}`} (ID ${id}) will disappear from the app for all users.`,
    okLabel: "Remove",
  });
  if (!ok) return;
  await busy(btn, async () => {
    try {
      const r = await call("adminNotifier", { action: "catalog_remove", movieId: String(id) }, 120000);
      toast(r.already ? `Already removed: ${r.name}` : `Removed: ${r.name}`);
      $("remove-movie").value = "";
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  });
}

$("btn-remove-movie").addEventListener("click", (e) => {
  const id = $("remove-movie").value.trim();
  if (!/^\d+$/.test(id)) return toast("Enter a numeric video ID.", true);
  const known = ((overview.catalog && overview.catalog.recent) || []).find((m) => String(m.id) === id);
  removeVideo(e.currentTarget, id, known ? known.name : "");
});

$("btn-toggle-catalog").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    const pause = !overview.catalog.paused;
    try {
      await call("adminNotifier", { action: pause ? "catalog_pause" : "catalog_resume" });
      toast(pause ? "Auto catalogue paused." : "Auto catalogue resumed.");
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

$("btn-run-catalog").addEventListener("click", (e) =>
  busy(e.currentTarget, async () => {
    try {
      const r = await call("adminNotifier", { action: "catalog_run" }, 540000);
      toast(describeCatalog(r), !!r.error);
      await refresh();
    } catch (err) {
      toast(errMsg(err), true);
    }
  })
);

updatePreview();
