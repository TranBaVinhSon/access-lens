#!/usr/bin/env python3
"""Join everything in ~/.access-lens/observed into one map, rank breaches by damage, and write the report.

  python3 build_map.py                       writes map.json and report.html, prints the ranking and what is new
  python3 build_map.py --breached rollbar    what Rollbar could reach, and what to do now
"""
import argparse, collections, datetime, hashlib, json, re, sys
from common import *
import ja

CAT = Catalog()
TODAY = datetime.date.today()
WEIGHT = {"full": 1.0, "admin": .9, "write": .7, "read": .45, "identity": .03}
NAME = {v: k for k, v in LEVELS.items()}
REAL = ("account", "service")
GROUP = dict(money="money", shopping="money", code="code", cloud="code", data="code", monitoring="code", work="work", files="work", ai="work", communication="work", passwords="work")
LISTS = ("scopes", "means", "labels", "sources", "repos")
LEFT_BEHIND = ("shell history", "AI transcript")
nodes, edges, findings, coverage, dropped, activity, autorun = {}, {}, [], [], [], [], []
accounts, domains, tally, held = collections.defaultdict(set), {}, collections.Counter(), collections.defaultdict(list)


def age(d):
    try:
        return (TODAY - datetime.date.fromisoformat((d + "-01-01")[:10] if len(d) == 4 else (d + "-01")[:10])).days
    except (TypeError, ValueError):
        return None


def load(name, default):
    p = OUT / name
    try:
        return json.loads(p.read_text(encoding="utf-8")) if p.exists() else default
    except ValueError:
        sys.exit("%s is not valid JSON" % tilde(p))


def node(sid=None, name=None, domain=None, account=None, guess=False):
    sid = sid or CAT.find(name, domain)
    if sid:
        s = CAT.services[sid]
        acc = accounts[sid]
        if account is None and len(acc) == 1:
            account = next(iter(acc))
        nid = sid if len(acc) < 2 else "%s:%s" % (sid, account or "unknown")
        base = dict(type="account" if s["sign_in_provider"] else "service", name=s["name"], service=sid, domain=(s["domains"] or [None])[0], crit=s["criticality"], data=s["data"], group=GROUP.get(s["category"], "personal"),
                    note=account or ("which account is not known" if len(acc) > 1 else None))
    else:
        key = domain and domains.get(domain)
        if not key:
            key = "app:" + (Catalog.norm(name) or domain or "unknown")
            if domain and nodes.get(key, {}).get("domain") not in (None, domain):       # another site with the same name before the dot
                key = "app:" + domain
        nid = key
        if domain:
            domains[domain] = nid
        nm = OVER.get("names", {}).get(domain or "") or name or domain
        base = dict(type="service", name=nm, service=None, domain=domain, crit=2, data="whatever you stored there", group="personal", note="guessed from a variable name" if guess else None, guess=guess or None)
    if nid not in nodes:
        base["crit"] = OVER.get("criticality", {}).get(sid or nid, base["crit"])
        nodes[nid] = dict(id=nid, **base)
    elif account and not nodes[nid].get("note"):
        nodes[nid]["note"] = account
    elif not guess and nodes[nid].get("guess"):          # another source confirms the guess
        nodes[nid].update(guess=None, note=None, name=name or nodes[nid]["name"], domain=domain or nodes[nid]["domain"])
    return nid


def add(nid, **kw):
    if nid not in nodes:
        nodes[nid] = dict(dict(id=nid, service=None, domain=None, crit=0, data="", note=None), **kw)
    return nid


def edge(a, b, kind, level, needs="full", certain=True, conf="confirmed", limited=None, code=True, **kw):
    """limited: 'owner/' or 'owner/repo' when the access covers only that part of the target. code: can it change code there."""
    if a == b:
        return
    k = (a, b, kind, limited or "")
    fresh = k not in edges
    e = edges.setdefault(k, {"from": a, "to": b, "kind": kind, "level": level, "needs": needs, "certain": certain, "conf": conf, "limited": limited, "code": bool(code),
                             "scopes": [], "means": [], "labels": [], "sources": [], "repos": []})
    if not fresh:
        e["code"] = e["code"] or bool(code)
    if e["conf"] == "likely" and conf == "confirmed":
        e.update(level=level, unknown=False, conf=conf)
    elif LEVELS[level] > LEVELS[e["level"]] and not (e["conf"] == "confirmed" and conf == "likely"):
        e["level"] = level
    e["certain"] = e["certain"] or certain
    if e["level"] != "identity":
        if level == "identity":
            kw.pop("means", None)
        elif e.pop("_basic", None):
            e["means"] = []
    elif kw.get("means"):
        e["_basic"] = True
    for f in LISTS:
        for v in kw.pop(f, []) or []:
            if v and v not in e[f]:
                e[f].append(v)
    for f, v in kw.items():
        if v is not None:
            e[f] = max(e[f], v) if f in ("last_used", "granted_at") and e.get(f) else v


ICON = [(r"(?i)two-step|two-factor|second step|text-message|passphrase", "lock"), (r"(?i)^Replace|\bkeys?\b|token|secret", "key"),
        (r"(?i)^Disconnect|sign-ins? you no longer|it can|still needs|still use", "link"), (r"(?i)^Close", "door"), (r"(?i)GitHub Action|MCP|extension|^Pin ", "box"), (r"(?i)file|private", "file")]


def find(sev, title, why, fix="", node_id=None, url=None, more=None, cuts=None, rank=None, verdict=None, about=None, say=None, act=None):
    """title is the action itself; cuts names the connection it removes, so the effect can be measured.
    verdict ('stop' or 'check') is what this fix says about the services in about; say is the short reason shown beside each.
    act describes a change fix.py can make by itself after the user says yes; it is data, never a command line."""
    cmd = re.search(r"Run: (.+)$", fix or "")
    if cmd:
        fix, cmd = fix[:cmd.start()].strip(), cmd.group(1).strip()
    findings.append(dict(severity=sev, title=title, why=why, fix=fix, cmd=cmd, node=node_id, url=url, more=more or [], cuts=cuts, act=act, id=hashlib.sha256(title.encode()).hexdigest()[:10],
                         icon=next((i for rx, i in ICON if re.search(rx, title)), "shield"), careful=title.startswith("Replace"), verdict=verdict, about=(about or ([node_id] if node_id else [])) if verdict else [], say=say,
                         rank=rank if rank is not None else (nodes.get(node_id or "", {}).get("crit") or 0)))


def ago(days):
    return "%d days ago" % days if days < 60 else "%d months ago" % round(days / 30.4) if days < 700 else "over %s ago" % plural(int(days / 365.25) or 1, "year")


_FILLER = set("read change delete send create manage see use post your only all and data it you the as in of to or can created picked every on with for more".split())


def tidy(means):
    """Put the most serious permission first, and drop a phrase that a stronger one about the same thing already covers."""
    def weight(m):
        s = m.lower()
        return (50 if re.search(r"\bemail\b(?! address)", s) else 0) + (45 if re.search(r"control everything|manage organi", s) else 0) + (30 if "delete" in s else 0) \
            + (25 if re.search(r"\bsend|post as", s) else 0) + (20 if re.search(r"\b(change|create|manage|push)\b", s) else 0)
    topic = lambda m: set(re.findall(r"[a-z]+", m.lower())) - _FILLER
    out = []
    for m in sorted(means, key=lambda m: -weight(m)):
        if m != "read data" and not any(topic(m) & topic(k) for k in out):
            out.append(m)
    return out or list(means)


def both(xs):
    return xs[0] if len(xs) == 1 else ", ".join(xs[:-1]) + " and " + xs[-1]


def page_url(sid, *words):
    pages = CAT.services.get(sid or "", {}).get("pages", [])
    for w in words:
        for p in pages:
            if w in p["what"].lower():
                return p["url"]
    return pages[0]["url"] if pages else None


def inbox_for(nid):
    s = CAT.services.get(nodes[nid].get("service") or "", {})
    if not s.get("inbox"):
        return None
    i = add(nid + "#inbox", type="inbox", name=s["inbox"], crit=5, data="every email, including password-reset links", note=nodes[nid].get("note"), service=nodes[nid]["service"])
    edge(nid, i, "owns", "full")
    return i


def inbox_of_email(email):
    dom = email.rsplit("@", 1)[-1].lower()
    for sid, doms in (("google", ("gmail.com", "googlemail.com")), ("microsoft", ("outlook.com", "hotmail.com", "live.com", "outlook.jp"))):
        if email in accounts[sid] or dom in doms:
            return inbox_for(node(sid, account=email if email in accounts[sid] else None))
    return None


STRENGTH = ["passkey", "key", "app", "prompt", "sms", "yes"]
STEP_NAME = {"passkey": "Passkey", "key": "Security key", "app": "Authenticator app", "prompt": "Phone prompt", "sms": "Text message", "yes": "On"}


def service_nodes(sid, emails=()):
    """Every node a fact about this service applies to. With two accounts at one provider, the one whose email matches, else both."""
    accs = sorted(accounts[sid]) if sid else []
    if len(accs) < 2:
        return [node(sid)]
    hit = [a for a in accs if a.lower() in [e.lower() for e in emails]]
    return [node(sid, account=a) for a in (hit or accs)]


def github_for(owner):
    accs = sorted(accounts["github"])
    hit = [a for a in accs if owner and a.lower() == owner.lower()]
    return node("github", account=hit[0]) if hit else node("github") if len(accs) < 2 else None


def own_url(url, sid):
    """True for an https address on one of the service's own domains. A link read off a page is used only if it passes this."""
    host = (host_of(url) or "").lower() if isinstance(url, str) and url.startswith("https://") and len(url) < 300 else ""
    return bool(host) and any(host == d or host.endswith("." + d) for d in CAT.services.get(sid or "", {}).get("domains", []))


def grant_url(e):
    b = nodes[e["to"].split("#")[0]] if e["kind"] == "mail" else nodes[e["from"]] if e["kind"] == "login" else nodes[e["to"]]
    if own_url(e.get("manage_url"), b["service"]):
        return e["manage_url"]
    if b["service"] == "github" and re.match(r"^[A-Za-z0-9.]{8,40}$", e.get("client_id") or ""):
        return "https://github.com/settings/connections/applications/" + e["client_id"]
    if b["service"] == "github":
        if e.get("limited") and e.get("org"):
            return "https://github.com/organizations/%s/settings/installations" % e["limited"].split("/")[0]
        return "https://github.com/settings/installations" if e.get("limited") else "https://github.com/settings/applications"
    return page_url(b["service"], "connected", "oauth apps", "integrations", "apps", "roles")


