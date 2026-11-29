// Yura's places.
// To add a place: put day.webp and/or night.webp in assets/places/<id>/
// (tools/make_frames.py makes them from assets/source/place_<id>_day.png and
// place_<id>_night.png) and add an entry below.
//   times   which pictures exist. With only "day", nights use a darkened copy.
//           With only "night", Yura goes there only after dark.
//   window  the glass area of an indoor picture (fractions of width/height),
//           where rain, snow and petals show. Outdoor places use the whole view.
export const PLACES = {
  room: {
    name: "her room",
    about: "Yura's cozy room with a big window looking at Bhutan's mountains and a dzong",
    times: ["day", "night"],
    window: { x: 0.311, y: 0.092, w: 0.395, h: 0.46 },
  },
  garden: {
    name: "the garden",
    about: "a flower garden on a hill with purple blossom trees, a Bhutanese pavilion, lanterns and a dzong in view",
    times: ["day"],
    outdoor: true,
  },
  cafe: {
    name: "the cafe",
    about: "a cozy Bhutanese cafe with lanterns, cakes and a big window looking at a dzong (open in the evening)",
    times: ["night"],
    window: { x: 0.33, y: 0.13, w: 0.49, h: 0.4 },
  },
  // Ready for later, once the pictures exist:
  // office:  { name: "her office", about: "a modern office/study", times: ["day","night"], window: {...} },
  // library: { name: "the library", about: "a quiet library", times: ["day","night"], window: {...} },
};

// Where Yura goes for each mode, if that place exists.
export const MODE_PLACES = {
  business: "office",
  teacher: "library",
};

export const canVisit = (id, time) => {
  const p = PLACES[id];
  if (!p) return false;
  return p.times.includes(time) || (time === "night" && p.times.includes("day"));
};

// The single-file preview packs its pictures into YURA_ASSETS.
const asset = (path) => globalThis.YURA_ASSETS?.[path] || path;

// Picture to show for a place at a time, and whether it needs darkening.
export function placeImage(id, time) {
  const p = PLACES[id];
  if (p.times.includes(time)) return { src: asset(`assets/places/${id}/${time}.webp`), darken: false };
  const other = p.times[0];
  return { src: asset(`assets/places/${id}/${other}.webp`), darken: time === "night" };
}
