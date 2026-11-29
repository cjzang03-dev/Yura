import { initScene, setTest, setPlace, placeForMode, sceneState, findCity, refreshScene } from "./scene.js";
import { startBlinking, smile } from "./avatar.js";
import { think, listModels, BrainError, DEFAULT_MODEL, CLAUDE_MODELS, DEFAULT_CLAUDE_MODEL } from "./brain.js";
import { runAbilities, applyGlow } from "./abilities.js";
import { buildPersona, parseReply } from "./persona.js";
import * as voice from "./voice.js";
import { store } from "./store.js";
import { initOrb } from "./orb.js";
import * as life from "./life.js";
import { openLink } from "./links.js";
import { startReminders, startRoutine, startCheckIns, openingLine, holdPlace, notify, askNotify, notifyAllowed, canNotify } from "./routine.js";
import { askPin, hasPin, setPin, removePin } from "./lock.js";

const $ = (id) => document.getElementById(id);
const MODES = ["normal", "teacher", "business", "translator", "roast", "dnd"];
const HISTORY_SENT = 24; // messages the brain sees each time
const HISTORY_KEPT = 80; // messages kept on this device

/* ---------- settings ---------- */
const DEFAULTS = {
  key: "", model: DEFAULT_MODEL, voice: "", rate: 1, pitch: 1.1, listen: "en-US",
  captions: true, roast: "medium", fx: "on", city: "", lat: null, lon: null,
  voiceout: true, rules: [], wishlist: [], glow: "purple",
  brain: "gemini", claudeKey: "", claudeModel: DEFAULT_CLAUDE_MODEL, effort: "low",
  contacts: [], routine: true, background: false,
};


let settings = { ...DEFAULTS, ...store.get("settings", {}) };
const saveSettings = () => store.set("settings", settings);

/* ---------- state ---------- */
let mode = MODES.includes(store.get("mode")) ? store.get("mode") : "normal";
let chat = store.get("chat", []);
let busy = false;

function setMode(m) {
  if (!MODES.includes(m)) return;
  mode = m;
  document.documentElement.dataset.mode = m;
  store.set("mode", m);
  placeForMode(m);
}

/* ---------- chat rendering ---------- */
function escapeHtml(s) {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

// Small, safe markdown: bold, italics, code, lists, paragraphs.
function renderText(text) {
  const inline = (s) => escapeHtml(s)
    .replace(/`([^`]+)`/g, "<code>$1</code>")
    .replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
    .replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<i>$2</i>");
  const out = [];
  let list = null;
  for (const line of text.split("\n")) {
    const ul = line.match(/^\s*[-•*]\s+(.*)/);
    const ol = line.match(/^\s*\d+[.)]\s+(.*)/);
    if (ul || ol) {
      const tag = ul ? "ul" : "ol";
      if (!list || list.tag !== tag) { if (list) out.push(`</${list.tag}>`); list = { tag }; out.push(`<${tag}>`); }
      out.push(`<li>${inline((ul || ol)[1])}</li>`);
      continue;
    }
    if (list) { out.push(`</${list.tag}>`); list = null; }
    if (line.trim()) out.push(`<p>${inline(line)}</p>`);
  }
  if (list) out.push(`</${list.tag}>`);
  return out.join("");
}

function addBubble(role, text, extra = "") {
  const d = document.createElement("div");
  d.className = `msg ${role} ${extra}`.trim();
  if (role === "hiro") d.textContent = text;
  else d.innerHTML = renderText(text);
  $("msgs").appendChild(d);
  $("msgs").scrollTop = $("msgs").scrollHeight;
  return d;
}

// A small note from Yura (changes, reminders), with an optional open button.
function addNote(note) {
  const d = addBubble("yura", note.text, "note");
  if (note.link) {
    if (!note.text) d.innerHTML = "";
    const a = document.createElement("a");
    a.className = `open-btn${note.link.calendar ? " soft" : ""}`;
    a.href = note.link.url; a.target = "_blank"; a.rel = "noopener";
    a.textContent = note.link.label;
    if (note.text) d.appendChild(document.createElement("br"));
    d.appendChild(a);
  }
  return d;
}

function renderChat() {
  $("msgs").innerHTML = "";
  if (!chat.length) greet();
  for (const m of chat) addBubble(m.role, m.text);
  if (chat.length) document.body.classList.add("chatted");
}

function greet() {
  const h = new Date().getHours();
  const hi = h < 5 ? "Still awake, Hiro? Hmph… I'm here." :
    h < 12 ? "Good morning, Hiro! 💜" : h < 17 ? "Good afternoon, Hiro! 💜" : "Good evening, Hiro! 💜";
  const hasBrain = settings.key || settings.claudeKey;
  if (!hasBrain && globalThis.YURA_DEMO) {
    addBubble("yura", `${hi} This is my **preview**, so I only know a few tricks. Try typing or saying **"roast me"**, **"let's go for a walk"**, **"let's get coffee"**, **"talk slower"**, **"call me Chief"**, **"teach me marketing"**, or **"open Spotify"**. Paste your Gemini key in ⚙️ Settings to talk to the real me.`);
    return;
  }
  addBubble("yura", hasBrain
    ? `${openingLine()} Tap me or press Space to talk, or just type here.`
    : `${hi} I'm Yura. To wake my brain up, open **Settings** (top right) and paste your free Gemini key. Then we can talk properly.`);
}