PRESS = {"github": ("Uninstall", "Revoke access"), "google": ("Delete all connections", "Delete all connections")}


def removal(e):
    """Where a connection is taken away, as exactly as it is known: the provider, the page, and the control to look for there."""
    a, b = nodes[e["from"]], nodes[e["to"].split("#")[0]]
    if e["kind"] in ("grant", "mail") and a["type"] in REAL and b["type"] in REAL:
        prov, app, url = b, a, grant_url(e)
        press = PRESS.get(prov["service"], (None, None))[0 if e.get("limited") else 1]
    elif e["kind"] == "login" and a["type"] in REAL and b["type"] in REAL:
        prov, app, url = a, b, grant_url(e)
        press = PRESS.get(prov["service"], (None, None))[1]
    elif e["kind"] == "key" and a["type"] == "key" and not a.get("where") and b["type"] in REAL:      # a key that lives at the provider, not in a file here
        prov, app, press = b, a, "Delete"
        url = "https://github.com/%s/settings/keys" % e["limited"] if b["service"] == "github" and e.get("limited") and "/" in e["limited"].rstrip("/") else \
            "https://github.com/settings/keys" if a["id"].startswith("key:ssh:") else page_url(b["service"], "token", "key")
    else:
        return None
    exact = bool(url) and (own_url(e.get("manage_url"), prov["service"]) or "/connections/applications/" in url or e["kind"] == "key" and "github.com" in url)
    return dict(url=url, exact=exact, press=press, at=prov["name"], what=app["name"])


def place(e):
    return nodes[e["to"]]["name"] + (" (%s)" % e["limited"].rstrip("/") if e.get("limited") else "")


