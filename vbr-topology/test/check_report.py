#!/usr/bin/env python3
"""Check a vbr-topology result: compare the two collectors' models and check the rendered report pages.

Usage:
  python3 test/check_report.py <result-dir> [--prev <older-result-dir>] [--commit <sha>] [--shots <dir>]
  python3 test/check_report.py --ps <topology.json> --py <topology.json> [...]

<result-dir> holds topology.json / topology.html (PowerShell) and python_result/topology.json / topology.html
(Python), as the lab run writes them. Either side may be missing.

Data checks list what differs; they do not judge it (known differences are in the CHANGELOG "Known
limitations"). FAIL lines are hard errors: wrong commit, different VBR, and page checks (JavaScript errors, a
legend or card outside the diagram, a link not drawn, an n/a cell without its note). The exit code is 1 when
there is a FAIL.

Page checks open each topology.html in headless Chrome (CHROME env var, else the usual install paths), in
English and Chinese, and save one full-size screenshot of each diagram to --shots (default: a temp folder).
Standard library only.
"""
import argparse
import base64
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

JOB_FIELDS = ["type", "typeDetail", "repository", "target", "lastRun", "lastResult", "retention", "gfs",
              "encrypted", "disabled", "sources"]
BACKUP_FIELDS = ["job", "created", "repository", "platform", "restorePoints", "lastBackup", "onDisk"]
OBJECT_FIELDS = ["restorePoints", "lastBackup", "onDisk"]

fails = []
lines = []


def out(s=""):
    lines.append(s)


def fail(s):
    fails.append(s)
    out("FAIL " + s)


def load(path):
    if path and os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    return None


def blank(v):
    return v is None or v == "" or v == [] or v == {}


def short(v, n=90):
    s = json.dumps(v, ensure_ascii=False) if not isinstance(v, str) else repr(v)
    return s if len(s) <= n else s[:n - 1] + "…"


def names(m):
    return {n["id"]: n["name"] for n in m["nodes"]}


def link_map(m):
    nm = names(m)
    return {(l["kind"], nm.get(l["source"], l["source"]), nm.get(l["target"], l["target"])): sorted(l.get("jobs") or [])
            for l in m["links"]}


def backup_key(b):
    return (b["name"], b.get("state"), b.get("group"))


def fmt_key(k):
    return " | ".join("" if x is None else str(x) for x in k)


# --------------------------------------------------------------------------
# Data checks
# --------------------------------------------------------------------------

def check_versions(sides, commit):
    out("== Versions")
    seen = {}
    for tag, m in sides:
        v = m.get("vbr") or {}
        out(f"  {tag}: {v.get('name')}  tool {v.get('toolVersion')} {v.get('toolCommit') or '(no commit)'}  "
            f"collected {v.get('collectedAt')}  {v.get('apiVersion') or ''} {v.get('build') or ''}".rstrip())
        seen[tag] = v
        if commit and not str(v.get("toolCommit") or "").startswith(commit):
            fail(f"{tag} ran commit {v.get('toolCommit')}, expected {commit}")
    if len(seen) == 2:
        a, b = (seen[t].get("name") or "" for t in ("PS", "PY"))
        if a.lower() != b.lower():
            fail(f"the collectors scanned different VBRs: PS {a}, PY {b}")
    out()


def diff_sets(title, a, b, fmt=str):
    only_a, only_b = sorted(a - b, key=str), sorted(b - a, key=str)
    out(f"== {title}: PS {len(a)}, PY {len(b)}")
    for k in only_a:
        out(f"  PS only: {fmt(k)}")
    for k in only_b:
        out(f"  PY only: {fmt(k)}")
    return a & b


def field_diffs(label, x, y, fields):
    """Fields that differ; a blank side without an n/a note is marked."""
    for f in fields:
        vx, vy = x.get(f), y.get(f)
        if vx == vy:
            continue
        note = ""
        ux, uy = x.get("unavailable") or {}, y.get("unavailable") or {}
        if blank(vx) and not blank(vy) and f not in ux:
            note = "  (PS blank, no n/a)"
        elif blank(vy) and not blank(vx) and f not in uy:
            note = "  (PY blank, no n/a)"
        out(f"  {label} {f}: PS={short(vx)} PY={short(vy)}{note}")