function remember(role, text) {
  chat.push({ role, text, at: Date.now() });
  if (chat.length > HISTORY_KEPT) chat = chat.slice(-HISTORY_KEPT);
  store.set("chat", chat);
}

/* ---------- caption ---------- */
let captionTimer = null;
function showCaption(text) {
  clearTimeout(captionTimer);
  if (!settings.captions) return;
  $("caption").textContent = voice.speakable(text) || text;
  $("caption").classList.add("show");
}
function hideCaption(delay = 2500) {
  clearTimeout(captionTimer);
  captionTimer = setTimeout(() => $("caption").classList.remove("show"), delay);
}

/* ---------- talking to the brain ---------- */
const ERRORS = {
  nokey: "Humph, I can't think without my brain key, Hiro. Open **Settings** and paste your free Gemini key first.",
  badkey: "That key doesn't seem to work. Could you check it in **Settings**? Copy it again from aistudio.google.com/apikey.",
  quota: "I'm out of energy for now. The free brain has a limit. Give me a little while (or until tomorrow) and try again. 😴",
  credits: "My Claude brain is out of credits, Hiro. Top up at console.anthropic.com, or switch me back to Gemini in **Settings**.",
  busy: "My brain is a bit overloaded right now. Try again in a minute?",
  model: "My brain model isn't available. Open **Settings → Find models** and pick another one.",
  offline: "I can't reach the internet right now. Check your connection and try again.",
  blocked: "I can't answer that one, Hiro. Let's talk about something else?",
  empty: "Hmm… my mind went blank for a second. Can you say that again?",
  other: "Something went wrong in my head. Try again in a moment?",
};

async function send(text) {
  text = text.trim();
  if (!text || busy) return;
  busy = true;
  $("send").disabled = true;
  voice.stopSpeaking();
  document.body.classList.add("chatted");
  addBubble("hiro", text);
  remember("hiro", text);
  const typing = addBubble("yura", "");
  typing.innerHTML = '<div class="typing"><i></i><i></i><i></i></div>';
  $("presence").textContent = "· thinking…";

  try {
    const system = buildPersona({ settings, mode, scene: sceneState() });
    const raw = await think({ settings, system, history: chat.slice(-HISTORY_SENT) });
    const reply = parseReply(raw);
    if (reply.mode && reply.mode !== mode) setMode(reply.mode);
    if (reply.place && reply.place !== sceneState().place && setPlace(reply.place)) holdPlace();
    const changes = await runAbilities(reply.actions, abilityCtx);
    if ($("settings").open) openSettings();
    typing.innerHTML = renderText(reply.text);
    for (const c of changes) addNote(c);
    // Open the first thing she was asked to open (a button stays in the chat too).
    const toOpen = changes.find((c) => c.link && !c.link.calendar);
    if (toOpen) openLink(toOpen.link.url);
    remember("yura", reply.text);
    $("msgs").scrollTop = $("msgs").scrollHeight;
    if (reply.mood === "happy" || reply.mood === "laugh") smile(reply.mood === "laugh" ? 2200 : 1400);
    await say(reply.text, reply.mood);
  } catch (err) {
    const kind = err instanceof BrainError ? err.kind : "other";
    typing.innerHTML = renderText(ERRORS[kind] || ERRORS.other);
    typing.classList.add("error");
    console.warn("Yura brain error:", err);
    if (kind === "nokey" || kind === "badkey") openSettings();
    await say(voice.speakable(ERRORS[kind] || ERRORS.other), "gentle");
  } finally {
    busy = false;
    $("send").disabled = false;
    $("presence").textContent = "· online";
  }
}

