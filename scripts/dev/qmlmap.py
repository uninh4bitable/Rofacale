#!/usr/bin/env python3
"""QML dependency map for the Mugen Shell tree (Graphify has no QML extractor).

Deterministic, local, regex-based. Every edge is backed by an import plus an
existing file; nothing is guessed from names alone.

Edge kinds
  import      explicit `import "dir"` / `import "dir" as A` used as A.Type or A.Singleton
  same-dir    QML's implicit import of the file's own directory
  qmldir      type registered in a qmldir file
Text references (regex over string literals, not resolved through QML):
  scripts, shaders, commands

Usage
  qmlmap.py build                 write docs/generated/qml-index.md and qml-graph.json
  qmlmap.py show NAME|PATH        one component: API + edges
  qmlmap.py usedby NAME|PATH [-d N]   reverse dependencies (depth N, default 1)
  qmlmap.py uses NAME|PATH        forward dependencies
  qmlmap.py grep WORD             components whose API (property/signal/function) mentions WORD
"""
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "config/quickshell/mugen-shell"
OUT_MD = REPO / "docs/generated/qml-index.md"
OUT_JSON = REPO / "docs/generated/qml-graph.json"

RE_IMPORT_DIR = re.compile(r'^\s*import\s+"([^"]+)"(?:\s+as\s+(\w+))?', re.M)
RE_IMPORT_MOD = re.compile(r'^\s*import\s+([A-Za-z][\w.]*)(?:\s+[\d.]+)?(?:\s+as\s+(\w+))?\s*$', re.M)
RE_PRAGMA_SINGLETON = re.compile(r'^\s*pragma\s+Singleton\b', re.M)
RE_PROP = re.compile(r'^\s*(?:(?:required|readonly|default)\s+)*property\s+([\w<>.]+)\s+(\w+)', re.M)
RE_ALIAS = re.compile(r'^\s*(?:readonly\s+)?property\s+alias\s+(\w+)', re.M)
RE_SIGNAL = re.compile(r'^\s*signal\s+(\w+)\s*(\([^)]*\))?', re.M)
RE_FUNC = re.compile(r'^\s*function\s+(\w+)\s*\(([^)]*)\)', re.M)
RE_TYPE_USE = re.compile(r'(?:^|[\s:{;])(?:(\w+)\.)?([A-Z]\w*)\s*\{', re.M)
RE_QUALIFIED = re.compile(r'\b([A-Za-z_]\w*)\.([A-Z]\w*)\b')
RE_BARE_SINGLETON = re.compile(r'(?<![\w.])([A-Z]\w*)\.[a-z_]\w*')
RE_SCRIPT = re.compile(r'scripts/([\w.-]+\.(?:sh|py|css))')
RE_SHADER = re.compile(r'([\w-]+\.(?:frag|vert)(?:\.qsb)?)(?![\w])')
RE_CMD = re.compile(r'(?:command|exec|execDetached|startDetached)\s*[:(]\s*\[\s*"([^"]+)"')
RE_SHC = re.compile(r'\[\s*"(?:sh|bash)"\s*,\s*"-c"\s*,\s*"([A-Za-z0-9_./-]+)')
RE_COMMENT_LINE = re.compile(r'^\s*//.*$', re.M)
RE_COMMENT_BLOCK = re.compile(r'/\*.*?\*/', re.S)



def write_if_changed(path, text):
    """Keep mtime stable when nothing changed (graph freshness checks rely on it)."""
    if not path.exists() or path.read_text() != text:
        path.write_text(text)

def strip_comments(text):
    return RE_COMMENT_LINE.sub("", RE_COMMENT_BLOCK.sub("", text))


def rel(p):
    return p.relative_to(ROOT).as_posix()


def parse_qmldirs():
    """qmldir entries: {dir: {TypeName: (file, singleton)}}"""
    out = defaultdict(dict)
    for qd in ROOT.rglob("qmldir"):
        for line in qd.read_text(errors="replace").splitlines():
            parts = line.split()
            if not parts or parts[0] in ("module", "plugin", "import", "depends", "#", "typeinfo", "classname"):
                continue
            single = parts[0] == "singleton"
            if single:
                parts = parts[1:]
            if len(parts) >= 3 and parts[-1].endswith(".qml"):
                out[qd.parent][parts[0]] = (qd.parent / parts[-1], single)
    return out


