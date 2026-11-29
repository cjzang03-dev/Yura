import { initScene, setTest, setPlace, placeForMode, sceneState, findCity, refreshScene } from "./scene.js";
import { startBlinking, smile } from "./avatar.js";
import { think, listModels, BrainError, DEFAULT_MODEL } from "./brain.js";
import { buildPersona, parseReply } from "./persona.js";
import * as voice from "./voice.js";
import { store } from "./store.js";
import { initOrb } from "./orb.js";

const $ = (id) => document.getElementById(id);
const MODES = ["normal", "teacher", "business", "translator", "roast", "dnd"];
const HISTORY_SENT = 24; // messages the brain sees each time
const HISTORY_KEPT = 80; // messages kept on this device

/* ---------- settings ---------- */
const DEFAULTS = {
  key: "", model: DEFAULT_MODEL, voice: "", rate: 1, pitch: 1.1, listen: "en-US",
  captions: true, roast: "medium", fx: "on", city: "", lat: null, lon: null,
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
  if (!settings.key && globalThis.YURA_DEMO) {
    addBubble("yura", `${hi} This is my **preview**, so I only know a few tricks. Try typing or saying **"roast me"**, **"let's go for a walk"**, **"let's get coffee"**, **"teach me marketing"**, or **"let's talk business"**. Paste your Gemini key in ⚙️ Settings to talk to the real me.`);
    return;
  }
  addBubble("yura", settings.key
    ? `${hi} Tap me or press Space to talk, or just type here.`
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
  nokey: "Hmph, I can't think without my brain key, Hiro. Open **Settings** and paste your Gemini key first.",
  badkey: "That key doesn't seem to work. Could you check it in **Settings**? Copy it again from aistudio.google.com/apikey.",
  quota: "I'm out of energy for now. The free brain has a limit. Give me a little while (or until tomorrow) and try again. 😴",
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
    const raw = await think({ key: settings.key, model: settings.model || DEFAULT_MODEL, system, history: chat.slice(-HISTORY_SENT) });
    const reply = parseReply(raw);
    if (reply.mode && reply.mode !== mode) setMode(reply.mode);
    if (reply.place) setPlace(reply.place);
    typing.innerHTML = renderText(reply.text);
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
  if (spoken.length > 420) {
    const first = (spoken.match(/[^.!?]+[.!?]+/g) || [spoken]).slice(0, 2).join(" ");
    spoken = `${first} The rest is in the chat, Hiro.`;
  }
  showCaption(spoken);
  await voice.speak(spoken, { voiceName: settings.voice, rate: settings.rate, pitch: settings.pitch, mood });
  hideCaption();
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
  $("sModel").value = settings.model;
  $("sRate").value = settings.rate;
  $("sPitch").value = settings.pitch;
  $("sListen").value = settings.listen;
  $("sCaptions").checked = settings.captions;
  $("sRoast").value = settings.roast;
  $("sFx").value = settings.fx;
  $("sCity").value = settings.city;
  fillVoices();
  if (!$("settings").open) $("settings").showModal();
}

function bindSettings() {
  const on = (id, ev, fn) => $(id).addEventListener(ev, fn);
  on("settingsBtn", "click", openSettings);
  on("sKey", "change", (e) => { settings.key = e.target.value.trim(); saveSettings(); renderChatIfEmpty(); });
  on("sModel", "change", (e) => { settings.model = e.target.value.trim() || DEFAULT_MODEL; saveSettings(); });
  on("sVoice", "change", (e) => { settings.voice = e.target.value; saveSettings(); });
  on("sRate", "input", (e) => { settings.rate = +e.target.value; saveSettings(); });
  on("sPitch", "input", (e) => { settings.pitch = +e.target.value; saveSettings(); });
  on("sListen", "change", (e) => { settings.listen = e.target.value; saveSettings(); });
  on("sCaptions", "change", (e) => { settings.captions = e.target.checked; saveSettings(); });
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
function start() {
  initScene();
  startBlinking();
  setMode(mode);
  renderChat();
  bindSettings();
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
    const typing = /INPUT|TEXTAREA|SELECT/.test(e.target.tagName) || $("settings").open;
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
