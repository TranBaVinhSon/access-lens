#!/usr/bin/env python3
"""Find the services you use from your browsers. Opt-in: run only after the user agrees to each part.

History (always, once they agree):
  * sign-in approvals ("Sign in with Google" and the like): the site, the permissions asked for, the date
  * services from the catalog, and sites you have a saved login for: the site, last visit, how often
  * pages of a second sign-in step (a code, a passkey, a security key): the site, the date, which kind
  Every other address is dropped as it is read. Paths, page titles and search terms are never kept.

Saved logins (--logins, a separate yes):
  * the site, the email used (only when the username is an email address), when it was saved and last used
  * the password column is never read

  python3 scan_history.py                 all supported browser profiles
  python3 scan_history.py --exclude-site example.org    optionally omit a domain and its subdomains
  python3 scan_history.py --db FILE      one history database (Chrome-style, Firefox or Safari)
"""
import argparse, datetime, glob, os, re, shutil, sqlite3, tempfile
from urllib.parse import parse_qs, quote, unquote, urlparse
from common import *

CAT = Catalog()
MAC = "Library/Application Support"
CHROMIUM = [("Chrome", MAC + "/Google/Chrome/*/History"), ("Chrome", ".config/google-chrome/*/History"), ("Arc", MAC + "/Arc/User Data/*/History"),
            ("Brave", MAC + "/BraveSoftware/Brave-Browser/*/History"), ("Brave", ".config/BraveSoftware/Brave-Browser/*/History"), ("Edge", MAC + "/Microsoft Edge/*/History"),
            ("Edge", ".config/microsoft-edge/*/History"), ("Vivaldi", MAC + "/Vivaldi/*/History"), ("Chromium", ".config/chromium/*/History")]
FIREFOX = [("Firefox", MAC + "/Firefox/Profiles/*/places.sqlite"), ("Firefox", ".mozilla/firefox/*/places.sqlite")]
SAFARI = [("Safari", "Library/Safari/History.db")]
PROVIDERS = [("google", r"^accounts\.google\.[a-z.]+$", r"/o/oauth2|/signin/oauth|/gsi/"), ("github", r"^github\.com$", r"/login"),
             ("facebook", r"(^|\.)facebook\.com$", r"/dialog/oauth|/login\.php"), ("apple", r"^appleid\.apple\.com$", r"/auth/authorize"),
             ("microsoft", r"^login\.(microsoftonline|live)\.com$", r"oauth"), ("x", r"^(api\.)?(twitter|x)\.com$", r"/oauth"),
             ("linkedin", r"(^|\.)linkedin\.com$", r"/oauth"), ("slack", r"(^|\.)slack\.com$", r"/oauth|/openid"), ("discord", r"(^|\.)discord\.com$", r"/oauth2"),
             ("line", r"^access\.line\.me$", r"/oauth2|/dialog"), ("yahoo-japan", r"^auth\.login\.yahoo\.co\.jp$", r"/yconnect"), ("gitlab", r"^gitlab\.com$", r"/oauth"), ("amazon", r"(^|\.)amazon\.[a-z.]+$", r"/ap/oa")]

# Reading pages, not using the service: these visits don't count as "you use it"
READING_HOST = re.compile(r"^(docs?|blog|support|help|status|developers?|community|learn|forum|careers|jobs|news|press|legal|engineering)\.")
READING_PATH = re.compile(r"(?i)^/(docs?|blog|pricing|help|support|guides?|changelog|api-reference|reference|legal|terms|privacy|about|careers|customers|features|solutions|products?|resources|learn|compare|press|news|contact)(/|$)")
# A page of the second sign-in step. The path only: a query string can carry someone else's address.
STEP = re.compile(r"(?i)(two[-_]?factor|two[-_]?step|2fa|2sv|\bmfa\b|multi[-_]?factor|totp|\botp\b|one[-_]?time[-_]?(code|pass)|webauthn|passkey|security[-_]?key|\bu2f\b|verify[-_]?(code|otp)|challenge/(totp|ipp|sk|pk|dp|az|ootp|sms))")
SIGNING_IN = re.compile(r"(?i)(log[-_]?in|sign[-_]?in|sessions?/|/auth(?![a-z])|challenge|\bsso\b|/verify|/u/)")
NOT_SIGNING_IN = re.compile(r"(?i)(settings|/docs?/|/help|/blog|support|/learn|/guide|pricing|features|set[-_]?up|enable|enroll|register|/manage|recovery|article)")
AUTH_HOST = re.compile(r"^(auth|login|accounts?|id|sso|signin|identity)\.")
EMAIL = re.compile(r"^[^@\s]{1,64}@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")
STRENGTH = ["passkey", "key", "app", "prompt", "sms"]


