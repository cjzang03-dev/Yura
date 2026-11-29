// Yura's surroundings: place, day/night, weather and seasons.
import { PLACES, MODE_PLACES, placeImage, canVisit } from "./places.js";
import { store } from "./store.js";

const $ = (id) => document.getElementById(id);
const DEFAULT_LOC = { lat: 27.4728, lon: 89.639, city: "Thimphu" };

const state = {
  place: "room",
  time: "night", // day | night
  season: "autumn",
  weather: { kind: "clear", temp: null, desc: "", city: DEFAULT_LOC.city, sunrise: null, sunset: null },
  test: { weather: "", season: "", time: "" },
};

export const sceneState = () => ({
  place: state.place,
  placeName: PLACES[state.place]?.name || state.place,
  places: Object.keys(PLACES).filter((id) => canVisit(id, currentTime())),
  time: currentTime(),
  season: currentSeason(),
  weather: { ...state.weather, kind: currentWeather() },
});

/* ---------- time, season ---------- */
function currentTime() {
  if (state.test.time) return state.test.time;
  const now = new Date();
  const { sunrise, sunset } = state.weather;
  if (sunrise && sunset) return now >= sunrise && now < sunset ? "day" : "night";
  const h = now.getHours();
  return h >= 6 && h < 18 ? "day" : "night";
}

function currentSeason() {
  if (state.test.season) return state.test.season;
  const m = new Date().getMonth() + 1; // Bhutan's seasons
  if (m >= 3 && m <= 5) return "spring";
  if (m >= 6 && m <= 8) return "summer";
  if (m >= 9 && m <= 11) return "autumn";
  return "winter";
}

const currentWeather = () => state.test.weather || state.weather.kind;

/* ---------- weather (Open-Meteo, free, no key) ---------- */
function weatherKind(code) {
  if (code == null) return "clear";
  if (code === 0 || code === 1) return "clear";
  if (code === 2 || code === 3) return "cloudy";
  if (code === 45 || code === 48) return "fog";
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return "rain";
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "snow";
  if (code >= 95) return "storm";
  return "cloudy";
}
const ICONS = { clear: { day: "☀️", night: "🌙" }, cloudy: "☁️", fog: "🌫️", rain: "🌧️", snow: "❄️", storm: "⛈️" };
const DESC = { clear: "clear sky", cloudy: "cloudy", fog: "foggy", rain: "raining", snow: "snowing", storm: "thunderstorm" };

function location() {
  const s = store.get("settings", {});
  if (s.lat != null && s.lon != null) return { lat: s.lat, lon: s.lon, city: s.city || "your area" };
  return DEFAULT_LOC;
}

export async function findCity(name) {
  const r = await fetch(`https://geocoding-api.open-meteo.com/v1/search?count=1&name=${encodeURIComponent(name)}`);
  const j = await r.json();
  const g = j.results && j.results[0];
  if (!g) throw new Error("City not found");
  return { lat: g.latitude, lon: g.longitude, city: g.name };
}

async function refreshWeather() {
  const loc = location();
  try {
    const url = `https://api.open-meteo.com/v1/forecast?latitude=${loc.lat}&longitude=${loc.lon}` +
      `&current=temperature_2m,weather_code&daily=sunrise,sunset&forecast_days=1&timezone=auto`;
    const j = await (await fetch(url)).json();
    state.weather = {
      kind: weatherKind(j.current?.weather_code),
      temp: Math.round(j.current?.temperature_2m),
      desc: "",
      city: loc.city,
      sunrise: j.daily?.sunrise?.[0] ? new Date(j.daily.sunrise[0]) : null,
      sunset: j.daily?.sunset?.[0] ? new Date(j.daily.sunset[0]) : null,
    };
    store.set("lastWeather", { ...state.weather, at: Date.now() });
  } catch {
    const last = store.get("lastWeather", null);
    if (last) state.weather = { ...last, sunrise: last.sunrise && new Date(last.sunrise), sunset: last.sunset && new Date(last.sunset) };
  }
  apply();
}