// Speak a reply. Long answers: say the start, the rest is in the chat.
async function say(text, mood) {
  if (mode === "dnd") return;
  let spoken = voice.speakable(text);
  if (!spoken) return;
  if (!settings.voiceout) { showCaption(spoken); hideCaption(Math.min(9000, 2500 + spoken.length * 45)); return; }
  if (spoken.length > 420) {
    const first = (spoken.match(/[^.!?]+[.!?]+/g) || [spoken]).slice(0, 2).join(" ");
    spoken = `${first} The rest is in the chat, Hiro.`;
  }
  showCaption(spoken);
  await voice.speak(spoken, { voiceName: settings.voice, rate: settings.rate, pitch: settings.pitch, mood });
  hideCaption();
}

/* ---------- abilities ---------- */
const abilityCtx = {
  settings, voice, findCity, refreshScene,
  save: () => saveSettings(),
  onLife: () => renderToday(),
};

/* ---------- Today: plan and reminders ---------- */
function showTab(which) {
  const today = which === "today";
  $("tabChat").classList.toggle("active", !today); $("tabChat").setAttribute("aria-selected", String(!today));
  $("tabToday").classList.toggle("active", today); $("tabToday").setAttribute("aria-selected", String(today));
  $("msgs").hidden = today; $("form").hidden = today; $("today").hidden = !today;
  if (today) renderToday();
}

function renderToday() {
  $("todayDate").textContent = new Date().toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric" });
  $("notifyBar").hidden = !canNotify() || notifyAllowed() || Notification.permission === "denied";
  const now = life.dayKey();
  const tasks = life.listTasks();
  $("taskList").innerHTML = tasks.length ? "" : '<li class="empty">Nothing planned. Ask Yura to “plan my day”.</li>';
  for (const t of tasks) {
    const li = document.createElement("li");
    li.className = `${t.done ? "done" : ""} ${!t.done && t.date < now ? "late" : ""}`;
    const when = t.date === now ? (t.time || "today") : `${t.date === life.parseDay("tomorrow") ? "tomorrow" : t.date}${t.time ? ` ${t.time}` : ""}`;
    li.innerHTML = `<input type="checkbox" ${t.done ? "checked" : ""} aria-label="Done"><span class="txt">${escapeHtml(t.text)}</span><span class="when">${escapeHtml(when)}</span><button class="x" aria-label="Delete">✕</button>`;
    li.querySelector("input").onchange = async (e) => { await life.setTaskDoneById(t.id, e.target.checked); renderToday(); };
    li.querySelector(".x").onclick = async () => { await life.removeTaskById(t.id); renderToday(); };
    $("taskList").appendChild(li);
  }
  const rems = life.listReminders();
  $("remList").innerHTML = rems.length ? "" : '<li class="empty">No reminders.</li>';
  for (const r of rems) {
    const li = document.createElement("li");
    li.innerHTML = `<span class="txt">⏰ ${escapeHtml(r.text)}</span><span class="when">${escapeHtml(life.niceWhen(r.at))}</span><a href="${life.calendarLink(r.text, r.at)}" target="_blank" rel="noopener" title="Add to Google Calendar">📅</a><button class="x" aria-label="Delete">✕</button>`;
    li.querySelector(".x").onclick = async () => { await life.removeReminderById(r.id); renderToday(); };
    $("remList").appendChild(li);
  }
  const open = tasks.filter((t) => !t.done && t.date <= now).length + rems.filter((r) => life.dayKey(new Date(r.at)) === now).length;
  $("todayCount").textContent = open ? String(open) : "";
}

