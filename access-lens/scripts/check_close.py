#!/usr/bin/env python3
"""Look up where to close each of your accounts, from a public directory of account-deletion pages.

Downloads the whole list and compares it here, so nobody learns which services you use.

  python3 check_close.py [--file sites.json]

Source: JustDeleteMe (justdeleteme.xyz, community-maintained). A missing site only means nobody has added it.
"""
import argparse, json, sys, urllib.request
from common import *

URL = "https://raw.githubusercontent.com/jdm-contrib/jdm/master/_data/sites.json"
LEVELS_OK = ("easy", "medium", "hard", "limited", "impossible")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--file")
    a = ap.parse_args()
    graph = OUT / "map.json"
    if not graph.exists():
        sys.exit("Run build_map.py first")
    try:
        if a.file:
            listed = json.load(open(a.file, encoding="utf-8"))
        else:
            with urllib.request.urlopen(urllib.request.Request(URL, headers={"User-Agent": "access-lens-local-skill"}), timeout=60) as r:
                listed = json.load(r)
    except (OSError, ValueError) as e:
        sys.exit("Could not read the list: %s. Nothing was changed." % e)
    if not isinstance(listed, list):
        sys.exit("The list has an unexpected shape. Nothing was changed.")
    cat, mine = Catalog(), {}
    for n in json.loads(graph.read_text(encoding="utf-8"))["nodes"]:
        if n["type"] in ("service", "account"):
            for d in filter(None, [n.get("domain")] + (cat.services[n["service"]]["domains"] if n.get("service") in cat.services else [])):
                mine.setdefault(d.lower(), n.get("domain") or d.lower())
    sites = {}
    for s in listed:
        if not isinstance(s, dict) or not isinstance(s.get("url"), str) or not s["url"].startswith("https://") or len(s["url"]) > 400:
            continue
        for d in s.get("domains") or []:
            key = mine.get(str(d).lower())
            if key and key not in sites:
                note = re.sub(r"[\x00-\x1f\x7f\u200b-\u200f\u202a-\u202e\u2066-\u2069]|<[^>]{0,200}>", " ", str(s.get("notes") or ""))        # other people's words: shown as plain text, never followed
                sites[key] = dict(url=s["url"], level=s.get("difficulty") if s.get("difficulty") in LEVELS_OK else None, note=" ".join(note.split())[:280] or None, by_email=bool(s.get("email")) or None)
    safe_write(OUT / "closing.json", json.dumps(dict(checked=now(), listed=len(listed), sites=sites), ensure_ascii=False, indent=1))
    c = [s["level"] for s in sites.values()]
    print("%d of your %d sites have a known page for closing the account (%d easy, %d need extra steps or support, %d can't be fully closed)."
          % (len(sites), len(set(mine.values())), c.count("easy"), c.count("medium") + c.count("hard"), c.count("limited") + c.count("impossible")))
    print("Run build_map.py again to show this in the report.")


if __name__ == "__main__":
    run_cli(main)