def build():
    files = sorted(ROOT.rglob("*.qml"))
    qmldirs = parse_qmldirs()
    by_dir = defaultdict(dict)  # dir -> {Type: path}
    for f in files:
        by_dir[f.parent][f.stem] = f
    singletons = set()
    info = {}
    for f in files:
        raw = f.read_text(errors="replace")
        text = strip_comments(raw)
        if RE_PRAGMA_SINGLETON.search(text):
            singletons.add(f)
        info[f] = {"raw": raw, "text": text}

    nodes, edges = {}, []
    for f in files:
        text = info[f]["text"]
        dir_imports, alias_dirs, modules = [], {}, []
        for m in RE_IMPORT_DIR.finditer(text):
            d = (f.parent / m.group(1)).resolve()
            if m.group(2):
                alias_dirs[m.group(2)] = d
            else:
                dir_imports.append(d)
        for m in RE_IMPORT_MOD.finditer(text):
            modules.append(m.group(1) + (f" as {m.group(2)}" if m.group(2) else ""))
        root_type = None
        body = RE_IMPORT_DIR.sub("", RE_IMPORT_MOD.sub("", text))
        mt = re.search(r'^\s*(?:(\w+)\.)?([A-Z]\w*)\s*\{', body, re.M)
        if mt:
            root_type = (mt.group(1) + "." if mt.group(1) else "") + mt.group(2)

        def lookup(name, alias=None):
            if alias is not None:
                d = alias_dirs.get(alias)
                if d is None:
                    return None, None
                hit = by_dir.get(d, {}).get(name) or qmldirs.get(d, {}).get(name, (None,))[0]
                return (hit, "import") if hit else (None, None)
            if name in by_dir.get(f.parent, {}) and by_dir[f.parent][name] != f:
                return by_dir[f.parent][name], "same-dir"
            for d in dir_imports:
                hit = by_dir.get(d, {}).get(name) or qmldirs.get(d, {}).get(name, (None,))[0]
                if hit:
                    return hit, "import"
            return None, None

        found = {}
        for m in RE_TYPE_USE.finditer(text):
            alias, name = m.group(1), m.group(2)
            tgt, kind = lookup(name, alias)
            if tgt and tgt != f:
                found[(tgt, "instantiates")] = kind
        for m in RE_QUALIFIED.finditer(text):
            alias, name = m.group(1), m.group(2)
            if alias in alias_dirs:
                tgt, kind = lookup(name, alias)
                if tgt and tgt != f:
                    rel_kind = "singleton" if tgt in singletons else "references"
                    found.setdefault((tgt, rel_kind), kind)
        for m in RE_BARE_SINGLETON.finditer(text):
            tgt, kind = lookup(m.group(1))
            if tgt and tgt in singletons and tgt != f:
                found.setdefault((tgt, "singleton"), kind)
        for (tgt, relname), kind in sorted(found.items(), key=lambda x: (rel(x[0][0]), x[0][1])):
            edges.append({"from": rel(f), "to": rel(tgt), "rel": relname, "via": kind})

        raw = info[f]["raw"]
        cmds = sorted({c.rsplit("/", 1)[-1] for c in RE_CMD.findall(text)} | set(RE_SHC.findall(text)))
        nodes[rel(f)] = {
            "type": root_type,
            "singleton": f in singletons,
            "modules": sorted(set(modules)),
            "properties": [f"{t} {n}" for t, n in RE_PROP.findall(text) if t != "alias"] + [f"alias {n}" for n in RE_ALIAS.findall(text)],
            "signals": [n + (a or "()") for n, a in RE_SIGNAL.findall(text)],
            "functions": [f"{n}({a.strip()})" for n, a in RE_FUNC.findall(text)],
            "scripts": sorted(set(RE_SCRIPT.findall(raw))),
            "shaders": sorted(set(RE_SHADER.findall(raw))),
            "commands": cmds,
            "lines": raw.count("\n") + 1,
        }
    return {"root": "config/quickshell/mugen-shell", "nodes": nodes, "edges": edges}


def index_by_target(g):
    inc, out = defaultdict(list), defaultdict(list)
    for e in g["edges"]:
        out[e["from"]].append(e)
        inc[e["to"]].append(e)
    return inc, out


