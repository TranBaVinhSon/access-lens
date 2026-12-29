#!/usr/bin/env python3
"""Take away one thing the map found: a connection between two services, an unused key, a file others can read.

This is the only script in the skill that changes anything outside ~/.access-lens, so it is built to be slow on purpose:
it acts on one named fix at a time, shows the plan first, and changes nothing without --yes, which is passed only after
the user has said yes to exactly that plan. What to change is read from map.json; no text from a web page, a file or the
report can add a command to it. It never deletes an account, never types a password, and prefers a change that can be undone.

  python3 fix.py list                everything that can be removed, with its id and how
  python3 fix.py plan ID             what would happen, what could break, how to undo it. Changes nothing.
  python3 fix.py run ID --yes        make the change, for the few fixes this script can make by itself
  python3 fix.py done ID             record a removal the user confirmed on the provider's own page
  python3 fix.py undo ID             put back what run changed, where that is possible

ID is the id shown in the report (or by list). A word from the title works too if it matches exactly one fix.

What run can do by itself:  make a file private (chmod 600) · turn off an AWS access key (not delete; undo turns it on again)
                            · delete a GitHub deploy key · delete an SSH key from your GitHub account
Everything else (an app's access to Google or GitHub, a sign-in, closing an account) has no command: the provider only
offers a button on its own page. plan gives the exact page and what to look for there.
"""
import argparse, json, os, re, stat, subprocess, sys
from common import *

READS = {"aws_keys": ["aws", "iam", "list-access-keys", "--user-name", "{user}", "--output", "json"],
         "gh_deploy_keys": ["gh", "api", "repos/{repo}/keys", "--paginate"],
         "gh_ssh_keys": ["gh", "api", "user/keys", "--paginate"]}
WRITES = {"aws_key_off": ["aws", "iam", "update-access-key", "--user-name", "{user}", "--access-key-id", "{key}", "--status", "Inactive"],
          "aws_key_on": ["aws", "iam", "update-access-key", "--user-name", "{user}", "--access-key-id", "{key}", "--status", "Active"],
          "gh_deploy_key": ["gh", "api", "-X", "DELETE", "repos/{repo}/keys/{key}"],
          "gh_ssh_key": ["gh", "api", "-X", "DELETE", "user/keys/{key}"]}
SHAPE = {"user": r"^[\w+=,.@-]{1,64}$", "repo": r"^[\w.-]{1,100}/[\w.-]{1,100}$", "key": r"^[A-Za-z0-9]{1,40}$", "profile": r"^[\w.@:+-]{1,64}$"}
QUIET = dict(os.environ, GH_NO_UPDATE_NOTIFIER="1", GH_PROMPT_DISABLED="1", GH_PAGER="", AWS_PAGER="")
LOG = OUT / "fixes.json"
INSIDE = os.path.join(os.path.realpath(HOME), "")         # the home folder can itself sit behind a link, as temporary folders do on macOS


def call(table, name, **args):
    """Run one of the fixed commands above. Every argument must have the plain shape expected of it; nothing goes through a shell."""
    args = {k: v for k, v in args.items() if v is not None}
    for k, v in args.items():
        if not re.match(SHAPE[k], str(v)) or str(v).startswith("-"):           # a name can never pass as an option
            sys.exit("Refused: %s has an unexpected shape." % k)
    argv = [a.format(**args) for a in table[name]] + (["--profile", args["profile"]] if args.get("profile") and table[name][0] == "aws" else [])
    try:
        r = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60, universal_newlines=True, env=QUIET)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, "%s could not be run (%s)" % (argv[0], type(e).__name__)
    return (r.stdout, None) if r.returncode == 0 else (None, "%s exited with status %d" % (argv[0], r.returncode))


def listed(name, **args):
    out, err = call(READS, name, **args)
    if err:
        return None, err
    try:
        return json.loads(out or "[]"), None
    except ValueError:
        return None, "the answer could not be read"


def load_map():
    p = OUT / "map.json"
    if not p.exists():
        sys.exit("Run build_map.py first")
    return json.loads(p.read_text(encoding="utf-8"))


def load_log():
    try:
        d = json.loads(LOG.read_text(encoding="utf-8")) if LOG.exists() else {}
    except ValueError:
        d = {}
    return d if isinstance(d.get("done"), list) else {"done": []}