def check_data(ps, py):
    nodes = diff_sets("Nodes (kind, name)", {(n["kind"], n["name"].lower()) for n in ps["nodes"]},
                      {(n["kind"], n["name"].lower()) for n in py["nodes"]}, lambda k: f"{k[0]} {k[1]}")
    kinds = lambda m: {k: sum(1 for n in m["nodes"] if n["kind"] == k) for k in sorted({n["kind"] for n in m["nodes"]})}
    out(f"  kinds PS {kinds(ps)}")
    out(f"  kinds PY {kinds(py)}")
    out()

    pj, yj = {j["name"]: j for j in ps["jobs"]}, {j["name"]: j for j in py["jobs"]}
    common = diff_sets("Jobs", set(pj), set(yj))
    for n in sorted(common):
        field_diffs(repr(n[:70]), pj[n], yj[n], JOB_FIELDS)
    out()

    pb, yb = {backup_key(b): b for b in ps["backups"]}, {backup_key(b): b for b in py["backups"]}
    common = diff_sets("Backups (name | state | group)", set(pb), set(yb), fmt_key)
    for k in sorted(common, key=str):
        x, y = pb[k], yb[k]
        label = repr(k[0][:50])
        field_diffs(label, x, y, BACKUP_FIELDS)
        ox, oy = {o["name"]: o for o in x.get("objects") or []}, {o["name"]: o for o in y.get("objects") or []}
        for o in sorted(set(ox) - set(oy)):
            out(f"  {label} object PS only: {o}")
        for o in sorted(set(oy) - set(ox)):
            out(f"  {label} object PY only: {o}")
        for o in sorted(set(ox) & set(oy)):
            field_diffs(f"{label} / {o!r}", ox[o], oy[o], OBJECT_FIELDS)
    out()

    pl, yl = link_map(ps), link_map(py)
    common = diff_sets("Links (kind, source, target)", set(pl), set(yl), lambda k: f"{k[0]} {k[1]} -> {k[2]}")
    for k in sorted(common):
        if pl[k] != yl[k]:
            out(f"  jobs differ {k[0]} {k[1]} -> {k[2]}:")
            out(f"    PS only: {sorted(set(pl[k]) - set(yl[k]))}")
            out(f"    PY only: {sorted(set(yl[k]) - set(pl[k]))}")
    out()

    for tag, m in (("PS", ps), ("PY", py)):
        jobs_without_links(tag, m)
    out()


def jobs_without_links(tag, m):
    linked = set()
    for l in m["links"]:
        for j in l.get("jobs") or []:
            linked.add(re.sub(r" \(disabled\)$", "", j))
    rows = [j for j in m["jobs"] if j["name"] not in linked]
    out(f"== {tag} jobs without a link: {len(rows)} (each needs a reason: tape, SureBackup, Entra ID, no source, known limitation)")
    for j in rows:
        out(f"  {j['name'][:70]!r} type={j.get('type')!r} repo={j.get('repository')!r} target={j.get('target')!r} "
            f"sources={short(j.get('sources'), 60)} disabled={j.get('disabled')}")


def check_warnings(sides):
    for tag, m in sides:
        out(f"== {tag} warnings: {len(m.get('warnings') or [])}")
        for w in m.get("warnings") or []:
            out(f"  {w[:220]}")
    out()


# Dates and times inside warning text (PowerShell error records carry the time of the error), so a warning
# that only differs by when it happened is not reported as added and gone.
TIME_RE = re.compile(r"(?:\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[/.]\d{1,2}[/.]\d{4})(?:[ T]\d{1,2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:\s?[AP]M)?)?"
                     r"|\b\d{1,2}:\d{2}:\d{2}(?:\s?[AP]M)?")


def warning_set(m):
    return {re.sub(r"\s+", " ", TIME_RE.sub("<time>", w)).strip() for w in m.get("warnings") or []}


def check_previous(sides, prev_sides):
    prev = dict(prev_sides)
    for tag, m in sides:
        p = prev.get(tag)
        if not p:
            continue
        out(f"== {tag} against the previous result ({(p.get('vbr') or {}).get('collectedAt')})")
        for title, get in (("nodes", lambda x: {(n["kind"], n["name"]) for n in x["nodes"]}),
                           ("jobs", lambda x: {j["name"] for j in x["jobs"]}),
                           ("backups", lambda x: {backup_key(b) for b in x["backups"]}),
                           ("warnings", warning_set)):
            a, b = get(p), get(m)
            for k in sorted(b - a, key=str):
                out(f"  {title} added: {k}")
            for k in sorted(a - b, key=str):
                out(f"  {title} gone: {k}")
        out(f"  links {len(p['links'])} -> {len(m['links'])}")
    out()