// A reminder is due: Yura says it, shows it, and notifies if she's in the background.
function onReminder(r, late) {
  const line = late ? `Hiro, you missed a reminder from ${life.niceWhen(r.at)}: ${r.text}` : `Hiro! Reminder: ${r.text}`;
  addNote({ text: `⏰ ${line}` });
  if (document.hidden || !document.hasFocus()) notify("⏰ Yura", r.text);
  say(line, "serious");
  renderToday();
}

/* ---------- listening ---------- */
async function talk() {
  if (voice.isListening()) { voice.stopListening(); return; }
  voice.stopSpeaking();
  hideCaption(0);
  if (!voice.canListen) {
    addBubble("yura", "This browser can't hear me… I mean, hear *you*. Open me in **Chrome** to talk by voice, or just type. 💜", "note");
    return;
  }
  document.body.classList.add("listening");
  try {
    const heard = await voice.listen({ lang: settings.listen, onPartial: (t) => { $("input").value = t; } });
    document.body.classList.remove("listening");
    $("input").value = "";
    if (heard) await send(heard);
  } catch (err) {
    document.body.classList.remove("listening");
    const msg = /not-allowed|service-not-allowed/.test(err.message)
      ? "I need microphone permission to hear you. Allow the mic for this page in your browser, then try again."
      : /language-not-supported/.test(err.message)
        ? "Your browser can't listen in that language yet. Switch \"I speak in\" back to English in Settings."
        : /network/.test(err.message)
          ? "Listening needs the internet. Check your connection."
          : "I couldn't hear that. Try again?";
    addBubble("yura", msg, "note");
  }
}

/* ---------- settings sheet ---------- */
function fillVoices() {
  const sel = $("sVoice");
  const list = voice.voices();
  const chosen = voice.pickVoice(settings.voice);
  sel.innerHTML = list.length ? "" : "<option value=''>Default voice</option>";
  for (const v of list) {
    const o = document.createElement("option");
    o.value = v.name; o.textContent = `${v.name} (${v.lang})`;
    if (chosen && v.name === chosen.name) o.selected = true;
    sel.appendChild(o);
  }
}

function openSettings() {
  $("sKey").value = settings.key;
  $("sBrain").value = settings.brain;
  $("sClaudeKey").value = settings.claudeKey;
  $("sClaudeModel").innerHTML = Object.entries(CLAUDE_MODELS).map(([id, name]) => `<option value="${id}">${name}</option>`).join("");
  $("sClaudeModel").value = settings.claudeModel;
  $("sEffort").value = settings.effort;
  if (settings.brain === "claude") $("claudeBox").open = true;
  $("sModel").value = settings.model;
  $("sRate").value = settings.rate;
  $("sPitch").value = settings.pitch;
  $("sListen").value = settings.listen;
  $("sCaptions").checked = settings.captions;
  $("sRoast").value = settings.roast;
  $("sFx").value = settings.fx;
  $("sCity").value = settings.city;
  $("sVoiceout").checked = settings.voiceout;
  renderList("rulesList", settings.rules, "rules", "No rules yet. Ask Yura, e.g. “call me Chief”.");
  renderMemories();
  renderContacts();
  $("sBackground").checked = settings.background;
  $("sRoutine").checked = settings.routine;
  $("bgHelp").innerHTML = backgroundHelp();
  $("pinState").textContent = hasPin() ? "PIN is on: asked when Yura opens and before Settings." : "No PIN set. Anyone using this device can open Yura.";
  renderList("wishList", settings.wishlist, "wishlist", "Empty. When Yura can't do something, she can add it here.");
  fillVoices();
  if (!$("settings").open) $("settings").showModal();
}