def pick(m, word):
    """The one fix or connection the word names: an id, or a word that only one title contains."""
    N = {n["id"]: n for n in m["nodes"]}
    items = [("fix", f, f["title"]) for f in m["findings"]] + [("link", e, "%s -> %s" % (N[e["from"]]["name"], N[e["to"].split("#")[0]]["name"])) for e in m["edges"] if e.get("rm")]
    hit = [x for x in items if x[1]["id"] == word] or [x for x in items if word.lower() in x[2].lower()]
    if len(hit) != 1:
        print("%s. Use an id from this list:" % ("Nothing matches %r" % word if not hit else "%d things match %r" % (len(hit), word)))
        show(m, [x for x in (hit or items)][:40])
        sys.exit(2)
    return hit[0], N


def how(kind, x):
    act = x.get("act") if kind == "fix" else None
    return "this script" if act and act.get("do") in ("chmod", "aws_key_off", "gh_deploy_key", "gh_ssh_key") else "provider's page" if (x.get("rm") or {}).get("url") or x.get("url") else "by hand"


def show(m, items):
    for kind, x, title in items:
        print("  %-11s %-18s %s%s" % (x["id"], "[%s]" % how(kind, x), title, "  (marked done %s)" % x["fixed"] if x.get("fixed") else ""))


def sources_of(m, kind, x):
    es = [e for e in m["edges"] if e["id"] in (x.get("edges") or [])] if kind == "fix" else [x]
    if kind == "fix" and not es:
        es = [e for e in m["edges"] if x.get("node") in (e["from"], e["to"])]
    return sorted({s for e in es for s in e.get("sources") or []}) or sorted({c["source"] for c in m["coverage"]})


def describe(kind, x, N):
    """The plan in plain lines: what goes away, where, what to press, what could break, how to undo."""
    act, rm, L = (x.get("act") if kind == "fix" else None), x.get("rm"), []
    title = x["title"] if kind == "fix" else "Remove %s from %s" % (N[x["from"]]["name"], N[x["to"].split("#")[0]]["name"]) if x["kind"] != "login" else "Remove the %s sign-in for %s" % (N[x["from"]]["name"], N[x["to"]]["name"])
    L.append("Fix:    %s  [%s]" % (title, x["id"]))
    if kind == "fix" and x.get("why"):
        L.append("Why:    %s" % x["why"])
    if kind == "link" and x.get("means"):
        L.append("It can: %s" % "; ".join(x["means"][:4]))
    do = (act or {}).get("do")
    if do == "chmod":
        L += ["Does:   makes %s readable by you only (chmod 600). Nothing else changes." % act["path"], "Undo:   fix.py undo %s puts the old permissions back." % x["id"]]
    elif do == "aws_key_off":
        L += ["Does:   turns OFF the AWS access key of %s that was created on %s. It is not deleted." % (act["user"], act["created"]),
              "Breaks: anything still using that key stops working until it is given another key.", "Undo:   fix.py undo %s turns it on again. Delete it on the AWS page once a week has passed quietly." % x["id"]]
    elif do == "gh_deploy_key":
        L += ["Does:   deletes the deploy key '%s' from %s on GitHub." % (act["name"], act["repo"]), "Breaks: a server or build that pulls or pushes with that key.", "Undo:   none. A new key can be added in the repository's settings."]
    elif do == "gh_ssh_key":
        L += ["Does:   deletes the SSH key '%s' from your GitHub account." % act["name"], "Breaks: the machine that holds that key can no longer push or pull.", "Undo:   none. The same public key can be added again."]
    if do:
        L.append("Next:   ask the user. After a clear yes to this plan:  python3 fix.py run %s --yes" % x["id"])
        return L
    page = (rm or {}).get("url") or x.get("url")
    if not page:
        L += ["How:    no page or command is known for this one. Walk the user through it: %s" % (x.get("fix") or "see the report"), "After:  python3 fix.py done %s" % x["id"]]
        return L
    if kind == "fix" and x.get("careful"):
        L.append("Care:   something may still use the old key. Ask the user what uses it before anything is replaced; replacing is theirs to do.")
    L.append("Where:  %s%s" % (page, "   (this app's own page)" if (rm or {}).get("exact") else "   (find it in the list on that page)" if rm else ""))
    if rm:
        L.append("Press:  %s, then confirm. The wording on the page can differ." % ('a control like "%s"' % rm["press"] if rm.get("press") else "Remove, Revoke or Disconnect next to %s" % rm["what"]))
        L.append("Breaks: %s stops working with %s until it is connected again. Nothing is deleted at %s itself." % (rm["what"], rm["at"], rm["what"]))
        L.append("Undo:   connect it again from %s." % rm["what"])
    elif x.get("fix"):
        L.append("How:    %s" % x["fix"])
    L.append("No command exists for this: the provider only offers it on its own page, signed in as the user.")
    L.append("Next:   guide the user through their own browser. Only after they confirm the item is gone,")
    L.append("        then:  python3 fix.py done %s" % x["id"])
    return L


