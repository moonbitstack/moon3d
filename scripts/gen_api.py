"""Regenerate docs/api.html from every package's pkg.generated.mbti and the
`///` doc comments in its sources. Run from the repository root with
`python3 scripts/gen_api.py`. The page is deterministic; CI reruns it and
requires an empty diff."""

import html
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

PACKAGES = [
    ("moon3d", "src", "moonbitstack/moon3d", "Short constructors for scenes, cameras, lights, materials and primitives, plus the offscreen Renderer3D."),
    ("camera", "src/camera", "moonbitstack/moon3d/camera", "Perspective and orthographic cameras, orbit and first-person controllers, frustum extraction and screen-space rays."),
    ("scene", "src/scene", "moonbitstack/moon3d/scene", "The scene graph: parented nodes, TRS transforms, mesh primitives, BVH culling and ray picking, and the glTF scene loader."),
    ("material", "src/material", "moonbitstack/moon3d/material", "The open Material trait, metallic-roughness PBR, cel-shaded Toon, custom closures and the name registry."),
    ("light", "src/light", "moonbitstack/moon3d/light", "Ambient, directional, point and spot lights, rigs, clustered grids, PCSS helpers and the cascaded shadow split solver."),
    ("post", "src/post", "moonbitstack/moon3d/post", "Ordered post-processing passes over RGBA8 buffers: bloom, tone mapping (Reinhard, ACES, AgX, Khronos PBR Neutral) and FXAA."),
    ("graph", "src/graph", "moonbitstack/moon3d/graph", "Declarative FrameGraph DAG compiler with dead-pass culling, topological sorting and transient resource aliasing."),
    ("skin", "src/skin", "moonbitstack/moon3d/skin", "Linear blend skinning (LBS) and volume-preserving dual quaternion skinning (DQS)."),
    ("laws", "src/laws", "moonbitstack/moon3d/laws", "Pure invariants proved with `moon prove`: band clamping, cascade monotonicity, aliasing, reversed-Z and culling bounds."),
]

DECL = re.compile(r"^pub(?:\((?:all|open)\))?\s+(fn|let|struct|enum|suberror|trait|typealias|type)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)")
VAR = re.compile(r"^\s+([A-Z]\w*)\s*(?:\([^)]*\))?\s*(?://\s*(.*))?$")


def sources(folder):
    for path in sorted((ROOT / folder).glob("*.mbt")):
        if path.name.endswith(("_test.mbt", "_wbtest.mbt")):
            continue
        yield path.read_text(encoding="utf-8").splitlines()


def docs_of(folder):
    """Doc comments keyed by declared name; inline notes keyed by Variant name."""
    out = {}
    for lines in sources(folder):
        pending, owner = [], None
        for line in lines:
            stripped = line.strip()
            if stripped == "///|":
                pending = []
                continue
            if stripped.startswith("///"):
                pending.append(stripped[3:].strip())
                continue
            if stripped.startswith("#"):
                continue
            m = DECL.match(line)
            if m:
                if pending:
                    out[m.group(2)] = "\n".join(pending)
                owner = m.group(2) if m.group(1) == "enum" else None
                pending = []
                continue
            if owner:
                if line.startswith("}"):
                    owner = None
                else:
                    v = VAR.match(line)
                    if v and v.group(2):
                        out[owner + "." + v.group(1)] = v.group(2)
            pending = []
    return out