def ingest():
    obs = []
    active = RUNS.get("scan_history", {}).get("active")
    for f in sorted(OBSERVED.glob("*.json")) if OBSERVED.exists() else []:
        if active is not None and f.stem.startswith(("browser-", "history-")) and f.stem not in active:
            continue
        obs.append(json.loads(f.read_text(encoding="utf-8")))
    if not obs:
        sys.exit("Nothing collected yet. Run scan_local.py first.")
    for o in obs:
        if o.get("account") and o["service"] in CAT.services:
            accounts[o["service"]].add(o["account"])
    device = None
    cli, creds, pub, awskeys, awsaccess, unpinned, resets, acts = {}, [], {}, collections.defaultdict(list), {}, [], [], []
    for o in obs:
        coverage.append(dict(source=o["source"], account=o.get("account"), service=o.get("service"), method=o["method"], page=o.get("page"), complete=bool(o.get("complete")), at=o.get("collected_at"), items=len(o["items"]), notes=o.get("notes") or []))
        src = [o["source"]]
        if o["service"] == "device":
            device = add("device", type="device", name="This computer", crit=5, data="every file and saved login on it", note=o.get("device"))
        me = node(o["service"], account=o.get("account")) if o["service"] in CAT.services and o["service"] != "1password" else None
        if me:
            inbox_for(me)
        for it in o["items"]:
            k = it["kind"]
            conf = it.get("confidence", "confirmed")
            dates = dict(last_used=it.get("last_used"), granted_at=it.get("granted_at"))
            if k in ("connected_app", "connected_to"):
                prov = o["service"] if k == "connected_app" else (CAT.find(it.get("app"), it.get("app_domain")) or "")
                code, inbox = True, False
                if prov == "github":
                    level, means, code, unknown = github_access(it.get("scopes"))
                else:
                    level, means, inbox, unknown = CAT.level_for(prov, it.get("scopes"))
                if not it.get("scopes"):
                    level, unknown = ("identity", False) if it.get("signs_in") else ("read", True)
                elif unknown:
                    level = "read"
                if it.get("level"):
                    level, unknown = it["level"], bool(it.get("unknown_scope"))
                if it.get("on_device"):
                    cli[me] = (level, it.get("scopes"), means)
                    continue
                n = node(None, it["app"], it.get("app_domain"))
                if n == me:
                    continue
                owner = (it.get("owner") or it.get("organization")) if prov == "github" else None
                limited = owner + "/" if owner else None
                is_org = bool(it.get("organization")) or bool(owner and o.get("account") and owner.lower() != str(o["account"]).lower())
                if limited and level == "admin":
                    level = "write"                   # settings of one organization's repositories, not the account
                a, b = (n, me) if k == "connected_app" else (me, n)
                edge(a, b, "grant", level, conf=conf, limited=limited, code=code, scopes=it.get("scopes"), means=means, sources=src, unknown=unknown or None,
                     labels=[it.get("detail"), owner and "%s %s" % ("organization" if is_org else "account", owner)], org=is_org or None,
                     manage_url=it.get("manage_url") if own_url(it.get("manage_url"), prov) else None, client_id=it.get("client_id") if re.match(r"^[A-Za-z0-9.]{8,40}$", str(it.get("client_id") or "")) else None, **dates)
                if inbox and inbox_for(b):
                    edge(a, inbox_for(b), "mail", "read", conf=conf, scopes=it.get("scopes"), sources=src, **dates)
                if k == "connected_app":
                    if it.get("signs_in"):
                        edge(me, n, "login", "full", conf=conf, sources=src, manage_url=it.get("manage_url") if own_url(it.get("manage_url"), prov) else None, **dates)
                    elif it.get("signs_in") is None:
                        nodes[n]["login_unknown"] = True
                if it.get("no_external_id"):
                    find("medium", "Add an external ID for %s in AWS" % nodes[n]["name"], "It can enter your account without one, so another customer of that vendor could trick it into opening your account.", "Add an sts:ExternalId condition to the role's trust policy, or delete the role if unused.", n, page_url("aws"))
            elif k == "service":
                sid = it.get("service") if it.get("service") in CAT.services else CAT.find(it.get("app") or it.get("name"), it.get("app_domain"))
                emails = it.get("emails") or ([it["email"]] if it.get("email") else [])
                for n in (service_nodes(sid, emails) if sid else [node(None, it.get("app") or it.get("name"), it.get("app_domain"))]):
                    v = nodes[n]
                    v["listed"] = True
                    if it.get("last_used") and it["last_used"][:4] >= "2005":
                        v["seen"] = max(v.get("seen") or "", it["last_used"])
                        how, strong = ("opened in your browser", 2) if it.get("seen_only") else ("signed in with a saved password", 2) if it.get("password") else ("last email from it", 0) if o["method"] == "mail" else ("last used", 1)
                        v.setdefault("ev", []).append((it["last_used"], how, strong))
                    if it.get("visits"):
                        v["visits"] = it["visits"]
                    if it.get("password"):
                        v["password"] = "vault" if it.get("vault") and v.get("password") in (None, "vault") else "browser"
                        v["since"] = min(filter(None, [v.get("since"), it.get("granted_at")]), default=None)
                        tally["saved"] += 1
                    if it.get("mfa") is not None:             # someone read it off a page, which beats a guess from history
                        v["mfa"], v["mfa_sure"] = it["mfa"], True
                    if it.get("login_with"):
                        p = CAT.find(it["login_with"])
                        if p:
                            edge(node(p), n, "login", "full", conf=conf, sources=src)
                    resets.extend((e, n, src) for e in emails)
            elif k == "second_step":
                sid = it.get("service") if it.get("service") in CAT.services else None
                if sid and len(accounts[sid]) >= 2:           # can't tell which of the accounts it was
                    for n in service_nodes(sid):
                        nodes[n]["mfa_note"] = "seen for one of your %d accounts" % len(accounts[sid])
                    continue
                n = node(sid) if sid else node(None, it.get("app"), it.get("app_domain"))
                v = nodes[n]
                v["listed"] = True
                if not v.get("mfa_sure"):
                    v["mfa"] = True
                v["mfa_kinds"] = sorted(set(v.get("mfa_kinds", [])) | set(x for x in it.get("kinds") or [] if x in STRENGTH), key=STRENGTH.index)
                v["mfa_seen"] = max(v.get("mfa_seen") or "", it.get("when") or "") or None
            elif k == "project_use":
                for n in service_nodes(it["service"]) if it.get("service") in CAT.services else []:
                    nodes[n]["listed"] = True
                    by = nodes[n].setdefault("used_by", [])
                    if it["project"] not in [b["project"] for b in by] and len(by) < 12:
                        by.append(dict(project=it["project"], via=it.get("via")))
            elif k == "action":
                if it["uses"].split("/")[0].lower() in ("actions", "github") or it.get("pinned"):
                    tally["actions_fixed"] += 1
                else:
                    acts.append((it, src))
            elif k == "ci_ref":
                name, repo = it.get("name") or "", it.get("repo")
                sid = CAT.from_env_name(name)
                gh = github_for(repo.split("/")[0]) if repo else github_for(None)
                if gh and sid and sid != "github" and not (re.search(r"(?i)(_id|_region|_url|_host|_name|_email|_user(name)?)$", name) and not re.search(r"(?i)secret|token|password", name)):
                    edge(gh, node(sid), "ci", "write", needs="write", sources=src, labels=["%s in %s" % (name, repo or it.get("project"))], repos=[repo] if repo else None, anyrepo=None if repo else True)
            elif k == "account":
                was = nodes[me].get("mfa") if nodes[me].get("mfa_sure") else None
                nodes[me]["mfa"] = False if False in (was, it.get("mfa")) else it.get("mfa")
                nodes[me]["mfa_sure"] = it.get("mfa") is not None or nodes[me].get("mfa_sure")
                if it.get("mfa_kinds"):
                    nodes[me]["mfa_kinds"] = [x for x in STRENGTH if x in it["mfa_kinds"]]
                if it.get("mfa") is False:
                    who = "%s (%s)" % (nodes[me]["name"], it["who"]) if it.get("who") else nodes[me]["name"]
                    find("high", "Turn on two-factor authentication for %s" % who, "A stolen or reused password is enough to take it over.", "Use a passkey or an authenticator app, not text messages.", me, page_url(o["service"], "sign in", "authentication"), rank=95, verdict="check", say="Two-factor is off")
            elif k == "access_token":
                if o["service"] == "github":
                    level, means, code, unknown = github_access(it.get("scopes"))
                else:
                    (level, means, _i, unknown), code = CAT.level_for(o["service"], it.get("scopes")), True
                level = it.get("level") or ("read" if unknown or not it.get("scopes") else level)
                t = add("key:%s:%s" % (me, it.get("name") or it.get("app")), type="key", name="%s token '%s'" % (nodes[me]["name"], it.get("name") or it.get("app")), service=o["service"], note="where it is stored is not known")
                edge(t, me, "key", level, code=code, scopes=it.get("scopes"), means=means, sources=src, **dates)
                if (age(it.get("last_used") or it.get("granted_at")) or 0) > 180:
                    find("medium", "Delete the unused %s token '%s'" % (nodes[me]["name"], it.get("name") or it.get("app")), "Last used %s, but it still works." % ago(age(it.get("last_used") or it.get("granted_at"))), "Nothing recent depends on it.", t, page_url(o["service"], "token"))
            elif k in ("ci_secret", "stored_secret"):
                name = it.get("name") or ""
                sid = it.get("service") or CAT.find(it.get("app")) or CAT.from_env_name(name)
                if re.search(r"(?i)(_id|_region|_url|_host|_name|_email|_user(name)?)$", name) and not re.search(r"(?i)secret|token|password", name):
                    continue                              # an identifier, not a secret
                if sid and sid != o["service"]:
                    edge(me, node(sid), "ci", "write", needs="write", sources=src, labels=["%s%s" % (name, " in " + it["repo"] if it.get("repo") else "")], repos=[it["repo"]] if it.get("repo") else None, anyrepo=None if it.get("repo") else True)
                else:
                    nodes[me].setdefault("other_secrets", []).append(name)
            elif k == "ssh_key":
                if it.get("public_key_id"):
                    pub[it["public_key_id"]] = (me, it)
            elif k == "deploy_key":
                t = add("key:deploy:%s:%s" % (it["repo"], it["name"]), type="key", name="Deploy key '%s'" % it["name"], service="github", note="opens " + it["repo"])
                edge(t, me, "key", it["level"], labels=["only " + it["repo"]], sources=src, limited=it["repo"], code=it["level"] == "write", **dates)
                if it["level"] == "write" and (age(it.get("last_used") or it.get("granted_at")) or 999) > 180:
                    find("medium", "Delete the deploy key '%s' on %s" % (it["name"], it["repo"]), "It looks unused, and whoever holds it can push code.", "If something still needs it, replace it with a read-only key.", t, "https://github.com/%s/settings/keys" % it["repo"], act=dict(do="gh_deploy_key", repo=it["repo"], name=it["name"]))
            elif k == "webhook":
                n = node(None, it["app_domain"], it["app_domain"])
                edge(n, me, "webhook", "identity", labels=["receives events from " + it["repo"]], sources=src)
            elif k == "access_key":
                awskeys[(me, it.get("user") or str(it.get("name", "")).split(",")[0])].append(it)
            elif k == "identity_access":
                pol = (it.get("policies") or []) + ["group " + g for g in it.get("groups") or []]
                awsaccess[me] = ("admin" if it.get("admin") else "write", ["use what these permissions allow: " + ", ".join(pol[:4]) + (" and more" if len(pol) > 4 else "")] if pol and not it.get("admin") else [])
            elif k in ("event", "session"):
                what = it.get("what") or "Signed in on %s" % (it.get("app") or it.get("name") or "a device")
                activity.append(dict(when=it.get("when") or it.get("last_used"), what=what, where=it.get("where"), detail=it.get("detail"), check=bool(it.get("check")),
                                     source=o["source"], account=o.get("account"), service=o["service"] if o["service"] in CAT.services else None))
            elif k == "credential":
                creds.append((it, src))
            elif k == "mcp_server":
                if it.get("runs_locally") and it.get("package") and it.get("pinned") is False:
                    p = add("pkg:" + it["package"], type="package", name=it["package"], note="MCP server '%s' in %s" % (it["name"], it["client"]), data="")
                    edge(p, device, "runs", "full", labels=["can pick up a new version by itself, and runs with your permissions"], sources=src)
                    unpinned.append((it, p))
                elif it.get("host") and not it.get("runs_locally") and it.get("service"):
                    edge(device, node(it["service"]), "mcp", "read", unknown=True, labels=["%s connection in %s" % (it["name"], it["client"])], sources=src)
            elif k == "code_runner":
                p = add("pkg:" + it["name"], type="package", name="%s (%d)" % (it["name"], it["count"]), kindname=it["name"], count=it["count"], note="update themselves", members=it["members"], data="")
                edge(p, device, "runs", "full", labels=[it["detail"]], sources=src)
            elif k == "browser_extensions":
                short = re.sub(r" that can read every site$", "", it["name"])
                add("pkg:" + it["name"], type="package", name="%s (%d)" % (short, it["count"]), kindname=short, count=it["count"], note="can act in any site you are signed in to", members=it["members"], data="", browser=True)
                find("medium", "Remove browser extensions you don't use", "%d %s. A hijacked one can act inside every site you are signed in to." % (it["count"], it["name"]), both(it["members"][:14]) + ("." if len(it["members"]) <= 14 else " and %d more." % (len(it["members"]) - 14)), "pkg:" + it["name"], rank=2)
            elif k == "auto_run":
                autorun.append(it)
    keys(creds, cli, pub, device, awsaccess)
    for email, n, src in resets:                       # whoever reads the inbox can reset the password, unless a second step stands in the way
        if nodes[n].get("mfa") is not True:
            i = inbox_of_email(email)
            if i:
                edge(i, n, "reset", "full", needs="read", certain=False, sources=src)
    for n in list(nodes.values()):
        if n.get("password") == "browser" and device and n.get("mfa") is not True:
            edge(device, n["id"], "saved", "full", certain=n.get("mfa") is False, labels=["its password is saved in your browser"], sources=["Browser saved logins"])
    groups = collections.defaultdict(list)
    for it, src in acts:
        groups[it["uses"]].append((it, src))
    for uses, its in sorted(groups.items()):
        p = add("pkg:action:" + uses.lower(), type="package", name=uses, note="GitHub Action that runs inside your builds", data="", ci=True)
        for it, src in its:
            gh = github_for(it["repo"].split("/")[0]) if it.get("repo") else None
            if gh:
                edge(p, gh, "grant", "write", limited=it["repo"], code=True, means=["run inside the builds of %s, next to its stored secrets" % it["repo"]], sources=src, labels=[it["workflow"]])
    if groups:
        n, first = len(groups), sorted(groups)[0]
        find("medium", "Pin %s to a fixed commit" % ("the GitHub Action %s" % first if n == 1 else "%d GitHub Actions" % n),
             "%s fetched by a tag that the publisher, or whoever takes over the publisher, can point at new code. That code then runs inside your builds, next to your stored secrets." % ("It is" if n == 1 else "They are"),
             "Replace the tag with the full commit ID, and let Dependabot keep it current.", "pkg:action:" + first.lower(), None,
             ["%s@%s in %s" % (u, its[0][0]["ref"], its[0][0]["workflow"]) for u, its in sorted(groups.items())][:10] + (["and %d more" % (n - 10)] if n > 10 else []), rank=3.2)
    for (me, user), ks in awskeys.items():
        act = [k for k in ks if k.get("active", True)]
        for k in ks:
            if k.get("last_used"):
                nodes[me].setdefault("ev", []).append((k["last_used"], "key used", 2))
        off = lambda k: dict(do="aws_key_off", user=user, created=k["granted_at"], profile=k.get("profile")) if k.get("granted_at") and re.match(r"^[\w+=,.@-]{1,64}$", user or "") else None
        used = lambda k: "never used" if k.get("never_used") else "last used %s%s" % (k["last_used"], " by " + k["last_service"] if k.get("last_service") else "") if k.get("last_used") else "last use not checked"
        if len(act) >= 2:
            find("medium", "Delete the spare AWS key for %s" % user, "It has %d active keys (%s). Each one works by itself, so each one is a way in." % (len(act), "; ".join("created %s, %s" % (k.get("granted_at"), used(k)) for k in act)),
                 "Keep the one your deploys use. Better still, switch to short-lived logins (aws login or SSO).", me, page_url("aws"), rank=4.5, act=off(min(act, key=lambda k: (not k.get("never_used"), k.get("last_used") or "", k.get("granted_at") or ""))))
        for k in act if len(act) < 2 else []:
            if k.get("never_used"):
                find("medium", "Delete the unused AWS key for %s" % user, "It was created %s and has never been used." % ago(age(k.get("granted_at")) or 0), "", me, page_url("aws"), rank=4.5, act=off(k))
            elif (age(k.get("granted_at")) or 0) > 90:
                find("medium", "Replace the AWS key for %s" % user, "It was created %s (%s). Long-lived keys are what attackers look for first." % (ago(age(k["granted_at"])), used(k)), "Better still, switch to short-lived logins (aws login or SSO).", me, page_url("aws"), rank=4)
    if unpinned:
        it, p = unpinned[0]
        one = len(unpinned) == 1
        find("medium", "Pin the version of %s" % ("the '%s' MCP server" % it["name"] if one else "%d MCP servers" % len(unpinned)),
             "%s the newest version of a package every time. If someone takes over %s, their code runs on your computer when %s starts." % ("It fetches" if one else "They fetch", it["package"] if one else "one of them", it["client"] if one else "the AI tool"),
             "Write the version after the name, like %s@1.2.3, in %s." % (it["package"], it["path"]), p, None, [] if one else ["%s (%s) in %s" % (i["name"], i["package"], i["path"]) for i, _p in unpinned], rank=3)
    if autorun:
        also = lambda a: " (and in %d working cop%s)" % (a["copies"], "y" if a["copies"] == 1 else "ies") if a.get("copies") else ""
        n, paths = len(autorun), [a["path"] + also(a) for a in autorun]
        find("low", "Check the %s that run%s commands by %s" % ("file" if n == 1 else "%d files" % n, "s" if n == 1 else "", "itself" if n == 1 else "themselves"),
             "Coding tools run these when you open the project. Attackers plant files like this in repositories, though these may well be yours.", "Open each one and check that you recognize the command.", None, None,
             paths[:8] + (["and %d more" % (n - 8)] if n > 8 else []), rank=3)
    if device:
        for n in list(nodes.values()):
            if n["type"] == "account":
                edge(device, n["id"], "session", "full", certain=False, labels=["signed-in browser sessions can be copied"])
                for p in list(nodes.values()):
                    if p.get("browser"):
                        edge(p["id"], n["id"], "session", "write", certain=False, labels=["acts inside signed-in tabs"])
    # A fully read page overrules guesses from browser history; so does a confirmed listing of the same connection
    done = {node(c["service"], account=c["account"]) for c in coverage if c["method"] == "page" and c["complete"] and c.get("page") == "main"}
    sure = {(e["from"], e["to"], e["kind"]) for e in edges.values() if e["conf"] == "confirmed"}
    for key, e in list(edges.items()):
        prov = e["to"] if e["kind"] in ("grant", "mail") else e["from"]
        if e["conf"] == "likely" and prov in done:
            dropped.append(nodes[e["from"] if prov == e["to"] else e["to"]]["name"])
            del edges[key]
        elif e["conf"] == "likely" and e.get("unknown") and (e["from"], e["to"], e["kind"]) in sure:
            del edges[key]
    used = {x for e in edges.values() for x in (e["from"], e["to"])}
    for nid in [n for n, v in nodes.items() if n not in used and not v.get("listed") and v["type"] in ("service",)]:
        del nodes[nid]