def record(m, kind, x, title, how_, undo=None):
    log = load_log()
    log["done"] = [d for d in log["done"] if d.get("id") != x["id"]]
    edges = (x.get("edges") or []) if kind == "fix" else [e["id"] for e in m["edges"] if e["id"] == x["id"] or (x["kind"] == "grant" and e["kind"] == "mail" and e["from"] == x["from"] and e["to"].split("#")[0] == x["to"])]
    log["done"].append(dict(id=x["id"], title=title, at=now(), how=how_, edges=edges, sources=sources_of(m, kind, x), undo=undo))
    safe_write(LOG, json.dumps(log, ensure_ascii=False, indent=1))


def run(m, kind, x):
    act = x.get("act") if kind == "fix" else None
    do = (act or {}).get("do")
    if do == "chmod":
        path = os.path.expanduser(act["path"])
        real = os.path.realpath(path)
        if not os.path.isabs(path) or os.path.islink(path) or not os.path.isfile(real) or not real.startswith(INSIDE):
            sys.exit("Refused: %s is not a plain file in your home folder." % act["path"])
        old = stat.S_IMODE(os.stat(real).st_mode)
        os.chmod(real, 0o600)
        if stat.S_IMODE(os.stat(real).st_mode) != 0o600:
            sys.exit("It did not take effect. Nothing was recorded.")
        record(m, kind, x, x["title"], "command", dict(do="chmod", path=act["path"], mode=old))
        return print("Done: %s is now readable by you only. Checked." % act["path"])
    if do == "aws_key_off":
        prof = act.get("profile")
        keys, err = listed("aws_keys", user=act["user"], profile=prof)
        if err:
            sys.exit("Could not list the keys (%s). Nothing was changed. Use the page instead: python3 fix.py plan %s" % (err, x["id"]))
        hit = [k for k in (keys or {}).get("AccessKeyMetadata", []) if str(k.get("CreateDate", ""))[:10] == act["created"] and k.get("Status") == "Active"]
        if len(hit) != 1:
            sys.exit("Expected one active key created on %s, found %d. Nothing was changed." % (act["created"], len(hit)))
        remember(hit[0]["AccessKeyId"])                       # the key's id is used once here and never printed or saved
        _o, err = call(WRITES, "aws_key_off", user=act["user"], key=hit[0]["AccessKeyId"], profile=prof)
        if err:
            sys.exit("AWS refused (%s). Nothing was changed." % err.replace(hit[0]["AccessKeyId"], "the key"))
        after, _e = listed("aws_keys", user=act["user"], profile=prof)
        ok = None if after is None else any(k.get("AccessKeyId") == hit[0]["AccessKeyId"] and k.get("Status") == "Inactive" for k in after.get("AccessKeyMetadata", []))
        record(m, kind, x, x["title"], "command", dict(do="aws_key_on", user=act["user"], created=act["created"], profile=prof))
        return print("Done: the key created on %s is turned off%s. Undo with: python3 fix.py undo %s" % (act["created"], ", and AWS confirms it" if ok else " (could not re-check)" if ok is None else ", but AWS still shows it as active: look at the page", x["id"]))
    if do in ("gh_deploy_key", "gh_ssh_key"):
        args = dict(repo=act["repo"]) if do == "gh_deploy_key" else {}
        keys, err = listed("gh_deploy_keys" if do == "gh_deploy_key" else "gh_ssh_keys", **args)
        if err:
            sys.exit("Could not list the keys (%s). Nothing was changed. Use the page instead: python3 fix.py plan %s" % (err, x["id"]))
        hit = [k for k in keys or [] if (k.get("title") or "")[:80] == act["name"]]
        if len(hit) != 1:
            sys.exit("Expected one key named '%s', found %d. Nothing was changed." % (act["name"], len(hit)))
        _o, err = call(WRITES, do, key=str(hit[0]["id"]), **args)
        if err:
            sys.exit("GitHub refused (%s). Nothing was changed. Delete it on the page instead: %s" % (err, x.get("url") or "https://github.com/settings/keys"))
        after, _e = listed("gh_deploy_keys" if do == "gh_deploy_key" else "gh_ssh_keys", **args)
        gone = None if after is None else not any(k.get("id") == hit[0]["id"] for k in after)
        record(m, kind, x, x["title"], "command")
        return print("Done: the key '%s' is deleted%s." % (act["name"], ", and GitHub confirms it" if gone else " (could not re-check)" if gone is None else ", but GitHub still lists it: look at the page"))
    sys.exit("This one has no command. See: python3 fix.py plan %s" % x["id"])


