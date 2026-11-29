// Yura's face: blinking, talking mouth, happy face.
const frame = (name) => document.querySelector(`[data-frame="${name}"]`);
const show = (name, on) => frame(name)?.classList.toggle("on", on);
const MOUTHS = ["mouth_eh", "mouth_ah", "mouth_oh"];

let mouthTimer = null;
let currentMouth = null;
let blinkTimer = null;

function blink() {
  show("eyes_half", true);
  setTimeout(() => { show("eyes_half", false); show("eyes_closed", true); }, 60);
  setTimeout(() => { show("eyes_closed", false); show("eyes_half", true); }, 150);
  setTimeout(() => show("eyes_half", false), 210);
  // Sometimes a quick double blink, like people do.
  const next = Math.random() < 0.15 ? 380 : 2500 + Math.random() * 3500;
  blinkTimer = setTimeout(blink, next);
}

export function startBlinking() {
  clearTimeout(blinkTimer);
  blinkTimer = setTimeout(blink, 1500);
}

function setMouth(name) {
  if (currentMouth) show(currentMouth, false);
  currentMouth = name;
  if (name) show(name, true);
}

// Mouth moves while she talks. A word boundary gives a fresh shape; the timer
// keeps it moving for voices that don't report word boundaries.
export function startTalking() {
  stopTalking();
  const shapes = [...MOUTHS, null, "mouth_ah", "mouth_eh", null];
  mouthTimer = setInterval(() => setMouth(shapes[Math.floor(Math.random() * shapes.length)]), 110);
}

export function wordBoundary() {
  setMouth(MOUTHS[Math.floor(Math.random() * MOUTHS.length)]);
}

export function stopTalking() {
  clearInterval(mouthTimer);
  mouthTimer = null;
  setMouth(null);
}

export async function smile(ms = 1600) {
  show("happy", true);
  await new Promise((r) => setTimeout(r, ms));
  show("happy", false);
}
