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


# Returns policy (owner decision, final): NO returns after receipt; the customer inspects the device at
# pickup or delivery; a clear technical defect not stated on the device page gets an immediate full refund.
# User-facing text must never promise a return/refund period in days or returns after receipt.
RET = r"(?:إرجاع|ارجاع|الإرجاع|استرجاع|الاسترجاع|استبدال|الاستبدال|تبديل|مرتجع\w*|استرداد|الاسترداد|رد\s+المبلغ|ردّ\s+المبلغ|يُرد|تُرد|يُسترد|يسترد|refund|return|exchange|replacement)"
PERIOD = (r"(?:(?:خلال|في\s+غضون|لمدة|مدة|within|in)\s+(?:\d+|يوم|يومين|يومان|أسبوع|أسبوعين|أسبوعان|ساعة|ساعتين|ساعات|ثلاثة|سبعة|أربعة عشر|ثلاثين)\b"
          r"|\d+[- ]*(?:يوم|يومًا|أيام|أسبوع|أسابيع|ساعة|ساعات|days?|weeks?|hours?)|(?:يومين|يومان|أسبوعين|أسبوعان|أسبوع)\b)")
NEG = r"(?:لا|ولا|دون|بدون|غير|no|not|without)\s+(?:\S+\s+){0,3}$"
AFTER = r"(?:بعد\s+(?:ال)?(?:استلام|تسليم|شراء|دفع|التوصيل)|after\s+(?:receipt|delivery|pickup|purchase))"
PROMISE = r"(?:يمكنك|يمكن|بإمكانك|يحق\s+لك|إمكانية|نقبل|نضمن|ضمان|مجاني\w*|متاح\w*|can|may|free)"


def returns_findings(s):
    """Yield (rule, message) for the returns-policy rules on one string."""
    for sent in re.split(r"(?<=[.؟!])\s+|[،,؛;]\s*|\n", s):
        low = sent.lower()
        for m in re.finditer(RET, low):
            before = low[: m.start()]
            negated = re.search(NEG, before) is not None
            near = low[max(0, m.start() - 60): m.end() + 60]
            if re.search(PERIOD, near):
                yield ("returns-period", "return/refund period in days/hours is not part of the policy (no returns after receipt)")
                break
            if negated:
                continue
            if re.search(AFTER, low):
                yield ("returns-after-receipt", "promises a return/refund after receipt (policy: none after receipt)")
                break
            if re.search(PROMISE, low) and not re.search(r"يُرد|تُرد|يُسترد|يسترد|رد\s+المبلغ|ردّ\s+المبلغ|استرداد|الاسترداد|refund", m.group(0)):
                yield ("returns-promise", "promises returns/exchange (policy: inspect at receipt; refund only for a clear defect)")
                break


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
            generated = p.name.endswith(".g.dart")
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
            # English prose (user-facing copy is Arabic, but a stray English promise must not slip through)
            for m in STR.finditer(text):
                s = next(g for g in m.groups() if g is not None)
                if not HAS_AR.search(s) and s.count(" ") >= 2 and re.search(r"(?i)\b(refund|return|exchange)", s):
                    for name, msg in returns_findings(s):
                        findings.append(("FAIL", str(p), text.count("\n", 0, m.start()) + 1, name, msg, s.strip()[:90]))
            for line, s in strings(p, text):
                if s.lstrip().startswith(("http", "/", "package:")) or re.fullmatch(r"[A-Za-z0-9_\-./]+", s):
                    continue
                if re.match(r"^\[?\^?\[", s) or "[0-9" in s or "\\d" in s:  # regex literals, not copy
                    continue
                s = re.sub(r"\$\{[^}]*\}", "X", s)  # Dart/JS interpolation is code
                for name, msg in returns_findings(s):
                    findings.append(("FAIL", str(p), line, name, msg, s.strip()[:90]))
                if generated:  # generated tables: only the returns rules (the web source is linted by its own tools)
                    continue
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
