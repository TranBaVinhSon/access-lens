#!/usr/bin/env python3
"""Ask command-line tools you are already signed in to what they can see, and what happened lately. Read-only.

  python3 collect_cli.py               GitHub, Google Cloud, AWS (each only if installed and signed in)
  python3 collect_cli.py --deep        also deploy keys, webhooks and CI secret NAMES for each GitHub repo you own
  python3 collect_cli.py --1password   also the names and websites of your 1Password logins (never passwords)
  python3 collect_cli.py --only github

Every command this script can run is listed in COMMANDS below. None of them changes anything.
"""
import argparse, datetime, hashlib, json, os, re, shutil, subprocess
from common import *

CAT = Catalog()
# {x} and {y} are filled with values returned by earlier commands (a login, a repo, a profile name).
COMMANDS = {
    "gh_status": ["gh", "auth", "status"],
    "gh_user": ["gh", "api", "user", "--jq", "{login,two_factor_authentication}"],
    "gh_keys": ["gh", "api", "user/keys", "--paginate"],
    "gh_pubkeys": ["gh", "api", "users/{x}/keys"],
    "gh_orgs": ["gh", "api", "user/orgs", "--paginate", "--jq", ".[].login"],
    "gh_org_apps": ["gh", "api", "orgs/{x}/installations", "--paginate"],
    "gh_my_apps": ["gh", "api", "user/installations", "--paginate"],
    "gh_repos": ["gh", "api", "user/repos?affiliation=owner&per_page=100&sort=pushed", "--jq", ".[] | select(.archived|not) | .full_name"],
    "gh_new_repos": ["gh", "api", "user/repos?affiliation=owner&sort=created&direction=desc&per_page=30", "--jq", "[.[] | {full_name, private, fork, created_at, description}]"],
    "gh_events": ["gh", "api", "users/{x}/events?per_page=100"],
    "gh_repo_keys": ["gh", "api", "repos/{x}/keys"],
    "gh_repo_hooks": ["gh", "api", "repos/{x}/hooks"],
    "gh_repo_secrets": ["gh", "api", "repos/{x}/actions/secrets?per_page=100"],
    "gc_auth": ["gcloud", "auth", "list", "--format=json"],
    "gc_projects": ["gcloud", "projects", "list", "--format=json", "--limit=50"],
    "aws_profiles": ["aws", "configure", "list-profiles"],
    "aws_id": ["aws", "sts", "get-caller-identity", "--output", "json", "--profile", "{x}"],
    "aws_keys": ["aws", "iam", "list-access-keys", "--output", "json", "--profile", "{x}"],
    "aws_key_used": ["aws", "iam", "get-access-key-last-used", "--access-key-id", "{x}", "--output", "json", "--profile", "{y}"],
    "aws_attached": ["aws", "iam", "list-attached-user-policies", "--user-name", "{x}", "--output", "json", "--profile", "{y}"],
    "aws_inline": ["aws", "iam", "list-user-policies", "--user-name", "{x}", "--output", "json", "--profile", "{y}"],
    "aws_groups": ["aws", "iam", "list-groups-for-user", "--user-name", "{x}", "--output", "json", "--profile", "{y}"],
    "aws_roles": ["aws", "iam", "list-roles", "--output", "json", "--profile", "{x}"],
    "aws_trail": ["aws", "cloudtrail", "lookup-events", "--lookup-attributes", "AttributeKey=EventName,AttributeValue={x}", "--max-results", "20", "--region", "us-east-1", "--output", "json", "--profile", "{y}"],
    "aws_summary": ["aws", "iam", "get-account-summary", "--output", "json", "--profile", "{x}"],
    "aws_login": ["aws", "iam", "get-login-profile", "--user-name", "{x}", "--output", "json", "--profile", "{y}"],
    "aws_mfa": ["aws", "iam", "list-mfa-devices", "--user-name", "{x}", "--output", "json", "--profile", "{y}"],
    "npm_profile": ["npm", "profile", "get", "--json"],
    "op_items": ["op", "item", "list", "--categories", "Login", "--format", "json"],
}
RECENT = 60          # days: how far back "new" goes
WORM = re.compile(r"(?i)shai[-_ ]?hulud|sha1[-_ ]?hulud|s1ngularity|the second coming")     # names used by credential-stealing worms for the repos they create
AWS_WATCH = {"CreateAccessKey": "new access key created", "CreateUser": "new user created", "CreateLoginProfile": "console password set for a user", "AttachUserPolicy": "permissions added to a user",
             "PutUserPolicy": "permissions added to a user", "DeactivateMFADevice": "two-factor device turned off", "ConsoleLogin": "console sign-in"}