def keys(creds, cli, pub, device, awsaccess):
    tracked, loose, plain, shared, own, found = collections.defaultdict(list), set(), [], [], set(), collections.defaultdict(list)
    secret = lambda it: it.get("fingerprint") or (it["path"], it["label"], it.get("name"))
    home_first = lambda row: (row[0]["where"] in LEFT_BEHIND, len(row[0]["path"]), row[0]["path"])
    key_id = lambda it: "key:" + hashlib.sha256(("%s|%s|%s" % (it["path"], it["label"], it.get("name"))).encode()).hexdigest()[:12]      # never from the fingerprint: it is keyed anew each run, so the id would change on every scan
    for it, src in creds:
        if it.get("role") == "own_app":
            own.add(secret(it))                       # session and sign-in secrets of the user's own apps: they open no outside account
        elif it["level"] != "identity":
            found[secret(it)].append((it, src))
    if own:
        tally["own_app"] = len(own)
    def opens(it):
        """Which service a stored key belongs to, how far it reaches there, and what to call it. Marks a GitHub SSH key as found here."""
        sid, level = it.get("service"), it["level"]
        gone = pub.get(it["public_key_id"]) if it.get("public_key_id") else None
        if it.get("ssh_key") and gone:
            sid, level = "github", "read" if gone[1].get("read_only") else "write"
            gone[1]["here"] = True
        svc_name = CAT.services[sid]["name"] if sid else it.get("guess")
        return sid, level, svc_name, it["label"] if not svc_name or svc_name.split(" ")[0].lower() in it["label"].lower() else "%s (%s)" % (it["label"], svc_name)
    stored = collections.defaultdict(list)
    for rows in found.values():                       # two secrets written under one name in one file stay one key
        stored[key_id(min(rows, key=home_first)[0])].extend(rows)
    for kid, rows in stored.items():
        rows.sort(key=home_first)
        home, paths, locked = rows[0][0], list(dict.fromkeys(it["path"] for it, _s in rows)), all(it.get("locked") for it, _s in rows)
        sid, _level, _svc, title = opens(home)
        add(kid, type="key", name=title, service=sid, note=home["path"], places=paths, locked=locked, storage=home.get("storage"), where=home["where"],
            modified=max((it["modified"] for it, _s in rows if it.get("modified")), default=None))
        edge(device, kid, "holds", "full", locked=locked or None, sources=[s for _it, src in rows for s in src])
        if len(paths) > 1:
            shared.append((kid, next((it["name"] for it, _s in rows if it.get("name")), title)))
        for it, src in rows:
            (sid, level, svc_name, title), path = opens(it), it["path"]
            fact = "Key on this computer: %s in %s" % (title, path)
            if fact not in held[kid]:
                held[kid].append(fact)
            target = node(sid) if sid else node(None, name=it["guess"], guess=True) if it.get("guess") else None
            if target:
                lv, sc, means, code = level, [], [], True
                if "CLI login" in it["label"] and target in cli:
                    lv, sc, means = cli[target]
                if sid == "aws" and it["label"].startswith("AWS key") and target in awsaccess:
                    lv, means = awsaccess[target]
                edge(kid, target, "key", lv, code=code, scopes=sc, means=means, sources=src)
            u = page_url(sid, "token", "key")
            if it.get("tracked_by_git"):
                tracked[path].append((kid, it.get("name") or title))
            if it.get("readable_by_others") and it["where"] in ("file", "AI tool config") and path not in loose:
                loose.add(path)
                find("low", "Make %s private" % path, "Other users of this computer can read it.", "Run: chmod 600 %s" % path, kid, rank=1, act=dict(do="chmod", path=path))
            if it.get("ssh_key") and not it.get("locked"):
                find("medium", "Add a passphrase to %s" % it["label"], "Anything running on this computer can copy and use it.", "Run: ssh-keygen -p -f %s" % path, kid, rank=3.5)
            if it["where"] == "shell history":
                find("high", "Replace the %s key you typed in a command" % (svc_name or "secret"), "Commands you type are kept in a plain file, %s, which credential stealers read first." % path, "Check that nothing still uses it, replace it, then delete that line from the file.", kid, u, rank=80)
            if it["where"] == "AI tool config":
                plain.append((kid, title, path))
            if "git address" in it["label"]:
                find("medium", "Take the token out of the git address in %s" % os.path.dirname(os.path.dirname(path)), "It sits in plain text in .git/config and is shown whenever the address is printed, including in logs.",
                     "Set the address again without it (git remote set-url origin https://...), sign in with gh auth login or SSH instead, then replace the token.", kid, rank=3.8)
    if plain:
        n = len({k for k, _t, _p in plain})
        find("medium", "Move %s out of your AI tool settings" % (plain[0][1] if n == 1 else "%d keys" % n), "%s in plain text in a file that credential stealers look for." % ("It sits" if n == 1 else "They sit"),
             "Keep %s in your password manager or an environment variable, then replace %s." % (("it", "the key") if n == 1 else ("them", "each key")), plain[0][0], None, sorted({"%s in %s" % (t, p) for _k, t, p in plain}), rank=3.5)
    for path, ks in tracked.items():
        find("high", "Replace %s saved in Git" % plural(len(ks), "key"), "%s is tracked by Git, so everyone who can read the repository has %s." % (path, ", ".join(n for _k, n in ks)),
             "Replace first, then run git rm --cached on the file and add it to .gitignore. Old commits still contain it.", ks[0][0], rank=90)
    if shared:
        names = [n for _k, n in shared]
        find("low", "Keep one copy of %s" % (names[0] if len(names) == 1 else "each shared secret"), "%s stored in more than one file, so replacing one means updating every copy%s." % (
             "This secret is" if len(names) == 1 else "%d secrets are" % len(names), "" if len(names) == 1 else ": " + ", ".join(names[:8]) + (" and more" if len(names) > 8 else "")),
             "Keep one and have the other files refer to it.", shared[0][0], None, sorted({p for k, _n in shared for p in nodes[k]["places"]})[:8], rank=2)
    for pid, (me, it) in pub.items():
        if not it.get("here"):
            t = add("key:ssh:%s" % it["name"], type="key", name="SSH key '%s'" % it["name"], service="github", note="not on this computer")
            edge(t, me, "key", "read" if it.get("read_only") else "write", last_used=it.get("last_used"), granted_at=it.get("granted_at"))
            if (age(it.get("last_used") or it.get("granted_at")) or 0) > 365:
                find("medium", "Remove the old SSH key '%s' from GitHub" % it["name"], "It isn't on this computer and was last used %s, but it still works." % ago(age(it.get("last_used") or it.get("granted_at"))), "Keep it only if you know which machine uses it.", t, "https://github.com/settings/keys", act=dict(do="gh_ssh_key", name=it["name"]))


def grants_findings():
    mail = {(e["from"], nodes[e["to"]]["service"]) for e in EL if e["kind"] == "mail"}
    for e in EL:
        if e["kind"] != "grant":
            continue
        a, b, lv = nodes[e["from"]], nodes[e["to"]], LEVELS[e["level"]]
        reads_mail = (e["from"], b["service"]) in mail
        if a["type"] not in REAL or b["crit"] < 4 or (lv < 1 and not reads_mail):
            continue
        words = [m for m in e["means"] if m != "read data"]
        if reads_mail and not any("email" in m for m in words):
            words = ["read your email"] + words
        can = both(words[:2]) if words else "reach your data there"
        strong = any(re.search(r"send|delete|control everything|manage organi", m) for m in e["means"])
        extra = " Email access includes password-reset links, so it can open other accounts." if reads_mail else ""
        likely = e["conf"] == "likely"
        seen = " Your browser history shows you approved this on %s. The settings page will confirm whether it is still connected." % e["last_used"] if likely and e.get("last_used") else ""
        old = None if likely else age(e.get("last_used")) if e.get("last_used") else None
        added = age(e.get("granted_at")) if e.get("granted_at") else None
        cuts, url = [e["from"], e["to"], e.get("limited")], grant_url(e)
        if old and old > 180 and (lv >= 2 or reads_mail):
            find("high", "Disconnect %s from %s" % (a["name"], place(e)), "It can still %s, and you last used it %s.%s" % (can, ago(old), extra), "", a["id"], url, cuts=cuts, rank=60 + b["crit"], verdict="stop", say="Unused for %s, yet it can still %s" % (ago(old).replace(" ago", ""), words[0] if words else "reach your data"))
        elif strong and (reads_mail or lv >= 2):
            find("high", "Check %s: it can %s" % (a["name"], words[0]), "In %s it can %s.%s%s" % (place(e), can, extra, seen), "Keep it only if you use it.", a["id"], url, cuts=cuts, rank=50 + b["crit"], verdict="check", say="It can %s" % words[0])
        elif reads_mail:
            find("medium", "Decide if %s still needs your email" % a["name"], "It can %s.%s%s" % (can, extra, seen), "Keep it only if you use it often.", a["id"], url, cuts=cuts, rank=5, verdict="check", say="It can read your email")
        elif not e.get("last_used") and added and added > 730:
            find("medium" if lv >= 2 and e.get("code") else "low", "Check if you still use %s on %s" % (a["name"], place(e)), "You added it %s. It can %s." % (ago(added), can), "Remove it if you don't.", a["id"], url, cuts=cuts, rank=4 if e.get("code") else 3, verdict="check", say="Added %s; it can %s" % (ago(added), can))