# --------------------------------------------------------------------------
# Page checks
# --------------------------------------------------------------------------

ERR_HOOK = "<script>window.__errs=[];addEventListener('error',e=>window.__errs.push(String(e.message)));</script>"

PAGE_CHECK = r"""
<script>setTimeout(() => {
  const res = { errors: (window.__errs || []).slice(), states: {}, na: {} };
  try {
    const nm = Object.fromEntries(MODEL.nodes.map(n => [n.id, n.name]));
    const tr = el => /translate\(([-\d.]+)[ ,]+([-\d.]+)\)/.exec(el.getAttribute("transform") || "") || [0, 0, 0];
    const snap = () => {
      const svg = document.getElementById("diagram");
      const W = +svg.getAttribute("width"), H = +svg.getAttribute("height");
      const lg = svg.querySelector(".legend");
      let legendRight = null;
      if (lg) { const b = lg.getBBox(); legendRight = Math.round(b.x + b.width + +tr(lg)[1]); }
      const nodesOut = [];
      svg.querySelectorAll(".node").forEach(g => {
        const c = g.querySelector(".card"), m = tr(g);
        const x = +m[1], y = +m[2], w = +c.getAttribute("width"), h = +c.getAttribute("height");
        if (x < 0 || y < 0 || x + w > W + 0.5 || y + h > H + 0.5) nodesOut.push(nm[g.dataset.id] || g.dataset.id);
      });
      const drawn = new Set([...svg.querySelectorAll(".link")].map(l => l.dataset.s + ">" + l.dataset.t));
      const showInf = document.getElementById("showInferred").checked;
      const missing = [], want = new Set();
      MODEL.links.forEach(l => {
        if (!showInf && l.kind === "inferred") return;
        const s = alias[l.source] || l.source, t = alias[l.target] || l.target;
        if (s === t) return;
        want.add(s + ">" + t);
        if (!drawn.has(s + ">" + t)) missing.push(`${nm[l.source] || l.source} -> ${nm[l.target] || l.target} [${l.kind}]`);
      });
      return { W, H, legendRight, nodesOut, links: { drawn: drawn.size, model: want.size, missing } };
    };
    res.states.default = snap();
    collapsed.clear();
    MODEL.nodes.filter(n => n.kind === "sobr").forEach(n => openSobr.add(n.id));
    document.getElementById("showInferred").checked = true;
    render();
    res.states.expanded = snap();
    for (const [table, notes] of [["#jobTable", "#jobNotes"], ["#backupSection", "#backupNotes"]]) {
      const n = document.querySelectorAll(notes + " li").length;
      const cells = [...document.querySelectorAll(table + " .na")];
      const bad = cells.filter(c => { const s = c.querySelector("sup"); return !s || +s.textContent < 1 || +s.textContent > n; })
        .map(c => (c.closest("tr")?.innerText || "").replace(/\s+/g, " ").slice(0, 80));
      res.na[table] = { cells: cells.length, notes: n, bad };
    }
  } catch (e) { res.errors.push("check script: " + e.message); }
  document.title = "CHK:" + btoa(unescape(encodeURIComponent(JSON.stringify(res))));
}, 1200);</script>
"""

SHOT = r"""
<script>setTimeout(() => {
  const s = document.getElementById("diagram");
  document.body.style.margin = "0";
  [...document.body.children].forEach(c => { if (c.tagName !== "SCRIPT") c.style.display = "none"; });
  document.body.prepend(s); s.style.display = "block";
}, 1200);</script>
"""


def find_chrome():
    for c in [os.environ.get("CHROME"), "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
              shutil.which("google-chrome"), shutil.which("chromium"), shutil.which("chromium-browser"),
              shutil.which("chrome")]:
        if c and os.path.exists(c):
            return c
    return None