TODAY = datetime.date.today()
# Keep the tools themselves quiet: no update checks, prompts, pagers, usage reports or log files of their own.
QUIET = dict(os.environ, NPM_CONFIG_UPDATE_NOTIFIER="false", NPM_CONFIG_FUND="false", GH_NO_UPDATE_NOTIFIER="1", GH_PROMPT_DISABLED="1", GH_PAGER="", AWS_PAGER="", CLOUDSDK_CORE_DISABLE_FILE_LOGGING="1", CLOUDSDK_CORE_DISABLE_PROMPTS="1", CLOUDSDK_CORE_DISABLE_USAGE_REPORTING="1")


def run(name, x=None, y=None, timeout=60):
    for v in (x, y):                       # values that came from an API never get to act as options
        if v is not None and (not v or v.startswith("-") or re.search(r"[\s\x00]", v)):
            return None
    argv = [c.replace("{x}", x or "").replace("{y}", y or "") for c in COMMANDS[name]]
    try:
        r = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout, env=QUIET)
    except (OSError, subprocess.TimeoutExpired):
        return None
    out = r.stdout.decode("utf-8", "replace")
    if name == "gh_status":
        return out + r.stderr.decode("utf-8", "replace")
    return out if r.returncode == 0 else None


def js(name, x=None, y=None):
    """Parsed output. Paged output (several JSON values in a row) is merged into one."""
    out = run(name, x, y)
    if out is None:
        return None
    dec, pos, vals = json.JSONDecoder(), 0, []
    out = out.strip()
    try:
        while pos < len(out):
            v, pos = dec.raw_decode(out, pos)
            vals.append(v)
            while pos < len(out) and out[pos] in " \r\n\t":
                pos += 1
    except ValueError:
        return None
    if len(vals) == 1:
        return vals[0]
    if vals and all(isinstance(v, list) for v in vals):
        return [i for v in vals for i in v]
    if vals and all(isinstance(v, dict) for v in vals):
        merged = dict(vals[0])
        for v in vals[1:]:
            for k, w in v.items():
                if isinstance(w, list) and isinstance(merged.get(k), list):
                    merged[k] = merged[k] + w
        return merged
    return None


def days_ago(d):
    try:
        return (TODAY - datetime.date.fromisoformat(str(d)[:10])).days
    except ValueError:
        return None


def event(when, what, check=False, where=None, detail=None):
    return dict(kind="event", when=str(when)[:10], what=str(what)[:160], where=where, detail=detail, check=bool(check))


def app_item(i, login):
    owner = (i.get("account") or {}).get("login") or ""
    page = i.get("html_url") if re.match(r"^https://github\.com/(settings|organizations/[\w.-]+/settings)/installations/\d+$", str(i.get("html_url") or "")) else None      # this app's own page, where it is removed
    return dict(kind="connected_app", manage_url=page, app=str(i.get("app_slug") or "app").replace("-", " ").title(), signs_in=False, owner=owner,
                organization=owner if owner and owner.lower() != (login or "").lower() else None,
                scopes=["%s: %s" % kv for kv in sorted((i.get("permissions") or {}).items())], granted_at=(i.get("created_at") or "")[:10], all_repos=i.get("repository_selection") == "all")