function renderList(id, items = [], key, empty) {
  const ul = $(id);
  ul.innerHTML = "";
  if (!items.length) { ul.innerHTML = `<li class="empty">${empty}</li>`; return; }
  items.forEach((text, i) => {
    const li = document.createElement("li");
    li.innerHTML = `<span>${i + 1}. ${escapeHtml(text)}</span>`;
    const del = document.createElement("button");
    del.type = "button"; del.className = "textbtn"; del.textContent = "Delete";
    del.onclick = () => { settings[key].splice(i, 1); saveSettings(); openSettings(); };
    li.appendChild(del);
    ul.appendChild(li);
  });
}

function renderMemories() {
  const ul = $("memList");
  const mems = life.listMemories();
  ul.innerHTML = mems.length ? "" : '<li class="empty">Nothing yet. Tell Yura about yourself!</li>';
  mems.forEach((m, i) => {
    const li = document.createElement("li");
    li.innerHTML = `<span>${i + 1}. ${escapeHtml(m.text)}</span>`;
    const del = document.createElement("button");
    del.type = "button"; del.className = "textbtn"; del.textContent = "Forget";
    del.onclick = async () => { await life.forgetMemory(i + 1); renderMemories(); };
    li.appendChild(del); ul.appendChild(li);
  });
}

function renderContacts() {
  const ul = $("contactList");
  const list = settings.contacts || [];
  ul.innerHTML = list.length ? "" : '<li class="empty">No contacts yet.</li>';
  list.forEach((c, i) => {
    const li = document.createElement("li");
    li.innerHTML = `<span>${escapeHtml(c.name)} <span class="muted">${escapeHtml(c.phone || c.email || "")}</span></span>`;
    const del = document.createElement("button");
    del.type = "button"; del.className = "textbtn"; del.textContent = "Delete";
    del.onclick = () => { settings.contacts.splice(i, 1); saveSettings(); renderContacts(); };
    li.appendChild(del); ul.appendChild(li);
  });
}

const isPhone = () => /Android|iPhone|iPad/i.test(navigator.userAgent);
function backgroundHelp() {
  if (!settings.background) return "";
  return isPhone()
    ? "📱 On phones, Android pauses web apps in the background, so reminders may be late while Yura is closed. Use the 📅 button on reminders to add them to Google Calendar, which always rings. Full background on the phone comes with the Android app."
    : "💻 Keep Yura open and minimized. Reminders and notifications keep working, and the ⤢ orb floats on top. To start her with Windows: install Yura (⊕ in the address bar), then open <b>chrome://apps</b>, right-click Yura → <b>Start app when you sign in</b>. The laptop helper (coming soon) adds a hotkey to talk from any app.";
}

