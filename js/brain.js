// Yura's brain. Phase 1 uses Google's Gemini (free tier).
// Another brain (for example Claude) can be added later as another provider
// with the same think() shape, without touching the rest of the app.

const GEMINI = "https://generativelanguage.googleapis.com/v1beta";
export const DEFAULT_MODEL = "gemini-2.5-flash";

export class BrainError extends Error {
  constructor(kind, message) { super(message); this.kind = kind; }
}

// history: [{ role: "hiro" | "yura", text }]
export async function think({ key, model, system, history }) {
  if (!key && globalThis.YURA_DEMO) {
    await new Promise((r) => setTimeout(r, 700));
    return demoReply(system, history);
  }
  if (!key) throw new BrainError("nokey", "No Gemini key yet");
  const contents = history.map((m) => ({
    role: m.role === "hiro" ? "user" : "model",
    parts: [{ text: m.text }],
  }));
  const body = {
    systemInstruction: { parts: [{ text: system }] },
    contents,
    generationConfig: { temperature: 0.9, maxOutputTokens: 2048 },
  };
  // Flash models answer faster when they skip deep thinking.
  if (/flash/.test(model)) body.generationConfig.thinkingConfig = { thinkingBudget: 0 };

  let res = await call(model, key, body);
  let data = await res.json().catch(() => ({}));
  if (res.status === 400 && body.generationConfig.thinkingConfig && /thinking/i.test(data?.error?.message || "")) {
    // This model doesn't accept the thinking setting; retry without it.
    delete body.generationConfig.thinkingConfig;
    res = await call(model, key, body);
    data = await res.json().catch(() => ({}));
  }
  if (!res.ok) {
    const msg = data?.error?.message || `HTTP ${res.status}`;
    if (res.status === 429) throw new BrainError("quota", msg);
    if (res.status === 404) throw new BrainError("model", msg);
    if (res.status === 400 && /api key/i.test(msg)) throw new BrainError("badkey", msg);
    if (res.status === 403) throw new BrainError("badkey", msg);
    throw new BrainError("other", msg);
  }
  const cand = data.candidates?.[0];
  const text = (cand?.content?.parts || []).filter((p) => p.text && !p.thought).map((p) => p.text).join("").trim();
  if (!text) {
    if (cand?.finishReason === "SAFETY" || data.promptFeedback?.blockReason) throw new BrainError("blocked", "blocked");
    throw new BrainError("empty", "Empty reply");
  }
  return text;
}