def items_of(folder):
    lines = (ROOT / folder / "pkg.generated.mbti").read_text(encoding="utf-8").splitlines()
    items, block = [], None
    derives = []
    for line in lines:
        m = re.match(r"#derive\((.*)\)$", line)
        if m:
            derives = [part.strip().split(".")[-1] for part in m.group(1).split(",")]
            continue
        if block is not None:
            if line.startswith("}"):
                items.append(block)
                block = None
            else:
                block["body"].append(line.strip())
            continue
        if not line.startswith("pub"):
            continue
        m = re.match(r"pub(?:\((?:all|open)\))?\s+(enum|struct|suberror|trait)\s+(\w+)", line)
        if m:
            block = {
                "kind": m.group(1),
                "name": m.group(2),
                "sig": line.rstrip(" {"),
                "body": [],
                "derives": derives,
            }
            derives = []
            if not line.rstrip().endswith("{"):
                items.append(block)
                block = None
            continue
        m = re.match(r"pub fn (\w+)::(\w+)", line)
        if m:
            items.append({"kind": "method", "name": m.group(1) + "::" + m.group(2), "sig": line, "owner": m.group(1)})
            continue
        m = re.match(r"pub fn (\w+)", line)
        if m:
            items.append({"kind": "fn", "name": m.group(1), "sig": line})
            continue
        m = re.match(r"pub let (\w+)", line)
        if m:
            items.append({"kind": "let", "name": m.group(1), "sig": line})
            continue
        m = re.match(r"pub (typealias|type) (\w+)", line)
        if m:
            items.append({"kind": m.group(1), "name": m.group(2), "sig": line})
            continue
        m = re.match(r"pub impl (\w+(?:\[[^\]]*\])?) for (\w+)", line)
        if m:
            items.append({"kind": "impl", "name": m.group(1), "sig": line, "owner": m.group(2)})
    return items


FENCE = re.compile(r"```[^\n`]*\n(.*?)```", re.S)


def inline(text):
    if not text:
        return ""
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    return f"<p>{text}</p>"


def prose(text):
    if not text:
        return ""
    out, pos = [], 0
    for m in FENCE.finditer(text):
        out.append(inline(text[pos : m.start()].strip()))
        code = html.escape(m.group(1).strip("\n"), quote=False)
        out.append(f'<pre class="code-inline">{code}</pre>')
        pos = m.end()
    out.append(inline(text[pos:].strip()))
    return "".join(part for part in out if part)


def sig(text):
    return f'<pre class="sig">{html.escape(text.strip(), quote=False)}</pre>'


def anchor(pkg, name):
    return f"{pkg}-{name}".replace("::", "-").lower()


def declared(folder):
    names = set()
    for line in (ROOT / folder / "pkg.generated.mbti").read_text(encoding="utf-8").splitlines():
        m = re.match(
            r"pub(?:\(all\)|\(open\))?\s+(?:fn|let|struct|enum|suberror|trait|type|typealias)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)",
            line,
        )
        if m:
            names.add(m.group(1))
    return names


