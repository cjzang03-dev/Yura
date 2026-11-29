// Yura's abilities: everything she can DO (not just say).
// Each ability is one entry. Its `line` is taught to the brain automatically,
// and `run` carries it out when her reply contains that action line.
// To give Yura a new ability in a later phase, add an entry here.
//
// In her reply an action looks like:  [[set speed=slower]]  [[rule add=Call him Chief]]
// `run(value, ctx)` returns a short note shown in the chat, so Hiro sees every change,
// or { text, link: { url, label } } when there's something to open.

export const GLOWS = {
  purple: ["#a66bff", "rgba(166,107,255,.38)"], pink: ["#ff6fb5", "rgba(255,111,181,.36)"],
  red: ["#ff5a6a", "rgba(255,90,106,.34)"], blue: ["#5b8cff", "rgba(91,140,255,.36)"],
  cyan: ["#3fd6e8", "rgba(63,214,232,.32)"], green: ["#4ee08a", "rgba(78,224,138,.32)"],
  gold: ["#f5c14b", "rgba(245,193,75,.34)"], white: ["#e8e6f5", "rgba(232,230,245,.3)"],
};

export function applyGlow(name) {
  const [c, soft] = GLOWS[name] || GLOWS.purple;
  const st = document.documentElement.style;
  st.setProperty("--glow-normal", c);
  st.setProperty("--glow-normal-soft", soft);
}

const clamp = (v, a, b) => Math.round(Math.min(b, Math.max(a, v)) * 100) / 100;
const onOff = (v) => /^(on|yes|true)$/i.test(v);
const ROASTS = { mild: "mild 🌶️", medium: "medium 🌶️🌶️", nomercy: "no mercy 🌶️🌶️🌶️" };

import { BUILD, findContact } from "./links.js";
import * as life from "./life.js";

const OPENERS = {
  app: "an app or site by name (youtube, instagram, tiktok, facebook, whatsapp, spotify, gmail, maps, google, calendar, drive, news, translate, linkedin, x, netflix, canva)",
  url: "a web address starting with https://",
  youtube: "search or play something on YouTube",
  search: "a Google search",
  maps: "find a place on Google Maps",
  spotify: "search a song/artist on Spotify",
  whatsapp: "<contact name or number> | <message>: opens WhatsApp with the message written; Hiro taps Send",
  sms: "<contact name or number> | <message>: opens SMS with the message written; Hiro taps Send",
  call: "<contact name or number>: opens the phone dialer",
  email: "<contact name or email> | <subject> | <body>: opens email written; Hiro taps Send",
};

const split = (v) => v.split("|").map((x) => x.trim());

