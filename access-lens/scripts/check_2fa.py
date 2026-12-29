#!/usr/bin/env python3
"""Look up which of your services offer a second sign-in step or passkeys, from two public directories.

Downloads both whole lists and compares them here, so nobody learns which services you use.

  python3 check_2fa.py [--file all.json] [--passkeys-file supported.json]

Sources: 2fa.directory and passkeys.2fa.directory (community-maintained, so a missing site is not proof it offers nothing).
"""
import argparse, json, sys, urllib.request
from common import *

URL = "https://api.2fa.directory/v4/all.json"
PASSKEYS = "https://passkeys-api.2fa.directory/v1/supported.json"


def get(url, path):
    if path:
        return json.load(open(path, encoding="utf-8"))
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "access-lens-local-skill"}), timeout=60) as r:
            return json.load(r)
    except (OSError, ValueError) as e:
        print("Could not download %s: %s" % (url, e))
        return None


def link(v):
    return v[:300] if isinstance(v, str) and v.startswith("https://") else None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--file")
    ap.add_argument("--passkeys-file")
    a = ap.parse_args()
    graph = OUT / "map.json"
    if not graph.exists():
        sys.exit("Run build_map.py first")
    two, keys = get(URL, a.file), get(PASSKEYS, a.passkeys_file)
    if not isinstance(two, dict) and not isinstance(keys, dict):
        sys.exit("Neither list could be read. Nothing was changed.")
    two, keys = two if isinstance(two, dict) else {}, keys if isinstance(keys, dict) else {}
    cat, mine = Catalog(), set()
    for n in json.loads(graph.read_text(encoding="utf-8"))["nodes"]:
        if n["type"] in ("service", "account"):
            mine.update(d.lower() for d in filter(None, [n.get("domain")] + (cat.services[n["service"]]["domains"] if n.get("service") in cat.services else [])))
    sites = {}
    for d in sorted(mine):
        t, k = two.get(d), keys.get(d)
        if not isinstance(t, dict) and not isinstance(k, dict):
            continue
        t, k = t if isinstance(t, dict) else {}, k if isinstance(k, dict) else {}
        methods = [str(m)[:30] for m in t.get("methods") or [] if isinstance(m, str)][:10] if d in two else None
        sites[d] = dict(methods=methods, doc=link(k.get("documentation")) or link(t.get("documentation")),
                        passkey="instead of a password" if k.get("passwordless") else "as the second step" if k.get("mfa") else None)
    safe_write(OUT / "twofactor.json", json.dumps(dict(checked=now(), listed=len(two), sites=sites), ensure_ascii=False, indent=1))
    yes = [d for d, s in sites.items() if s["methods"] or s["passkey"]]
    print("%d of your %d sites are in the directories; %d offer a second step or passkeys (%d offer passkeys)." % (len(sites), len(mine), len(yes), len([1 for s in sites.values() if s["passkey"]])))
    print("Run build_map.py again to show this in the report.")


if __name__ == "__main__":
    run_cli(main)