def github(deep):
    st = run("gh_status") or ""
    if "Logged in" not in st:
        return print("GitHub: gh is not signed in, skipped")
    me = js("gh_user") or {}
    login = me.get("login")
    m = re.search(r"Token scopes:\s*(.+)", st)
    scopes = re.findall(r"[\w:]+", m.group(1)) if m else []
    items, notes, seen = [], [], set()
    items.append(dict(kind="connected_app", app="GitHub CLI", scopes=scopes, signs_in=False, on_device=True))
    if me.get("two_factor_authentication") is not None:
        items.append(dict(kind="account", mfa=bool(me["two_factor_authentication"])))
    keys = js("gh_keys")
    if keys is None and login:                         # the dated list needs an extra permission; the public list does not
        keys = js("gh_pubkeys", login) or []
    for n, k in enumerate(keys or [], 1):
        body = (k.get("key") or "").split()
        items.append(dict(kind="ssh_key", name=(k.get("title") or "key %d" % n)[:80], public_key_id=hashlib.sha256(body[1].encode()).hexdigest()[:16] if len(body) > 1 else None,
                          granted_at=(k.get("created_at") or "")[:10] or None, last_used=(k.get("last_used") or "")[:10] or None, read_only=k.get("read_only")))
        if k.get("created_at") and (days_ago(k["created_at"]) or 999) <= RECENT:
            items.append(event(k["created_at"], "New SSH key '%s' added to your GitHub account" % (k.get("title") or "key")[:60], True))
    mine = js("gh_my_apps")
    for i in (mine or {}).get("installations", []) if isinstance(mine, dict) else []:
        it = app_item(i, login)
        seen.add((it["app"], it["owner"].lower()))
        items.append(it)
    if not any(o == login.lower() for _a, o in seen):       # GitHub only answers this for the calling app's own installs, so an empty answer proves nothing
        notes.append("Apps installed on your personal account can't be listed from the command line: read the page 'github installed-apps'")
    for org in (run("gh_orgs") or "").split()[:30]:
        inst = js("gh_org_apps", org)
        if inst is None:
            if not any(o == org.lower() for _a, o in seen):
                notes.append("Could not list apps in organization %s (needs owner access)" % org)
            continue
        for i in inst.get("installations", []) if isinstance(inst, dict) else []:
            i.setdefault("account", {"login": org})
            it = app_item(i, login)
            if (it["app"], it["owner"].lower()) not in seen:
                seen.add((it["app"], it["owner"].lower()))
                items.append(it)
    for it in [i for i in items if i["kind"] == "connected_app" and i.get("granted_at") and (days_ago(i["granted_at"]) or 999) <= RECENT]:
        items.append(event(it["granted_at"], "%s was installed on %s" % (it["app"], it["owner"]), True))
    # recent activity
    for r in js("gh_new_repos") or []:
        age = days_ago(r.get("created_at") or "")
        bad = WORM.search("%s %s" % (r.get("full_name"), r.get("description") or ""))
        if bad or (age is not None and age <= RECENT and not r.get("fork")):
            items.append(event(r["created_at"], "New %s repository %s" % ("private" if r.get("private") else "public", r["full_name"]), bool(bad),
                               detail="Its name or description matches a known credential-stealing worm" if bad else None))
    for ev in (js("gh_events", login) or []) if login else []:
        t, pl, repo = ev.get("type"), ev.get("payload") or {}, (ev.get("repo") or {}).get("name", "")
        if t == "PublicEvent":
            items.append(event(ev.get("created_at"), "Repository %s was made public" % repo, True))
        elif t == "MemberEvent" and pl.get("action") == "added":
            items.append(event(ev.get("created_at"), "%s was given access to %s" % ((pl.get("member") or {}).get("login", "Someone"), repo), True))
    if deep:
        repos = (run("gh_repos") or "").split()[:100]
        for r in repos:
            for k in js("gh_repo_keys", r) or []:
                items.append(dict(kind="deploy_key", name=(k.get("title") or "deploy key")[:80], repo=r, level="read" if k.get("read_only") else "write", granted_at=(k.get("created_at") or "")[:10], last_used=(k.get("last_used") or "")[:10] or None))
                if (days_ago(k.get("created_at") or "") or 999) <= RECENT:
                    items.append(event(k["created_at"], "New deploy key '%s' on %s" % ((k.get("title") or "key")[:60], r), True))
            for h in js("gh_repo_hooks", r) or []:
                host = host_of((h.get("config") or {}).get("url") or "")
                if host:
                    items.append(dict(kind="webhook", app_domain=site(host) or host, repo=r, last_used=(h.get("updated_at") or "")[:10], insecure=str((h.get("config") or {}).get("insecure_ssl")) == "1" or None))
                    if (days_ago(h.get("created_at") or "") or 999) <= RECENT:
                        items.append(event(h["created_at"], "New webhook on %s sends events to %s" % (r, site(host) or host), True))
            sec = js("gh_repo_secrets", r)
            for s in (sec or {}).get("secrets", []) if isinstance(sec, dict) else []:
                items.append(dict(kind="ci_secret", name=s["name"], repo=r, service=CAT.from_env_name(s["name"]), modified=(s.get("updated_at") or "")[:10]))
        notes.append("Checked %d repositories you own (most recent 100 at most)" % len(repos))
    save_observation("cli-github", dict(source="GitHub CLI", service="github", account=login, method="cli", complete=False, notes=notes, items=items))
    ev = [i for i in items if i["kind"] == "event"]
    print("GitHub (%s): %d items, %d recent events, %d to check. Sign-in history and OAuth apps are only on the settings pages." % (login, len(items) - len(ev), len(ev), len([e for e in ev if e["check"]])))