/* ---------- applying the look ---------- */
function apply() {
  const time = currentTime();
  if (!canVisit(state.place, time)) setPlace("room");
  const kind = currentWeather();
  $("scene").classList.toggle("is-day", time === "day");
  const icon = kind === "clear" ? ICONS.clear[time] : ICONS[kind];
  state.weather.desc = DESC[kind];
  const t = state.weather.temp != null && !state.test.weather ? ` ${state.weather.temp}°` : "";
  $("status").textContent = `${icon}${t} ${state.weather.city}`;
  $("status").title = `${DESC[kind]} in ${state.weather.city} · ${currentSeason()}`;
  // Whole-room mood for weather
  const tint = {
    cloudy: "rgba(40,45,70,.22)", rain: "rgba(20,30,55,.32)", storm: "rgba(10,15,40,.42)",
    fog: "rgba(170,170,190,.12)", snow: "rgba(200,215,255,.08)",
  }[kind] || "transparent";
  $("placeTint").style.background = tint;
  fx.setup();
}

let placeTimer = null;
function showPlaceImages() {
  const night = placeImage(state.place, "night");
  const day = placeImage(state.place, "day");
  $("bgNight").src = night.src;
  $("bgNight").classList.toggle("darken", night.darken);
  $("bgDay").src = day.src;
}

// Move Yura to a place, with a soft fade. Returns false if she can't go now.
export function setPlace(id, { instant = false } = {}) {
  if (!canVisit(id, currentTime())) return false;
  if (id === state.place && $("bgNight").getAttribute("src")) return true;
  state.place = id;
  store.set("place", id);
  clearTimeout(placeTimer);
  if (instant) { showPlaceImages(); fx.setup(); return true; }
  $("scene").classList.add("moving");
  placeTimer = setTimeout(() => {
    showPlaceImages();
    $("scene").classList.remove("moving");
    fx.setup();
  }, 700);
  return true;
}

// Modes with their own place (office, library) take Yura there; leaving
// the mode brings her back to where she was.
let beforeMode = null;
export function placeForMode(mode) {
  const want = MODE_PLACES[mode];
  const modePlaces = Object.values(MODE_PLACES);
  if (want && PLACES[want]) {
    if (!modePlaces.includes(state.place)) beforeMode = state.place;
    setPlace(want);
  } else if (modePlaces.includes(state.place)) {
    setPlace(beforeMode && canVisit(beforeMode, currentTime()) ? beforeMode : "room");
  }
}

export function setTest(t) {
  state.test = { ...state.test, ...t };
  apply();
}