def covers(scope, e):
    """Does access limited to scope ('*', 'owner/' or 'owner/repo') include a repository that holds these secrets?
    A secret whose repository is not known counts as yes."""
    if scope == "*" or e.get("anyrepo") or not e["repos"]:
        return True
    s = scope.lower()
    return any(r.lower().startswith(s) if s.endswith("/") else r.lower() == s for r in e["repos"])


def reach(src, possible):
    """Highest access level reachable at each node. Stored secrets are only followed by someone who can change code in the
    repository that holds them, so each arrival also records what it covers: caps[node] = {(scope, can_change_code)}."""
    best, prev, how, q = {src: 4}, {}, {src: {("*", True): None}}, collections.deque([src])
    while q:
        u = q.popleft()
        for i in OUTGO.get(u, ()):
            e = EL[i]
            if e.get("locked") or (not possible and not e["certain"]) or best[u] < LEVELS[e["needs"]]:
                continue
            if e["kind"] == "ci" and not any(c[1] and covers(c[0], e) for c in how[u]):
                continue
            to, lv = e["to"], LEVELS[e["level"]]
            if to == src:
                continue
            cap, mine, again = (e.get("limited") or "*", bool(e.get("code", True))), how.setdefault(to, {}), False
            if lv >= 2 and cap not in mine and ("*", True) not in mine:
                mine[cap] = i
                again = True
            if lv > best.get(to, -1):
                best[to], prev[to] = lv, i
                again = True
            if again:
                q.append(to)
    best.pop(src)
    return best, prev, how


def path_to(n, src, prev, how):
    out, i = [], prev[n]
    while len(out) < 40:
        out.append(i)
        e = EL[i]
        u = e["from"]
        if u == src:
            break
        via = next((j for c, j in how.get(u, {}).items() if j is not None and c[1] and covers(c[0], e)), None) if e["kind"] == "ci" else None
        i = via if via is not None else prev[u]
    return out[::-1]


def analyse(src):
    sure, p1, h1 = reach(src, False)
    maybe, p2, h2 = reach(src, True)
    res, cnt, score = [], collections.Counter(), 0.0
    for n, lv in maybe.items():
        certain = n in sure and (sure[n] >= lv or sure[n] >= 2)
        lvl, prev, how = (sure[n], p1, h1) if certain else (lv, p2, h2)
        if lvl == 0:
            continue
        r = dict(id=n, level=NAME[lvl], possible=not certain, path=path_to(n, src, prev, how))
        if EL[r["path"][-1]].get("unknown"):
            r["unknown"] = True
        res.append(r)
        if nodes[n]["type"] in REAL or nodes[n]["type"] == "inbox":
            score += nodes[n]["crit"] * WEIGHT[NAME[lvl]] * (.3 if r["possible"] else 1)
        if nodes[n]["type"] in REAL:
            cnt["in" if lvl >= 3 and not r["possible"] else "risk"] += 1
        elif nodes[n]["type"] == "device":
            cnt["device"] = 1; score += 5
    own = nodes[src]
    if own["type"] in REAL or own["type"] == "device":
        score += own["crit"]
    res.sort(key=lambda r: (r["possible"], -LEVELS[r["level"]], -nodes[r["id"]]["crit"], nodes[r["id"]]["name"].lower()))
    return dict(id=src, score=round(score, 2), counts=dict(cnt), reach=res, steps=steps(src, res), headline=headline(src, cnt, res), unread=unread(nodes[src]))


def plural(n, w):
    return "%d %s%s" % (n, w, "" if n == 1 else "s")


def called(n):
    if n.get("count"):
        return "one of your %d %s" % (n["count"], n["kindname"])
    return "this computer" if n["type"] == "device" else "your %s account" % n["name"] if n["type"] == "account" else n["name"]


def verb(n):
    return {"key": "leaks", "package": "is hijacked"}.get(n["type"], "is hacked")


def kept(n):
    more = len(n.get("places") or []) - 1
    return "%s%s" % (n.get("note"), " and %s" % plural(more, "other file") if more > 0 else "")


def names(ids):
    ids = [nodes[i]["name"] for i in ids]
    return ids[0] if len(ids) == 1 else ", ".join(ids[:-1]) + " and " + ids[-1]


def unread(n):
    """True when 'nothing found' would only mean 'nobody looked'."""
    if n["type"] in ("key", "package"):
        return False
    pages = {x["service"] for x in coverage if x["method"] == "page"}
    if n["type"] == "device":
        return not pages
    s = CAT.services.get(n.get("service") or "", {})
    return n["service"] not in pages and bool(s.get("pages") or s.get("menu") or s.get("sign_in_provider"))


def headline(src, c, res):
    """One sentence, two numbers: what they get into, and what is at risk."""
    hit = [r for r in res if nodes[r["id"]]["type"] in REAL]
    inn = [r["id"] for r in hit if not r["possible"] and LEVELS[r["level"]] >= 3]
    risk = [r["id"] for r in hit if r["id"] not in inn]
    some = lambda ids, more="": names(ids) if len(ids) <= 3 else "%d%s services" % (len(ids), more)
    lead = "If %s %s, " % (called(nodes[src]), verb(nodes[src]))
    if inn and risk:
        t = lead + "the attacker also gets into %s, and %s at risk." % (some(inn, " other"), "%d more are" % len(risk) if len(risk) > 3 else names(risk) + (" is" if len(risk) == 1 else " are"))
    elif inn:
        t = lead + "the attacker also gets into %s." % some(inn, " other")
    elif risk:
        t = lead + "%s %s at risk too." % (some(risk, " other"), "is" if len(risk) == 1 else "are")
    else:
        t = lead + ("it isn't known yet what else falls with it, because its connections weren't checked." if unread(nodes[src]) else "nothing else on your map falls with it.")
    return t + (" They can also run code on this computer." if c["device"] else "")


def steps(src, res):
    n, out = nodes[src], []
    sid, s = n.get("service"), CAT.services.get(n.get("service") or "", {})
    direct = [EL[i] for i in OUTGO.get(src, ())]
    got = {r["id"] for r in res if not r["possible"]}
    log = lambda sv: ((sv.get("watch") or [{}])[0].get("url") or sv.get("security_log")) if sv else None
    def step(do, why, url=None):
        out.append(dict(do=do, why=why, url=url))
    if n["type"] in REAL:
        if n["type"] == "account":
            step("Secure the %s account: new password, passkey or 2FA, sign out all other sessions" % n["name"], "This closes the door to everything below.", log(s))
        for e in sorted(direct, key=lambda e: -LEVELS[e["level"]]):
            if e["kind"] == "grant" and e["level"] != "identity" and nodes[e["to"]]["type"] in REAL:
                tag = "It could " + ("; ".join(e["means"][:3]) if e["means"] else "access it, and the exact permissions were not checked") + "."
                step("Remove %s from %s" % (n["name"], place(e)), tag, grant_url(e))
        mine = [e for e in EL if e["kind"] == "key" and e["to"] == src and nodes[e["from"]]["type"] == "key"]
        if mine:
            step("Replace %s issued by %s" % (plural(len(mine), "key"), n["name"]), "; ".join("%s in %s" % (nodes[e["from"]]["name"], kept(nodes[e["from"]])) for e in mine[:8]) + (" and %d more" % (len(mine) - 8) if len(mine) > 8 else ""), page_url(sid, "token", "key"))
        for e in [e for e in EL if e["kind"] == "ci" and e["to"] == src]:
            step("Update the copy stored in %s" % nodes[e["from"]]["name"], ", ".join(e["labels"][:8]))
    elif n["type"] == "key":
        step("Delete this key%s" % (" in " + s["name"] if s else ""), "A leaked key keeps working until it is deleted at the source.", page_url(sid, "token", "key"))
        step("Create a replacement with fewer permissions and an expiry date", "Then update %s." % kept(n))
    elif n["type"] == "package":
        step("Remove %s or pin a version you trust" % ("the ones you don't use," if n.get("count") else "it"), "It runs with your permissions.")
        if n.get("ci"):
            step("If a bad version already ran, replace every secret stored in those repositories", "It ran inside the build, where the secrets are handed to it.")
        elif not n.get("browser"):
            step("If a bad version already ran, treat every key on this computer as stolen", "Select This computer to see the list.")
    elif n["type"] == "device":
        step("From a different device, sign out all sessions of your sign-in accounts", ", ".join(x["name"] for x in nodes.values() if x["type"] == "account") or "Google, GitHub, Apple and any others you use.")
        step("Replace every key stored on this computer", "Start with cloud, code and payment keys.")
    for r in res:
        if r["possible"] or LEVELS[r["level"]] < 2 or r["level"] == "full" and nodes[r["id"]]["type"] != "account":
            continue
        t = nodes[r["id"]]
        cis = [e for e in EL if e["kind"] == "ci" and e["from"] == r["id"] and e["to"] in got]
        url = log(CAT.services.get(t.get("service") or ""))
        if url and r["id"] != src:
            step("Check the %s security log for anything you don't recognize" % t["name"], "Look from the breach date onward.", url)
        if cis:
            step("Replace the secrets stored in %s" % t["name"], "Someone who can change code there can read them: " + "; ".join(", ".join(e["labels"][:4]) for e in cis[:6]))
    uniq, final = set(), []
    for x in out:
        if x["do"] not in uniq:
            uniq.add(x["do"]); final.append(x)
    return final[:12]


