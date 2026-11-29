// Hiro's everyday life with Yura: memories, tasks, reminders, contacts.
// Kept on this device (IndexedDB via db.js, with a localStorage fallback).
// Numbers ("task 2", "memory 3") always follow the order of the list* functions,
// which is the same order Yura sees in her instructions.
import { db, newId } from "./db.js";
import { store } from "./store.js";

const cache = { memories: [], tasks: [], reminders: [] };
const CACHE_OF = { memories: "memories", plans: "tasks", reminders: "reminders" }; // storage shelf → list
let useDb = true;

async function load(shelf) {
  if (useDb) {
    try { return await db.all(shelf); } catch { useDb = false; }
  }
  return store.get(`life.${shelf}`, []);
}
async function save(shelf, item) {
  const stamped = { ...item, id: item.id || newId(), updatedAt: Date.now() };
  const list = cache[CACHE_OF[shelf]];
  const i = list.findIndex((x) => x.id === stamped.id);
  if (i >= 0) list[i] = stamped; else list.push(stamped);
  if (useDb) { try { await db.put(shelf, stamped); return stamped; } catch { useDb = false; } }
  store.set(`life.${shelf}`, list);
  return stamped;
}
async function drop(shelf, id) {
  const key = CACHE_OF[shelf];
  cache[key] = cache[key].filter((x) => x.id !== id);
  if (useDb) { try { await db.remove(shelf, id); return; } catch { useDb = false; } }
  store.set(`life.${shelf}`, cache[key]);
}

export async function loadLife() {
  const [memories, tasks, reminders] = await Promise.all([load("memories"), load("plans"), load("reminders")]);
  cache.memories = memories; cache.tasks = tasks; cache.reminders = reminders;
}

/* ---------- dates ---------- */
const pad = (n) => String(n).padStart(2, "0");
export const dayKey = (d = new Date()) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const timeKey = (d = new Date()) => `${pad(d.getHours())}:${pad(d.getMinutes())}`;
const WEEKDAYS = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"];

export function parseDay(v) {
  const s = String(v || "").trim().toLowerCase();
  const d = new Date();
  if (!s || s === "today") return dayKey(d);
  if (s === "tomorrow") { d.setDate(d.getDate() + 1); return dayKey(d); }
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s;
  const wd = WEEKDAYS.findIndex((w) => s.startsWith(w.slice(0, 3)));
  if (wd >= 0) { d.setDate(d.getDate() + ((wd - d.getDay() + 7) % 7 || 7)); return dayKey(d); }
  return dayKey(d);
}

// "17:00", "5pm", "5:30 pm" → "17:00"; nothing usable → ""
export function parseTime(v) {
  const m = String(v || "").trim().toLowerCase().match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/);
  if (!m) return "";
  let h = +m[1];
  const min = +(m[2] || 0);
  if (m[3] === "pm" && h < 12) h += 12;
  if (m[3] === "am" && h === 12) h = 0;
  if (h > 23 || min > 59) return "";
  return `${pad(h)}:${pad(min)}`;
}

// "2026-11-29 17:00", "today 5pm", "in 10 minutes" → Date, or null
export function parseWhen(v) {
  const s = String(v || "").trim().toLowerCase();
  const rel = s.match(/^in\s+(\d+)\s*(min|minute|minutes|hour|hours|h|m)$/);
  if (rel) return new Date(Date.now() + +rel[1] * (/^h/.test(rel[2]) ? 3600e3 : 60e3));
  const parts = s.split(/\s+/);
  const time = parseTime(parts.slice(1).join(" ")) || parseTime(parts[0]);
  if (!time) return null;
  const day = parseTime(parts[0]) ? dayKey() : parseDay(parts[0]);
  const at = new Date(`${day}T${time}:00`);
  return Number.isNaN(at.getTime()) ? null : at;
}

export function niceWhen(ms) {
  const d = new Date(ms);
  const today = dayKey();
  const tmr = new Date(); tmr.setDate(tmr.getDate() + 1);
  const day = dayKey(d) === today ? "today" : dayKey(d) === dayKey(tmr) ? "tomorrow" : d.toLocaleDateString("en-US", { weekday: "short", month: "short", day: "numeric" });
  return `${day} ${d.toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit" })}`;
}