def write(g):
    inc, out = index_by_target(g)
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    write_if_changed(OUT_JSON, json.dumps(g, indent=1, sort_keys=True) + "\n")
    L = ["# QML index (generated)", "",
         "Generated by `scripts/dev/qmlmap.py build` (`make qml-index`). Do not edit by hand.",
         "Paths are relative to `config/quickshell/mugen-shell/`. Edges are resolved through",
         "QML imports and existing files only (`via`: import | same-dir | qmldir).",
         "Scripts/shaders/commands are regex matches on string literals (text references).",
         "Query one component: `graphify section \"<path>.qml\"` or `make qml Q=<Name>`.", "",
         f"Files: {len(g['nodes'])} · edges: {len(g['edges'])} · singletons: "
         f"{sum(1 for n in g['nodes'].values() if n['singleton'])}", ""]
    groups = defaultdict(list)
    for p in g["nodes"]:
        groups[p.rsplit("/", 1)[0] if "/" in p else "."].append(p)
    L.append("## Directories\n")
    for d in sorted(groups):
        L.append(f"- `{d}/` — {len(groups[d])} files")
    L.append("")
    for d in sorted(groups):
        L.append(f"## {d}/\n")
        for p in sorted(groups[d]):
            n = g["nodes"][p]
            L.append(f"### {p}\n")
            kind = "singleton " if n["singleton"] else ""
            L.append(f"- root: {kind}`{n['type']}` · {n['lines']} lines")
            if n["modules"]:
                L.append("- modules: " + ", ".join(n["modules"]))
            for key in ("properties", "signals", "functions"):
                if n[key]:
                    vals = n[key]
                    shown = ", ".join(f"`{v}`" for v in vals[:40]) + (f" … (+{len(vals) - 40})" if len(vals) > 40 else "")
                    L.append(f"- {key}: {shown}")
            uses = out.get(p, [])
            if uses:
                L.append("- uses: " + ", ".join(f"[{e['to']}] ({e['rel']}, {e['via']})" for e in uses))
            used = inc.get(p, [])
            if used:
                L.append("- used by: " + ", ".join(f"[{e['from']}] ({e['rel']})" for e in used))
            if n["scripts"]:
                # Code spans with repo paths: Graphify turns them into heading -> file `references` edges.
                L.append("- scripts (text refs): " + ", ".join(f"`{g['root']}/scripts/{x}`" for x in n["scripts"]))
            for key in ("shaders", "commands"):
                if n[key]:
                    L.append(f"- {key} (text refs): " + ", ".join(n[key]))
            L.append("")
    write_if_changed(OUT_MD, "\n".join(L))
    print(f"qml-index: {len(g['nodes'])} files, {len(g['edges'])} edges -> {OUT_MD.relative_to(REPO)}")


def load():
    if not OUT_JSON.exists():
        sys.exit("no index yet: run `make qml-index`")
    return json.loads(OUT_JSON.read_text())


def resolve(g, q):
    q = q.removeprefix("config/quickshell/mugen-shell/")
    if q in g["nodes"]:
        return [q]
    hits = [p for p in g["nodes"] if p.rsplit("/", 1)[-1].removesuffix(".qml") == q]
    if not hits:
        hits = [p for p in g["nodes"] if q.lower() in p.lower()]
    if not hits:
        sys.exit(f"no QML file matches '{q}'")
    return hits


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return
    cmd, args = argv[0], argv[1:]
    if cmd == "build":
        write(build())
        return
    g = load()
    inc, out = index_by_target(g)
    if cmd == "grep":
        w = args[0].lower()
        for p, n in sorted(g["nodes"].items()):
            api = [v for k in ("properties", "signals", "functions") for v in n[k] if w in v.lower()]
            if api:
                print(f"{p}: {', '.join(api[:8])}")
        return
    depth = 1
    if "-d" in args:
        depth = int(args[args.index("-d") + 1])
        args = [a for i, a in enumerate(args) if a != "-d" and (i == 0 or args[i - 1] != "-d")]
    for p in resolve(g, args[0]):
        n = g["nodes"][p]
        if cmd == "show":
            print(f"{p}  ({'singleton ' if n['singleton'] else ''}{n['type']}, {n['lines']} lines)")
            for key in ("modules", "properties", "signals", "functions", "scripts", "shaders", "commands"):
                if n[key]:
                    print(f"  {key}: {', '.join(n[key])}")
                elif key in ("properties", "signals", "functions"):
                    # Explicit "none": an absent line made agents re-check the source.
                    print(f"  {key}: (none declared in this file)")
            for e in out.get(p, []):
                print(f"  uses    {e['to']} ({e['rel']}, {e['via']})")
            for e in inc.get(p, []):
                print(f"  used by {e['from']} ({e['rel']})")
        elif cmd in ("usedby", "uses"):
            seen, frontier = {p}, [p]
            for level in range(1, depth + 1):
                nxt = []
                for x in frontier:
                    for e in (inc if cmd == "usedby" else out).get(x, []):
                        y = e["from"] if cmd == "usedby" else e["to"]
                        if y not in seen:
                            seen.add(y)
                            nxt.append(y)
                            print(f"{'  ' * level}{y} ({e['rel']})")
                frontier = nxt
        else:
            sys.exit(f"unknown command: {cmd}")


if __name__ == "__main__":
    main(sys.argv[1:])