def gaps():
    read = {c["service"] for c in coverage if c["method"] == "page"}
    out, skip = [], set(OVER.get("not_used", []))
    linked = collections.Counter(x for e in edges.values() if e["kind"] in ("login", "grant") for x in (e["from"], e["to"]))
    for s in CAT.services.values():
        if s["id"] in read or s["id"] in skip or not (s["pages"] or s["menu"]):
            continue
        on = [n for n in nodes.values() if n["service"] == s["id"] and n["type"] in REAL]
        if not on and not s["sign_in_provider"]:
            continue
        out.append(dict(service=s["id"], name=s["name"], seen=bool(on), url=s["pages"][0]["url"] if s["pages"] else None, menu=s["menu"], crit=s["criticality"], signin=s["sign_in_provider"], n=linked[s["id"]]))
    out.sort(key=lambda g: (not (g["signin"] and g["seen"]), not g["seen"], not g["signin"], -g["crit"]))
    return out


def watchlist():
    """Security pages (sign-ins, devices, recent changes) for the accounts on the map, and whether each was read."""
    read = {(c["service"], c.get("page")) for c in coverage if c["method"] == "page"}
    out = []
    for s in CAT.services.values():
        if not any(n["service"] == s["id"] and n["type"] in REAL for n in nodes.values()):
            continue
        for w in s["watch"]:
            out.append(dict(service=s["id"], name=s["name"], id=w["id"], what=w["what"], url=w["url"], done=(s["id"], w["id"]) in read))
        if s["watch_menu"] and not s["watch"] and s["sign_in_provider"]:
            out.append(dict(service=s["id"], name=s["name"], id="activity", what=s["watch_menu"], url=None, done=(s["id"], "activity") in read))
    return out


def offered(n):
    """What the public directories say this site offers for a second step, if check_2fa.py was run."""
    sites = (TWO or {}).get("sites", {})
    for d in filter(None, [n.get("domain")] + (CAT.services[n["service"]]["domains"] if n.get("service") in CAT.services else [])):
        if d in sites:
            return sites[d]
    return {}


def signin():
    """How each account is protected. One row per account that has a password of its own, or that signs you in elsewhere."""
    via, rows = {}, []
    for e in EL:
        if e["kind"] == "login":
            via.setdefault(e["to"], nodes[e["from"]]["name"])
    for n in nodes.values():
        if n["type"] not in REAL or not (n.get("password") or n["type"] == "account" or n.get("mfa") is not None or n.get("mfa_note")) or n.get("service") in OVER.get("not_used", []):
            continue
        kinds, info = n.get("mfa_kinds") or [], offered(n)
        rows.append(dict(id=n["id"], name=n["name"], note=n.get("note"), crit=n["crit"], password=n.get("password") or None, also=via.get(n["id"]), minor=bool(n.get("minor")),
                         second="off" if n.get("mfa") is False else (kinds[0] if kinds else "yes") if n.get("mfa") else "covered" if via.get(n["id"]) and not n.get("password") else "unknown", sure=bool(n.get("mfa_sure")), seen=n.get("mfa_seen"), hint=n.get("mfa_note"),
                         last=n.get("seen"), since=n.get("since"), offers=info.get("methods"), passkey=info.get("passkey"), doc=info.get("doc") or next((p["url"] for p in CAT.services.get(n.get("service") or "", {}).get("pages", []) if p.get("id") == "sign-in"), None)))
    rows.sort(key=lambda r: (-r["crit"], r["name"].lower()))
    return rows


def signin_findings(rows):
    some = lambda rs, k=12: [r["name"] for r in rs[:k]] + (["and %d more" % (len(rs) - k)] if len(rs) > k else [])
    need = [r for r in rows if r["second"] == "unknown" and (r["crit"] >= 4 or nodes[r["id"]]["type"] == "account") and r["offers"] != []]
    if need:
        one = len(need) == 1
        find("medium", "Check that %s asks for a second step at sign-in" % need[0]["name"] if one else "Check two-step sign-in on %d important accounts" % len(need),
             "No second sign-in step showed up for %s. That isn't proof it is off, because a trusted device can skip it for months. But %s where a stolen password would hurt most." % ("it" if one else "them", "this is an account" if one else "these are the accounts"),
             "Open the security settings and look for passkeys or two-step verification. Pick a passkey or an authenticator app over text messages.", need[0]["id"], need[0]["doc"], [] if one else some(need), rank=4.6,
             verdict="check", about=[x["id"] for x in need], say="No second sign-in step seen")
    sms = [r for r in rows if r["second"] == "sms"]
    if sms:
        find("low", "Move %s off text-message codes" % (sms[0]["name"] if len(sms) == 1 else "%d accounts" % len(sms)), "A text message can be redirected by someone who takes over your phone number.",
             "Add a passkey or an authenticator app, then remove the phone number as a way to sign in.", sms[0]["id"], sms[0]["doc"], [] if len(sms) == 1 else some(sms), rank=3)
    old = sorted([r for r in rows if r["password"] and r["last"] and (age(r["last"]) or 0) > 730], key=lambda r: (-r["crit"], r["last"]))
    if old:
        find("low", "Close your old %s account" % old[0]["name"] if len(old) == 1 else "Close %d accounts you haven't used in two years" % len(old),
             "Each one still holds your email address, a password and whatever you left there. Forgotten accounts are the ones that turn up in breach lists.",
             "Delete the account on the site itself, then remove its saved password. Start with any that hold a card or your address.", None, None,
             ["%s (last used %s)" % (r["name"], r["last"][:4]) for r in old[:10]] + (["and %d more" % (len(old) - 10)] if len(old) > 10 else []), rank=1.5,
             verdict="stop", about=[x["id"] for x in old], say="Not used in over two years, and your password is still there")


def full_date(d):
    return (d + "-01-01")[:10] if len(d) == 4 else (d + "-01")[:10]


BUCKETS = [("month", "This month", 30), ("quarter", "1 to 3 months ago", 90), ("year", "3 to 12 months ago", 365), ("two", "1 to 2 years ago", 730), ("old", "Over 2 years ago", 10 ** 6), ("none", "No record", None)]


def last_activity():
    """The most recent sign that each service was used, and how we know. Weak signs (a file date, an email) only count when nothing better exists."""
    ev = collections.defaultdict(list)
    for n in nodes.values():
        ev[n["id"]].extend(n.pop("ev", []))
        if n["type"] == "key" and n.get("modified"):
            for i in OUTGO.get(n["id"], ()):
                ev[EL[i]["to"]].append((n["modified"], "its key file last changed", 0))
    for e in EL:
        d, a, b = e.get("last_used"), nodes[e["from"]], nodes[e["to"]]
        if not d:
            continue
        if e["kind"] in ("grant", "mail") and a["type"] in REAL:
            ev[a["id"]].append((d, ("last used with %s" if e["conf"] == "confirmed" else "approved with %s") % b["name"], 2))
        elif e["kind"] == "login":
            ev[b["id"]].append((d, "signed in with %s" % a["name"], 2))
        elif e["kind"] == "key" and a["type"] == "key":
            ev[b["id"]].append((d, "key used", 2))
    for x in activity:
        if x.get("when") and x.get("service") and len(accounts[x["service"]]) < 2:
            ev[node(x["service"])].append((x["when"], "account activity", 1))
    count = collections.Counter()
    for n in nodes.values():
        if n["type"] not in REAL:
            continue
        got = [(full_date(d), how, s) for d, how, s in ev.get(n["id"], []) if d and age(d) is not None and d[:4] >= "2005"]
        strong, weak = [x for x in got if x[2] > 0], [x for x in got if x[2] == 0]
        if strong:
            n["last"], n["last_how"] = max(strong)[:2]
        elif weak:                                         # a file date or an email is a hint, not proof of use
            n["trace"] = "%s in %s" % (max(weak)[1], datetime.date.fromisoformat(max(weak)[0]).strftime("%b %Y"))
        days = age(n["last"]) if strong else None
        n["bucket"] = next(k for k, _l, top in BUCKETS if (top is None) or (days is not None and days <= top))
        count[n["bucket"]] += 1
    return [dict(key=k, label=l, n=count[k]) for k, l, _t in BUCKETS]


def describe():
    """Up to three short facts per service: what it can do, how you get in, what is stored where."""
    out = collections.defaultdict(list)
    def say(nid, text):
        if text not in out[nid] and len(out[nid]) < 4:
            out[nid].append(text)
    keys_here, signs = collections.Counter(), collections.Counter()
    for e in EL:
        a, b = nodes[e["from"]], nodes[e["to"]]
        if e["kind"] == "grant" and a["type"] in REAL and b["type"] in REAL and e["level"] != "identity":
            say(a["id"], "Can %s in %s" % (e["means"][0] if e["means"] else "reach your data", place(e)))
        elif e["kind"] == "mail" and a["type"] in REAL:
            say(a["id"], "Can read your email")
        elif e["kind"] == "login":
            say(b["id"], "You sign in with %s" % a["name"])
            signs[a["id"]] += 1
        elif e["kind"] == "key" and a["type"] == "key" and a.get("where"):
            keys_here[b["id"]] += 1
        elif e["kind"] == "ci":
            say(b["id"], "A key for it is stored in %s" % a["name"])
    for n in nodes.values():
        if n["type"] not in REAL:
            continue
        if signs[n["id"]]:
            out[n["id"]].insert(0, "Signs you in to %s" % plural(signs[n["id"]], "site"))
        if keys_here[n["id"]]:
            say(n["id"], "%s on this computer" % plural(keys_here[n["id"]], "key"))
        if n.get("password"):
            say(n["id"], "Password saved in your browser" if n["password"] == "browser" else "Password in 1Password")
        if n.get("used_by"):
            say(n["id"], "Used by your code: %s" % ", ".join(sorted({os.path.basename(b["project"]) for b in n["used_by"]})[:3]))
        n["facts"] = out[n["id"]][:3]