def parse(url):
    """(provider, site, scopes, app id) or None. Drops state, codes and every other parameter. The app id is the public name of the app at
    the provider (never a secret); it is kept for GitHub only, where it leads straight to that app's own page for removing it."""
    u = urlparse(url)
    host = u.hostname or ""
    prov = next((p for p, h, path in PROVIDERS if re.search(h, host) and re.search(path, u.path)), None)
    if not prov:
        return None
    q = parse_qs(u.query)
    for k in ("return_to", "continue", "next"):           # sign-in page shown first, with the real request inside
        if k in q and "client_id" not in q:
            inner = unquote(q[k][0])
            q.update(parse_qs(urlparse(inner).query))
    red = (q.get("redirect_uri") or q.get("origin") or [""])[0]
    if red.startswith("storagerelay://"):
        red = red.replace("storagerelay://", "").replace("/", "://", 1)
    dest = site(urlparse(red).hostname) if red.startswith("http") else None
    if not dest or CAT.find(domain=dest) == prov:
        return None
    scopes = [s for s in re.split(r"[\s,+]+", " ".join(q.get("scope", []))) if s and len(s) < 160]
    cid = (q.get("client_id") or [""])[0]
    return prov, dest, sorted(set(scopes)), cid if prov == "github" and re.match(r"^[A-Za-z0-9.]{8,40}$", cid) and not find_leaks(cid) else None


def second_step(host, path):
    """'passkey', 'key', 'app', 'prompt', 'sms' or 'yes' if this address is a second sign-in step, else None."""
    if not STEP.search(path) or NOT_SIGNING_IN.search(path) or not (SIGNING_IN.search(path) or AUTH_HOST.search(host)):
        return None
    if READING_HOST.match(host) or any(seg.count("-") >= 4 for seg in path.split("/")):       # an article about two-factor, not the step itself
        return None
    p = path.lower()
    for kind, rx in (("passkey", r"passkey|webauthn|challenge/pk"), ("key", r"security[-_]?key|\bu2f\b|challenge/sk"), ("sms", r"\bsms\b|challenge/ipp|text[-_]?message"),
                     ("app", r"totp|authenticator|challenge/ootp|two-factor/app"), ("prompt", r"challenge/(dp|az)|\bpush\b")):
        if re.search(rx, p):
            return kind
    return "yes"


def day_of(t, kind):
    if not t:
        return None
    sec = t + 978307200 if kind == "safari" else t / 1e6 - (0 if kind == "firefox" else 11644473600)
    try:
        d = datetime.datetime.fromtimestamp(sec, datetime.timezone.utc).date()
    except (OverflowError, OSError, ValueError):
        return None
    return d.isoformat() if d.year >= 2005 else None          # browsers write 0 or a placeholder when they have no date


def copied(db):
    """A private copy that is deleted afterwards: browsers keep their own files locked while they run."""
    tmp = tempfile.mkdtemp(prefix="access-lens-")
    os.chmod(tmp, 0o700)
    copy = os.path.join(tmp, "h.sqlite")
    shutil.copyfile(db, copy)
    if os.path.exists(db + "-wal"):
        shutil.copyfile(db + "-wal", copy + "-wal")
    return tmp, copy