function call(model, key, body) {
  return fetch(`${GEMINI}/models/${encodeURIComponent(model)}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": key },
    body: JSON.stringify(body),
  }).catch(() => { throw new BrainError("offline", "No internet connection"); });
}

export async function listModels(key) {
  const res = await fetch(`${GEMINI}/models?pageSize=200`, { headers: { "x-goog-api-key": key } });
  if (!res.ok) throw new BrainError("badkey", "Could not list models");
  const data = await res.json();
  return (data.models || [])
    .filter((m) => (m.supportedGenerationMethods || []).includes("generateContent"))
    .map((m) => m.name.replace(/^models\//, ""))
    .filter((n) => /gemini/.test(n));
}

// A few scripted answers so the single-file preview works without a key.
// Only used when YURA_DEMO is set (the preview file); the real app never uses it.
function demoReply(system, history) {
  const said = (history[history.length - 1]?.text || "").toLowerCase();
  const places = (system.match(/place=<([^>]+)>/)?.[1] || "room").split("|");
  const current = system.match(/MODES \(current: (\w+)\)/)?.[1] || "normal";
  const line = (mode, mood, place, text) => `[[mode=${mode}; mood=${mood}; place=${place}]]\n${text}`;
  const here = system.match(/currently in: ([^.]+)\./)?.[1] || "";
  const at = here.includes("garden") ? "garden" : here.includes("cafe") ? "cafe" : "room";

  const callMe = said.match(/call me ([\w\s]{1,20}?)(?:[.!,]|$)/);
  if (callMe) { const n = callMe[1].trim().replace(/^\w/, (c) => c.toUpperCase()); return line(current, "happy", at, `[[rule add=Call Hiro "${n}" instead of Hiro or Boss]]\nFine, fine… ${n} it is. Hmph, it suits you. 💜`); }
  const glow = said.match(/glow (purple|pink|red|blue|cyan|green|gold|white)/);
  if (glow) return line("normal", "happy", at, `[[set glow=${glow[1]}]]\nOoh, ${glow[1]}! How do I look, Hiro?`);
  if (/slower/.test(said)) return line(current, "gentle", at, "[[set speed=slower]]\nOkay… slowing… down. Better, Hiro?");
  if (/faster|speed up/.test(said)) return line(current, "happy", at, "[[set speed=faster]]\nFaster? Okay! Try to keep up, Hiro!");
  if (/deeper|lower/.test(said)) return line(current, "neutral", at, "[[set pitch=lower]]\nLike this? A little more serious now.");
  if (/higher|cuter/.test(said)) return line(current, "happy", at, "[[set pitch=higher]]\nHow about this? Cuter, right?");
  if (/(different|another|change your) voice/.test(said)) return line(current, "neutral", at, "[[set voice=next]]\nNew voice! Do you like this one, or should I try another?");
  if (/captions? off|no captions/.test(said)) return line(current, "neutral", at, "[[set captions=off]]\nCaptions off. Just listen to me then. 😌");
  if (/captions? on/.test(said)) return line(current, "neutral", at, "[[set captions=on]]\nCaptions are back on.");
  if (/emoji/.test(said)) return line(current, "neutral", at, "[[rule add=Never use emojis]]\nOkay. No more emojis from now on.");
  if (/no mercy/.test(said)) return line("roast", "laugh", at, "[[set roast=nomercy]]\nNo mercy? You asked for it, Hiro. Your to-do list has been \"almost done\" since last month.");
  if (/go easy|be nice/.test(said)) return line(current, "gentle", at, "[[set roast=mild]]\nOkay, okay, I'll go easy on you. Gently.");
  if (/open|spotify|alarm|remind|send|whatsapp|learn to/.test(said)) return line(current, "tease", at, "[[wish add=" + said.replace(/[\[\]]/g, "").slice(0, 80) + "]]\nHmph, I can't do that yet, Hiro. But I've added it to my wishlist so it can be built for me later!");
  if (/roast/.test(said)) return line("roast", "laugh", at, "Roast you? Hiro, you opened YouTube \"for research\" six times today. Your business will be the best-informed one in Bhutan. Eventually. 😏");
  if (/coffee|cafe|café/.test(said)) return places.includes("cafe")
    ? line("normal", "happy", "cafe", "Coffee date? Fine… but you're paying, Hiro. ☕ Look, you can see the dzong from here.")
    : line(current, "tease", at, "Hmph, the café only opens in the evening, Hiro. Patience! How about a walk in the garden instead?");
  if (/walk|garden|outside/.test(said)) return line("normal", "happy", "garden", "A walk? Okay! The garden is so pretty right now. Come on, before you change your mind.");
  if (/home|room|go back/.test(said)) return line(current, "neutral", "room", "Back home it is. Ahh, my cozy room. 💜");
  if (/teach|learn|lesson/.test(said)) return line("teacher", "neutral", at, "Great choice! Lesson one of marketing:\n- **Know your customer**: who exactly are you selling to?\n- **Know their problem**: what keeps them up at night?\n- **Show your solution**: why you, not someone else?\n\nQuick question: who is your ideal customer?");
  if (/business|boss|project|work/.test(said)) return line("business", "serious", at, "Sure thing, Boss. What are we working on today: the plan, the pitch, or the numbers?");
  if (/translat/.test(said)) return line("translator", "neutral", at, "Translator mode on. Tell me what to translate and into which language.");
  if (/sad|tired|stress|bad day|upset/.test(said)) return line("normal", "gentle", at, "Hey… come here. You don't have to be strong all the time, Hiro. Tell me what happened. I'm listening.");
  if (/dzongkha|kuzu/.test(said)) return line(current, "happy", at, "ཀུ་ཟུ་ཟང་པོ་ལགས། Kuzuzangpo la, Hiro! I can read and write Dzongkha, but my voice can't speak it yet.");
  if (/disturb|busy|focus/.test(said)) return line("dnd", "neutral", at, "Okay. I'll stay quiet.");
  if (/normal|stop|enough/.test(said)) return line("normal", "happy", at, "Back to normal! So, what's up, Hiro?");
  if (/who are you|your name|about you/.test(said)) return line(current, "happy", at, "I'm Yura, your Ultra Reliable Assistant! Born 01/01/2000, living in your devices. Kind, smart… and only a tiny bit tsundere. Hmph.");
  return line(current, "tease", at, "This is only my preview brain, Hiro, so I know just a few tricks. Try: \"roast me\", \"let's go for a walk\", \"talk slower\", \"call me Chief\", \"teach me marketing\", or \"open Spotify\". Paste your Gemini key in Settings to talk to the real me!");
}