def verdicts():
    """Keep, check or stop for every service, with the reason. A fix that names a service decides it; otherwise how recently it was used does."""
    stale = [e for e in EL if e["kind"] == "login" and e["conf"] == "confirmed" and e.get("last_used") and (age(e["last_used"]) or 0) > 365 and nodes[e["to"]]["type"] == "service"]
    if stale:
        stale.sort(key=lambda e: e["last_used"])
        one, prov = len(stale) == 1, nodes[stale[0]["from"]]
        find("low", "Remove the %s sign-in for %s" % (prov["name"], nodes[stale[0]["to"]]["name"]) if one else "Remove %d sign-ins you no longer use" % len(stale),
             "You haven't signed in to %s this way for over a year. Each one is another site that falls if your sign-in account is taken over." % ("it" if one else "them"),
             "Remove them on the sign-in account's connections page. You can always sign in again later.", stale[0]["to"], page_url(prov.get("service")),
             [] if one else ["%s (%s, last used %s)" % (nodes[e["to"]]["name"], nodes[e["from"]]["name"], e["last_used"][:4]) for e in stale[:12]] + (["and %d more" % (len(stale) - 12)] if len(stale) > 12 else []),
             rank=2.5, verdict="stop", about=[e["to"] for e in stale], say="Signed in this way over a year ago, never since")
    weight = {"stop": 2, "check": 1}
    for f in findings:
        for nid in f["about"]:
            n = nodes.get(nid)
            if n and n["type"] in REAL and weight[f["verdict"]] > weight.get(n.get("verdict"), 0):
                label = "Remove access" if f["icon"] == "link" and f["verdict"] == "stop" else "Open settings" if f["url"] else None
                url = f["url"] or ("https://" + n["domain"] if n.get("domain") and re.match(r"^[a-z0-9.-]+$", n["domain"]) and f["icon"] == "door" else None)
                if f["icon"] == "door" and closing(n):
                    label, url = "Close account", closing(n)["url"]
                n.update(verdict=f["verdict"], reason=f["say"] or f["title"], fix=f["id"], act=dict(label=label or "Open site to close it", url=url) if url else None)
    count = collections.Counter()
    for n in nodes.values():
        if n["type"] not in REAL:
            continue
        if not n.get("verdict"):
            days = age(n["last"]) if n.get("last") else None
            holds = n.get("password") or any(f.startswith(("Can ", "A key", "1 key", "2 key")) or " keys on" in f for f in n.get("facts", []))
            if n["type"] == "account":
                n.update(verdict="keep", reason="One of the accounts you sign in with")
            elif days is not None and days <= 365:
                n.update(verdict="keep", reason="%s%s %s" % (n["last_how"][0].upper(), n["last_how"][1:], ago(days) if days > 1 else "today"))
            elif days is not None and days > 730 and holds:
                n.update(verdict="stop", reason="Not used since %s, and it still holds access or a key" % n["last"][:4],
                         act=dict(label="Close account", url=closing(n)["url"]) if closing(n) else dict(label="Open site to close it", url="https://" + n["domain"]) if n.get("domain") and re.match(r"^[a-z0-9.-]+$", n["domain"]) else None)
            elif days is not None and days > 365:
                n.update(verdict="check", reason="Not used for %s" % ago(days).replace(" ago", ""))
            elif n.get("used_by"):
                n.update(verdict="keep", reason="Your code uses it")
            elif any(f.startswith("Can ") for f in n.get("facts", [])):
                n.update(verdict="check", reason="It has access, and there is no record of you using it")
            else:
                n.update(verdict="unknown", reason="No record of use%s" % (" in recent browser history" if any(c["method"] == "history" for c in coverage) else ""))
        if n["type"] == "service" and closing(n):
            n["close"] = closing(n)
        count[n["verdict"]] += 1
    return dict(count)


def closing(n):
    """The page for closing this account, from the public directory, if check_close.py was run."""
    c = (CLOSE or {}).get(n.get("domain") or "")
    return dict(url=c["url"], level=c.get("level"), note=c.get("note")) if isinstance(c, dict) and str(c.get("url", "")).startswith("https://") else None


def site_icons():
    """Icons kept earlier by fetch_icons.py, for the sites on this map only. Anything that isn't a small picture is left out."""
    kept = (load("icons.json", {}) or {}).get("icons")
    mine = {n.get("domain") for n in nodes.values() if n["type"] in REAL}
    return {k: v for k, v in (kept if isinstance(kept, dict) else {}).items()
            if k in mine and isinstance(v, str) and len(v) < 45000 and re.match(r"^data:image/(png|x-icon|gif|jpeg|svg\+xml);base64,[A-Za-z0-9+/=]+$", v) and not find_leaks(v)}


def breaches():
    """The saved breach matches, without those for services that are no longer on the map."""
    b, bare = load("breaches.json", None), lambda nid: nid.split(":")[0] if nid.split(":")[0] in CAT.services else nid      # a second account adds ":name" to the id
    here = {bare(k) for k, n in nodes.items() if n.get("type") in ("service", "account")}
    return b and dict(b, hits=[h for h in b.get("hits", []) if bare(str(h.get("node"))) in here])


def facts():
    """One plain sentence per connection, key and add-on, keyed so that two scans can be compared."""
    out = {}
    for e in EL:
        a, b, src = nodes[e["from"]], nodes[e["to"]], (e["sources"] or ["This computer"])[0]
        if e["kind"] == "grant" and a["type"] in REAL and e["level"] != "identity":
            t = "%s can %s in %s" % (a["name"], e["means"][0] if e["means"] else "reach your data", place(e))
        elif e["kind"] == "login":
            t = "%s signs you in to %s" % (a["name"], b["name"])
        elif e["kind"] == "ci":
            t = "A key for %s is stored in %s" % (b["name"], a["name"])
        elif e["kind"] == "runs":
            t = "%s can run code on this computer" % a["name"]
        else:
            continue
        out[t] = dict(text=t, src=src)
    for n in nodes.values():
        for t in held[n["id"]] if n["type"] == "key" and n.get("where") else []:      # one per file, home first; "of" says which are the same secret
            out[t] = dict(text=t, src="This computer", of=n["id"])
        for m in n.get("members") or []:
            t = "%s: %s" % (re.sub(r"s$", "", n.get("kindname") or "Add-on"), m)
            out[t] = dict(text=t, src="This computer")
    for n in nodes.values():
        if n.get("password"):
            t = "Saved login for %s" % n["name"]
            out[t] = dict(text=t, src="Browser saved logins" if n["password"] == "browser" else "1Password login list")
        if n.get("ci"):
            t = "GitHub Action that is not pinned: %s" % n["name"]
            out[t] = dict(text=t, src="This computer")
    for x in activity:                       # so a flagged event is raised once, not on every later check
        if x["check"]:
            t = event_key(x)
            out[t] = dict(text=t, src=x["source"], event=True)
    for b in (breaches() or {}).get("hits", []):
        t = "Breach listed for a service you use: %s (%s)" % (b.get("title"), b.get("date"))
        out[t] = dict(text=t, src="Have I Been Pwned")
    for a in autorun:
        for p in [a["path"]] + a.get("also", []):
            t = "File that runs commands by itself: %s" % p
            out[t] = dict(text=t, src="This computer", of="run:" + a["path"])
    return out


def event_key(x):
    return "Activity: %s%s%s" % (x["what"], " on " + x["when"] if x.get("when") else "", " (%s)" % x["where"] if x.get("where") else "")


PREV = set()


def news(facts, known):
    """The facts that known lacks. Facts that share an "of" are one thing kept in several files: news only when none of them is
    known, and then told once, by the first."""
    groups = collections.defaultdict(list)
    for k, v in facts.items():
        groups[v.get("of") or k].append(k)
    return [facts[ks[0]] for ks in groups.values() if not any(k in known for k in ks)]


def compare(now_facts, draft=False):
    """Save today's facts (not for a draft) and return what changed since the last scan made on an earlier day."""
    hist, today = OUT / "history", TODAY.isoformat()
    old = sorted(p for p in hist.glob("*.json") if p.stem < today) if hist.exists() else []
    base = json.loads(old[-1].read_text(encoding="utf-8")) if old else None
    srcs = sorted({c["source"] for c in coverage} | ({"Have I Been Pwned"} if (OUT / "breaches.json").exists() else set()))
    # A change of scope must not bring excluded names back as "removed" items.
    browser = {k: v for k, v in RUNS.get("scan_history", {}).items() if k != "active"}
    scope = hashlib.sha256(json.dumps([RUNS.get("scan_local"), browser], sort_keys=True).encode()).hexdigest()
    if not draft:
        safe_write(hist / (today + ".json"), json.dumps(dict(date=today, scope=scope, sources=srcs, facts=now_facts), ensure_ascii=False))
        for p in old[:-12]:
            p.unlink()
    if not base or base.get("scope") != scope:
        return dict(since=None, first=True, added=[], removed=[])
    was, known = base.get("facts", {}), set(base.get("sources", []))
    PREV.update(was)
    return dict(since=old[-1].stem, first=False,
                added=[dict(text=v["text"], source=v["src"]) for v in news(now_facts, was) if v["src"] in known and not v.get("event")],       # a source read for the first time is not news
                removed=[v["text"] for v in news(was, now_facts) if v.get("src") in srcs])


def card(a, limit=40):
    n = nodes[a["id"]]
    L = [a["headline"], ""]
    word = {"full": "GETS IN", "admin": "GETS IN", "write": "can change", "read": "can read"}
    for r in [r for r in a["reach"] if nodes[r["id"]]["type"] != "key"][:limit]:
        t = nodes[r["id"]]
        via = " > ".join(nodes[EL[i]["from"]]["name"] for i in r["path"][1:])
        L.append("  %-11s %s%s%s" % ("one step" if r["possible"] else "has access" if r.get("unknown") else word[r["level"]], t["name"], " (via %s)" % via if via else "", ": " + t["data"] if not r["possible"] and t["data"] else ""))
    L += ["", "Do now:"] + ["  %d. %s%s\n     %s" % (i, s["do"], "  " + s["url"] if s["url"] else "", s["why"]) for i, s in enumerate(a["steps"], 1)]
    return "\n".join(L)