// ctx: { settings, save(), voice, refreshScene(), findCity(name), onLife() }
export const ABILITIES = [
  ...Object.entries(OPENERS).map(([kind, about]) => ({
    id: `open ${kind}`, line: `[[open ${kind}=${kind === "app" ? "<name>" : kind === "url" ? "<https://…>" : /^(whatsapp|sms|call|email)$/.test(kind) ? "…" : "<what>"}]]`, about,
    raw: true,
    run(value, { settings }) {
      const r = BUILD[kind](value, settings.contacts || []);
      if (r.error) return `⚠️ ${r.error}`;
      if (r.needsContact) return { text: `💬 WhatsApp is ready, but I don't have ${r.needsContact}'s number, so pick the chat yourself (or tell me the number to save it).`, link: { url: r.url, label: r.label } };
      return { text: "", link: { url: r.url, label: r.label } };
    },
  })),
  {
    id: "contact add", line: "[[contact add=<name> | <phone with country code> | <email, optional>]]", about: "save a contact Hiro gives you",
    raw: true,
    run(value, { settings }) {
      const [name, phone = "", email = ""] = split(value);
      if (!name || (!phone && !email)) return null;
      settings.contacts ||= [];
      const old = findContact(settings.contacts, name);
      if (old && old.name.toLowerCase() === name.toLowerCase()) Object.assign(old, { phone: phone || old.phone, email: email || old.email });
      else if (settings.contacts.length < 200) settings.contacts.push({ name, phone, email });
      return `📇 Saved contact: ${name}${phone ? ` (${phone})` : ""}`;
    },
  },
  {
    id: "contact remove", line: "[[contact remove=<name>]]", about: "delete a contact",
    raw: true,
    run(value, { settings }) {
      const c = findContact(settings.contacts, value);
      if (!c) return null;
      settings.contacts = settings.contacts.filter((x) => x !== c);
      return `🗑️ Contact removed: ${c.name}`;
    },
  },
  {
    id: "memory add", line: "[[memory add=<a lasting fact about Hiro, short>]]", about: "remember something about Hiro",
    raw: true,
    async run(value, { onLife }) {
      const m = await life.addMemory(value);
      onLife?.();
      return m ? `🧠 Remembered: ${m.text}` : null;
    },
  },
  {
    id: "memory forget", line: "[[memory forget=<memory number>]]", about: "forget one memory",
    async run(v, { onLife }) {
      const m = await life.forgetMemory(parseInt(v, 10));
      onLife?.();
      return m ? `🧹 Forgot: ${m.text}` : null;
    },
  },
  {
    id: "task add", line: "[[task add=<task> | <today|tomorrow|YYYY-MM-DD> | <HH:MM, optional>]]", about: "add to Hiro's plan",
    raw: true,
    async run(value, { onLife }) {
      const [text, date, time] = split(value);
      const t = await life.addTask({ text, date, time });
      onLife?.();
      return t ? `📅 Added: ${t.text}${t.date !== life.dayKey() ? ` (${t.date})` : ""}${t.time ? ` at ${t.time}` : ""}` : null;
    },
  },
  {
    id: "task done", line: "[[task done=<task number>]]", about: "tick off a task",
    async run(v, { onLife }) {
      const t = await life.setTaskDone(parseInt(v, 10));
      onLife?.();
      return t ? `✅ Done: ${t.text}` : null;
    },
  },
  {
    id: "task remove", line: "[[task remove=<task number>]]", about: "delete a task",
    async run(v, { onLife }) {
      const t = await life.removeTask(parseInt(v, 10));
      onLife?.();
      return t ? `🗑️ Removed task: ${t.text}` : null;
    },
  },
  {
    id: "remind at", line: "[[remind at=<YYYY-MM-DD HH:MM, or 'in 20 minutes'> | <what to remind>]]", about: "set a reminder",
    raw: true,
    async run(value, { onLife }) {
      const [when, ...what] = split(value);
      const at = life.parseWhen(when);
      if (!at) return `⚠️ I couldn't understand the time "${when}"`;
      const r = await life.addReminder({ at: at.getTime(), text: what.join(" | ") });
      onLife?.();
      if (!r) return null;
      return { text: `⏰ Reminder ${life.niceWhen(r.at)}: ${r.text}`, link: { url: life.calendarLink(r.text, r.at), label: "📅 Also add to Google Calendar", calendar: true } };
    },
  },
  {
    id: "remind remove", line: "[[remind remove=<reminder number>]]", about: "cancel a reminder",
    async run(v, { onLife }) {
      const r = await life.removeReminder(parseInt(v, 10));
      onLife?.();
      return r ? `🗑️ Reminder cancelled: ${r.text}` : null;
    },
  },
  {
    id: "set speed", line: "[[set speed=faster|slower|normal]]", about: "voice speed",
    run(v, { settings }) {
      settings.rate = v === "normal" ? 1 : clamp(settings.rate + (v === "faster" ? 0.1 : -0.1), 0.7, 1.3);
      return `⚙️ Voice speed → ${settings.rate}`;
    },
  },
  {
    id: "set pitch", line: "[[set pitch=higher|lower|normal]]", about: "voice pitch",
    run(v, { settings }) {
      settings.pitch = v === "normal" ? 1.1 : clamp(settings.pitch + (v === "higher" ? 0.1 : -0.1), 0.7, 1.5);
      return `⚙️ Voice pitch → ${settings.pitch}`;
    },
  },
  {
    id: "set voice", line: "[[set voice=next]]", about: "try another voice",
    run(v, { settings, voice }) {
      const list = voice.voices();
      if (!list.length) return "⚙️ No other voices on this device";
      const cur = voice.pickVoice(settings.voice);
      const i = list.findIndex((x) => x.name === cur?.name);
      settings.voice = list[(i + 1) % list.length].name;
      return `⚙️ Voice → ${settings.voice}`;
    },
  },
  {
    id: "set captions", line: "[[set captions=on|off]]", about: "captions under you",
    run(v, { settings }) { settings.captions = onOff(v); return `⚙️ Captions ${settings.captions ? "on" : "off"}`; },
  },
  {
    id: "set voiceout", line: "[[set voiceout=on|off]]", about: "speak out loud, or text only",
    run(v, { settings }) { settings.voiceout = onOff(v); return `⚙️ Speaking out loud ${settings.voiceout ? "on" : "off"}`; },
  },
  {
    id: "set roast", line: "[[set roast=mild|medium|nomercy]]", about: "roast level",
    run(v, { settings }) {
      if (!ROASTS[v]) return null;
      settings.roast = v; return `⚙️ Roast level → ${ROASTS[v]}`;
    },
  },
  {
    id: "set effects", line: "[[set effects=on|light|off]]", about: "weather effects",
    run(v, { settings, save, refreshScene }) {
      if (!["on", "light", "off"].includes(v)) return null;
      settings.fx = v; save(); refreshScene(); return `⚙️ Weather effects → ${v}`;
    },
  },
  {
    id: "set glow", line: `[[set glow=${Object.keys(GLOWS).join("|")}]]`, about: "your colour in normal mode (purple is default)",
    run(v, { settings }) {
      if (!GLOWS[v]) return null;
      settings.glow = v; applyGlow(v); return `⚙️ Glow colour → ${v}`;
    },
  },
  {
    id: "set city", line: "[[set city=<city name>]]", about: "the city for weather",
    async run(value, { settings, save, refreshScene, findCity }) {
      try {
        const loc = await findCity(value);
        Object.assign(settings, { city: loc.city, lat: loc.lat, lon: loc.lon });
        save(); refreshScene();
        return `⚙️ Weather city → ${loc.city}`;
      } catch { return `⚙️ Couldn't find "${value}"`; }
    },
  },
  {
    id: "rule add", line: "[[rule add=<the rule, short, written as an instruction to you>]]", about: "remember one of Hiro's personal rules",
    raw: true,
    run(value, { settings }) {
      settings.rules ||= [];
      if (value.length > 200 || settings.rules.length >= 30) return null;
      settings.rules.push(value); return `📝 New rule: ${value}`;
    },
  },
  {
    id: "rule remove", line: "[[rule remove=<rule number>]]", about: "forget one of his rules",
    run(v, { settings }) {
      const n = parseInt(v, 10) - 1;
      return settings.rules?.[n] ? `🗑️ Rule removed: ${settings.rules.splice(n, 1)[0]}` : null;
    },
  },
  {
    id: "wish add", line: "[[wish add=<the ability, short>]]", about: "add an ability you don't have yet to your wishlist",
    raw: true,
    run(value, { settings }) {
      settings.wishlist ||= [];
      if (value.length > 200 || settings.wishlist.length >= 50) return null;
      settings.wishlist.push(value); return `⭐ Added to wishlist: ${value}`;
    },
  },
  {
    id: "wish remove", line: "[[wish remove=<wish number>]]", about: "remove a wish",
    run(v, { settings }) {
      const n = parseInt(v, 10) - 1;
      return settings.wishlist?.[n] ? `🗑️ Wish removed: ${settings.wishlist.splice(n, 1)[0]}` : null;
    },
  },
];

// Lines taught to the brain.
export const abilityGuide = () => ABILITIES.map((a) => `${a.line}   (${a.about})`).join("\n");

// Carry out the action lines from one reply. Returns the notes to show.
export async function runAbilities(actions, ctx) {
  const notes = [];
  for (const { id, value } of actions.slice(0, 12)) {
    const ability = ABILITIES.find((a) => a.id === id);
    if (!ability) continue;
    const note = await ability.run(ability.raw ? value : value.toLowerCase(), ctx);
    if (note) notes.push(typeof note === "string" ? { text: note } : note);
  }
  ctx.save();
  return notes;
}
