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
