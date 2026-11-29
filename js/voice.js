// Yura's voice (speech out) and ears (speech in), using the browser's
// free built-in speech features. Best in Chrome or Edge.
import { startTalking, stopTalking, wordBoundary } from "./avatar.js";

const synth = window.speechSynthesis;
export const canSpeak = !!synth;
const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition;
export const canListen = !!Recognition;

// Voice tone per mood: multiplies the speed and pitch chosen in Settings.
const MOODS = {
  neutral: [1, 1], happy: [1.05, 1.08], laugh: [1.08, 1.12], tease: [1.02, 1.06],
  gentle: [0.9, 0.96], serious: [0.95, 0.9], thinking: [0.95, 1], sleepy: [0.85, 0.94],
};
const PREFERRED = ["Aria", "Jenny", "Ava", "Michelle", "Emma", "Samantha", "Google US English", "Zira", "female", "Female"];

export function voices() {
  if (!synth) return [];
  return synth.getVoices().filter((v) => /^en[-_]/i.test(v.lang));
}

export function pickVoice(name) {
  const all = voices();
  if (name) { const v = all.find((x) => x.name === name); if (v) return v; }
  const us = all.filter((v) => /en[-_]US/i.test(v.lang));
  for (const p of PREFERRED) { const v = us.find((x) => x.name.includes(p)); if (v) return v; }
  return us[0] || all[0] || null;
}

export function onVoicesReady(cb) {
  if (!synth) return;
  if (synth.getVoices().length) cb();
  synth.addEventListener?.("voiceschanged", cb);
}

// Turn a reply into something nice to hear.
export function speakable(text) {
  return text
    .replace(/^\s*(?:[-•*]|\d+[.)])\s+/gm, "")
    .replace(/```[\s\S]*?```/g, " ")
    .replace(/`([^`]*)`/g, "$1")
    .replace(/\*\*|__|\*|_|#+\s/g, "")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/[ༀ-࿿]+/g, " ") // Dzongkha script: no free voice can read it yet
    .replace(/[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]/gu, "")
    .replace(/\s+/g, " ")
    .trim();
}

// Words free voices read badly (or spell out letter by letter), and how to say them.
const SAY_AS = [
  [/\bh+m+p+h+\b/gi, "humph"],           // Hmph, Hmmph
  [/\bh+m+f+\b/gi, "humph"],
  [/\bh+m{2,}\b/gi, "hmm"],               // Hmmmm
  [/\bmm+\b/gi, "mmm"],
  [/\bt+s+k+\b|\btch\b/gi, "tsk"],
  [/\bh+e+h+\b/gi, "heh"],
  [/\b(?:ha){2,}h?\b/gi, "haha"],
  [/\blol\b/gi, "haha"],
  [/\bu+g+h+\b/gi, "ugh"],
  [/\bp+f+t+\b/gi, "pft"],
  [/\bHir0\b/g, "Hiro"],
  [/[~→←↑↓•]/g, " "],
];
export function pronounce(text) {
  return SAY_AS.reduce((t, [re, say]) => t.replace(re, say), text);
}

function sentences(text) {
  // Chrome stops long utterances early, so speak sentence by sentence.
  return (text.match(/[^.!?…]+[.!?…]*["')\]]*\s*/g) || [text]).map((s) => s.trim()).filter(Boolean);
}

let token = 0;
export function stopSpeaking() {
  token++;
  synth?.cancel();
  stopTalking();
  document.body.classList.remove("speaking");
}

// Speaks text; resolves when done or stopped.
export function speak(text, { voiceName, rate = 1, pitch = 1.1, mood = "neutral" } = {}) {
  stopSpeaking();
  const clean = pronounce(speakable(text));
  if (!clean || !synth) return Promise.resolve();
  const my = ++token;
  const [mr, mp] = MOODS[mood] || MOODS.neutral;
  const voice = pickVoice(voiceName);
  const parts = sentences(clean);
  document.body.classList.add("speaking");
  startTalking();
  return new Promise((resolve) => {
    let i = 0;
    const finish = () => {
      if (my === token) { stopTalking(); document.body.classList.remove("speaking"); }
      resolve();
    };
    const next = () => {
      if (my !== token) return resolve();
      if (i >= parts.length) return finish();
      const u = new SpeechSynthesisUtterance(parts[i++]);
      if (voice) { u.voice = voice; u.lang = voice.lang; } else u.lang = "en-US";
      u.rate = Math.min(2, rate * mr);
      u.pitch = Math.min(2, pitch * mp);
      u.onboundary = (e) => { if (e.name === "word") wordBoundary(); };
      // A watchdog in case a voice never fires "end" (happens on some phones).
      const guard = setTimeout(next, Math.max(4000, u.text.length * 120));
      u.onend = () => { clearTimeout(guard); next(); };
      u.onerror = () => { clearTimeout(guard); next(); };
      synth.speak(u);
    };
    next();
  });
}

// Listens once. onPartial gets live text; resolves with the final text ("" if nothing).
let rec = null;
export function listen({ lang = "en-US", onPartial } = {}) {
  if (!Recognition) return Promise.reject(new Error("unsupported"));
  stopListening();
  return new Promise((resolve, reject) => {
    rec = new Recognition();
    rec.lang = lang;
    rec.interimResults = true;
    rec.continuous = false;
    rec.maxAlternatives = 1;
    let finalText = "";
    rec.onresult = (e) => {
      let interim = "";
      for (let i = e.resultIndex; i < e.results.length; i++) {
        const r = e.results[i];
        if (r.isFinal) finalText += r[0].transcript;
        else interim += r[0].transcript;
      }
      onPartial?.((finalText + interim).trim());
    };
    rec.onerror = (e) => {
      if (e.error === "no-speech" || e.error === "aborted") return;
      reject(new Error(e.error));
    };
    rec.onend = () => { rec = null; resolve(finalText.trim()); };
    try { rec.start(); } catch (err) { reject(err); }
  });
}

export function stopListening() {
  try { rec?.stop(); } catch { /* already stopped */ }
}

export const isListening = () => !!rec;
