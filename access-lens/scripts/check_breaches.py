#!/usr/bin/env python3
"""Match services on your map against the public Have I Been Pwned breach list.

Downloads the whole public list and compares it here, so nobody learns which services you use.

  python3 check_breaches.py [--file breaches.json]
"""
import argparse, json, sys, urllib.request
from common import *

URL = "https://haveibeenpwned.com/api/v3/breaches"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--file")
    a = ap.parse_args()
    graph = OUT / "map.json"
    if not graph.exists():
        sys.exit("Run build_map.py first")
    if a.file:
        data = json.load(open(a.file, encoding="utf-8"))
    else:
        try:
            with urllib.request.urlopen(urllib.request.Request(URL, headers={"User-Agent": "access-lens-local-skill"}), timeout=60) as r:
                data = json.load(r)
        except OSError as e:
            sys.exit("Could not download the breach list: %s" % e)
    cat, mine = Catalog(), {}
    for n in json.loads(graph.read_text(encoding="utf-8"))["nodes"]:
        if n["type"] in ("service", "account"):
            for d in filter(None, [n.get("domain")] + (cat.services[n["service"]]["domains"] if n.get("service") in cat.services else [])):
                mine.setdefault(d.lower(), n["id"])
    hits = []
    for b in data:
        d = (b.get("Domain") or "").lower()
        if d and (d in mine or site(d) in mine) and not b.get("IsFabricated") and not b.get("IsSpamList"):
            hits.append(dict(node=mine.get(d) or mine[site(d)], title=str(b.get("Title"))[:80], date=b.get("BreachDate"), added=str(b.get("AddedDate"))[:10], data=[str(x)[:60] for x in b.get("DataClasses") or []]))
    hits.sort(key=lambda h: h["date"] or "", reverse=True)
    safe_write(OUT / "breaches.json", json.dumps(dict(checked=now(), total=len(data), hits=hits), ensure_ascii=False, indent=1))
    print("%d of the %d listed breaches involve services on your map (source: Have I Been Pwned)" % (len(hits), len(data)))
    for h in hits:
        print("  %s  %-24s %s" % (h["date"], h["title"], ", ".join(h["data"][:6])))
    print("The list covers leaked user data. It often misses incidents where only a vendor's integration tokens were stolen, so a clean result is not proof of safety.\nRun build_map.py again to show these in the report.")


if __name__ == "__main__":
    run_cli(main)
