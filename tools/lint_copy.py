#!/usr/bin/env python3
"""Arabic copy linter (stdlib only). Scans string literals that contain Arabic in Dart, JS/JSX and PHP.

Usage: python3 tools/lint_copy.py [--root DIR ...] [--glossary docs/copy-glossary.json]
Default roots: ./lib, ../wex-web/src, ../wex-api/app (those that exist).
Exit 1 when any FAIL finding exists; WARN findings are printed only.
"""
import json, pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent
AR = "؀-ۿ"
EMOJI = re.compile("[\U0001F300-\U0001FAFF☀-➿\U0001F000-\U0001F2FF⭐⬆↔-↪]")
HAS_AR = re.compile(f"[{AR}]")
STR = re.compile(r"""'((?:[^'\\\n]|\\.)*)'|"((?:[^"\\\n]|\\.)*)"|`((?:[^`\\]|\\.)*)`""", re.S)
JSX_TEXT = re.compile(r">([^<>{}\n]*[%s][^<>{}\n]*)<" % AR)

RULES = [
    ("space-before-punct", re.compile(f"(?<=[{AR}\\d]) +[،؟!:؛]"), "FAIL", "space before ، ؟ ! : ؛"),
    ("space-before-dot", re.compile(f"(?<=[{AR}]) +\\.(?!\\w)"), "FAIL", "space before a full stop"),
    ("latin-punct", re.compile(f"[{AR}][?,;]|[?,;](?=[{AR}])"), "FAIL", "Latin ? , ; next to Arabic letters (use ؟ ، ؛)"),
    ("exclamation", re.compile("!"), "FAIL", "exclamation mark"),
    ("double-space", re.compile("  +"), "FAIL", "double space"),
    ("tatweel", re.compile("ـ"), "FAIL", "tatweel"),
    ("arabic-digits", re.compile("[٠-٩۰-۹]"), "FAIL", "Arabic-Indic digits (use Western digits)"),
    ("emoji", EMOJI, "FAIL", "emoji"),
    ("double-dots", re.compile(r"(?<!\.)\.\.(?!\.)"), "FAIL", "'..'"),
    ("ellipsis", re.compile(r"\.\.\."), "WARN", "three dots (use … only where it reads naturally)"),
    ("no-space-after-punct", re.compile(f"[،؟؛](?=[{AR}A-Za-z0-9])"), "FAIL", "missing space after ، ؟ ؛"),
]


def load_glossary(path):
    g = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    out = []
    for level, key in (("FAIL", "fail"), ("WARN", "warn")):
        for e in g.get(key, []):
            if e.get("bad") and e.get("good") != "":
                pat = re.compile(f"(?<![{AR}]){re.escape(e['bad'])}(?![{AR}])")
                out.append((f"glossary:{e['bad']}", pat, level, f"{e['bad']} -> {e['good']}" + (f" ({e['note']})" if e.get("note") else "")))
    return out


def strings(path, text):
    """Yield (lineno, string) for string literals / JSX text containing Arabic."""
    suffix = path.suffix
    seen = set()
    for m in STR.finditer(text):
        s = next(g for g in m.groups() if g is not None)
        if HAS_AR.search(s):
            line = text.count("\n", 0, m.start()) + 1
            seen.add((line, s))
            yield line, s
    if suffix in (".jsx", ".tsx", ".js"):
        for m in JSX_TEXT.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            if (line, m.group(1)) not in seen:
                yield line, m.group(1)


def scan(roots, glossary_rules):
    findings = []
    exts = {".dart", ".js", ".jsx", ".ts", ".tsx", ".php"}
    for root in roots:
        root = pathlib.Path(root)
        if not root.exists():
            continue
        for p in root.rglob("*"):
            if p.suffix not in exts or any(x in p.parts for x in ("node_modules", "build", "dist", ".dart_tool", "vendor", "__tests__", "tests", "test")):
                continue
            if p.name.endswith(".g.dart"):
                continue
            # digit conversion tables (Arabic-Indic -> Western) are data used to normalise what customers type, not copy
            if p.name == "ascii_digits.dart":
                continue
            # CLI developer output and historical (already-applied) migrations are not UI copy.
            if "Commands" in p.parts or re.search(r"Migrations/2026-11-(1\d|2[0-7])-", str(p)):
                continue
            try:
                text = p.read_text(encoding="utf-8")
            except Exception:
                continue
            for line, s in strings(p, text):
                if s.lstrip().startswith(("http", "/", "package:")) or re.fullmatch(r"[A-Za-z0-9_\-./]+", s):
                    continue
                if re.match(r"^\[?\^?\[", s) or "[0-9" in s or "\\d" in s:  # regex literals, not copy
                    continue
                s = re.sub(r"\$\{[^}]*\}", "X", s)  # Dart/JS interpolation is code
                for name, pat, level, msg in RULES + glossary_rules:
                    for m in pat.finditer(s):
                        findings.append((level, str(p), line, name, msg, s.strip()[:90]))
                        break
    return findings


def main(argv):
    roots, gloss = [], HERE / "docs/copy-glossary.json"
    i = 0
    while i < len(argv):
        if argv[i] == "--root":
            roots.append(argv[i + 1]); i += 2
        elif argv[i] == "--glossary":
            gloss = argv[i + 1]; i += 2
        else:
            i += 1
    if not roots:
        roots = [HERE / "lib", HERE.parent / "wex-web/src", HERE.parent / "wex-api/app"]
    findings = scan(roots, load_glossary(gloss))
    fails = 0
    for level, f, line, name, msg, s in sorted(findings, key=lambda x: (x[1], x[2])):
        print(f"{level} [{name}] {msg} -> {f}:{line}: {s}")
        fails += level == "FAIL"
    print(f"lint_copy: {fails} fail, {len(findings) - fails} warn")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