def undo(word):
    log = load_log()
    hit = [d for d in log["done"] if d.get("id") == word]
    if not hit:
        sys.exit("Nothing recorded under %r." % word)
    u = hit[0].get("undo") or {}
    if u.get("do") == "chmod":
        real = os.path.realpath(os.path.expanduser(u["path"]))
        if not os.path.isfile(real) or not real.startswith(INSIDE) or not isinstance(u.get("mode"), int):
            sys.exit("Refused: the file is not where it was.")
        os.chmod(real, u["mode"] & 0o777)
        print("Put back: %s has its old permissions again." % u["path"])
    elif u.get("do") == "aws_key_on":
        keys, err = listed("aws_keys", user=u["user"], profile=u.get("profile"))
        hit2 = [k for k in (keys or {}).get("AccessKeyMetadata", []) if str(k.get("CreateDate", ""))[:10] == u["created"] and k.get("Status") == "Inactive"] if not err else []
        if len(hit2) != 1:
            sys.exit("Could not find the one key that was turned off (%s). Nothing was changed." % (err or "found %d" % len(hit2)))
        remember(hit2[0]["AccessKeyId"])
        _o, err = call(WRITES, "aws_key_on", user=u["user"], key=hit2[0]["AccessKeyId"], profile=u.get("profile"))
        if err:
            sys.exit("AWS refused. Nothing was changed.")
        print("Put back: the key created on %s is on again." % u["created"])
    elif hit[0].get("how") == "page":
        print("Forgotten: it is no longer marked as removed. Nothing was changed at the provider; connect it again there if you want it back.")
    else:
        sys.exit("This change can't be put back by a command.")
    log["done"] = [d for d in log["done"] if d.get("id") != word]
    safe_write(LOG, json.dumps(log, ensure_ascii=False, indent=1))
    print("Run build_map.py again to update the report.")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", choices=["list", "plan", "run", "done", "undo"])
    ap.add_argument("id", nargs="?")
    ap.add_argument("--yes", action="store_true", help="the user has said yes to the plan for this id")
    a = ap.parse_args()
    if a.what == "undo":
        return undo(a.id or "")
    m = load_map()
    if a.what == "list":
        N = {n["id"]: n for n in m["nodes"]}
        print("Fixes:")
        show(m, [("fix", f, f["title"]) for f in m["findings"]])
        links = [("link", e, "%s -> %s%s" % (N[e["from"]]["name"], N[e["to"].split("#")[0]]["name"], " (sign-in)" if e["kind"] == "login" else "")) for e in m["edges"] if e.get("rm") and e["kind"] != "mail" and e["level"] != "identity" or e.get("rm") and e["kind"] == "login"]
        print("\nConnections that can be removed (%d):" % len(links))
        show(m, links[:200])
        return
    if not a.id:
        sys.exit("Which one? Give an id from: python3 fix.py list")
    (kind, x, title), N = pick(m, a.id)
    if a.what == "plan":
        return print("\n".join(describe(kind, x, N)))
    if a.what == "run":
        if not a.yes:
            print("\n".join(describe(kind, x, N)))
            sys.exit("\nNothing was changed. Show the user this plan; pass --yes only after they agree to it.")
        if find_leaks("\n".join(describe(kind, x, N)), free_text=True):          # its result could not be shown afterwards
            sys.exit("Refused: the name of this item looks like a secret. Nothing was changed. The user can do this on the provider's own page.")
        return run(m, kind, x)
    record(m, kind, x, title if kind == "fix" else describe(kind, x, N)[0][8:].rsplit("  [", 1)[0], "page")
    print("Recorded: %s. It is left off the map from now on; reading %s again confirms it for good." % (title, ", ".join(sources_of(m, kind, x)[:2]) or "the page"))
    print("Run build_map.py again to update the report.")


if __name__ == "__main__":
    run_cli(main)
