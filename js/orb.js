// The floating orb: a tiny always-on-top window for when Yura is in the
// background. Works in Chrome/Edge on computers (Document Picture-in-Picture).
// Phones get a floating bubble later, with the Android app.

const ORB_CSS = `
:root{--glow:#a66bff;--glow-soft:rgba(166,107,255,.38)}
:root[data-mode="teacher"]{--glow:#4da3ff;--glow-soft:rgba(77,163,255,.38)}
:root[data-mode="business"]{--glow:#f5c14b;--glow-soft:rgba(245,193,75,.34)}
:root[data-mode="translator"]{--glow:#3fdc8f;--glow-soft:rgba(63,220,143,.34)}
:root[data-mode="roast"]{--glow:#ff8a3d;--glow-soft:rgba(255,138,61,.38)}
:root[data-mode="dnd"]{--glow:#8a85a0;--glow-soft:rgba(138,133,160,.22)}
html,body{margin:0;height:100%;background:#07060d;color:#efecf8;font-family:"Segoe UI",system-ui,sans-serif;overflow:hidden}
body{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;padding:10px;box-sizing:border-box}
.orb{width:96px;height:96px;border-radius:50%;border:none;cursor:pointer;position:relative;flex:none;
  background:radial-gradient(circle at 35% 30%,#fff 0%,var(--glow) 30%,#1b1030 78%);
  box-shadow:0 0 24px var(--glow),0 0 70px var(--glow-soft);animation:float 3s ease-in-out infinite;transition:background .8s,box-shadow .8s}
.orb::after{content:"";position:absolute;inset:-8px;border-radius:50%;border:2px solid var(--glow);opacity:0}
body.speaking .orb::after,body.listening .orb::after{animation:ripple 1.3s ease-out infinite}
body.listening .orb{box-shadow:0 0 34px var(--glow),0 0 90px var(--glow)}
@keyframes ripple{from{opacity:.85;transform:scale(.9)}to{opacity:0;transform:scale(1.5)}}
@keyframes float{0%,100%{transform:translateY(0)}50%{transform:translateY(-4px)}}
.cap{font-size:13px;line-height:1.35;text-align:center;max-height:5.4em;overflow:hidden;color:#efecf8;opacity:.92}
.cap:empty{display:none}
.hint{font-size:11px;color:#a59fc0}
body.speaking .hint,body.listening .hint{display:none}
`;

export function initOrb({ talk }) {
  const btn = document.getElementById("orbBtn");
  if (!("documentPictureInPicture" in window)) return; // not supported: keep hidden
  btn.hidden = false;
  let pip = null;

  btn.addEventListener("click", async () => {
    if (pip) { pip.close(); return; }
    pip = await window.documentPictureInPicture.requestWindow({ width: 220, height: 230 });
    const doc = pip.document;
    doc.head.innerHTML = `<meta charset="utf-8"><title>Yura</title><style>${ORB_CSS}</style>`;
    doc.body.innerHTML = `<button class="orb" aria-label="Talk to Yura"></button><div class="cap"></div><div class="hint">Tap to talk</div>`;
    doc.querySelector(".orb").addEventListener("click", () => talk());

    // Mirror Yura's state into the orb window.
    const sync = () => {
      doc.documentElement.dataset.mode = document.documentElement.dataset.mode;
      const css = getComputedStyle(document.documentElement);
      doc.documentElement.style.setProperty("--glow", css.getPropertyValue("--glow"));
      doc.documentElement.style.setProperty("--glow-soft", css.getPropertyValue("--glow-soft"));
      doc.body.classList.toggle("speaking", document.body.classList.contains("speaking"));
      doc.body.classList.toggle("listening", document.body.classList.contains("listening"));
      const cap = document.getElementById("caption");
      doc.querySelector(".cap").textContent = cap.classList.contains("show") ? cap.textContent : "";
    };
    const obs = new MutationObserver(sync);
    obs.observe(document.body, { attributes: true, attributeFilter: ["class"] });
    obs.observe(document.documentElement, { attributes: true, attributeFilter: ["data-mode", "style"] });
    obs.observe(document.getElementById("caption"), { attributes: true, childList: true, characterData: true, subtree: true });
    sync();
    document.body.classList.add("orb-out");
    pip.addEventListener("pagehide", () => { obs.disconnect(); pip = null; document.body.classList.remove("orb-out"); });
  });
}