def main():
    global EL, OUTGO, RUNS, OVER, TWO, CLOSE
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--breached", metavar="NAME")
    ap.add_argument("--draft", action="store_true", help="do not count this build as a check that later ones are compared with")
    a = ap.parse_args()
    RUNS = load("config.json", {}).get("runs", {})
    OVER = load("overrides.json", {})
    TWO = load("twofactor.json", None)
    CLOSE = (load("closing.json", None) or {}).get("sites")
    ingest()
    for x in OVER.get("ignore", []):
        nodes.pop(x, None)
    for e in edges.values():
        e.pop("_basic", None)
        e["means"] = tidy(e["means"])
    stands = lambda x: isinstance(x, dict) and x.get("at") and not any(c["source"] in (x.get("sources") or []) and c["method"] != "history" and (c.get("at") or "") > x["at"] for c in coverage)
    fixed = {x["id"]: x for x in (load("fixes.json", {}) or {}).get("done", []) if stands(x)}      # a fix made through fix.py counts until its source is read again; then the data speaks for itself
    cut = {i: x for x in fixed.values() for i in x.get("edges") or []}
    for k, e in edges.items():
        e["id"] = "c" + hashlib.sha256("|".join(k).encode()).hexdigest()[:9]
    removed = [dict(id=e["id"], text=("%s no longer signs you in to %s" if e["kind"] == "login" else "%s can no longer reach %s") % (nodes[e["from"]]["name"], place(e)),
                    at=cut[e["id"]]["at"][:10]) for e in edges.values() if e["id"] in cut and e["from"] in nodes and e["to"] in nodes and e["kind"] != "mail"]
    EL = [e for e in edges.values() if e["from"] in nodes and e["to"] in nodes and e["id"] not in cut]
    for e in EL:
        rm = removal(e)
        if rm and rm["url"]:
            e["rm"] = rm
    OUTGO = collections.defaultdict(list)
    for i, e in enumerate(EL):
        OUTGO[e["from"]].append(i)
    busy = collections.Counter(x for e in EL if e["kind"] not in ("reset", "saved") for x in (e["from"], e["to"]))
    for n in nodes.values():                 # small password accounts with no other connection: counted, listed under Details, not drawn one by one
        if n["type"] == "service" and not n["service"] and not n.get("used_by") and not busy[n["id"]] and n["crit"] <= 2:
            n["minor"] = True
    ranking = sorted((analyse(n["id"]) for n in nodes.values() if n["type"] != "inbox" and not n.get("minor")), key=lambda r: (-r["score"], nodes[r["id"]]["name"]))
    if a.breached:
        want = Catalog.norm(a.breached)
        sid = CAT.find(a.breached, a.breached if "." in a.breached else None)
        hits = [r for r in ranking if (sid and nodes[r["id"]]["service"] == sid and nodes[r["id"]]["type"] in REAL)] or [r for r in ranking if want in Catalog.norm(nodes[r["id"]]["name"])]
        if not hits:
            miss = [g["name"] for g in gaps() if g["signin"] and g["seen"]]
            sys.exit("%s is not on your map. That only counts as good news if every page was read. Not read yet: %s" % (a.breached, ", ".join(miss) or "none"))
        return print("\n\n".join(card(h) for h in hits[:3]))
    grants_findings()
    buckets = last_activity()
    describe()
    rows = signin()
    signin_findings(rows)
    split = verdicts()
    keyed = {e["to"] for e in EL if e["kind"] in ("key", "ci")}
    elsewhere = [dict(name=n["name"], by=sorted({os.path.basename(b["project"]) for b in n["used_by"]})[:4]) for n in nodes.values() if n.get("used_by") and n["id"] not in keyed and n["type"] in REAL]
    for f in findings:                       # how much smaller does each fix make the breach?
        if f["cuts"]:
            a_, b_, lim = f["cuts"]
            gone = {i for i in OUTGO[a_] if EL[i]["kind"] in ("grant", "mail") and EL[i]["to"].split("#")[0] == b_ and (EL[i]["kind"] == "mail" or (EL[i].get("limited") or None) == lim)}
            size = lambda: len([n for n in reach(a_, True)[0].items() if nodes[n[0]]["type"] in REAL and n[1] > 0])
            before, keep = size(), OUTGO[a_]
            OUTGO[a_] = [i for i in keep if i not in gone]
            f["before"], f["after"] = before, size()
            OUTGO[a_] = keep
    order = {"high": 0, "medium": 1, "low": 2}
    for f in findings:
        if f["id"] in fixed:
            f["fixed"] = fixed[f["id"]]["at"][:10]
        if f["cuts"]:                        # the connections this fix takes away, so fix.py and the report can name them
            f["edges"] = [e["id"] for e in EL if e["from"] == f["cuts"][0] and e["to"].split("#")[0] == f["cuts"][1] and (e["kind"] == "mail" or e["kind"] == "grant" and (e.get("limited") or None) == f["cuts"][2])]
            f["rm"] = next((e["rm"] for e in EL if e["id"] in f["edges"] and e.get("rm") and e["kind"] == "grant"), None) or next((e["rm"] for e in EL if e["id"] in f["edges"] and e.get("rm")), None)
    findings.sort(key=lambda f: (bool(f.get("fixed")), order[f["severity"]], -f["rank"], f["title"]))
    g, changes = gaps(), compare(facts(), a.draft)
    worry = lambda x: 3 if re.search(r"(?i)worm|new device|unrecogni|password|recovery|two-factor|2-step", "%s %s" % (x.get("what"), x.get("detail"))) else 2 if re.search(r"(?i)key|token|was given access|made public", x.get("what") or "") else 1
    activity.sort(key=lambda x: (x.get("when") or "", worry(x)), reverse=True)
    here = [n for n in nodes.values() if n["type"] == "key" and n.get("where")]
    recent = lambda x: not x.get("when") or (age(x["when"]) is not None and age(x["when"]) <= 90)
    checks = [dict(x, kind="event", new=changes["first"] or event_key(x) not in PREV) for x in activity if x["check"] and recent(x)] + [dict(when=TODAY.isoformat(), what=c["text"], source=c["source"], kind="new", new=True) for c in changes["added"]]
    checks.sort(key=lambda x: not x["new"])
    data = dict(generated=now(), nodes=list(nodes.values()), edges=EL, ranking=ranking, findings=findings, coverage=coverage, gaps=g, dropped=sorted(set(dropped)), breaches=breaches(),
                activity=activity[:200], checks=checks, changes=changes, watch=watchlist(), local=dict(tally), signin=rows, elsewhere=elsewhere, twofactor=bool(TWO), closing=bool(CLOSE), removed=removed,
                stats=dict(services=len([n for n in nodes.values() if n["type"] in REAL]), buckets=buckets, verdicts=split, keys=len(here), places=sum(len(n["places"]) for n in here),
                           apps=len({e["from"] for e in EL if e["kind"] in ("grant", "mail") and e["level"] != "identity" and nodes[e["from"]]["type"] in REAL}),
                           history=any(c["method"] == "history" for c in coverage), fixes=dict(collections.Counter(f["severity"] for f in findings))),
                icons=site_icons())
    ja.apply(data)                           # a Japanese version beside each sentence, for the report's language switch
    safe_write(OUT / "map.json", json.dumps(data, ensure_ascii=False, indent=1))
    blob = json.dumps(data, ensure_ascii=False).replace("&", "\\u0026").replace("<", "\\u003c").replace(">", "\\u003e").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")
    tpl = (SKILL / "assets" / "report.html").read_text(encoding="utf-8")
    p = safe_write(OUT / "report.html", tpl.replace("/*DATA*/null", blob, 1))
    real = [n for n in nodes.values() if n["type"] in REAL]
    st = data["stats"]
    print("Map: %d services and accounts, %d keys on this computer%s, %d connections. Report: %s" % (len(real), st["keys"], " stored in %d places" % st["places"] if st["places"] > st["keys"] else "", len(EL), tilde(p)))
    print("\nWorst first:")
    software = [r for r in ranking if nodes[r["id"]]["type"] == "package" and r["counts"].get("device")]
    for i, r in enumerate([r for r in ranking if nodes[r["id"]]["type"] not in ("package", "key")][:8], 1):
        n = nodes[r["id"]]
        print("%2d. %s%s" % (i, r["headline"], " [%s]" % n["note"] if n.get("note") else ""))
    if software:
        print("\nSoftware that could take over this computer if hijacked: " + ", ".join(nodes[r["id"]]["name"] for r in software[:12]))
    print("\nServices: %d. Keep %d, check %d, stop %d, no record of use %d." % (data["stats"]["services"], split.get("keep", 0), split.get("check", 0), split.get("stop", 0), split.get("unknown", 0)))
    c = collections.Counter(f["severity"] for f in findings)
    print("To fix: %d high, %d medium, %d low" % (c["high"], c["medium"], c["low"]))
    for f in findings[:8]:
        print("  [%s] %s%s" % (f["severity"], f["title"], "  (marked done %s, not confirmed yet)" % f["fixed"] if f.get("fixed") else ""))
    if removed:
        print("Removed by you, to be confirmed when the page is read again: " + "; ".join(x["text"] for x in removed[:8]))
    pw = [x for x in rows if x["password"]]
    if rows:
        c2 = collections.Counter("on" if x["second"] not in ("off", "unknown") else x["second"] for x in rows)
        print("\nAccounts with a password of their own: %d. Second sign-in step: on for %d, off for %d, not seen for %d." % (len(pw), c2["on"], c2["off"], c2["unknown"]))
    if elsewhere:
        print("Used by your code, with no key found here or in your build secrets: " + ", ".join("%s (%s)" % (x["name"], ", ".join(x["by"])) for x in elsewhere[:12]))
    if checks:
        print("\nDid you do this? (%d, %d of them new)" % (len(checks), len([x for x in checks if x["new"]])))
        for x in checks[:10]:
            print("  %s %s  %s%s" % ("new" if x["new"] else "   ", x.get("when") or "          ", x["what"], "  [%s]" % x["where"] if x.get("where") else ""))
    if changes["first"]:
        print("\nFirst check: saved as the baseline. The next run will say what is new.")
    else:
        print("\nSince %s: %d new, %d gone%s" % (changes["since"], len(changes["added"]), len(changes["removed"]), "" if changes["added"] or changes["removed"] else " (nothing changed)"))
    left = [x["name"] for x in g if x["signin"] and x["seen"]]
    if left:
        print("\nNot read yet, so the map is incomplete: " + ", ".join(left))
    todo = [w for w in data["watch"] if not w["done"] and w["url"]]
    if todo:
        print("Security pages not read yet: " + ", ".join("%s %s" % (w["name"], w["what"].lower()) for w in todo[:8]))


if __name__ == "__main__":
    run_cli(main)