def rows(db, kind):
    tmp, copy = copied(db)
    try:
        con = sqlite3.connect(copy)
        sql = {"firefox": "SELECT url, last_visit_date, visit_count FROM moz_places",
               "safari": "SELECT i.url, MAX(v.visit_time), i.visit_count FROM history_items i JOIN history_visits v ON v.history_item = i.id GROUP BY i.id",
               "chromium": "SELECT url, last_visit_time, visit_count FROM urls"}[kind]
        for url, t, n in con.execute(sql):
            yield url, day_of(t, kind), n or 1
        con.close()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def saved_logins(profile, firefox):
    """(host, username-if-email, created, last used, times used) per saved login. Never the password."""
    if firefox:
        try:
            data = json.loads(read_text(os.path.join(profile, "logins.json")) or "{}")
        except ValueError:
            return
        ms = lambda v: day_of(v * 1000, "firefox") if v else None
        for l in data.get("logins") or []:
            yield host_of(l.get("hostname") or ""), None, ms(l.get("timeCreated")), ms(l.get("timeLastUsed")), l.get("timesUsed") or 0
        return
    for name in ("Login Data", "Login Data For Account"):
        db = os.path.join(profile, name)
        if not os.path.isfile(db):
            continue
        tmp = None
        try:
            try:                                           # read in place without copying the file, which also holds the encrypted passwords
                con = sqlite3.connect("file:%s?mode=ro&immutable=1" % quote(db), uri=True)
                cols = {r[1] for r in con.execute("PRAGMA table_info(logins)")}
            except sqlite3.Error:
                tmp, copy = copied(db)
                con = sqlite3.connect(copy)
                cols = {r[1] for r in con.execute("PRAGMA table_info(logins)")}
            want = ["origin_url", "username_value", "date_created", "date_last_used" if "date_last_used" in cols else "NULL", "times_used" if "times_used" in cols else "0"]
            never = " WHERE blacklisted_by_user = 0" if "blacklisted_by_user" in cols else ""       # "never save for this site" entries are not accounts
            for url, user, made, used, n in con.execute("SELECT %s FROM logins%s" % (", ".join(want), never)):
                user = (user or "").strip()
                yield host_of(url or ""), user if EMAIL.match(user) else None, day_of(made, "chromium"), day_of(used, "chromium"), n or 0
            con.close()
        finally:
            if tmp:
                shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--db")
    ap.add_argument("--logins", action="store_true", help="also list the sites that have a saved login (never the passwords)")
    ap.add_argument("--exclude-site", action="append", default=[], metavar="DOMAIN", help="omit this site and its subdomains from browser results")
    a = ap.parse_args()
    left_out = {(site(x) or x).lower().lstrip(".") for x in a.exclude_site}
    ours = lambda dom: bool(dom) and not any(dom == s or dom.endswith("." + s) for s in left_out)
    if a.db:
        # Read and remember the same file, however its folder was written. Its own name tells which browser it is from.
        a.db = os.path.join(os.path.realpath(os.path.dirname(a.db)), os.path.basename(a.db))
        dbs = [("file", a.db, "firefox" if a.db.endswith("places.sqlite") else "safari" if a.db.endswith("History.db") else "chromium")]
    else:
        dbs = [(n, f, k) for k, group in (("chromium", CHROMIUM), ("firefox", FIREFOX), ("safari", SAFARI)) for n, p in group for f in glob.glob(str(HOME / p))]
    failed, notes = [], []

    # ---- saved logins first: they say which unknown sites are worth keeping from history
    accounts = {}
    if a.logins:
        n = 0
        for name, f, kind in dbs:
            if kind == "safari":
                notes.append("Safari keeps its passwords in the keychain, which can't be listed")
                continue
            try:
                for host, email, made, used, times in saved_logins(os.path.dirname(f), kind == "firefox"):
                    dom = site(host)
                    if not ours(dom) or (email and not ours(email.rsplit("@", 1)[1].lower())):
                        continue
                    n += 1
                    e = accounts.setdefault(dom, dict(emails=[], made=None, used=None, times=0))
                    if email and email.lower() not in e["emails"] and len(e["emails"]) < 3:
                        e["emails"].append(email.lower())
                    e["made"] = min(filter(None, [e["made"], made]), default=None)
                    e["used"] = max(filter(None, [e["used"], used or made]), default=None)
                    e["times"] += times
            except (OSError, sqlite3.Error) as x:
                failed.append("%s saved logins (%s)" % (name, type(x).__name__))
        logins = []
        for dom, e in sorted(accounts.items()):
            sid = CAT.find(domain=dom)
            logins.append(dict(kind="service", app=CAT.services[sid]["name"] if sid else dom, app_domain=dom, email=e["emails"][0] if e["emails"] else None, emails=e["emails"] or None,
                              password=True, granted_at=e["made"], last_used=e["used"], used=e["times"] or None))

    # ---- history
    found, usage, steps = {}, {}, {}
    for name, f, kind in dbs:
        try:
            for url, day, count in rows(f, kind):
                if not url.startswith("http"):
                    continue
                try:
                    u = urlparse(url)
                    host = (u.hostname or "").lower()
                    dom = site(host)
                    if not ours(dom):
                        continue
                    r = parse(url) if "client_id" in url else None
                except ValueError:
                    continue
                if r:
                    if not ours(r[1]):
                        continue
                    e = found.setdefault((r[0], r[1]), dict(scopes=set(), day=None, cid=None))
                    e["cid"] = r[3] or e["cid"]
                    e["scopes"].update(r[2])
                    e["day"] = max(filter(None, [e["day"], day]), default=None)
                    continue
                step = second_step(host, u.path or "")
                if step:
                    s = steps.setdefault(dom, dict(day=None, kinds=set()))
                    s["day"] = max(filter(None, [s["day"], day]), default=None)
                    s["kinds"].add(step)
                sid = CAT.find(domain=host)
                if not (sid or dom in accounts) or READING_HOST.match(host) or READING_PATH.match(u.path or "/"):
                    continue
                key = sid or dom
                e = usage.setdefault(key, dict(day=None, visits=0, dom=dom))
                e["day"] = max(filter(None, [e["day"], day]), default=None)
                e["visits"] += count
        except (OSError, sqlite3.Error) as x:
            failed.append("%s (%s)" % (name, "needs Full Disk Access" if kind == "safari" else type(x).__name__))
    blind = [x for x in failed if " saved logins (" not in x]
    if len(blind) == len(dbs):
        sys.exit("No browser history could be read%s. What earlier scans found was kept." % (": " + ", ".join(blind) if blind else ""))
    if a.logins:
        save_observation("browser-logins", dict(source="Browser saved logins", service="device", method="local", complete=False,
                                                notes=["Sites and email addresses only. The password column was not read."] + notes, items=logins))
        print("Saved logins: %d sites (%d entries). Passwords were not read." % (len(accounts), n))
    per = {}
    for (prov, dest), e in found.items():
        sid = CAT.find(domain=dest)
        level, _w, inbox, unknown = CAT.level_for(prov, e["scopes"])
        per.setdefault(prov, []).append(dict(kind="connected_app", app=CAT.services[sid]["name"] if sid else dest, app_domain=dest, scopes=sorted(e["scopes"]),
                                             signs_in=True if level == "identity" and not inbox and e["scopes"] else None, last_used=e["day"], confidence="likely", hosted_login=dest.endswith(HOSTED_LOGIN) or None, client_id=e["cid"]))
    for prov, its in per.items():
        save_observation("history-" + prov, dict(source="Browser history (%s)" % CAT.services[prov]["name"], service=prov, method="history", complete=False, items=its))
        print("%s: %s" % (CAT.services[prov]["name"], ", ".join(sorted(i["app"] for i in its))))
    items = []
    for key, e in sorted(usage.items()):
        known = key in CAT.services
        if known and e["visits"] < 3:
            continue                                       # a visit or two is looking, not using
        items.append(dict(kind="service", app=CAT.services[key]["name"] if known else key, app_domain=None if known else key, service=key if known else None,
                          last_used=e["day"], visits=e["visits"], confidence="likely", seen_only=True))
    for dom, s in sorted(steps.items()):
        sid = CAT.find(domain=dom)
        kinds = [k for k in STRENGTH if k in s["kinds"]]
        items.append(dict(kind="second_step", app=CAT.services[sid]["name"] if sid else dom, app_domain=None if sid else dom, service=sid, when=s["day"], kinds=kinds))
    if dbs:
        save_observation("browser-history", dict(source="Browser history", service="device", method="history", complete=False,
                                                 notes=["Kept: services from the catalog, sites with a saved login, and second-step sign-in pages. Everything else was dropped."], items=items))
    used = [i for i in items if i["kind"] == "service"]
    print("Services you use, by history: %d%s" % (len(used), " (%s)" % ", ".join(i["app"] for i in sorted(used, key=lambda i: -i["visits"])[:15]) if used else ""))
    print("A second sign-in step was seen on: %s" % (", ".join(sorted(i["app"] for i in items if i["kind"] == "second_step")) or "no site"))
    active = ["history-" + prov for prov in per]
    if dbs:
        active.append("browser-history")
    if a.logins:
        active.append("browser-logins")
    options = dict(db=a.db, logins=a.logins, exclude_site=sorted(left_out))
    last = saved_config().get("runs", {}).get("scan_history", {})
    if failed and all(last.get(k) == v for k, v in options.items()):          # same sources, one unreadable today: keep what it held
        active = sorted({*active, *last.get("active", [])})
    remember_run("scan_history", dict(options, active=active))
    print("Read %d history database(s)%s. Chrome keeps about 90 days, so older visits and sign-ins will be missing." % (len(dbs) - len(blind), "; could not read " + ", ".join(failed) if failed else ""))


if __name__ == "__main__":
    run_cli(main)