function bindSettings() {
  const on = (id, ev, fn) => $(id).addEventListener(ev, fn);
  on("settingsBtn", "click", async () => { if (await askPin({ reason: "PIN to open Settings", remember: true })) openSettings(); });
  on("sKey", "change", (e) => { settings.key = e.target.value.trim(); saveSettings(); renderChatIfEmpty(); });
  on("sBrain", "change", (e) => { settings.brain = e.target.value; saveSettings(); if (settings.brain === "claude") $("claudeBox").open = true; renderChatIfEmpty(); });
  on("sClaudeKey", "change", (e) => { settings.claudeKey = e.target.value.trim(); saveSettings(); renderChatIfEmpty(); });
  on("sClaudeModel", "change", (e) => { settings.claudeModel = e.target.value; saveSettings(); });
  on("sEffort", "change", (e) => { settings.effort = e.target.value; saveSettings(); });
  on("sModel", "change", (e) => { settings.model = e.target.value.trim() || DEFAULT_MODEL; saveSettings(); });
  on("sVoice", "change", (e) => { settings.voice = e.target.value; saveSettings(); });
  on("sRate", "input", (e) => { settings.rate = +e.target.value; saveSettings(); });
  on("sPitch", "input", (e) => { settings.pitch = +e.target.value; saveSettings(); });
  on("sListen", "change", (e) => { settings.listen = e.target.value; saveSettings(); });
  on("sCaptions", "change", (e) => { settings.captions = e.target.checked; saveSettings(); });
  on("sVoiceout", "change", (e) => { settings.voiceout = e.target.checked; saveSettings(); });
  on("sBackground", "change", async (e) => {
    settings.background = e.target.checked; saveSettings();
    if (settings.background) await askNotify();
    $("bgHelp").innerHTML = backgroundHelp(); renderToday();
  });
  on("sRoutine", "change", (e) => { settings.routine = e.target.checked; saveSettings(); });
  on("forgetAll", "click", async () => {
    if (!life.listMemories().length) return;
    if (!(await askPin({ reason: "PIN to erase all memories" }))) return;
    if (!confirm("Erase everything Yura remembers about you?")) return;
    await life.forgetAllMemories(); renderMemories();
  });
  on("addContact", "click", () => {
    const name = $("cName").value.trim(), phone = $("cPhone").value.trim();
    if (!name || !phone) return;
    settings.contacts = [...(settings.contacts || []), { name, phone, email: "" }];
    $("cName").value = ""; $("cPhone").value = ""; saveSettings(); renderContacts();
  });
  on("pinSet", "click", async () => {
    const pin = $("pinNew").value.trim();
    if (!/^\d{4,6}$/.test(pin)) { $("pinState").textContent = "The PIN must be 4 to 6 digits."; return; }
    if (hasPin() && !(await askPin({ reason: "Enter your current PIN" }))) return;
    await setPin(pin); $("pinNew").value = ""; openSettings();
  });
  on("pinRemove", "click", async () => {
    if (!hasPin() || !(await askPin({ reason: "Enter your PIN to remove it" }))) return;
    removePin(); openSettings();
  });
  on("lockNow", "click", async () => {
    if (!hasPin()) { $("pinState").textContent = "Set a PIN first."; return; }
    $("settings").close();
    await askPin({ reason: "Yura is locked", canCancel: false });
  });
  on("addRule", "click", () => {
    const t = $("newRule").value.trim();
    if (!t) return;
    settings.rules = [...(settings.rules || []), t.slice(0, 200)];
    $("newRule").value = ""; saveSettings(); openSettings();
  });
  on("copyWishes", "click", async () => {
    const text = (settings.wishlist || []).map((w, i) => `${i + 1}. ${w}`).join("\n") || "(empty)";
    try { await navigator.clipboard.writeText(text); $("copyWishes").textContent = "Copied!"; }
    catch { $("copyWishes").textContent = "Couldn't copy"; }
    setTimeout(() => { $("copyWishes").textContent = "Copy list"; }, 1500);
  });
  on("sRoast", "change", (e) => { settings.roast = e.target.value; saveSettings(); });
  on("sFx", "change", (e) => { settings.fx = e.target.value; saveSettings(); refreshScene(); });
  on("testVoice", "click", () => {
    const line = "Hi Hiro! This is how I sound. Not bad, right? Hmph, of course not.";
    showCaption(line);
    voice.speak(line, { voiceName: settings.voice, rate: settings.rate, pitch: settings.pitch }).then(() => hideCaption());
  });
  on("findModels", "click", async () => {
    const btn = $("findModels");
    if (!settings.key) { btn.textContent = "Add key first"; return; }
    btn.textContent = "Looking…";
    try {
      const names = await listModels(settings.key);
      $("modelList").innerHTML = names.map((n) => `<option value="${escapeHtml(n)}">`).join("");
      btn.textContent = `${names.length} found ▾`;
      $("sModel").focus();
    } catch { btn.textContent = "Key not working"; }
  });
  on("sCity", "change", async (e) => {
    const name = e.target.value.trim();
    if (!name) { Object.assign(settings, { city: "", lat: null, lon: null }); saveSettings(); refreshScene(); return; }
    try {
      const loc = await findCity(name);
      Object.assign(settings, { city: loc.city, lat: loc.lat, lon: loc.lon });
      e.target.value = loc.city;
      saveSettings(); refreshScene();
    } catch { e.target.value = ""; e.target.placeholder = "City not found, try again"; }
  });
  on("useGps", "click", () => {
    if (!navigator.geolocation) return;
    $("useGps").textContent = "Finding…";
    navigator.geolocation.getCurrentPosition((pos) => {
      Object.assign(settings, { lat: pos.coords.latitude, lon: pos.coords.longitude, city: "My location" });
      $("sCity").value = "My location"; $("useGps").textContent = "Use my location";
      saveSettings(); refreshScene();
    }, () => { $("useGps").textContent = "Not allowed"; });
  });
  for (const [id, key] of [["tWeather", "weather"], ["tSeason", "season"], ["tTime", "time"]]) {
    on(id, "change", (e) => setTest({ [key]: e.target.value }));
  }
}

