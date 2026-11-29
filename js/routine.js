// Yura's own rhythm: reminders that ring, speaking first, moving between her
// places through the day, and notifications while she runs in the background.
import * as life from "./life.js";
import { store } from "./store.js";
import { setPlace, sceneState } from "./scene.js";
import { MODE_PLACES } from "./places.js";

/* ---------- notifications ---------- */
export const canNotify = () => "Notification" in globalThis;
export const notifyAllowed = () => canNotify() && Notification.permission === "granted";

export async function askNotify() {
  if (!canNotify()) return false;
  if (Notification.permission === "default") await Notification.requestPermission();
  return notifyAllowed();
}

export async function notify(title, body) {
  if (!notifyAllowed()) return false;
  const opts = { body, icon: "icons/icon-192.png", badge: "icons/icon-192.png", tag: `yura-${Date.now()}`, requireInteraction: true };
  try {
    const reg = await navigator.serviceWorker?.getRegistration?.();
    if (reg) { await reg.showNotification(title, opts); return true; }
  } catch { /* fall back below */ }
  try { new Notification(title, opts); return true; } catch { return false; }
}

/* ---------- reminders ---------- */
// Checks every 15 s (browsers slow this to about once a minute in the background,
// which is fine for reminders).
export function startReminders(onDue) {
  const check = async () => {
    for (const r of life.dueReminders()) {
      const late = Date.now() - r.at > 3 * 60e3;
      await life.markFired(r);
      onDue(r, late);
    }
  };
  check();
  setInterval(check, 15e3);
  document.addEventListener("visibilitychange", () => { if (!document.hidden) check(); });
}

/* ---------- daily routine ---------- */
// Where Yura likes to be at each part of the day. Asking her to go somewhere
// overrides this for two hours.
const OVERRIDE_MS = 2 * 3600e3;
export const holdPlace = () => store.set("placeHoldUntil", Date.now() + OVERRIDE_MS);

function wantedPlace() {
  const s = sceneState();
  const h = new Date().getHours();
  const wet = ["rain", "storm", "snow"].includes(s.weather.kind);
  if (h >= 6 && h < 10 && !wet && s.places.includes("garden")) return "garden"; // morning walk
  if (h >= 17 && h < 22 && s.places.includes("cafe")) return "cafe";            // evening coffee
  return "room";
}

export function startRoutine({ enabled, mode }) {
  const tick = () => {
    if (!enabled()) return;
    if (store.get("placeHoldUntil", 0) > Date.now()) return;
    if (MODE_PLACES[mode()] && sceneState().places.includes(MODE_PLACES[mode()])) return;
    const want = wantedPlace();
    if (want !== sceneState().place) setPlace(want);
  };
  setTimeout(tick, 4000);
  setInterval(tick, 5 * 60e3);
}

/* ---------- speaking first ---------- */
// Break reminders after long sessions and one gentle check-in late at night.
// These are written here (no brain needed), so they cost nothing.
export function startCheckIns({ say, quiet }) {
  let sessionStart = Date.now();
  let lastActive = Date.now();
  const touch = () => {
    if (Date.now() - lastActive > 15 * 60e3) sessionStart = Date.now(); // a new session after a 15-min gap
    lastActive = Date.now();
  };
  for (const ev of ["pointerdown", "keydown"]) document.addEventListener(ev, touch, { passive: true });

  setInterval(() => {
    if (quiet() || document.hidden) return;
    const now = Date.now();
    const active = now - lastActive < 10 * 60e3;
    const lastBreak = store.get("lastBreakNudge", 0);
    if (active && now - sessionStart > 90 * 60e3 && now - lastBreak > 90 * 60e3) {
      store.set("lastBreakNudge", now);
      say(pick([
        "Hiro, you've been at it for an hour and a half. Stand up, stretch, drink some water. I'll wait.",
        "Break time! Humph, don't look at me like that. Your eyes need a rest. Five minutes.",
        "Ninety minutes straight… impressive. Now go stretch before you turn into a chair.",
      ]));
    }
    const h = new Date().getHours();
    const today = life.dayKey();
    if ((h >= 23 || h < 2) && active && store.get("lastNightNudge") !== today) {
      store.set("lastNightNudge", today);
      say(pick([
        "It's getting late, Hiro… You did enough today. Get some sleep, okay? I'll be here tomorrow.",
        "Humph, still awake? Go to sleep, Hiro. Tomorrow-you will thank me.",
      ]));
    }
  }, 60e3);
}

// Greeting when Hiro opens Yura (only if they haven't talked for a few hours).
export function openingLine() {
  const s = sceneState();
  const h = new Date().getHours();
  const hi = h < 5 ? "Still awake, Hiro? Humph… I'm here." : h < 12 ? "Good morning, Hiro!" : h < 17 ? "Good afternoon, Hiro!" : "Good evening, Hiro!";
  const w = s.weather;
  const weather = w.temp != null ? ` It's ${w.temp}° and ${w.desc || w.kind} in ${w.city}.` : "";
  const today = life.listTasks().filter((t) => !t.done && t.date <= life.dayKey());
  const tasks = today.length ? ` You have ${today.length} thing${today.length > 1 ? "s" : ""} on your plan today.` : "";
  const next = life.listReminders()[0];
  const rem = next && next.at - Date.now() < 12 * 3600e3 ? ` Next reminder: ${next.text}, ${life.niceWhen(next.at)}.` : "";
  const umbrella = ["rain", "storm"].includes(w.kind) ? " Take an umbrella if you go out!" : "";
  return `${hi}${weather}${umbrella}${tasks}${rem}`;
}

const pick = (list) => list[Math.floor(Math.random() * list.length)];
