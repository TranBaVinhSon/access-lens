#!/usr/bin/env python3
"""Check and save what was read from an account's settings page. Reads JSON on stdin or from a file.

  python3 add_page.py < page.json
  python3 add_page.py --list         every page worth reading, and which are done

The format is in references/data-format.md. Only import reviewed metadata. Detected credentials stop the import.
"""
import argparse, json, re, sys
from common import *

CAT = Catalog()
KINDS = {"connected_app", "connected_to", "service", "access_token", "account", "stored_secret", "event", "session"}
TEXT = ("app", "app_domain", "detail", "last_used", "granted_at", "email", "name", "login_with", "organization", "owner", "what", "when", "where", "who")
FREE_TEXT = ("app", "name", "what", "detail", "where", "who")            # addresses and dates are left out: both hold digits honestly
SIGN_IN_CODE = re.compile(r"(?<!\d)(?:\d{6,8}|\d{3}[ -]\d{3})(?!\d)")


def clean(v, n=160):
    return re.sub(r"[\x00-\x1f\x7f\u200b-\u200f\u202a-\u202e\u2066-\u2069]", " ", str(v)).strip()[:n]


def check(o):
    if not isinstance(o, dict) or not isinstance(o.get("items"), list):
        sys.exit("Expected an object with 'service' and 'items'")
    sid = o.get("service") if o.get("service") in CAT.services else CAT.find(o.get("service"))
    if not sid:
        sys.exit("Unknown service %r. Use an id from assets/services.json, or add the service there first." % clean(o.get("service"), 60))
    out = []
    for n, it in enumerate(o["items"], 1):
        kind = it.get("kind", "connected_app")
        if kind not in KINDS:
            sys.exit("Item %d: kind must be one of %s" % (n, ", ".join(sorted(KINDS))))
        if kind == "event" and not it.get("what"):
            sys.exit("Item %d: an event needs 'what'" % n)
        if kind not in ("account", "event") and not (it.get("app") or it.get("name")):
            sys.exit("Item %d: needs 'app'" % n)
        r = {"kind": kind}
        for k in TEXT:
            if it.get(k):
                r[k] = clean(it[k])
        for k in ("last_used", "granted_at", "when"):
            if k in r and not re.match(r"^\d{4}(-\d\d(-\d\d)?)?$", r[k]):
                r["detail"] = ("%s; " % r["detail"] if r.get("detail") else "") + "%s: %s" % (k.replace("_", " "), r[k])
                del r[k]
        if kind not in ("event", "session"):
            r["scopes"] = [clean(s, 200) for s in (it.get("scopes") or [])][:60]
        link = str(it.get("manage_url") or "")                    # the app's own page at this service, where it can be removed
        if re.match(r"^https://[A-Za-z0-9.-]+/[^\s\"'<>\\]{0,240}$", link) and any((host_of(link) or "").lower() in (d, "www." + d) or (host_of(link) or "").lower().endswith("." + d) for d in CAT.services[sid]["domains"]):
            r["manage_url"] = link.split("?")[0].split("#")[0]        # the page itself; whatever followed a ? is dropped
        if kind == "connected_app" and re.match(r"^[A-Za-z0-9.]{8,40}$", str(it.get("client_id") or "")):
            r["client_id"] = str(it["client_id"])
        for k in ("signs_in", "mfa", "check", "all_repos"):
            if it.get(k) in (True, False):
                r[k] = it[k]
        if it.get("level") in LEVELS:
            r["level"] = it["level"]
        if kind == "account" and isinstance(it.get("mfa_kinds"), list):
            r["mfa_kinds"] = [x for x in it["mfa_kinds"] if x in ("passkey", "key", "app", "prompt", "sms")]
        out.append(r)
    page = clean(o.get("page") or "main", 40)
    mail = page.startswith(("mail", "email"))          # read from an inbox search, not from the service's own page
    return dict(source="Email search" if mail else CAT.services[sid]["name"] + " settings page", service=sid, account=clean(o["account"], 80) if o.get("account") else None, page=page,
                method="mail" if mail else "page", complete=bool(o.get("complete")), notes=[clean(x, 300) for x in o.get("notes") or []], items=out)


def strings(o):
    """Every text value as it will be saved. JSON escaping can hide a pattern that spans two lines."""
    if isinstance(o, str):
        yield o
    for x in list(o) + list(o.values()) if isinstance(o, dict) else o if isinstance(o, list) else ():
        yield from strings(x)


def done_pages():
    done = {}
    for f in OBSERVED.glob("*.json") if OBSERVED.exists() else []:
        o = json.loads(f.read_text(encoding="utf-8"))
        if o.get("method") == "page":
            done[(o["service"], o.get("page"))] = "done" if o.get("complete") else "partly"
    return done


def listing():
    done = done_pages()
    def rows(s, key):
        for p in s[key]:
            print("  [%-6s] %-12s %-24s %s  %s" % (done.get((s["id"], p["id"]), ""), s["id"], p["id"], p["what"], p["url"]))
    for title, test, key in (("Connected apps: sign-in accounts first", lambda s: s["sign_in_provider"], "pages"), ("Connected apps and keys: other services", lambda s: not s["sign_in_provider"], "pages"),
                             ("Security activity: sign-ins, devices, recent changes", lambda s: True, "watch")):
        print(title)
        for s in CAT.services.values():
            if test(s):
                rows(s, key)
                menu = s["menu"] if key == "pages" else s["watch_menu"]
                if menu and not s[key]:
                    print("  [      ] %-12s %-24s menu: %s" % (s["id"], "main" if key == "pages" else "activity", menu))
    print("\nOpen one with: python3 scripts/pages.py open <service> <page>")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("file", nargs="?")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    if a.list:
        return listing()
    raw = open(a.file, encoding="utf-8").read() if a.file else sys.stdin.read()
    try:
        data = json.loads(raw)
    except ValueError as e:
        sys.exit("Not valid JSON: %s" % e)
    leaks = [x for s in [raw, *strings(data)] for x in find_leaks(s, free_text=True)]
    if leaks:
        sys.exit("REFUSED: the page data contains %s. Remove the value; only names, permissions and dates are needed." % ", ".join(sorted(set(leaks))))
    o = check(data)
    words = [it.get(k) for it in o["items"] for k in FREE_TEXT] + o["notes"]
    if o["method"] == "mail" and any(SIGN_IN_CODE.search(str(v or "")) for v in words):
        sys.exit("REFUSED: a mail item contains what looks like a sign-in code. Describe the email in your own words and leave the subject out.")
    p = save_observation("page-%s-%s-%s" % (o["service"], o["account"] or "main", o["page"]), o)
    print("Saved %d items to %s" % (len(o["items"]), tilde(p)))


if __name__ == "__main__":
    run_cli(main)
