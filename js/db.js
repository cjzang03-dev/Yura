// Yura's long-term storage on this device (IndexedDB).
// Foundation for Phase 2: memories, plans, reminders and lessons each get
// their own "shelf". Bigger and sturdier than localStorage, and works offline.
//
//   await db.put("memories", { id: "m1", text: "Hiro likes momos" })
//   await db.get("memories", "m1")
//   await db.all("memories")
//   await db.remove("memories", "m1")

const NAME = "yura";
const VERSION = 1;
export const SHELVES = ["memories", "plans", "reminders", "lessons", "meta"];

let opening = null;
function open() {
  if (opening) return opening;
  opening = new Promise((resolve, reject) => {
    if (!("indexedDB" in globalThis)) return reject(new Error("No storage in this browser"));
    const req = indexedDB.open(NAME, VERSION);
    req.onupgradeneeded = () => {
      for (const shelf of SHELVES) {
        if (!req.result.objectStoreNames.contains(shelf)) req.result.createObjectStore(shelf, { keyPath: "id" });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
  opening.catch(() => { opening = null; });
  return opening;
}

async function run(shelf, mode, work) {
  const conn = await open();
  return new Promise((resolve, reject) => {
    const tx = conn.transaction(shelf, mode);
    const req = work(tx.objectStore(shelf));
    tx.oncomplete = () => resolve(req?.result);
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error);
  });
}

export const newId = () => (crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random().toString(36).slice(2)}`);

export const db = {
  put: (shelf, item) => {
    const stamped = { ...item, id: item.id || newId(), updatedAt: Date.now() };
    return run(shelf, "readwrite", (s) => s.put(stamped)).then(() => stamped);
  },
  get: (shelf, id) => run(shelf, "readonly", (s) => s.get(id)),
  all: (shelf) => run(shelf, "readonly", (s) => s.getAll()),
  remove: (shelf, id) => run(shelf, "readwrite", (s) => s.delete(id)),
  clear: (shelf) => run(shelf, "readwrite", (s) => s.clear()),
};
