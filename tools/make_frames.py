"""Builds Yura's animation frames from the source pictures.

Every frame is a transparent overlay the same size as the master picture.
Only the eyes or the mouth are painted, so nothing else moves when frames swap.

Run from the repository root:  python3 tools/make_frames.py
Needs: pip install pillow numpy opencv-python-headless "rembg[cpu]"
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "source"
OUT = ROOT / "assets" / "yura"
SIZE = 1024  # size the app uses
SS = 4  # supersampling for smooth lines

master = Image.open(SRC / "yura_master.png").convert("RGB")
happy = Image.open(SRC / "yura_happy.png").convert("RGB")
W, H = master.size

# Happy picture lines up with the master after this shift (measured).
HAPPY_DX, HAPPY_DY = 1, 0


def to_full(points, ox, oy, scale=3):
    return [(ox + x / scale, oy + y / scale) for x, y in points]


# Eye outlines, traced on 3x zooms of the master.
EYES = [
    {
        "upper": to_full([(35, 170), (90, 142), (160, 126), (230, 120), (290, 134), (312, 150)], 440, 360),
        "lower": to_full([(312, 150), (292, 192), (240, 216), (170, 240), (110, 254), (62, 246), (35, 205)], 440, 360),
        "skin_box": (470, 372, 560, 392),
    },
    {
        "upper": to_full([(72, 188), (120, 132), (200, 106), (270, 96), (312, 112)], 610, 300),
        "lower": to_full([(312, 112), (304, 168), (252, 200), (182, 214), (122, 206), (80, 192)], 610, 300),
        "skin_box": (650, 300, 720, 318),
    },
]

LASH = (58, 30, 48, 255)


def skin_color(box):
    px = np.asarray(master.crop(box), dtype=float).reshape(-1, 3)
    r, g, b = px[:, 0], px[:, 1], px[:, 2]
    skin = px[(r > 200) & (g > 140) & (g < 215) & (b > 130) & (b < 205) & (r > g + 20)]
    if len(skin) == 0:
        skin = px
    return tuple(int(v) for v in np.median(skin, axis=0))


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def resample(points, n):
    """Even points along a polyline."""
    pts = np.array(points, dtype=float)
    seg = np.sqrt(((pts[1:] - pts[:-1]) ** 2).sum(1))
    dist = np.concatenate([[0], np.cumsum(seg)])
    out = []
    for t in np.linspace(0, dist[-1], n):
        i = min(np.searchsorted(dist, t, side="right") - 1, len(seg) - 1)
        f = (t - dist[i]) / seg[i] if seg[i] else 0
        out.append(tuple(pts[i] + (pts[i + 1] - pts[i]) * f))
    return out


def tapered(points, max_w, min_frac=0.3):
    """Polygon for a lash line that is thick in the middle, thin at the ends."""
    pts = np.array(points, dtype=float)
    n = len(pts)
    left, right = [], []
    for i in range(n):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        t = b - a
        nrm = np.array([-t[1], t[0]]) / (np.hypot(*t) or 1)
        w = max_w * (min_frac + (1 - min_frac) * np.sin(np.pi * i / (n - 1))) / 2
        left.append(tuple(pts[i] + nrm * w))
        right.append(tuple(pts[i] - nrm * w))
    return left + right[::-1]


def inpaint(region_mask, radius=9):
    """Fill the masked area of the master from its surroundings."""
    img = cv2.cvtColor(np.asarray(master), cv2.COLOR_RGB2BGR)
    out = cv2.inpaint(img, region_mask, radius, cv2.INPAINT_TELEA)
    return Image.fromarray(cv2.cvtColor(out, cv2.COLOR_BGR2RGB))


def skin_fill(region_mask):
    """Fill the masked area column by column, blending the skin just above
    and just below it. Hair colours are ignored so no dark smudges appear."""
    src = np.asarray(master, dtype=float)
    out = src.copy()
    msk = region_mask > 0
    ys, xs = np.where(msk)
    fallback = np.array(skin_color((600, 420, 680, 470)), dtype=float)

    def is_skin(px):
        r, g, b = px[:, 0], px[:, 1], px[:, 2]
        return (r > 190) & (r > g + 25) & (g > 120) & (b > 110) & (r - b > 25)

    def sample(x, y0, y1):
        y0, y1 = max(y0, 0), min(y1, H)
        if y1 <= y0:
            return None
        px = src[y0:y1, max(x - 4, 0):x + 5].reshape(-1, 3)
        px = px[is_skin(px)]
        return np.median(px, axis=0) if len(px) >= 4 else None

    cols = {}
    for x in range(xs.min(), xs.max() + 1):
        col = np.where(msk[:, x])[0]
        if len(col):
            top_c = sample(x, col[0] - 16, col[0] - 2)
            bot_c = sample(x, col[-1] + 2, col[-1] + 16)
            cols[x] = (col[0], col[-1], top_c, bot_c)
    # Fill gaps where no skin was found with neighbours or the fallback.
    for x, (y0, y1, tc, bc) in cols.items():
        tc = tc if tc is not None else (bc if bc is not None else fallback)
        bc = bc if bc is not None else tc
        for y in range(y0, y1 + 1):
            if msk[y, x]:
                t = (y - y0) / max(y1 - y0, 1)
                out[y, x] = tc * (1 - t) + bc * t
    img = Image.fromarray(out.clip(0, 255).astype(np.uint8))
    # Soften so the fill has no visible streaks.
    soft = img.filter(ImageFilter.GaussianBlur(3))
    keep = Image.fromarray(region_mask).filter(ImageFilter.GaussianBlur(1))
    return Image.composite(soft, img, keep)


def eye_frame(closure):
    """closure 0.5 = half closed, 1.0 = fully closed."""
    cover = Image.new("L", (W, H), 0)
    dc = ImageDraw.Draw(cover)
    lids = []
    for eye in EYES:
        upper = resample(eye["upper"], 24)
        lower = resample(list(reversed(eye["lower"])), 24)  # left to right
        lid = [lerp(u, l, 0.72 if closure >= 1 else 0.45) for u, l in zip(upper, lower)]
        lids.append(lid)
        if closure >= 1:
            # Remove the whole open eye, lashes included.
            poly = [(x, y - 9) for x, y in upper] + [(x, y + 6) for x, y in reversed(lower)]
        else:
            poly = [(x, y - 9) for x, y in upper] + list(reversed(lid))
        dc.polygon(poly, fill=255)
    cover = cover.filter(ImageFilter.MaxFilter(5))
    filled = skin_fill(np.asarray(cover))

    # Draw the new lid lines on a supersampled layer.
    lines = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    for lid in lids:
        width = 6 if closure >= 1 else 9
        d.polygon([(x * SS, y * SS) for x, y in tapered(lid, width)], fill=LASH)
        if closure >= 1:
            for i in (14, 17, 20):
                x, y = lid[i]
                d.line([(x * SS, y * SS), ((x + 3) * SS, (y + 7) * SS)], fill=LASH, width=2 * SS)
    lines = lines.resize((W, H), Image.LANCZOS)

    alpha = cover.filter(ImageFilter.GaussianBlur(2))
    layer = filled.convert("RGBA")
    layer.putalpha(alpha)
    return Image.alpha_composite(layer, lines)


# Mouth: taken from the happy picture, which is already open.
MOUTH_BOX = (568, 470, 700, 560)
CLOSED_MOUTH = (586, 500, 678, 534)  # the master's closed lips


def mouth_patch():
    hx0, hy0, hx1, hy1 = (MOUTH_BOX[0] + HAPPY_DX, MOUTH_BOX[1] + HAPPY_DY,
                          MOUTH_BOX[2] + HAPPY_DX, MOUTH_BOX[3] + HAPPY_DY)
    patch = happy.crop((hx0, hy0, hx1, hy1))
    base = master.crop(MOUTH_BOX)
    a = np.asarray(patch, dtype=float)
    b = np.asarray(base, dtype=float)
    diff = np.abs(a - b).sum(2)
    m = (diff > 45).astype(np.uint8) * 255
    mask = Image.fromarray(m).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(2))
    oval = Image.new("L", patch.size, 0)
    ImageDraw.Draw(oval).ellipse((8, 6, patch.size[0] - 8, patch.size[1] - 6), fill=255)
    oval = oval.filter(ImageFilter.GaussianBlur(6))
    mask = Image.fromarray(np.minimum(np.asarray(mask), np.asarray(oval)))
    return patch, mask


def mouth_frame(sx, sy):
    """sx, sy scale the open mouth: (1,1) = 'ah', smaller = 'eh' / 'oh'."""
    patch, mask = mouth_patch()
    pw, ph = patch.size
    nw, nh = max(1, int(pw * sx)), max(1, int(ph * sy))
    p2 = patch.resize((nw, nh), Image.LANCZOS).convert("RGBA")
    p2.putalpha(mask.resize((nw, nh), Image.LANCZOS))
    x = MOUTH_BOX[0] + (pw - nw) // 2
    y = MOUTH_BOX[1] + int((ph - nh) * 0.35)

    # Erase the closed lips, then place the open mouth on top.
    erase = Image.new("L", (W, H), 0)
    ImageDraw.Draw(erase).ellipse(CLOSED_MOUTH, fill=255)
    filled = inpaint(np.asarray(erase), radius=7)
    alpha = erase.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(3))
    layer = filled.convert("RGBA")
    layer.putalpha(alpha)
    layer.alpha_composite(p2, (x, y))
    return layer


def save(img, name):
    OUT.mkdir(parents=True, exist_ok=True)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / name, "WEBP", quality=88, method=6)


def cut_out(img):
    """Remove the plain background so Yura can stand in her places.
    Needs: pip install "rembg[cpu]" (downloads the isnet-anime model once)."""
    from rembg import new_session, remove

    out = remove(img.convert("RGB"), session=new_session("isnet-anime")).convert("RGBA")
    # Trim the dark fringe left over from the old grey background.
    a = out.getchannel("A").filter(ImageFilter.MinFilter(5)).filter(ImageFilter.GaussianBlur(1.2))
    arr = np.asarray(out).astype(float)
    al = np.asarray(a).astype(float)
    lum = arr[..., :3].mean(2)
    sat = arr[..., :3].max(2) - arr[..., :3].min(2)
    al[(al < 250) & (lum < 60) & (sat < 25)] *= 0.4
    out.putalpha(Image.fromarray(al.clip(0, 255).astype(np.uint8)))
    return out


def places():
    """Every assets/source/place_<name>_<day|night>.png becomes
    assets/places/<name>/<day|night>.webp (room_* files are the room)."""
    for src in sorted(SRC.glob("*.png")):
        stem = src.stem
        if stem.startswith("room_"):
            name, time = "room", stem.split("_", 1)[1]
        elif stem.startswith("place_"):
            _, name, time = stem.split("_", 2)
        else:
            continue
        if time not in ("day", "night"):
            continue
        dest = ROOT / "assets" / "places" / name
        dest.mkdir(parents=True, exist_ok=True)
        Image.open(src).convert("RGB").resize((1600, 900), Image.LANCZOS).save(
            dest / f"{time}.webp", "WEBP", quality=82, method=6)
        print("place", name, time)


def main():
    save(cut_out(master), "base.webp")
    happy_aligned = Image.new("RGB", happy.size)
    happy_aligned.paste(happy, (-HAPPY_DX, -HAPPY_DY))
    save(cut_out(happy_aligned), "happy.webp")
    save(eye_frame(0.5), "eyes_half.webp")
    save(eye_frame(1.0), "eyes_closed.webp")
    save(mouth_frame(1.0, 1.0), "mouth_ah.webp")
    save(mouth_frame(1.0, 0.55), "mouth_eh.webp")
    save(mouth_frame(0.72, 0.8), "mouth_oh.webp")
    places()
    print("frames written to", OUT)


if __name__ == "__main__":
    main()