/* ---------- particle effects ---------- */
const fx = (() => {
  const canvas = $("fx");
  const ctx = canvas.getContext("2d");
  let parts = [];
  let rect = null;
  let running = false;
  let last = 0;
  let nextFlash = 0;
  let mode = "on";

  function windowRect() {
    const W = canvas.clientWidth, H = canvas.clientHeight;
    const img = $("bgNight");
    const iw = img.naturalWidth || 1600, ih = img.naturalHeight || 900;
    const s = Math.max(W / iw, H / ih);
    const dw = iw * s, dh = ih * s, ox = (W - dw) / 2, oy = (H - dh) / 2;
    const w = PLACES[state.place]?.window;
    if (!w) return { x: 0, y: 0, w: W, h: H };
    return { x: ox + w.x * dw, y: oy + w.y * dh, w: w.w * dw, h: w.h * dh };
  }

  function rand(a, b) { return a + Math.random() * (b - a); }

  function make(kind) {
    const r = rect;
    const area = (r.w * r.h) / 100000;
    const k = mode === "light" ? 0.45 : 1;
    const n = (x) => Math.max(4, Math.round(x * area * k));
    const list = [];
    if (kind === "rain" || kind === "storm") {
      const count = n(kind === "storm" ? 90 : 60);
      for (let i = 0; i < count; i++) list.push({ t: "rain", x: rand(0, r.w), y: rand(0, r.h), v: rand(9, 14) * (kind === "storm" ? 1.3 : 1), l: rand(10, 22) });
      for (let i = 0; i < n(10); i++) list.push({ t: "drop", x: rand(0, r.w), y: rand(0, r.h), v: rand(0.1, 0.6), s: rand(1.2, 2.6) });
    } else if (kind === "snow") {
      for (let i = 0; i < n(45); i++) list.push({ t: "snow", x: rand(0, r.w), y: rand(0, r.h), v: rand(0.5, 1.4), s: rand(1.8, 4), p: rand(0, 6) });
    } else if (kind === "fog") {
      for (let i = 0; i < 5; i++) list.push({ t: "fog", x: rand(0, r.w), y: rand(r.h * 0.3, r.h), v: rand(0.1, 0.3), s: rand(0.4, 0.8) * r.w });
    }
    const season = currentSeason();
    if (kind === "clear" || kind === "cloudy") {
      if (season === "spring") for (let i = 0; i < n(9); i++) list.push({ t: "petal", x: rand(0, r.w), y: rand(0, r.h), v: rand(0.4, 0.9), s: rand(5, 8), p: rand(0, 6), c: Math.random() < 0.6 ? "#f6a9c4" : "#ee6f9a" });
      if (season === "autumn") for (let i = 0; i < n(8); i++) list.push({ t: "leaf", x: rand(0, r.w), y: rand(0, r.h), v: rand(0.5, 1.1), s: rand(7, 11), p: rand(0, 6), c: ["#e0902f", "#c8562b", "#e9b949"][i % 3] });
      if (season === "summer" && currentTime() === "night") for (let i = 0; i < n(10); i++) list.push({ t: "firefly", x: rand(0, r.w), y: rand(r.h * 0.4, r.h), p: rand(0, 6), s: rand(2.2, 3.6) });
    }
    return list;
  }

  function setup() {
    mode = store.get("settings", {}).fx || "on";
    const W = canvas.clientWidth, H = canvas.clientHeight;
    canvas.width = W; canvas.height = H; // device-pixel ratio 1 keeps it light
    rect = windowRect();
    const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
    parts = mode === "off" || reduce ? [] : make(currentWeather());
    nextFlash = performance.now() + rand(4000, 9000);
    draw(0);
    if (!running && parts.length) { running = true; requestAnimationFrame(loop); }
  }

  function loop(now) {
    if (!parts.length) { running = false; ctx.clearRect(0, 0, canvas.width, canvas.height); drawStatic(); return; }
    if (document.hidden) { requestAnimationFrame(loop); return; }
    const minGap = mode === "light" ? 50 : 33; // ~20 or ~30 fps is plenty
    if (now - last >= minGap) { draw(Math.min(3, (now - last) / 16.7)); last = now; }
    if (currentWeather() === "storm" && now > nextFlash) {
      const f = $("flash"); f.classList.remove("on"); void f.offsetWidth; f.classList.add("on");
      nextFlash = now + rand(6000, 15000);
    }
    requestAnimationFrame(loop);
  }

  function drawStatic() {
    const r = rect; if (!r) return;
    const kind = currentWeather();
    ctx.save();
    ctx.beginPath(); ctx.rect(r.x, r.y, r.w, r.h); ctx.clip();
    const wash = { rain: "rgba(25,35,60,.28)", storm: "rgba(15,22,45,.38)", cloudy: "rgba(90,95,120,.2)", fog: "rgba(215,215,228,.3)" }[kind];
    if (wash) { ctx.filter = "blur(8px)"; ctx.fillStyle = wash; ctx.fillRect(r.x + 6, r.y + 6, r.w - 12, r.h - 12); ctx.filter = "none"; }
    if (currentSeason() === "winter" && !PLACES[state.place]?.outdoor) {
      // Frost creeping in from the window's corners
      const rad = Math.min(r.w, r.h) * 0.45;
      for (const [cx, cy] of [[r.x, r.y + r.h], [r.x + r.w, r.y + r.h], [r.x, r.y], [r.x + r.w, r.y]]) {
        const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, rad);
        g.addColorStop(0, "rgba(235,242,255,.42)"); g.addColorStop(1, "rgba(235,242,255,0)");
        ctx.fillStyle = g; ctx.fillRect(cx - rad, cy - rad, rad * 2, rad * 2);
      }
    }
    ctx.restore();
  }

  function draw(dt) {
    const r = rect;
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    drawStatic();
    ctx.save();
    ctx.beginPath(); ctx.rect(r.x, r.y, r.w, r.h); ctx.clip();
    ctx.translate(r.x, r.y);
    const t = performance.now() / 1000;
    for (const p of parts) {
      switch (p.t) {
        case "rain":
          p.y += p.v * dt; p.x -= p.v * 0.12 * dt;
          if (p.y > r.h) { p.y = -p.l; p.x = rand(0, r.w + 40); }
          ctx.strokeStyle = "rgba(210,222,255,.55)"; ctx.lineWidth = 1.5;
          ctx.beginPath(); ctx.moveTo(p.x, p.y); ctx.lineTo(p.x - p.l * 0.12, p.y + p.l); ctx.stroke();
          break;
        case "drop":
          p.y += p.v * dt; if (p.y > r.h) { p.y = -4; p.x = rand(0, r.w); }
          ctx.fillStyle = "rgba(225,235,255,.55)";
          ctx.beginPath(); ctx.ellipse(p.x, p.y, p.s * 0.8, p.s, 0, 0, 7); ctx.fill();
          break;
        case "snow":
          p.y += p.v * dt; p.x += Math.sin(t + p.p) * 0.3 * dt;
          if (p.y > r.h) { p.y = -4; p.x = rand(0, r.w); }
          ctx.fillStyle = "rgba(255,255,255,.85)";
          ctx.beginPath(); ctx.arc(p.x, p.y, p.s, 0, 7); ctx.fill();
          break;
        case "fog": {
          p.x += p.v * dt; if (p.x - p.s > r.w) p.x = -p.s;
          const g = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, p.s);
          g.addColorStop(0, "rgba(225,225,235,.28)"); g.addColorStop(1, "rgba(225,225,235,0)");
          ctx.fillStyle = g; ctx.fillRect(p.x - p.s, p.y - p.s, p.s * 2, p.s * 2);
          break;
        }
        case "petal":
        case "leaf":
          p.y += p.v * dt; p.x += (Math.sin(t * 0.8 + p.p) * 0.6 + (p.t === "leaf" ? 0.25 : 0.4)) * dt;
          if (p.y > r.h + 10 || p.x > r.w + 10) { p.y = -10; p.x = rand(-20, r.w * 0.8); }
          ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(t * 1.2 + p.p);
          ctx.fillStyle = p.c; ctx.globalAlpha = 0.85;
          ctx.beginPath(); ctx.ellipse(0, 0, p.s, p.s * (p.t === "leaf" ? 0.55 : 0.45), 0, 0, 7); ctx.fill();
          ctx.restore();
          break;
        case "firefly": {
          const a = 0.35 + 0.35 * Math.sin(t * 2 + p.p);
          p.x += Math.sin(t * 0.5 + p.p) * 0.25 * dt; p.y += Math.cos(t * 0.4 + p.p) * 0.2 * dt;
          ctx.fillStyle = `rgba(255,230,120,${a})`; ctx.shadowColor = "#ffe27a"; ctx.shadowBlur = 14;
          ctx.beginPath(); ctx.arc(p.x, p.y, p.s, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
          break;
        }
      }
    }
    ctx.restore();
  }

  addEventListener("resize", () => setup());
  $("bgNight").addEventListener("load", () => setup());
  return { setup };
})();

export function initScene() {
  const saved = store.get("place", "room");
  if (!setPlace(saved, { instant: true })) setPlace("room", { instant: true });
  apply();
  refreshWeather();
  setInterval(refreshWeather, 20 * 60 * 1000);
  setInterval(apply, 60 * 1000); // day/night changes
}

export const refreshScene = () => { apply(); refreshWeather(); };