// Opens Google Calendar with the event filled in; Calendar then rings even when Yura is closed.
export function calendarLink(text, ms, minutes = 30) {
  const f = (d) => `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}T${pad(d.getHours())}${pad(d.getMinutes())}00`;
  const start = new Date(ms), end = new Date(ms + minutes * 60e3);
  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "Asia/Thimphu";
  return `https://calendar.google.com/calendar/render?action=TEMPLATE&text=${encodeURIComponent(text)}` +
    `&dates=${f(start)}/${f(end)}&ctz=${encodeURIComponent(tz)}&details=${encodeURIComponent("Reminder from Yura 💜")}`;
}

/* ---------- memories ---------- */
export const listMemories = () => [...cache.memories].sort((a, b) => (a.createdAt || 0) - (b.createdAt || 0));
export async function addMemory(text) {
  const t = String(text).trim().slice(0, 240);
  if (!t) return null;
  if (cache.memories.some((m) => m.text.toLowerCase() === t.toLowerCase())) return null;
  if (cache.memories.length >= 200) return null;
  return save("memories", { text: t, createdAt: Date.now() });
}
export async function forgetMemory(n) {
  const m = listMemories()[n - 1];
  if (m) await drop("memories", m.id);
  return m;
}
export async function forgetAllMemories() {
  for (const m of [...cache.memories]) await drop("memories", m.id);
}

/* ---------- tasks ---------- */
// Open tasks first (by date, then time), then tasks done today.
export function listTasks() {
  const today = dayKey();
  const open = cache.tasks.filter((t) => !t.done)
    .sort((a, b) => `${a.date || "9999"} ${a.time || "99"}`.localeCompare(`${b.date || "9999"} ${b.time || "99"}`) || a.createdAt - b.createdAt);
  const doneToday = cache.tasks.filter((t) => t.done && t.doneDay === today);
  return [...open, ...doneToday];
}
export async function addTask({ text, date, time }) {
  const t = String(text || "").trim().slice(0, 200);
  if (!t || cache.tasks.filter((x) => !x.done).length >= 100) return null;
  return save("plans", { text: t, date: date ? parseDay(date) : dayKey(), time: parseTime(time), done: false, createdAt: Date.now() });
}
export async function setTaskDone(n, done = true) {
  const t = listTasks()[n - 1];
  if (!t) return null;
  return save("plans", { ...t, done, doneDay: done ? dayKey() : null });
}
export async function setTaskDoneById(id, done) {
  const t = cache.tasks.find((x) => x.id === id);
  if (t) await save("plans", { ...t, done, doneDay: done ? dayKey() : null });
}
export async function removeTask(n) {
  const t = listTasks()[n - 1];
  if (t) await drop("plans", t.id);
  return t;
}
export const removeTaskById = (id) => drop("plans", id);
// Old finished tasks are cleared away quietly.
export async function tidyTasks() {
  const today = dayKey();
  for (const t of [...cache.tasks]) if (t.done && t.doneDay && t.doneDay < today) await drop("plans", t.id);
}

/* ---------- reminders ---------- */
export const listReminders = () => cache.reminders.filter((r) => !r.fired).sort((a, b) => a.at - b.at);
export async function addReminder({ at, text }) {
  const t = String(text || "").trim().slice(0, 200);
  if (!t || !at || at < Date.now() - 60e3 || listReminders().length >= 100) return null;
  return save("reminders", { text: t, at, fired: false, createdAt: Date.now() });
}
export async function removeReminder(n) {
  const r = listReminders()[n - 1];
  if (r) await drop("reminders", r.id);
  return r;
}
export const removeReminderById = (id) => drop("reminders", id);
export const dueReminders = (now = Date.now()) => listReminders().filter((r) => r.at <= now);
export async function markFired(r) {
  await save("reminders", { ...r, fired: true });
  // Keep the shelf small: forget fired reminders older than a week.
  for (const x of [...cache.reminders]) if (x.fired && x.at < Date.now() - 7 * 864e5) await drop("reminders", x.id);
}
