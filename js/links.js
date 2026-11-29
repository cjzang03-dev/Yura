// Opening apps and websites. A web page can't start programs, but it can open
// links, and on Android many links open the real app (YouTube, WhatsApp, Maps…).
// Messages are only ever pre-filled: Hiro taps Send himself.

export const APPS = {
  youtube: "https://www.youtube.com",
  instagram: "https://www.instagram.com",
  tiktok: "https://www.tiktok.com",
  facebook: "https://www.facebook.com",
  whatsapp: "https://web.whatsapp.com",
  spotify: "https://open.spotify.com",
  gmail: "https://mail.google.com",
  maps: "https://www.google.com/maps",
  google: "https://www.google.com",
  calendar: "https://calendar.google.com",
  drive: "https://drive.google.com",
  docs: "https://docs.google.com",
  news: "https://news.google.com",
  translate: "https://translate.google.com",
  linkedin: "https://www.linkedin.com",
  x: "https://x.com",
  netflix: "https://www.netflix.com",
  canva: "https://www.canva.com",
};

const isPhone = () => /Android|iPhone|iPad/i.test(navigator.userAgent);
const q = encodeURIComponent;

export function findContact(contacts = [], who = "") {
  const w = who.trim().toLowerCase();
  if (!w) return null;
  return contacts.find((c) => c.name.toLowerCase() === w) ||
    contacts.find((c) => c.name.toLowerCase().includes(w) || w.includes(c.name.toLowerCase())) || null;
}

const digits = (s) => String(s || "").replace(/[^\d+]/g, "").replace(/(?!^)\+/g, "");

// Each builder returns { url, label } or { error }.
export const BUILD = {
  app(v) {
    const key = v.trim().toLowerCase().replace(/\s+/g, "");
    const url = APPS[key] || (key === "whatsapp" && isPhone() ? "https://wa.me/" : null);
    if (!url) return { error: `I don't know the app "${v}" yet` };
    return { url: key === "whatsapp" && isPhone() ? "https://wa.me/" : url, label: `Open ${v.trim()}` };
  },
  url(v) {
    const s = v.trim();
    if (!/^https?:\/\/[^\s]+$/i.test(s)) return { error: "That doesn't look like a web address" };
    return { url: s, label: `Open ${s.replace(/^https?:\/\//, "").slice(0, 40)}` };
  },
  youtube: (v) => ({ url: `https://www.youtube.com/results?search_query=${q(v.trim())}`, label: `▶ YouTube: ${v.trim()}` }),
  search: (v) => ({ url: `https://www.google.com/search?q=${q(v.trim())}`, label: `🔎 Search: ${v.trim()}` }),
  maps: (v) => ({ url: `https://www.google.com/maps/search/?api=1&query=${q(v.trim())}`, label: `📍 Maps: ${v.trim()}` }),
  spotify: (v) => ({ url: `https://open.spotify.com/search/${q(v.trim())}`, label: `🎵 Spotify: ${v.trim()}` }),
  whatsapp(v, contacts) {
    const [who, ...rest] = v.split("|");
    const text = rest.join("|").trim();
    const c = findContact(contacts, who);
    const num = digits(c?.phone || (/\d{6,}/.test(who) ? who : "")).replace(/^\+/, "");
    const url = `https://wa.me/${num}${text ? `?text=${q(text)}` : ""}`;
    return { url, label: `💬 WhatsApp${c ? ` ${c.name}` : num ? ` ${num}` : ""}: “${text.slice(0, 40)}”`, needsContact: !num && who.trim() ? who.trim() : null };
  },
  sms(v, contacts) {
    const [who, ...rest] = v.split("|");
    const text = rest.join("|").trim();
    const c = findContact(contacts, who);
    const num = digits(c?.phone || who);
    if (!num) return { error: `I don't have ${who.trim()}'s number yet` };
    return { url: `sms:${num}${text ? `?body=${q(text)}` : ""}`, label: `✉️ SMS ${c?.name || num}` };
  },
  call(v, contacts) {
    const c = findContact(contacts, v);
    const num = digits(c?.phone || v);
    if (!num) return { error: `I don't have ${v.trim()}'s number yet` };
    return { url: `tel:${num}`, label: `📞 Call ${c?.name || num}` };
  },
  email(v, contacts) {
    const [who = "", subject = "", ...body] = v.split("|").map((s) => s.trim());
    const c = findContact(contacts, who);
    const to = c?.email || (/@/.test(who) ? who : "");
    return { url: `mailto:${to}?subject=${q(subject)}&body=${q(body.join(" | "))}`, label: `📧 Email${c ? ` ${c.name}` : to ? ` ${to}` : ""}: ${subject.slice(0, 40)}` };
  },
};

// Try to open right away. Browsers may block this when it isn't straight after
// a tap; the chat always shows a button too, so one tap is enough.
export function openLink(url) {
  try {
    if (/^https?:/i.test(url)) {
      const w = window.open(url, "_blank");
      if (w) { try { w.opener = null; } catch { /* cross-origin */ } return true; }
      return false;
    }
    const a = document.createElement("a"); // tel:, sms:, mailto: hand over to the phone/app
    a.href = url; a.rel = "noopener";
    document.body.appendChild(a); a.click(); a.remove();
    return true;
  } catch { return false; }
}
