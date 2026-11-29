// Yura's brain. Two providers with the same shape:
//   Gemini (Google, free tier) is the default.
//   Claude (Anthropic, paid) is ready for later: it only runs if Hiro adds a
//   Claude key and picks it in Settings.
// think() uses the chosen brain and falls back to the other one when it can.

export const DEFAULT_MODEL = "gemini-2.5-flash";
export const CLAUDE_MODELS = {
  "claude-opus-5-5": "Claude Opus 5.5 (smartest)",
  "claude-sonnet-5-5": "Claude Sonnet 5.5 (cheaper)",
  "claude-haiku-5-5": "Claude Haiku 5.5 (cheapest, fastest)",
};
export const DEFAULT_CLAUDE_MODEL = "claude-opus-5-5";

export class BrainError extends Error {
  constructor(kind, message) { super(message); this.kind = kind; }
}

// system: { stable, context }. "stable" rarely changes (cached by Claude);
// "context" (time, weather, place) changes every message.
// history: [{ role: "hiro" | "yura", text }]
export async function think({ settings, system, history }) {
  if (!settings.key && !settings.claudeKey && globalThis.YURA_DEMO) {
    await new Promise((r) => setTimeout(r, 700));
    return demoReply(`${system.stable}\n\n${system.context}`, history);
  }
  const order = settings.brain === "claude" ? ["claude", "gemini"] : ["gemini", "claude"];
  const usable = order.filter((b) => (b === "claude" ? settings.claudeKey : settings.key));
  if (!usable.length) throw new BrainError("nokey", "No brain key yet");

  let firstError = null;
  for (const brain of usable) {
    try {
      return brain === "claude"
        ? await claude({ key: settings.claudeKey, model: settings.claudeModel || DEFAULT_CLAUDE_MODEL, effort: settings.effort || "low", system, history })
        : await gemini({ key: settings.key, model: settings.model || DEFAULT_MODEL, system, history });
    } catch (err) {
      firstError ||= err;
      // Only switch brains for problems the other brain doesn't share.
      if (!(err instanceof BrainError) || !["quota", "credits", "busy", "badkey", "model"].includes(err.kind)) throw err;
    }
  }
  throw firstError;
}

/* ---------------- Gemini (free) ---------------- */
const GEMINI = "https://generativelanguage.googleapis.com/v1beta";