def render():
    toc, body = [], []
    for pkg, folder, route, intro in PACKAGES:
        docs, items = docs_of(folder), items_of(folder)
        names = declared(folder)
        types = [i for i in items if i["kind"] in ("struct", "enum", "suberror", "trait")]
        fns = [i for i in items if i["kind"] == "fn"]
        lets = [i for i in items if i["kind"] == "let"]
        aliases = [i for i in items if i["kind"] in ("type", "typealias")]
        methods, impls = {}, {}
        for i in items:
            if i["kind"] == "method":
                methods.setdefault(i["owner"], []).append(i)
            if i["kind"] == "impl":
                impls.setdefault(i["owner"], []).append(i["name"])
        types.sort(key=lambda i: i["name"].lower())
        fns.sort(key=lambda i: i["name"].lower())
        lets.sort(key=lambda i: i["name"].lower())
        aliases.sort(key=lambda i: i["name"].lower())

        toc.append(f'<a href="#{anchor(pkg, "top")}">{pkg}</a>')
        for f in fns:
            toc.append(f'<a class="sub" href="#{anchor(pkg, f["name"])}">{f["name"]}</a>')
        for t in types:
            toc.append(f'<a class="sub" href="#{anchor(pkg, t["name"])}">{t["name"]}</a>')

        body.append(f'<section class="api-pkg" id="{anchor(pkg, "top")}">')
        body.append(f'<div class="api-band"><h2>{pkg}</h2><span class="route">{route}</span></div>')
        body.append(f'<p class="api-intro">{html.escape(intro)}</p>')

        for f in fns:
            body.append(f'<div class="api-entry" id="{anchor(pkg, f["name"])}">')
            body.append(f'<h3><span class="kind">fn</span>{f["name"]}</h3>')
            body.append(sig(f["sig"]))
            body.append(f'<div class="doc">{prose(docs.get(f["name"], ""))}</div>')
            body.append("</div>")

        for l in lets:
            body.append(f'<div class="api-entry" id="{anchor(pkg, l["name"])}">')
            body.append(f'<h3><span class="kind">let</span>{l["name"]}</h3>')
            body.append(sig(l["sig"]))
            body.append(f'<div class="doc">{prose(docs.get(l["name"], ""))}</div>')
            body.append("</div>")

        for t in types:
            body.append(f'<div class="api-entry" id="{anchor(pkg, t["name"])}">')
            body.append(f'<h3><span class="kind {t["kind"]}">{t["kind"]}</span>{t["name"]}</h3>')
            doc = prose(docs.get(t["name"], ""))
            if doc:
                body.append(f'<div class="doc">{doc}</div>')
            body.append(sig(t["sig"] + (" {" if t["body"] else "")))
            if t["kind"] == "enum" and t["body"]:
                chips = []
                for raw in t["body"]:
                    variant = re.match(r"([A-Z]\w*)", raw)
                    if not variant:
                        continue
                    note = docs.get(t["name"] + "." + variant.group(1), "")
                    chips.append(f"<li>{html.escape(raw)}" + (f"<small>{html.escape(note)}</small>" if note else "") + "</li>")
                body.append(f'<ul class="variants">{"".join(chips)}</ul>')
            elif t["kind"] == "trait" and t["body"]:
                members = "".join(f'<li>{html.escape(line)}</li>' for line in t["body"])
                body.append(f'<ul class="variants">{members}</ul>')
            elif t["kind"] == "struct" and t["body"]:
                fields = "".join(f'<li>{html.escape(line)}</li>' for line in t["body"])
                body.append(f'<ul class="variants">{fields}</ul>')
            extra = []
            if impls.get(t["name"]):
                extra.append("implements " + ", ".join(f"<code>{html.escape(n)}</code>" for n in impls[t["name"]]))
            if t.get("derives"):
                extra.append("derives " + ", ".join(f"<code>{html.escape(n)}</code>" for n in t["derives"]))
            if extra:
                body.append(f'<div class="doc"><p>The type {", and ".join(extra)}.</p></div>')
            ms = sorted(methods.get(t["name"], []), key=lambda i: i["name"].lower())
            if ms:
                body.append('<div class="members">')
                for m in ms:
                    body.append(f'<div class="member" id="{anchor(pkg, m["name"])}">')
                    body.append(f'<h3><span class="kind method">method</span>{m["name"]}</h3>')
                    body.append(sig(m["sig"]))
                    body.append(f'<div class="doc">{prose(docs.get(m["name"], ""))}</div>')
                    body.append("</div>")
                body.append("</div>")
            body.append("</div>")

        for a in aliases:
            body.append(f'<div class="api-entry" id="{anchor(pkg, a["name"])}">')
            body.append(f'<h3><span class="kind">{a["kind"]}</span>{a["name"]}</h3>')
            body.append(sig(a["sig"]))
            body.append(f'<div class="doc">{prose(docs.get(a["name"], ""))}</div>')
            body.append("</div>")

        body.append("</section>")

        shown = {f["name"] for f in fns} | {l["name"] for l in lets} | {t["name"] for t in types} | {a["name"] for a in aliases}
        shown |= {m["name"] for group in methods.values() for m in group}
        missing = sorted(n for n in names if n not in shown)
        if missing:
            raise SystemExit(f"{pkg}: the reference leaves out {', '.join(missing)}")
    body.append(
        '<div class="pager"><a class="btn btn-ghost" href="guide.html">← Guide</a>'
        '<a class="btn btn-ghost" href="https://github.com/moonbitstack/moon3d" rel="noopener">GitHub</a></div>'
    )
    page = (ROOT / "docs" / "api.template.html").read_text(encoding="utf-8")
    page = page.replace("<!-- toc -->", "\n".join(toc)).replace("<!-- body -->", "\n".join(body))
    (ROOT / "docs" / "api.html").write_text(page, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    render()
