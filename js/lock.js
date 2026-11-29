// PIN lock for Yura: asked when she opens, before Settings, and before
// serious actions (like erasing her memory). Only a scrambled hash of the PIN
// is stored. It keeps casual snoopers out; it isn't bank-grade security.
import { store } from "./store.js";

const enc = new TextEncoder();
async function hash(pin, salt) {
  const buf = await crypto.subtle.digest("SHA-256", enc.encode(`${salt}:${pin}`));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export const hasPin = () => !!store.get("pin", null);

export async function setPin(pin) {
  const salt = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => b.toString(16)).join("");
  store.set("pin", { salt, hash: await hash(pin, salt) });
}
export const removePin = () => store.remove("pin");

async function check(pin) {
  const p = store.get("pin", null);
  return !p || (await hash(pin, p.salt)) === p.hash;
}

// Shows the PIN pad. Resolves true when the right PIN is entered,
// false if cancelled (only when cancel is allowed).
let unlockedUntil = 0;
export function askPin({ reason = "Enter your PIN", canCancel = true, remember = false } = {}) {
  if (!hasPin()) return Promise.resolve(true);
  if (remember && Date.now() < unlockedUntil) return Promise.resolve(true);
  return new Promise((resolve) => {
    const box = document.createElement("div");
    box.className = "pinlock";
    box.innerHTML = `
      <div class="pin-card" role="dialog" aria-label="${reason}">
        <div class="pin-face" style="background-image:url('${document.querySelector(".avatar img.base")?.src || ""}')"></div>
        <p class="pin-reason">${reason}</p>
        <div class="pin-dots"><i></i><i></i><i></i><i></i><i></i><i></i></div>
        <div class="pin-keys">${[1, 2, 3, 4, 5, 6, 7, 8, 9, "⌫", 0, "✓"].map((k) => `<button type="button" data-k="${k}">${k}</button>`).join("")}</div>
        ${canCancel ? '<button type="button" class="textbtn pin-cancel">Cancel</button>' : ""}
      </div>`;
    document.body.appendChild(box);
    let entered = "";
    const dots = box.querySelectorAll(".pin-dots i");
    const draw = () => dots.forEach((d, i) => d.classList.toggle("on", i < entered.length));
    const done = (ok) => { box.remove(); document.removeEventListener("keydown", onKey, true); if (ok && remember) unlockedUntil = Date.now() + 5 * 60e3; resolve(ok); };
    const submit = async () => {
      if (await check(entered)) return done(true);
      entered = ""; draw();
      box.querySelector(".pin-card").classList.add("shake");
      box.querySelector(".pin-reason").textContent = "Wrong PIN. Try again.";
      setTimeout(() => box.querySelector(".pin-card")?.classList.remove("shake"), 400);
    };
    const press = (k) => {
      if (k === "⌫") entered = entered.slice(0, -1);
      else if (k === "✓") return submit();
      else if (entered.length < 6) entered += k;
      draw();
      if (entered.length === 6) submit();
    };
    const onKey = (e) => {
      if (/^\d$/.test(e.key)) press(e.key);
      else if (e.key === "Backspace") press("⌫");
      else if (e.key === "Enter") press("✓");
      else if (e.key === "Escape" && canCancel) done(false);
      else return;
      e.preventDefault(); e.stopPropagation();
    };
    document.addEventListener("keydown", onKey, true);
    box.querySelector(".pin-keys").addEventListener("click", (e) => { const k = e.target.dataset?.k; if (k != null) press(k); });
    box.querySelector(".pin-cancel")?.addEventListener("click", () => done(false));
  });
}