async function gemini({ key, model, system, history }) {
  const body = {
    systemInstruction: { parts: [{ text: `${system.stable}\n\n${system.context}` }] },
    contents: history.map((m) => ({ role: m.role === "hiro" ? "user" : "model", parts: [{ text: m.text }] })),
    generationConfig: { temperature: 0.9, maxOutputTokens: 2048 },
  };
  // Flash models answer faster when they skip deep thinking.
  if (/flash/.test(model)) body.generationConfig.thinkingConfig = { thinkingBudget: 0 };

  let res = await geminiCall(model, key, body);
  let data = await res.json().catch(() => ({}));
  if (res.status === 400 && body.generationConfig.thinkingConfig && /thinking/i.test(data?.error?.message || "")) {
    delete body.generationConfig.thinkingConfig; // this model doesn't accept that setting
    res = await geminiCall(model, key, body);
    data = await res.json().catch(() => ({}));
  }
  if (!res.ok) {
    const msg = data?.error?.message || `HTTP ${res.status}`;
    if (res.status === 429) throw new BrainError("quota", msg);
    if (res.status === 404) throw new BrainError("model", msg);
    if ((res.status === 400 && /api key/i.test(msg)) || res.status === 403) throw new BrainError("badkey", msg);
    if (res.status >= 500) throw new BrainError("busy", msg);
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

function geminiCall(model, key, body) {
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

/* ---------------- Claude (paid, for later) ---------------- */
// Raw HTTP to the Messages API, because this app has no build step to bundle the SDK.
// Each request sends a fresh text-only history (no thinking blocks are echoed back),
// so the time/weather context can change between messages safely.
const CLAUDE_URL = "https://api.anthropic.com/v1/messages";

async function claude({ key, model, effort, system, history }) {
  const body = {
    model,
    max_tokens: 16000,
    system: [
      { type: "text", text: system.stable, cache_control: { type: "ephemeral" } }, // cached: cheaper repeats
      { type: "text", text: system.context },
    ],
    messages: claudeMessages(history),
    output_config: { effort }, // thinking is always on for these models; effort sets how much
  };
  const headers = {
    "content-type": "application/json",
    "x-api-key": key,
    "anthropic-version": "2026-10-21",
    "anthropic-dangerous-direct-browser-access": "true", // called from Hiro's own browser with his own key
  };
  // If a safety classifier declines, the API retries on a fallback model inside the same call.
  // (Claude Haiku 5.5 has no server-side fallback.)
  if (!/haiku/.test(model)) {
    body.fallbacks = "default";
    headers["anthropic-beta"] = "server-side-fallback-2026-07-01";
  }

  let res;
  try {
    res = await fetch(CLAUDE_URL, { method: "POST", headers, body: JSON.stringify(body) });
  } catch {
    throw new BrainError("offline", "No internet connection");
  }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const msg = data?.error?.message || `HTTP ${res.status}`;
    const type = data?.error?.type || "";
    if (res.status === 401 || res.status === 403 || type === "authentication_error" || type === "permission_error") throw new BrainError("badkey", msg);
    if (res.status === 429 || type === "rate_limit_error") throw new BrainError("quota", msg);
    if (res.status === 529 || res.status >= 500 || type === "overloaded_error") throw new BrainError("busy", msg);
    if (res.status === 404 || type === "not_found_error") throw new BrainError("model", msg);
    if (/credit balance|billing|purchase credits/i.test(msg)) throw new BrainError("credits", msg);
    throw new BrainError("other", msg);
  }
  // Check why it stopped before reading the content.
  if (data.stop_reason === "refusal") throw new BrainError("blocked", data.stop_details?.explanation || "refusal");
  const text = (data.content || []).filter((b) => b.type === "text").map((b) => b.text).join("").trim();
  if (!text) throw new BrainError("empty", "Empty reply");
  return text;
}

// Claude needs the first message to be from the user (same-role neighbours are fine).
function claudeMessages(history) {
  const msgs = history.map((m) => ({ role: m.role === "hiro" ? "user" : "assistant", content: m.text }));
  while (msgs.length && msgs[0].role !== "user") msgs.shift();
  return msgs;
}

// A few scripted answers so the single-file preview works without a key.
// Only used when YURA_DEMO is set (the preview file); the real app never uses it.
function demoReply(system, history) {
  const said = (history[history.length - 1]?.text || "").toLowerCase();
  const places = ([...system.matchAll(/place=<([^>]+)>/g)].pop()?.[1] || "room").split("|");
  const current = system.match(/MODES \(current: (\w+)\)/)?.[1] || "normal";
  const line = (mode, mood, place, text) => `[[mode=${mode}; mood=${mood}; place=${place}]]\n${text}`;
  const here = system.match(/currently in: ([^.]+)\./)?.[1] || "";
  const at = here.includes("garden") ? "garden" : here.includes("cafe") ? "cafe" : "room";

  if (/sad|tired|exhausted|stress|bad day|upset|lonely|depress|not (feeling|doing) (well|good|okay)|cry|anxious|worried/.test(said)) return line("normal", "gentle", at, "Hey… come here. You don't have to be strong all the time, Hiro. Tell me what happened. I'm listening.");
  const memSection = system.match(/WHAT YOU REMEMBER ABOUT HIRO\n([\s\S]*?)\n\n/)?.[1] || "";
  const rememberIt = said.match(/(?:remember (?:that )?|don'?t forget (?:that )?)(.{3,120})/);
  if (rememberIt && !/remind/.test(said)) { const fact = rememberIt[1].replace(/\bi'?m\b|\bi am\b/g, "Hiro is").replace(/\bi (love|like|hate|want|need|play|work|study)\b/g, (_, v) => `Hiro ${v}s`).replace(/\bi have\b/g, "Hiro has").replace(/\bi\b/g, "Hiro").replace(/\bmy\b/g, "Hiro's").replace(/[.!]$/, ""); return line(current, "happy", at, `[[memory add=${fact}]]\nGot it. I'll remember that, Hiro. 💜`); }
  if (/what do you (know|remember) about me/.test(said)) return line(current, "happy", at, /\(nothing yet\)/.test(memSection) || !memSection ? "Hmm… not much yet! Tell me about yourself and I'll remember." : `Here's what I remember:\n${memSection.split("\n").map((l) => `- ${l.replace(/^\d+\.\s*/, "")}`).join("\n")}`);
  const remIn = said.match(/remind me in (\d+) ?(min|minute|minutes|hour|hours)s? (?:to )?(.+)/);
  if (remIn) return line(current, "neutral", at, `[[remind at=in ${remIn[1]} ${remIn[2]} | ${remIn[3]}]]\nOkay! I'll remind you in ${remIn[1]} ${remIn[2]}.`);
  const remAt = said.match(/remind me (?:at|by) (\d{1,2}(?::\d{2})?\s?(?:am|pm)?)(?: (tomorrow))? (?:to )?(.+)/);
  if (remAt) return line(current, "neutral", at, `[[remind at=${remAt[2] || "today"} ${remAt[1].replace(/\s/g, "")} | ${remAt[3]}]]\nReminder set. Don't make me remind you twice, Humph.`);
  if (/plan my day/.test(said)) return line(current, "happy", at, "[[task add=Work on the business pitch | today | 10:00]]\n[[task add=Lunch break | today | 13:00]]\n[[task add=Learn one marketing lesson with Yura | today | 16:00]]\n[[task add=Walk and relax | today | 18:00]]\nHere's a simple plan for today. Tell me what else you need to do and I'll fit it in!");
  const addTask = said.match(/(?:add|put) (.+?) (?:to|on|in) (?:my )?(?:plan|list|tasks?|to-?do)(?: for (today|tomorrow))?/);
  if (addTask) return line(current, "neutral", at, `[[task add=${addTask[1]} | ${addTask[2] || "today"}]]\nAdded to your plan.`);
  const ytPlay = said.match(/(?:play|put on) (.+?)(?: on youtube)?$/);
  if (/youtube/.test(said) && ytPlay) return line(current, "happy", at, `[[open youtube=${ytPlay[1].replace(/ on youtube/, "")}]]\nPlaying it on YouTube for you.`);
  const openApp = said.match(/open (youtube|instagram|tiktok|facebook|spotify|gmail|maps|google|calendar|whatsapp|netflix|canva|news|translate)/);
  if (openApp) return line(current, "neutral", at, `[[open app=${openApp[1]}]]\nOpening ${openApp[1]}!`);
  const findPlace = said.match(/(?:find|where is|where are|search for) (.+?) near me/);
  if (findPlace) return line(current, "neutral", at, `[[open maps=${findPlace[1]} near me]]\nHere, on Maps.`);
  const wa = said.match(/(?:message|text|tell) (\w+)(?: on whatsapp)?(?: that)? (.+)/);
  if (wa && /whatsapp|message|text/.test(said)) return line(current, "neutral", at, `[[open whatsapp=${wa[1]} | ${wa[2].replace(/ on whatsapp/, "")}]]\nYour message is ready. Just tap send.`);
  const callWho = said.match(/call (\w+)/);
  if (callWho && !/call me/.test(said)) return line(current, "neutral", at, `[[open call=${callWho[1]}]]\nOpening the dialer for ${callWho[1]}.`);
  const google = said.match(/(?:google|search(?: the web)? for|look up) (.+)/);
  if (google) return line(current, "neutral", at, `[[open search=${google[1]}]]\nSearching for that.`);
  const callMe = said.match(/call me ([\w\s]{1,20}?)(?:[.!,]|$)/);
  if (callMe) { const n = callMe[1].trim().replace(/^\w/, (c) => c.toUpperCase()); return line(current, "happy", at, `[[rule add=Call Hiro "${n}" instead of Hiro or Boss]]\nFine, fine… ${n} it is. Hmph, it suits you. 💜`); }
  const glow = said.match(/glow (purple|pink|red|blue|cyan|green|gold|white)/);
  if (glow) return line("normal", "happy", at, `[[set glow=${glow[1]}]]\nOoh, ${glow[1]}! How do I look, Hiro?`);
  if (/slow(er)? down|slower|too fast|so fast|can'?t (catch|follow|understand) you|calm down/.test(said)) return line(current, "gentle", at, "[[set speed=slower]]\nOkay… slowing… down. Better, Hiro?");
  if (/faster|speed up|too slow|so slow|hurry( up)?|quicker/.test(said)) return line(current, "happy", at, "[[set speed=faster]]\nFaster? Okay! Try to keep up, Hiro!");
  if (/deeper|lower (your )?voice|more serious voice|mature voice/.test(said)) return line(current, "neutral", at, "[[set pitch=lower]]\nLike this? A little more serious now.");
  if (/higher|cuter|squeaky|cute voice|sweeter voice/.test(said)) return line(current, "happy", at, "[[set pitch=higher]]\nHow about this? Cuter, right?");
  if (/(different|another|new|other) voice|change (your|the) voice|don'?t like (your|this) voice|switch voice/.test(said)) return line(current, "neutral", at, "[[set voice=next]]\nNew voice! Do you like this one, or should I try another?");
  if (/(captions?|subtitles?|text under you)\b.*\b(off|hide|remove|stop)|(hide|remove|no|stop|turn off)\b.*\b(captions?|subtitles?)/.test(said)) return line(current, "neutral", at, "[[set captions=off]]\nCaptions off. Just listen to me then. 😌");
  if (/(captions?|subtitles?)\b.*\b(on|show|back)|(show|turn on)\b.*\b(captions?|subtitles?)/.test(said)) return line(current, "neutral", at, "[[set captions=on]]\nCaptions are back on.");
  if (/emoji|smiley|those faces/.test(said)) return line(current, "neutral", at, "[[rule add=Never use emojis]]\nOkay. No more emojis from now on.");
  if (/no mercy|savage|destroy me|go hard|harder roast|brutal/.test(said)) return line("roast", "laugh", at, "[[set roast=nomercy]]\nNo mercy? You asked for it, Hiro. Your to-do list has been \"almost done\" since last month.");
  if (/go easy|be nice|too mean|that hurt|softer roast|gentle roast/.test(said)) return line(current, "gentle", at, "[[set roast=mild]]\nOkay, okay, I'll go easy on you. Gently.");
  if (/\b(open|launch|start)\b.*\b(chrome|word|excel|game|program|settings|files?)|turn (up|down) the volume|screenshot|alarm clock|learn to|can you (draw|sing|make (a|an) (image|picture|video))/.test(said)) return line(current, "tease", at, "[[wish add=" + said.replace(/[\[\]]/g, "").slice(0, 80) + "]]\nHmph, I can't do that yet, Hiro. But I've added it to my wishlist so it can be built for me later!");
  if (/roast|insult me|make fun of me|tease me|burn me|say something mean/.test(said)) return line("roast", "laugh", at, "Roast you? Hiro, you opened YouTube \"for research\" six times today. Your business will be the best-informed one in Bhutan. Eventually. 😏");
  if (/coffee|caf[eé]|tea\b|thirsty|caffeine|hungry|snack|cake|eat something|grab a drink/.test(said)) return places.includes("cafe")
    ? line("normal", "happy", "cafe", "Coffee date? Fine… but you're paying, Hiro. ☕ Look, you can see the dzong from here.")
    : line(current, "tease", at, "Hmph, the café only opens in the evening, Hiro. Patience! How about a walk in the garden instead?");
  if (/walk|garden|outside|go out|fresh air|stroll|bored|let'?s go somewhere|park|flowers/.test(said)) return line("normal", "happy", "garden", "A walk? Okay! The garden is so pretty right now. Come on, before you change your mind.");
  if (/home|your room|go back|go inside|back in/.test(said)) return line(current, "neutral", "room", "Back home it is. Ahh, my cozy room. 💜");
  if (/business|project|startup|company|my work|pitch|customers?|marketing plan|sales|revenue|idea for/.test(said)) return line("business", "serious", at, "Sure thing, Boss. What are we working on today: the plan, the pitch, or the numbers?");
  if (/translat|in english|in dzongkha|what does .* mean|how do (you|i) say/.test(said)) return line("translator", "neutral", at, "Translator mode on. Tell me what to translate and into which language.");
  if (/dzongkha|kuzu|bhutanese language/.test(said)) return line(current, "happy", at, "ཀུ་ཟུ་ཟང་པོ་ལགས། Kuzuzangpo la, Hiro! I can read and write Dzongkha, but my voice can't speak it yet.");
  if (/disturb|i'?m busy|need to focus|leave me|be quiet|shh+|silence/.test(said)) return line("dnd", "neutral", at, "Okay. I'll stay quiet.");
  if (/normal|back to (you|yourself)|that'?s enough|enough|stop (that|it)/.test(said)) return line("normal", "happy", at, "Back to normal! So, what's up, Hiro?");
  if (/who are you|your name|about you(rself)?|introduce|what are you/.test(said)) return line(current, "happy", at, "I'm Yura, your Ultra Reliable Assistant! Born 01/01/2000, living in your devices. Kind, smart… and only a tiny bit tsundere. Hmph.");
  if (/teach|learn|lesson|explain|how (do|does|to)|what (is|are)|tutor|study|understand/.test(said)) return line("teacher", "neutral", at, "Great choice! Lesson one of marketing:\n- **Know your customer**: who exactly are you selling to?\n- **Know their problem**: what keeps them up at night?\n- **Show your solution**: why you, not someone else?\n\nQuick question: who is your ideal customer?");
  return line(current, "tease", at, "This is only my preview brain, Hiro, so I know just a few tricks. Try: \"roast me\", \"let's go for a walk\", \"talk slower\", \"call me Chief\", \"teach me marketing\", or \"open Spotify\". Paste your Gemini key in Settings to talk to the real me!");
}