def gcloud():
    if not (HOME / ".config" / "gcloud").is_dir() and not os.environ.get("CLOUDSDK_CONFIG"):
        return print("Google Cloud: gcloud has never been signed in here, skipped")      # asking it would make it create its settings folder
    acc = js("gc_auth") or []
    if not acc:
        return print("Google Cloud: gcloud is not signed in, skipped")
    items = [dict(kind="connected_to", app="Google Cloud", level="admin", detail="%s project(s)" % len(js("gc_projects") or []))]
    for a in acc:
        save_observation("cli-gcloud-" + a.get("account", "x"), dict(source="gcloud", service="google", account=a.get("account"), method="cli", complete=False, items=items))
    print("Google Cloud: %d account(s)" % len(acc))


def aws():
    profs = (run("aws_profiles") or "").split()
    seen = set()
    for p in profs[:20]:
        me = js("aws_id", p)
        if not me or me["Account"] in seen:
            continue
        seen.add(me["Account"])
        items, notes, own = [], [], me["Account"]
        user = (re.search(r":user/(?:.*/)?([^/]+)$", me.get("Arn", "")) or [None, None])[1]
        for k in (js("aws_keys", p) or {}).get("AccessKeyMetadata", []):
            kid = k.get("AccessKeyId") or ""
            remember(kid)
            used = ((js("aws_key_used", kid, p) or {}).get("AccessKeyLastUsed") or {}) if kid else {}
            items.append(dict(kind="access_key", user=k.get("UserName"), profile=p, granted_at=str(k.get("CreateDate"))[:10], active=k.get("Status") == "Active",
                              last_used=str(used["LastUsedDate"])[:10] if used.get("LastUsedDate") else None, last_service=used.get("ServiceName") if used.get("LastUsedDate") else None,
                              never_used=bool(used) and not used.get("LastUsedDate")))
        summary = (js("aws_summary", p) or {}).get("SummaryMap") or {}
        if "AccountMFAEnabled" in summary:
            items.append(dict(kind="account", who="the root user", mfa=bool(summary["AccountMFAEnabled"])))
        if user and js("aws_login", user, p) is not None:              # only people who sign in to the console have a password to protect
            mfa = js("aws_mfa", user, p)
            if mfa is not None:
                items.append(dict(kind="account", who="user " + user, mfa=bool(mfa.get("MFADevices"))))
        if user:
            pol = [x.get("PolicyName") for x in (js("aws_attached", user, p) or {}).get("AttachedPolicies", [])] + list((js("aws_inline", user, p) or {}).get("PolicyNames", []))
            grp = [x.get("GroupName") for x in (js("aws_groups", user, p) or {}).get("Groups", [])]
            if pol or grp:
                items.append(dict(kind="identity_access", user=user, profile=p, policies=[str(x)[:80] for x in pol][:20], groups=[str(x)[:80] for x in grp][:20],
                                  admin=any(re.search(r"(?i)AdministratorAccess|IAMFullAccess|PowerUserAccess", str(x)) for x in pol + grp)))
            else:
                notes.append("Could not read which permissions %s has" % user)
        for r in (js("aws_roles", p) or {}).get("Roles", []):
            for stm in (r.get("AssumeRolePolicyDocument") or {}).get("Statement", []):
                pr = (stm.get("Principal") or {})
                vals = pr.get("AWS", []) if isinstance(pr, dict) else [pr]
                for v in [vals] if isinstance(vals, str) else vals:
                    acct = (re.search(r"\d{12}", v) or [None])[0]
                    if v == "*" or (acct and acct != own):
                        guess = CAT.find(re.split(r"[-_]", r["RoleName"])[0])
                        items.append(dict(kind="connected_app", app=CAT.services[guess]["name"] if guess else "Outside AWS account (role %s)" % r["RoleName"], signs_in=False, level="read",
                                          unknown_scope=True, detail="IAM role %s" % r["RoleName"], granted_at=str(r.get("CreateDate"))[:10], no_external_id="sts:ExternalId" not in json.dumps(stm.get("Condition") or {})))
        trail = 0
        for name, plain in AWS_WATCH.items():
            got = js("aws_trail", name, p)
            if got is None:
                continue
            trail += 1
            for e in got.get("Events", [])[:10]:
                try:
                    raw = json.loads(e.get("CloudTrailEvent") or "{}")
                except ValueError:
                    raw = {}
                who = e.get("Username") or (raw.get("userIdentity") or {}).get("type") or "someone"
                failed = bool(raw.get("errorCode") or raw.get("errorMessage")) or "Failure" in json.dumps(raw.get("responseElements") or {})
                root = (raw.get("userIdentity") or {}).get("type") == "Root"
                check = name != "ConsoleLogin" or failed or root
                items.append(event(e.get("EventTime"), "AWS: %s%s, by %s" % (plain, " (failed)" if failed else "", str(who)[:60]), check, where=str(raw.get("sourceIPAddress") or "")[:45] or None))
        notes.append("Read the last 90 days of sensitive account events" if trail else "Could not read the account's event history (CloudTrail), so recent activity is unknown")
        save_observation("cli-aws-" + own[-4:], dict(source="AWS CLI", service="aws", account="account ending " + own[-4:], method="cli", complete=False, notes=notes, items=items))
    print("AWS: %d account(s)" % len(seen))


