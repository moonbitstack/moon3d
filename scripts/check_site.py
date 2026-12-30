"""Static checks for the documentation site under docs/.

Run from the repository root with `python3 scripts/check_site.py`. It verifies
the five-piece structure, per-page chrome, machine-checkable layout rules,
API completeness against the generated interfaces, and that the CSS keeps the
standard scrollbar properties inside the feature query. Exit code is non-zero
when any check fails."""

import html.parser
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html", "showcase.html"]
OPTIONAL_FILES = [
    "assets/logo.svg",
    "assets/site.css",
    "assets/studio.js",
    "assets/gl.js",
]

errors = []


def fail(msg):
    errors.append(msg)


class Page(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.tags = []
        self.ids = set()
        self.links = []
        self.scripts = []
        self.styles = []
        self.meta = []
        self.img_alt = []
        self.pres_lang = []
        self.zh_attrs = 0
        self.html_attrs = None
        self.text_by_tag = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        self.tags.append(tag)
        if "id" in a:
            self.ids.add(a["id"])
        if tag == "html":
            self.html_attrs = a
        if tag == "a" and "href" in a:
            self.links.append(a["href"])
        if tag == "script" and "src" in a:
            self.scripts.append(a["src"])
        if tag == "link" and a.get("rel"):
            if "stylesheet" in a["rel"]:
                self.styles.append(a.get("href", ""))
            elif a["rel"] == "icon":
                self.meta.append(("icon", a.get("href", "")))
        if tag == "meta" and "name" in a:
            self.meta.append((a["name"], a.get("content", "")))
        if tag == "img":
            self.img_alt.append("alt" in a and bool(a["alt"].strip()))
        if tag == "pre" and "data-lang" in a:
            self.pres_lang.append(a["data-lang"])
        if any(k.startswith("data-zh") for k in a):
            self.zh_attrs += 1


def internal_target(href):
    if href.startswith(("#", "http://", "https://", "mailto:", "data:")):
        return None
    return href.split("#", 1)[0].split("?", 1)[0]


for name in PAGES:
    path = DOCS / name
    if not path.exists():
        fail(f"missing page docs/{name}")
        continue
    text = path.read_text(encoding="utf-8")
    p = Page()
    p.feed(text)
    if p.html_attrs is None or p.html_attrs.get("lang") != "en":
        fail(f"{name}: <html lang=\"en\"> is required (Chinese is layered on top)")
    if "viewport" not in [m[0] for m in p.meta]:
        fail(f"{name}: viewport meta is missing")
    if not any(k == "icon" and v for k, v in p.meta):
        fail(f"{name}: favicon link is missing")
    if "assets/site.css" not in p.styles:
        fail(f"{name}: does not load assets/site.css")
    if "stage" not in p.ids:
        fail(f"{name}: no #stage canvas")
    if text.count("assets/logo.svg") < 2:
        fail(f"{name}: logo.svg should appear in the header and the page body/footer")
    for src in p.scripts:
        if not src.startswith("assets/"):
            fail(f"{name}: unexpected external script {src}")
    if not any("studio.js" in s for s in p.scripts):
        fail(f"{name}: assets/studio.js is not loaded")
    for href in p.links:
        if href.startswith("http://"):
            fail(f"{name}: insecure link {href}")
        target = internal_target(href)
        if target and not (DOCS / target).exists():
            fail(f"{name}: broken local link {href}")
    for href in p.styles:
        if href.startswith("http"):
            fail(f"{name}: external stylesheet {href}")
    gh = sum(1 for h in p.links if "github.com/moonbitstack/moon3d" in h)
    if gh < 2:
        fail(f"{name}: needs GitHub links in both the header and the bottom of the page ({gh} found)")
    for link in ("index.html", "guide.html", "api.html", "showcase.html"):
        if link not in " ".join(p.links):
            fail(f"{name}: missing navigation link to {link}")
    if not all(p.img_alt):
        fail(f"{name}: an <img> is missing alt text")
    if p.zh_attrs < 12:
        fail(f"{name}: expected bilingual data-zh labels ({p.zh_attrs} found)")
    if re.search(r"\b0\.\d+\.\d+\b", text):
        fail(f"{name}: hard-codes a module version number")
    if name == "index.html":
        stations = text.count("data-station=")
        if stations < 4:
            fail(f"index.html: expected at least four 3D stations, found {stations}")
    if name in ("guide.html", "api.html"):
        if "reader" not in text:
            fail(f"{name}: missing reading plate")
    if name in ("index.html", "guide.html"):
        if '<pre data-lang="mbt"' not in text:
            fail(f"{name}: expected at least one compile-checked MoonBit block")

# Generated API page lists every name from every interface file.
mbti_names = {}
for folder in ("src", "src/camera", "src/scene", "src/material", "src/light", "src/post", "src/graph", "src/skin", "src/laws"):
    mbti = ROOT / folder / "pkg.generated.mbti"
    if not mbti.exists():
        fail(f"missing interface file {folder}/pkg.generated.mbti")
        continue
    names = set()
    for line in mbti.read_text(encoding="utf-8").splitlines():
        m = re.match(
            r"pub(?:\(all\)|\(open\))?\s+(?:fn|let|struct|enum|suberror|trait|type|typealias)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)",
            line,
        )
        if m:
            names.add(m.group(1))
    mbti_names[folder] = names
api_path = DOCS / "api.html"
if api_path.exists():
    api_text = api_path.read_text(encoding="utf-8")
    for folder, names in mbti_names.items():
        for n in sorted(names):
            leaf = n.split("::")[-1]
            if f">{leaf}<" not in api_text and f"::{leaf}" not in api_text:
                fail(f"api.html: missing {folder} item {n}")

# CSS rules.
css_path = DOCS / "assets/site.css"
if css_path.exists():
    css = css_path.read_text(encoding="utf-8")
    if "user-select: none" not in css or "-webkit-user-select: none" not in css:
        fail("site.css: global user-select: none is missing")
    if "no-contextual" not in css:
        fail("site.css: font-variant-ligatures: no-contextual is missing")
    if "prefers-reduced-motion" not in css:
        fail("site.css: reduced-motion handling is missing")
    if "::-webkit-scrollbar" not in css:
        fail("site.css: custom scrollbars are missing")
    # Standard scrollbar properties are only allowed inside @supports not selector(::-webkit-scrollbar).
    marker = "@supports not selector(::-webkit-scrollbar)"
    stripped, pos = [], 0
    while True:
        i = css.find(marker, pos)
        if i < 0:
            stripped.append(css[pos:])
            break
        stripped.append(css[pos:i])
        j = css.find("{", i)
        depth, k = 1, j + 1
        while k < len(css) and depth > 0:
            if css[k] == "{":
                depth += 1
            elif css[k] == "}":
                depth -= 1
            k += 1
        stripped.append(" ")
        pos = k
    outside = "".join(stripped)
    if re.search(r"scrollbar-(width|color)\s*:", outside):
        fail("site.css: scrollbar-width/scrollbar-color must stay inside @supports not selector(::-webkit-scrollbar)")
    # No one-sided border joined with a border-radius in the same rule.
    for block in re.finditer(r"([^{}]+)\{([^{}]*)\}", css):
        sel, body = block.group(1).strip().split("\n")[-1], block.group(2)
        if "border-radius" in body and re.search(r"border-(left|right|top|bottom)\s*:", body):
            fail(f"site.css: one-sided border with border-radius in '{sel.strip()}'")

logo = DOCS / "assets" / "logo.svg"
if logo.exists():
    svg = logo.read_text(encoding="utf-8")
    if "<svg" not in svg or 'viewBox=' not in svg or 'xmlns="http://www.w3.org/2000/svg"' not in svg:
        fail("logo.svg: needs a viewBox and xmlns")

for rel in OPTIONAL_FILES:
    if not (DOCS / rel).exists():
        fail(f"missing docs/{rel}")

if errors:
    print("site check failed:")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print("site check passed: 4 pages, 4 assets, API coverage complete, CSS rules honoured")
