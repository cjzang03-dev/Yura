// Locks and unlocks Yura's data with a passphrase only Hiro knows.
// Foundation for Phase 2 sync: data is encrypted on the device BEFORE it is
// uploaded, so the cloud only ever stores scrambled bytes it can't read.
// Uses the browser's built-in Web Crypto (AES-GCM 256 with a PBKDF2 key).
//
//   const box = await lock({ hello: "world" }, "my passphrase");
//   const data = await unlock(box, "my passphrase");   // { hello: "world" }

const ITERATIONS = 310000;
const enc = new TextEncoder();
const dec = new TextDecoder();

const toB64 = (bytes) => {
  const u8 = new Uint8Array(bytes);
  let s = "";
  for (let i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode(...u8.subarray(i, i + 0x8000));
  return btoa(s);
};
const fromB64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

async function keyFrom(passphrase, salt) {
  const base = await crypto.subtle.importKey("raw", enc.encode(passphrase), "PBKDF2", false, ["deriveKey"]);
  return crypto.subtle.deriveKey(
    { name: "PBKDF2", salt, iterations: ITERATIONS, hash: "SHA-256" },
    base,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"],
  );
}

// Returns a small JSON-safe box: { v, salt, iv, data } (all base64).
export async function lock(value, passphrase) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const key = await keyFrom(passphrase, salt);
  const data = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, enc.encode(JSON.stringify(value)));
  return { v: 1, salt: toB64(salt), iv: toB64(iv), data: toB64(data) };
}

// Throws if the passphrase is wrong or the box was tampered with.
export async function unlock(box, passphrase) {
  const key = await keyFrom(passphrase, fromB64(box.salt));
  try {
    const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: fromB64(box.iv) }, key, fromB64(box.data));
    return JSON.parse(dec.decode(plain));
  } catch {
    throw new Error("Wrong passphrase, or the data was changed");
  }
}