def npm():
    me = js("npm_profile")
    if not isinstance(me, dict) or not me.get("name"):
        return print("npm: not signed in, skipped")
    tfa = me.get("tfa")
    save_observation("cli-npm", dict(source="npm CLI", service="npm", account=str(me["name"])[:60], method="cli", complete=False,
                                     items=[dict(kind="account", mfa=isinstance(tfa, dict) and not tfa.get("pending"), detail="publishing packages" if isinstance(tfa, dict) and tfa.get("mode") == "auth-and-writes" else None)]))
    print("npm (%s): two-factor is %s" % (str(me["name"])[:60], "on" if isinstance(tfa, dict) and not tfa.get("pending") else "off"))


def onepassword():
    data = js("op_items")
    if data is None:
        return print("1Password: op is not signed in or the request was declined, skipped")
    items = []
    for it in data:
        url = next((u.get("href") for u in it.get("urls") or [] if u.get("href")), None)
        dom = site(host_of(url if "//" in (url or "") else "https://" + url) or "") if url else None
        email = it.get("additional_information") or ""
        items.append(dict(kind="service", app=(it.get("title") or dom or "")[:80], app_domain=dom, email=email if re.match(r"^\S+@\S+\.\S+$", email) else None, password=True, vault=True))
    save_observation("cli-1password", dict(source="1Password login list", service="1password", method="cli", complete=True, items=items))
    print("1Password: %d logins (names, sites and email only)" % len(items))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--deep", action="store_true")
    ap.add_argument("--1password", dest="op", action="store_true")
    ap.add_argument("--only", choices=["github", "gcloud", "aws", "npm", "1password"])
    a = ap.parse_args()
    for key, exe, fn in (("github", "gh", lambda: github(a.deep)), ("gcloud", "gcloud", gcloud), ("aws", "aws", aws), ("npm", "npm", npm), ("1password", "op", onepassword)):
        if (a.only and a.only != key) or (key == "1password" and not a.op and a.only != key):
            continue
        fn() if shutil.which(exe) else print("%s: %s is not installed, skipped" % (key, exe))
    if not a.only:
        remember_run("collect_cli", dict(deep=bool(a.deep), op=bool(a.op)))


if __name__ == "__main__":
    main()
