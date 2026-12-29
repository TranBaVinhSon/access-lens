#!/usr/bin/env python3
"""Repeat the last scans with the same options, rebuild the map, and say what is new since the previous check.

  python3 recheck.py             repeat saved local scans only
  python3 recheck.py --cli       also repeat the last account CLI collection, which can contact providers
  python3 recheck.py --online    also refresh the public breach list (and, now and then, the two-factor and account-closing lists)

Made to be run on a schedule. It only repeats scans you ran before (their options are kept in ~/.access-lens/config.json),
changes nothing outside ~/.access-lens, and ends with one RESULT line: "nothing new" or how many things need a look.
Settings pages are not re-read here; the output says which ones are getting old.
"""
import argparse, datetime, json, subprocess, sys
from pathlib import Path
from common import *

HERE = Path(__file__).resolve().parent


def step(script, args, show=None):
    r = subprocess.run([sys.executable, str(HERE / script)] + args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    if r.returncode:
        sys.exit("%s FAILED. Output withheld. Check this scan locally before repeating it." % script)
    lines = r.stdout.strip().splitlines() or [""]
    last = lines[min(show, len(lines) - 1)] if show is not None else lines[-1]
    print("%-18s ok: %s" % (script, last[:150]))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--online", action="store_true")
    ap.add_argument("--cli", action="store_true")
    a = ap.parse_args()
    cfg = OUT / "config.json"
    runs = (json.loads(cfg.read_text(encoding="utf-8")) if cfg.exists() else {}).get("runs", {})
    if "scan_local" not in runs:
        sys.exit("Nothing to repeat yet. Run scan_local.py first.")
    o = runs["scan_local"]
    args = ["--projects"] + o["projects"] if o.get("projects") else []
    args += [x for e in o.get("exclude", []) for x in ("--exclude", e)]
    args += ["--" + k.replace("_", "-") for k in ("projects_only", "agent_logs", "shell_history") if o.get(k)]
    step("scan_local.py", args, 1)
    if "scan_history" in runs:
        h = runs["scan_history"]
        step("scan_history.py", (["--db", h["db"]] if h.get("db") else []) + (["--logins"] if h.get("logins") else []) + [x for s in h.get("exclude_site", []) for x in ("--exclude-site", s)])
    if a.cli and "collect_cli" in runs:
        c = runs["collect_cli"]
        step("collect_cli.py", (["--only", c["only"]] if c.get("only") else []) + (["--deep"] if c.get("deep") else []) + (["--1password"] if c.get("op") else []))
    icons = OUT / "icons.json"
    stores = json.loads(icons.read_text(encoding="utf-8")).get("stores") if icons.exists() else None
    if a.online or stores is not None:
        step("build_map.py", [], 0)
    if a.online:
        step("check_breaches.py", [], 0)
        two = OUT / "twofactor.json"
        old = not two.exists() or (datetime.datetime.now().timestamp() - two.stat().st_mtime) > 7 * 86400
        if old:
            step("check_2fa.py", [], 0)
        close = OUT / "closing.json"
        if close.exists() and (datetime.datetime.now().timestamp() - close.stat().st_mtime) > 30 * 86400:
            step("check_close.py", [], 0)
    if stores is not None:
        step("fetch_icons.py", ["--offline"] + ["--store=" + path for path in stores], 0)
    r = subprocess.run([sys.executable, str(HERE / "build_map.py")], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    if r.returncode:
        sys.exit("Map rebuild failed. Output withheld.")
    print(r.stdout.rstrip())
    m = json.loads((OUT / "map.json").read_text(encoding="utf-8"))
    ch, asks = m.get("changes") or {}, [x for x in m.get("checks") or [] if x.get("new")]
    if ch.get("first"):
        print("\nRESULT: first check, saved as the baseline. %d thing(s) to confirm." % len(asks))
    elif asks:
        print("\nRESULT: %d new thing(s) need a look." % len(asks))
        for x in asks[:15]:
            print("  - %s%s%s" % (x["what"], ", " + x["when"] if x.get("when") and x["kind"] == "event" else "", " [%s]" % x["where"] if x.get("where") else ""))
    else:
        print("\nRESULT: nothing new since %s." % ch.get("since"))

if __name__ == "__main__":
    run_cli(main)
