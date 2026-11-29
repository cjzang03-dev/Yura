"""Packs the whole Yura app into ONE html file you can open without hosting.

Pictures, styles and code all go inside the file. It also switches on the
demo brain, so the preview answers a few things even without a Gemini key.

Run from the repository root:  python3 tools/build_preview.py [output.html]
"""
import base64
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "dist" / "yura_preview.html"

# Modules in the order they depend on each other.
ORDER = ["store", "db", "places", "links", "life", "abilities", "avatar", "scene", "routine", "lock", "brain", "persona", "voice", "orb", "app"]


def data_uri(path):
    mime = {"webp": "image/webp", "png": "image/png"}[path.suffix[1:]]
    return f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode()


def module_js(name):
    """Wrap one ES module so it can live in a single script with the others."""
    src = (ROOT / "js" / f"{name}.js").read_text(encoding="utf-8")
    lines = []
    for line in src.splitlines():
        m = re.match(r'\s*import \* as (\w+) from "\./(\w+)\.js";', line)
        if m:
            lines.append(f"const {m[1]} = __yura_{m[2]};")
            continue
        m = re.match(r'\s*import \{([^}]*)\} from "\./(\w+)\.js";', line)
        if m:
            names = ", ".join(n.strip().replace(" as ", ": ") for n in m[1].split(",") if n.strip())
            lines.append(f"const {{ {names} }} = __yura_{m[2]};")
            continue
        lines.append(line)
    body = "\n".join(lines)
    exports = re.findall(r"^export (?:async )?(?:function|const|class|let) (\w+)", body, re.M)
    body = re.sub(r"^export ", "", body, flags=re.M)
    return f"const __yura_{name} = (() => {{\n{body}\nreturn {{ {', '.join(exports)} }};\n}})();\n"


def main():
    html = (ROOT / "index.html").read_text(encoding="utf-8")
    css = (ROOT / "css" / "style.css").read_text(encoding="utf-8")

    # Every picture the app might ask for by path.
    assets = {}
    for p in sorted((ROOT / "assets" / "places").rglob("*.webp")):
        assets[p.relative_to(ROOT).as_posix()] = data_uri(p)

    # Pictures written directly in the page.
    def inline_src(m):
        path = ROOT / m[1]
        return f'src="{data_uri(path)}"' if path.exists() else m[0]
    html = re.sub(r'src="((?:assets|icons)/[^"]+\.(?:webp|png))"', inline_src, html)
    html = re.sub(r'href="(icons/[^"]+\.png)"', lambda m: f'href="{data_uri(ROOT / m[1])}"', html)

    # Styles and code inline; no manifest or service worker in a single file.
    html = html.replace('<link rel="stylesheet" href="css/style.css">', f"<style>\n{css}\n</style>")
    html = re.sub(r'\s*<link rel="manifest"[^>]*>', "", html)
    code = "".join(module_js(n) for n in ORDER)
    boot = f"globalThis.YURA_DEMO = true;\nglobalThis.YURA_ASSETS = {json.dumps(assets)};\n"
    html = html.replace('<script type="module" src="js/app.js"></script>',
                        f"<script>\n{boot}</script>\n<script type=\"module\">\n{code}</script>")
    html = html.replace("<title>Yura</title>", "<title>Yura Preview</title>")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(html, encoding="utf-8")
    print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