def chrome(exe, args, url):
    cmd = [exe, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--virtual-time-budget=5000"] + args + [url]
    return subprocess.run(cmd, capture_output=True, text=True, timeout=120).stdout


def with_scripts(html, tail):
    i = html.find("<head")
    if i >= 0:
        j = html.find(">", i) + 1
        html = html[:j] + ERR_HOOK + html[j:]
    return html + tail


def check_page(exe, tag, path, tmp, shots):
    with open(path, encoding="utf-8") as f:
        html = f.read()
    chk, shot = os.path.join(tmp, f"{tag}-check.html"), os.path.join(tmp, f"{tag}-shot.html")
    with open(chk, "w", encoding="utf-8") as f:
        f.write(with_scripts(html, PAGE_CHECK))
    with open(shot, "w", encoding="utf-8") as f:
        f.write(with_scripts(html, SHOT))
    for lang in ("en", "zh"):
        name = f"{tag} {lang}"
        dom = chrome(exe, ["--window-size=2000,1400", "--dump-dom"], f"file://{chk}?lang={lang}")
        m = re.search(r"<title>CHK:([A-Za-z0-9+/=]+)</title>", dom)
        if not m:
            fail(f"{name}: the page check did not run (no result from Chrome)")
            continue
        res = json.loads(base64.b64decode(m.group(1)).decode("utf-8"))
        rel = os.path.relpath(path)
        out(f"== Page {name}: {path if rel.startswith('..') else rel}")
        for e in res["errors"]:
            fail(f"{name}: JavaScript error: {e}")
        for st, g in res["states"].items():
            out(f"  {st}: diagram {g['W']:.0f} x {g['H']:.0f}, legend right {g['legendRight']}, "
                f"links drawn {g['links']['drawn']} / expected {g['links']['model']} (distinct card pairs)")
            if g["legendRight"] is not None and g["legendRight"] > g["W"] + 0.5:
                fail(f"{name} {st}: the legend ends at {g['legendRight']}, past the diagram width {g['W']:.0f}")
            for n in g["nodesOut"]:
                fail(f"{name} {st}: card outside the diagram: {n}")
            for l in g["links"]["missing"]:
                fail(f"{name} {st}: link not drawn: {l}")
        for table, r in res["na"].items():
            out(f"  {table}: {r['cells']} n/a cells, {r['notes']} notes")
            for b in r["bad"]:
                fail(f"{name} {table}: n/a without its note: {b}")
        if lang == "en":
            W, H = int(res["states"]["default"]["W"]), int(res["states"]["default"]["H"])
            png = os.path.join(shots, f"{tag}-{lang}.png")
            chrome(exe, [f"--window-size={W},{H}", f"--screenshot={png}"], f"file://{shot}?lang={lang}")
            out(f"  screenshot: {png}")
        out()


# --------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("result", nargs="?", help="result folder (topology.json and python_result/topology.json)")
    ap.add_argument("--ps", help="PowerShell topology.json (instead of the result folder)")
    ap.add_argument("--py", help="Python topology.json (instead of the result folder)")
    ap.add_argument("--prev", help="an older result folder of the same VBR, to list what was added or gone")
    ap.add_argument("--commit", help="the commit both collectors should have run (short sha)")
    ap.add_argument("--shots", help="folder for the diagram screenshots (default: a temp folder)")
    ap.add_argument("--no-pages", action="store_true", help="skip the page checks (no Chrome)")
    a = ap.parse_args()

    ps_json = a.ps or (a.result and os.path.join(a.result, "topology.json"))
    py_json = a.py or (a.result and os.path.join(a.result, "python_result", "topology.json"))
    ps, py = load(ps_json), load(py_json)
    if not ps and not py:
        ap.error("no topology.json found")
    sides = [(t, m) for t, m in (("PS", ps), ("PY", py)) if m]

    check_versions(sides, a.commit)
    if ps and py:
        check_data(ps, py)
    else:
        for tag, m in sides:
            jobs_without_links(tag, m)
        out()
    check_warnings(sides)
    if a.prev:
        prev = [(t, load(p)) for t, p in (("PS", os.path.join(a.prev, "topology.json")),
                                          ("PY", os.path.join(a.prev, "python_result", "topology.json")))]
        check_previous(sides, [(t, m) for t, m in prev if m])

    if not a.no_pages:
        exe = find_chrome()
        if not exe:
            fail("Chrome not found (set CHROME), page checks skipped")
        else:
            tmp = tempfile.mkdtemp(prefix="vbrtopo-check-")
            shots = a.shots or tmp
            os.makedirs(shots, exist_ok=True)
            for tag, j in (("PS", ps_json), ("PY", py_json)):
                html = j and os.path.join(os.path.dirname(j), "topology.html")
                if html and os.path.isfile(html):
                    check_page(exe, tag, html, tmp, shots)

    out(f"== Summary: {len(fails)} FAIL")
    for f in fails:
        out(f"  {f}")
    print("\n".join(lines))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