function renderChatIfEmpty() { if (!chat.length) renderChat(); }

/* ---------- start ---------- */
async function start() {
  applyGlow(settings.glow);
  initScene();
  startBlinking();
  setMode(mode);
  try { await life.loadLife(); await life.tidyTasks(); } catch (err) { console.warn("Yura storage:", err); }
  if (hasPin()) await askPin({ reason: "Hi Hiro! Enter your PIN", canCancel: false });
  renderChat();
  // Greet with today's summary if it's been a while since they talked.
  const last = chat[chat.length - 1];
  if (last && Date.now() - last.at > 3 * 3600e3 && (settings.key || settings.claudeKey)) addBubble("yura", openingLine());
  bindSettings();
  renderToday();
  $("tabChat").addEventListener("click", () => showTab("chat"));
  $("tabToday").addEventListener("click", () => showTab("today"));
  $("notifyBtn").addEventListener("click", async () => { await askNotify(); renderToday(); });
  $("taskForm").addEventListener("submit", async (e) => {
    e.preventDefault();
    const text = $("taskInput").value.trim();
    if (!text) return;
    await life.addTask({ text, time: $("taskTime").value });
    $("taskInput").value = ""; $("taskTime").value = "";
    renderToday();
  });
  startReminders(onReminder);
  startRoutine({ enabled: () => settings.routine, mode: () => mode });
  startCheckIns({ say: (line) => { addNote({ text: line }); say(line, "gentle"); }, quiet: () => mode === "dnd" });
  setInterval(renderToday, 60e3);
  voice.onVoicesReady(() => { if ($("settings").open) fillVoices(); });

  $("form").addEventListener("submit", (e) => {
    e.preventDefault();
    const t = $("input").value;
    $("input").value = "";
    send(t);
  });
  $("avatar").addEventListener("click", talk);
  $("mic").addEventListener("click", talk);
  $("newChat").addEventListener("click", () => {
    voice.stopSpeaking();
    chat = []; store.set("chat", chat);
    document.body.classList.remove("chatted");
    if (mode !== "normal") setMode("normal");
    renderChat();
  });
  document.addEventListener("keydown", (e) => {
    const typing = /INPUT|TEXTAREA|SELECT/.test(e.target.tagName) || $("settings").open || document.querySelector(".pinlock");
    if (e.code === "Space" && !typing && !e.repeat) { e.preventDefault(); talk(); }
    if (e.code === "Escape") { voice.stopSpeaking(); voice.stopListening(); hideCaption(0); }
  });

  initOrb({ talk });

  // Test hooks, e.g. ?weather=rain&season=autumn&time=night&place=garden&mode=roast
  const q = new URLSearchParams(location.search);
  setTest({ weather: q.get("weather") || "", season: q.get("season") || "", time: q.get("time") || "" });
  if (q.get("mode")) setMode(q.get("mode"));
  if (q.get("place")) setPlace(q.get("place"), { instant: true });

  if ("serviceWorker" in navigator && location.protocol === "https:") {
    navigator.serviceWorker.register("sw.js").catch(() => {});
  }
}

start();
