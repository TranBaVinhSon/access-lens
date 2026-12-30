#!/usr/bin/env python3
"""List the credentials and AI-tool connections stored on this computer. Read-only.

  python3 scan_local.py                              known credential files, SSH, shell files, AI tools, editor extensions
  python3 scan_local.py --all-projects               also check project files throughout your home folder
  python3 scan_local.py --projects ~/code ~/side     also .env files, MCP configs and auto-run hooks in those folders
  python3 scan_local.py --projects-only --projects ~/code    just this project tree, no home-wide checks
  python3 scan_local.py --exclude ~/work             skip a folder (repeatable; also applies to known locations)
  python3 scan_local.py --shell-history              also check command history for known credential patterns
  python3 scan_local.py --agent-logs                 also look for secrets left in AI agent transcripts (slow)

Prints a filtered summary and saves the local inventory to ~/.access-lens/observed/local.json.
"""
import argparse, base64, configparser, glob, hashlib, json, os, platform, re, subprocess, sys
from pathlib import Path
import agents
from common import *

CAT = Catalog()
SERVICE_FILES = {os.path.basename(f) for service in CAT.services.values() for f in service["files"]}
MAC = "Library/Application Support"
# path (globs allowed), service, what it is, access level, regex that must match for a credential to be there (None = file exists)
K = r"(?i)(token|secret|password|passwd|auth|api_?key|access_?key)[\w\-]*[\"']?\s*[:=]\s*[\"']?(?P<v>[^\s\"',}#]{12,})"
FILES = [
    (".config/gcloud/application_default_credentials.json", "gcp", "Google Cloud default login", "admin", r'"(?:refresh_token|private_key)"\s*:\s*"(?P<v>[^"]+)"'),
    (".config/gcloud/credentials.db", "gcp", "gcloud CLI login", "admin", None),
    (".azure/msal_token_cache.json", "azure", "Azure CLI login", "admin", r'"secret"\s*:\s*"(?P<v>[^"]+)"'),
    (".config/doctl/config.yaml", "digitalocean", "doctl CLI login", "admin", K),
    (MAC + "/doctl/config.yaml", "digitalocean", "doctl CLI login", "admin", K),
    (".fly/config.yml", "fly", "flyctl login", "admin", K),
    (MAC + "/com.vercel.cli/auth.json", "vercel", "Vercel CLI login", "admin", r'"token"\s*:\s*"(?P<v>[^"]+)"'),
    (".local/share/com.vercel.cli/auth.json", "vercel", "Vercel CLI login", "admin", r'"token"\s*:\s*"(?P<v>[^"]+)"'),
    ("Library/Preferences/netlify/config.json", "netlify", "Netlify CLI login", "admin", r'"token"\s*:\s*"(?P<v>[^"]+)"'),
    (".config/netlify/config.json", "netlify", "Netlify CLI login", "admin", r'"token"\s*:\s*"(?P<v>[^"]+)"'),
    ("Library/Preferences/.wrangler/config/default.toml", "cloudflare", "Wrangler CLI login", "admin", K),
    (".config/.wrangler/config/default.toml", "cloudflare", "Wrangler CLI login", "admin", K),
    (".wrangler/config/default.toml", "cloudflare", "Wrangler CLI login", "admin", K),
    (".supabase/access-token", "supabase", "Supabase CLI login", "admin", r"(?P<v>\S{12,})"),
    (".railway/config.json", "railway", "Railway CLI login", "admin", r'"(?:token|accessToken)"\s*:\s*"(?P<v>[^"]+)"'),
    (".config/stripe/config.toml", "stripe", "Stripe CLI login", "admin", K),
    (".config/configstore/firebase-tools.json", "firebase", "Firebase CLI login", "admin", r'"refresh_token"\s*:\s*"(?P<v>[^"]+)"'),
    (".terraform.d/credentials.tfrc.json", "terraform", "Terraform login", "admin", r'"token"\s*:\s*"(?P<v>[^"]+)"'),
    (".pulumi/credentials.json", "pulumi", "Pulumi login", "admin", r'"[Aa]ccess[Tt]okens?"[^}]*"(?P<v>pul-[^"]+)"'),
    (".vault-token", "vault", "Vault token", "admin", r"(?P<v>\S{8,})"),
    (".doppler/.doppler.yaml", "doppler", "Doppler CLI login", "admin", K),
    (".snowflake/connections.toml", "snowflake", "Snowflake login", "admin", K),
    (".snowsql/config", "snowflake", "SnowSQL login", "admin", K),
    (".databrickscfg", "databricks", "Databricks CLI login", "admin", K),
    (".dbt/profiles.yml", "postgres", "dbt database login", "admin", K),
    (".pgpass", "postgres", "saved Postgres passwords", "admin", r"(?m)^[^#\n]+:(?P<v>[^:\n]{4,})$"),
    (".my.cnf", "postgres", "saved MySQL password", "admin", r"(?m)^\s*password\s*=\s*(?P<v>\S{4,})"),
    (".config/neonctl/credentials.json", "neon", "Neon CLI login", "admin", r'"(?:refresh_token|access_token)"\s*:\s*"(?P<v>[^"]+)"'),
    (".sentryclirc", "sentry", "Sentry CLI login", "write", K),
    (".config/ngrok/ngrok.yml", "ngrok", "ngrok login", "write", K),
    (MAC + "/ngrok/ngrok.yml", "ngrok", "ngrok login", "write", K),
    (".expo/state.json", "expo", "Expo CLI login", "write", r'"sessionSecret"\s*:\s*"(?P<v>[^"]+)"'),
    (".kube/config", "kubernetes", "cluster login", "admin", r"(?m)^\s*(?:token|client-key-data|password)\s*:\s*(?P<v>\S{8,})"),
    (".git-credentials", None, "saved Git password", "write", r"https?://[^:\s]+:(?P<v>[^@\s]+)@(?P<host>[^/\s]+)"),
    (".config/git/credentials", None, "saved Git password", "write", r"https?://[^:\s]+:(?P<v>[^@\s]+)@(?P<host>[^/\s]+)"),
    (".config/glab-cli/config.yml", "gitlab", "GitLab CLI login", "write", K),
    (".npmrc", "npm", "npm login", "write", r"(?m)^(?:(?P<host>//[^:\s]+):)?_(?:authToken|auth|password)\s*=\s*(?P<v>[^\s$]{8,})"),
    (".yarnrc.yml", "npm", "Yarn registry login", "write", r"npmAuth(?:Token|Ident)\s*:\s*[\"']?(?P<v>[^\s\"'$]{8,})"),
    (".pypirc", "pypi", "PyPI login", "write", r"(?m)^\s*password\s*[=:]\s*(?P<v>\S{6,})"),
    (".cargo/credentials.toml", "cargo", "crates.io login", "write", K),
    (".cargo/credentials", "cargo", "crates.io login", "write", K),
    (".gem/credentials", "rubygems", "RubyGems login", "write", r":\s*(?P<v>\S{12,})"),
    (".m2/settings.xml", None, "Maven repository password", "write", r"<password>(?P<v>[^<$]{4,})</password>"),
    (".composer/auth.json", None, "Composer login", "write", r'"(?:password|token|[\w.]+)"\s*:\s*"(?P<v>[A-Za-z0-9_\-]{20,})"'),
    (".claude/.credentials.json", "anthropic", "Claude Code login", "write", r'"(?:accessToken|refreshToken)"\s*:\s*"(?P<v>[^"]+)"'),
    (".codex/auth.json", "openai", "Codex login", "write", r'"(?:access_token|refresh_token|OPENAI_API_KEY)"\s*:\s*"(?P<v>[^"]+)"'),
    (".gemini/oauth_creds.json", "google", "Gemini CLI login", "write", r'"(?:refresh_token|access_token)"\s*:\s*"(?P<v>[^"]+)"'),
    (".config/github-copilot/*.json", "github", "GitHub Copilot login", "read", r'"oauth_token"\s*:\s*"(?P<v>[^"]+)"'),
    (".local/share/opencode/auth.json", None, "OpenCode provider keys", "write", r'"(?:key|access|refresh)"\s*:\s*"(?P<v>[^"]{12,})"'),
    (".qwen/oauth_creds.json", None, "Qwen Code login", "write", r'"(?:refresh_token|access_token)"\s*:\s*"(?P<v>[^"]+)"'),
    (".copilot/config.json", "github", "GitHub Copilot CLI login", "write", r"(?P<v>gh[ousp]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,})"),
    (".cline/data/settings/providers.json", None, "Cline provider keys", "write", K),
    (".cline/data/secrets.json", None, "Cline provider keys", "write", K),
    (".local/share/amp/secrets.json", None, "Amp login", "write", r'"apiKey[^"]*"\s*:\s*"(?P<v>[^"]+)"'),
    (".openclaw/agents/*/agent/auth-profiles.json", None, "OpenClaw provider keys", "write", r'"(?:key|token|access|refresh|apiKey)"\s*:\s*"(?P<v>[^"]{12,})"'),
    (".continue/config.*", None, "Continue provider keys", "write", r"(?i)apiKey[\"']?\s*:\s*[\"']?(?P<v>[^\s\"',}$]{12,})"),
    (".aider.conf.yml", None, "Aider provider keys", "write", K),
    (".cache/huggingface/token", "huggingface", "Hugging Face login", "write", r"(?P<v>\S{12,})"),
    (".huggingface/token", "huggingface", "Hugging Face login", "write", r"(?P<v>\S{12,})"),
    (".netrc", None, "saved logins (.netrc)", "write", r"machine\s+(?P<host>\S+)[\s\S]*?password\s+(?P<v>\S{4,})"),
]
SHELL = [".zshrc", ".zshenv", ".zprofile", ".bashrc", ".bash_profile", ".profile", ".envrc", ".config/fish/config.fish"]
HISTORY = [".zsh_history", ".bash_history", ".local/share/fish/fish_history", ".python_history", ".node_repl_history", ".psql_history"]
PROJECT_HINTS = ["code", "src", "dev", "projects", "Projects", "workspace", "Developer", "repos", "git", "ghq", "go/src", "Documents/GitHub", "side-projects"]
SKIP_DIRS = {"node_modules", ".git", "venv", ".venv", "dist", "build", ".next", "target", "vendor", "Pods", "__pycache__", ".cache", ".terraform"}
SECRETISH = re.compile(r"(?i)(secret|token|password|passwd|private|credential|api_?key|access_?key|_key$|_pat$|dsn|database_url|_uri$|connection_?string)")
PUBLIC = re.compile(r"^(NEXT_PUBLIC_|VITE_|PUBLIC_|EXPO_PUBLIC_|REACT_APP_|NUXT_PUBLIC_|GATSBY_)")
PUBLIC_VALUE = re.compile(r"^(pk_(live|test)_|phc_|pk-lf-|sb_publishable_|pk\.ey)")        # meant to be shipped to browsers
PUBLIC_NAME = re.compile(r"(?i)(publishable|public_key|_pub_key$|anon_key$)")
KEY_ID = re.compile(r"(?i)(_access_key_id|_key_id)$")                                         # the id half of a pair; the secret half is listed
OWN_APP = re.compile(r"(?i)((^|_)(jwt|nextauth|session|cookie|csrf|encryption|signing|hmac|salt|internal)(_[a-z0-9]+)*_(secret|key|salt)$"
                     r"|^(auth|better_auth|app)_(secret|key)$|^auth_[a-z0-9_]+_secret$|^secret_key(_base)?$"
                     r"|(client|consumer)_(secret|key)$|oauth[a-z0-9_]*secret$|webhook_(secret|signing_secret|key)$|signing_secret$|encryption_key$)")
PLACEHOLDER = re.compile(r"(?i)^(|true|false|null|none|\d+|x{3,}.*|\*+|\.{3,}|<.*>|\$\{?.*|\{(env|file):.*|op://.*|your[-_ ]?.*|change[-_]?me.*|example.*|dummy.*|test|todo|replace.*|placeholder.*|sk-\.\.\..*)$")

items, notes, excluded, settings_read = [], [], [], set()
linked = {"folders": [], "files": 0}            # links are not followed out of a project, so say what that left out


def skip(p):
    if not excluded:
        return False
    p = os.path.abspath(str(p))
    return any(path == e or path.startswith(os.path.join(e, "")) for path in (p, os.path.realpath(p)) for e in excluded)


def credential(path, service, label, level, value=None, locked=False, name=None, where="file", **extra):
    it = dict(kind="credential", service=service, label=label, level=level, path=tilde(path), where=where, locked=locked)
    if value is not None:
        it["fingerprint"] = fingerprint(value)
    if name:
        it["name"] = name
    m = loose_mode(path) if where == "file" and not locked else None
    if m:
        it["readable_by_others"] = m
    it["modified"] = modified(path)
    it.update({k: v for k, v in extra.items() if v is not None})
    items.append(it)


def scan_known():
    for pattern, svc, label, level, rx in FILES:
        for f in glob.glob(str(HOME / pattern)):
            if skip(f) or not os.path.isfile(f):
                continue
            if rx is None:
                credential(f, svc, label, level)
                continue
            text = read_text(f) or ""
            seen = set()
            for m in re.finditer(rx, text):
                g = m.groupdict()
                v = g["v"].strip("\"'")
                if PLACEHOLDER.match(v):
                    continue
                remember(v)
                s, lab, lev = svc, label, level
                if g.get("host"):
                    host = g["host"].strip("/").split("/")[0]
                    found = CAT.find(domain=host)
                    if found or svc is None:
                        s, lab = found, "%s for %s" % (label, host)
                    elif "npmjs" not in host:
                        s, lab = None, "%s for private registry %s" % (label, host)
                c = classify(v)
                if c and s is None and c[0]:
                    s, lab, lev = c[0], "%s %s" % (CAT.services[c[0]]["name"], c[1]), c[2]
                fp = fingerprint(v)
                if (s, lab) in seen or (s, fp) in seen:
                    continue
                seen.update({(s, lab), (s, fp)})
                credential(f, s, lab, lev, v)

    # AWS profiles
    aws = HOME / ".aws/credentials"
    if aws.is_file() and not skip(aws):
        cp = configparser.RawConfigParser(strict=False)
        try:
            cp.read(str(aws))
        except configparser.Error:
            notes.append("~/.aws/credentials could not be parsed")
        for sec in cp.sections():
            v = cp.get(sec, "aws_secret_access_key", fallback=None)
            if v:
                remember(cp.get(sec, "aws_access_key_id", fallback=""))
                short = cp.get(sec, "aws_session_token", fallback=None)
                if short:
                    remember(short)
                credential(aws, "aws", "AWS key, profile '%s'%s" % (sec, " (temporary)" if short else ""), "admin", v, name=sec, temporary=bool(short) or None)

    # GitHub CLI: the token may live in the OS keychain instead of the file
    gh = HOME / ".config/gh/hosts.yml"
    if gh.is_file() and not skip(gh):
        text = read_text(gh) or ""
        m = re.search(r"oauth_token\s*:\s*(\S{12,})", text)
        for host in re.findall(r"(?m)^([\w.\-]+):\s*$", text)[:4]:
            credential(gh, CAT.find(domain=host), "GitHub CLI login", "write", m.group(1) if m else None, locked=not m, storage=None if m else "system keychain")

    # Docker: plain auths vs credential helper
    dk = HOME / ".docker/config.json"
    if dk.is_file() and not skip(dk):
        try:
            cfg = json.loads(read_text(dk) or "{}")
        except ValueError:
            cfg = {}
        for reg, val in (cfg.get("auths") or {}).items():
            a = (val or {}).get("auth") if isinstance(val, dict) else None
            host = host_of(reg if "//" in reg else "https://" + reg) or reg
            credential(dk, CAT.find(domain=host) or ("github" if host == "ghcr.io" else None), "Docker login for %s" % host, "write", a, locked=not a, storage=None if a else "credential helper")


def ssh():
    d = HOME / ".ssh"
    if not d.is_dir() or skip(d):
        return
    hosts = {}
    cur = []
    config = None if skip(d / "config") else read_text(d / "config")
    for line in (config or "").splitlines():
        m = re.match(r"\s*(Host|HostName|IdentityFile)\s+(.+)", line, re.I)
        if not m:
            continue
        k, v = m.group(1).lower(), m.group(2).strip().strip('"')
        if k == "host":
            cur = [h for h in v.split() if "*" not in h]
        elif k == "hostname":
            cur = [v]
        else:
            hosts.setdefault(os.path.basename(v), []).extend(cur)
    try:
        files = sorted(d.iterdir())
    except OSError:
        BLOCKED.append("~/.ssh")
        return
    for f in files:
        if skip(f) or not f.is_file() or f.suffix == ".pub":
            continue
        text = read_text(f, 100_000) or ""
        if "PRIVATE KEY-----" not in text[:200]:
            continue
        for ln in text.splitlines()[1:-1]:
            remember(ln)
        locked = "ENCRYPTED" in text[:300]
        if "OPENSSH PRIVATE KEY" in text[:60]:
            try:
                raw = base64.b64decode("".join(text.split("-----")[2].split()))
                n = int.from_bytes(raw[15:19], "big")
                locked = raw[19:19 + n] != b"none"
            except (IndexError, ValueError):
                pass
        public_file = str(f) + ".pub"
        pub = "" if skip(public_file) else read_text(public_file) or ""
        pf = None
        if len(pub.split()) >= 2:
            pf = hashlib.sha256(pub.split()[1].encode()).hexdigest()[:16]   # public half only
        tgt = hosts.get(f.name) or [None]
        for h in dict.fromkeys(tgt):
            svc = CAT.find(domain=h) if h else None
            credential(f, svc, "SSH key %s%s" % (f.name, " for " + h if h else ""), "write", locked=locked, storage="passphrase" if locked else None, public_key_id=pf, ssh_key=True, target_host=h)


def env_lines(path, text, where, project=None, tracked=None):
    for m in re.finditer(r"(?m)^\s*(?:export\s+|set\s+-gx\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*[= ]\s*(.+?)\s*$", text):
        var, val = m.group(1), m.group(2).strip().strip("\"'")
        val = re.split(r"\s+#", val)[0]
        if PLACEHOLDER.match(val) or val.startswith("$("):
            continue
        c = classify(val)
        named = c and not c[3]                       # the value itself says which service it belongs to
        secretish = SECRETISH.search(var) and len(val) >= 12 and not PUBLIC.match(var) and "=" in m.group(0) and not re.match(r"^(/|~|\./|https?://[^@]*$)", val)
        if not c and not secretish:
            continue
        remember(val)
        if PUBLIC_VALUE.match(val) or KEY_ID.search(var) or (PUBLIC_NAME.search(var) and not named):
            continue                                 # public by design, or only an identifier
        extra = dict(name=var, where=where, project=project, tracked_by_git=tracked)
        if (c and c[2] == "identity") or (not named and OWN_APP.search(var)):
            credential(path, None, var, "identity", val, role="own_app", **extra)     # opens no outside account
            continue
        if named:
            svc, level = c[0] or CAT.from_env_name(var), c[2]
            host = re.search(r"://[^@\s]*@([^/:?\s]+)", val) if "connection string" in c[1] else None
            svc = (host and CAT.find(domain=host.group(1))) or svc          # a database URL names its host
        else:
            svc, level = CAT.from_env_name(var), "write"
            if svc is None and c and guess_service(var) is None:
                svc = c[0]                                                  # nothing in the name: fall back to what the value looks like
        if svc in ("postgres", "redis", "mongodb") and re.search(r"@?(localhost|127\.0\.0\.1|db|postgres|redis)(:\d+)?(/|$)", val):
            continue   # local development database
        credential(path, svc, var, level, val, guess=None if svc else guess_service(var), **extra)


def shell(history):
    for rel in SHELL:
        p = HOME / rel
        if p.is_file() and not skip(p):
            env_lines(p, read_text(p) or "", "shell startup file")
    if not history:
        return
    for rel in HISTORY:
        p = HOME / rel
        if not p.is_file() or skip(p):
            continue
        found = {}
        text = read_text(p, 50_000_000) or ""
        for rx, svc, label, level in TOKENS:
            for v in set(rx.findall(text)):
                if svc and level != "identity":
                    found.setdefault((svc, label, level), set()).add(v)
        for (svc, label, level), vals in found.items():
            for v in vals:
                credential(p, svc, "%s %s typed in a command" % (CAT.services[svc]["name"], label), level, v, where="shell history")


def running_env():
    names = sorted(k for k, v in os.environ.items() if SECRETISH.search(k) and len(v) >= 12 and not PUBLIC.match(k) and not PLACEHOLDER.match(v) and not re.match(r"^(/|https?://[^@]*$)", v))
    for k in names:
        remember(os.environ[k])
    if names:
        notes.append("Secret-looking variables set in this terminal: " + ", ".join(names))


def mcp_package(cmd, args):
    """Read only the package position. An unknown option may consume the next argument."""
    if cmd == "docker":
        if not args or args[0] != "run":
            return None, None
        rest = iter(args[1:])
        for arg in rest:
            if arg in ("--rm", "-i", "-t", "-it", "-d", "--interactive", "--tty", "--detach", "--init", "--privileged", "--read-only", "-q", "--quiet"):
                continue
            if arg in ("-e", "--env", "--env-file", "-v", "--volume", "--mount", "--name", "--network", "--net", "--pull", "-p", "--publish", "-u", "--user",
                       "-w", "--workdir", "--entrypoint", "--platform", "--add-host", "-l", "--label", "-m", "--memory", "--cpus", "--gpus"):
                next(rest, None)
                continue
            if re.match(r"--[a-z][a-z-]*=", arg):                     # the value is attached, so the next argument is a new one
                continue
            match = re.fullmatch(r"([a-z0-9][a-z0-9._-]*(?::\d+)?(?:/[a-z0-9][a-z0-9._-]*)*(?::[\w.-]+)?)(@sha256:[0-9a-fA-F]{64})?", arg)
            if match and not find_leaks(arg):
                return match[1], bool(match[2])
            break
    elif cmd in ("npx", "bunx", "pnpx", "uvx", "pipx", "npm", "pnpm", "yarn"):
        rest = iter(args)
        for arg in rest:
            if arg in ("-y", "--yes", "-q", "--quiet", "--no-install", "run", "exec", "dlx", "x", "--"):
                continue
            if arg in ("--from", "--spec", "--package") or arg == "-p" and cmd in ("npx", "npm"):
                arg = next(rest, "")
            elif arg.startswith(("--from=", "--spec=", "--package=")):
                arg = arg.split("=", 1)[1]
            elif cmd == "uvx" and arg in ("--python", "-p", "--with"):
                next(rest, None)
                continue
            match = re.fullmatch(r"((?:@[\w.-]+/)?[\w][\w.-]*)(?:\[[\w,-]+\])?(?:(?:@|==)([\w.+-]+))?", arg)
            if match and not find_leaks(arg):
                return match[1], bool(match[2] and match[2][0].isdigit())
            break
    return None, None


def mcp_servers(path, client, client_svc, project=None):
    """What an AI agent connects to, and the keys written into its settings."""
    real = os.path.realpath(str(path))
    if real in settings_read:
        return
    text = read_text(path, 60_000_000)
    if not text or not text.strip():
        return
    settings_read.add(real)
    data = agents.load(path, text)
    if not isinstance(data, dict):
        notes.append("%s could not be read as settings, skipped" % tilde(path))
        return
    if isinstance(data.get("env"), dict):
        env_lines(path, "\n".join("%s=%s" % kv for kv in data["env"].items()), "AI tool config", project)
    for name, sv in agents.servers(data, client, skip):
        cmd, args, url, env = sv["cmd"], sv["args"], sv["url"], sv["env"]
        if not cmd and not url:
            continue                                 # built into the agent: nothing outside is involved
        host = host_of(url) if url else None
        pkg, pinned = mcp_package(cmd, args)
        svc = CAT.find(name, host) or (CAT.find(domain=host) if host else None) or next((x for x in (CAT.from_env_name(k) for k in list(env) + sv["names"]) if x), None)
        safe = name if not find_leaks(name) else "(unnamed)"
        if sv["on"]:                                 # one that is switched off doesn't run, but a key left in it still works
            items.append(dict(kind="mcp_server", client=client, client_service=client_svc, name=safe, service=svc, host=host, package=pkg, pinned=pinned,
                              runs_locally=bool(cmd), path=tilde(path), project=project))
        for k, v in list(env.items()) + list(sv["headers"].items()):
            v2 = re.sub(r"(?i)^bearer\s+", "", v)
            c = classify(v2)
            if PLACEHOLDER.match(v2) or not (c or ((SECRETISH.search(k) or k.lower() == "authorization") and len(v2) >= 12)):
                continue
            credential(path, (c and c[0]) or CAT.from_env_name(k) or svc, "%s in MCP server '%s'" % (k, safe), c[2] if c else "write", v2, name=k, where="AI tool config", project=project)
        for a in args + ([url] if url else []):
            c = classify(a)
            if c:
                credential(path, c[0] or svc, "%s %s in MCP server '%s'" % (CAT.services[c[0]]["name"] if c[0] else "Unknown", c[1], safe), c[2], a, where="AI tool config", project=project)
    known = {i.get("fingerprint") for i in items if i["kind"] == "credential" and i["path"] == tilde(path)}
    for k, v, above in agents.loose_keys(data):
        c = classify(v)
        if PLACEHOLDER.match(v) or fingerprint(v) in known:
            continue
        svc = (c and not c[3] and c[0]) or next((x for x in (CAT.find(a) for a in reversed(above)) if x), None)
        whose = next((a for a in reversed(above) if a.lower() not in ("options", "auth", "config", "models")), None)
        credential(path, svc, "%s%s in %s settings" % (k, " for " + whose[:40] if whose and not find_leaks(whose) else "", client), c[2] if c else "write", v, name=k, where="AI tool config", project=project)


def extensions():
    for app, rel in agents.EXTENSIONS:
        manifest = HOME / rel / "extensions" / "extensions.json"
        if skip(manifest):
            continue
        try:
            data = json.loads(read_text(manifest) or "[]")
        except ValueError:
            continue
        ids = sorted({(e.get("identifier") or {}).get("id") for e in data if isinstance(e, dict)} - {None})
        if ids:
            items.append(dict(kind="code_runner", name="%s extensions" % app, count=len(ids), members=ids, detail="Extensions run with your full user permissions and update themselves."))
    roots = [("Chrome", MAC + "/Google/Chrome/*/Extensions"), ("Chrome", ".config/google-chrome/*/Extensions"), ("Arc", MAC + "/Arc/User Data/*/Extensions"),
             ("Brave", MAC + "/BraveSoftware/Brave-Browser/*/Extensions"), ("Edge", MAC + "/Microsoft Edge/*/Extensions")]
    for app, pat in roots:
        found = {}
        for man in glob.glob(str(HOME / pat / "*" / "*" / "manifest.json")):
            if skip(man):
                continue
            try:
                m = json.loads(read_text(man) or "{}")
            except ValueError:
                continue
            perms = [str(x) for x in (m.get("host_permissions") or []) + (m.get("permissions") or [])]
            for cs in m.get("content_scripts") or []:
                perms += cs.get("matches") or []
            if not any(p in ("<all_urls>", "*://*/*", "https://*/*", "http://*/*") for p in perms):
                continue
            name = str(m.get("name") or "")
            mm = re.match(r"__MSG_(\w+)__", name)
            if mm:
                loc = Path(man).parent / "_locales" / str(m.get("default_locale") or "en") / "messages.json"
                if skip(loc):
                    continue
                try:
                    msgs = {k.lower(): v for k, v in json.loads(read_text(loc) or "{}").items()}
                    name = msgs.get(mm.group(1).lower(), {}).get("message") or name
                except (ValueError, AttributeError):
                    pass
            found[Path(man).parent.parent.name] = name[:80]
        if found:
            items.append(dict(kind="browser_extensions", name="%s extensions that can read every site" % app, count=len(found), members=sorted(set(found.values()))))


def git_tracked(path):
    try:
        r = subprocess.run(["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "ls-files", "--error-unmatch", "--", os.path.basename(path)],
                           cwd=os.path.dirname(path), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
        return r.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return None


TF = {"google": "gcp", "google-beta": "gcp", "azurerm": "azure", "azuread": "azure", "mongodbatlas": "mongodb"}
remotes, uses, actions, refs, autos = {}, {}, {}, {}, {}
scanned, mains, reported_under = [], {}, {}


def repository(claimed):
    """The main checkout that a worktree names, under the name this scan has for it. None unless it is a real repository inside the
    folders being scanned and not excluded: a pointer must not lead the scan anywhere else. A path that fails the first test is
    compared as text only, never opened."""
    for root in scanned:
        real = os.path.realpath(root)
        for r in dict.fromkeys((root, real)):
            if claimed == r or claimed.startswith(os.path.join(r, "")):
                main = root + claimed[len(r):]
                git = os.path.join(main, ".git")
                if not skip(git) and os.path.realpath(main) == real + main[len(root):] and os.path.isdir(git) and not os.path.islink(git):
                    return main
    return None


def worktree(dp):
    """True when dp is a linked git worktree, an extra working copy of a repository: its .git is a file that names a folder inside
    the repository's own .git. Records which checkout the copy is reported under: the repository when the scan may read it, else
    the first copy seen. A repository that can be read must list the copy too, so a stranger's folder cannot pass for one."""
    mine = os.path.join(dp, ".git")
    m = re.fullmatch(r"gitdir:[ \t]*(\S.*?)\s*", read_text(mine, 4096) or "")
    entry = os.path.normpath(os.path.join(dp, m.group(1))) if m else ""             # <repository>/.git/worktrees/<name>
    git, kind = os.path.split(os.path.dirname(entry))
    if kind != "worktrees" or os.path.basename(git) != ".git":
        return False                                                             # a submodule points into .git/modules
    claimed = os.path.dirname(git)
    if claimed not in mains:
        main = repository(claimed)
        mains[claimed] = (main or dp, bool(main))
    main, readable = mains[claimed]
    if readable:
        inside = os.path.join(".git", "worktrees", os.path.basename(entry), "gitdir")
        listed = os.path.join(main, inside)
        no_link = os.path.realpath(listed) == os.path.join(os.path.realpath(main), inside)
        back = (read_text(listed, 4096) or "").strip() if no_link and not skip(listed) else ""
        if not back or os.path.normpath(os.path.join(os.path.dirname(listed), back)) not in (mine, os.path.realpath(mine)):
            return False
        git_remote(main)                              # a copy can be walked before its repository, and its rows need the address
    reported_under[dp] = main
    return True


def canon(p):
    """The same path in the checkout its working copy is reported under. Every project name goes through here, so the copies of
    one repository are one project."""
    p = d = str(p)
    while d not in reported_under:
        d, below = os.path.dirname(d), d
        if d == below:
            return p
    return reported_under[d] + p[len(d):]


def sight(table, key, p, row):
    """One row per key, with the files it was found in. The first file supplies the row, unless that was in a working copy and
    the same thing turns up in the checkout the copies are reported under: then that one is shown."""
    home, got = canon(p) == p, table.get(key)
    if not got or home and not got[0]:
        table[key] = [home, row, (got[2] if got else set()) | {p}]
    else:
        got[2].add(p)


def git_remote(dp):
    """Which repository a project folder is a copy of. A token written into the address is reported like any other key."""
    config = os.path.join(dp, ".git", "config")
    if dp in remotes or skip(config) or os.path.islink(os.path.dirname(config)) or os.path.islink(config) or not os.path.isfile(config):
        return
    remotes[dp] = None
    cfg = read_text(config, 500_000) or ""
    for url in re.findall(r"(?m)^\s*url\s*=\s*(\S+)", cfg):
        m = re.match(r"^(?:https?|ssh|git)://(?:([^/@\s]+)@)?([^/:\s]+)(?::\d+)?/(.+?)(?:\.git)?/?$", url) or re.match(r"^(?:([^/@\s]+)@)?([^/:\s]+):(.+?)(?:\.git)?/?$", url)
        if not m:
            continue
        info, host, path = m.groups()
        sid = CAT.find(domain=host)
        if info and url.startswith("http"):
            secret = info.split(":", 1)[-1] if ":" in info else (info if classify(info) else None)
            if secret and len(secret) >= 8 and not PLACEHOLDER.match(secret):
                c = classify(secret)
                credential(os.path.join(dp, ".git", "config"), (c and c[0]) or sid, "token written into a git address", (c and c[2]) or "write", secret, name="remote address", where="project file", project=tilde(canon(dp)))
        if sid == "github" and path.count("/") == 1 and not remotes[dp]:
            remotes[dp] = path
        items.append(dict(kind="repo", service=sid, host=site(host), repo=path if sid in ("github", "gitlab", "bitbucket") else None, project=tilde(canon(dp))))


def dependencies(fn, text):
    names = set()
    if fn == "package.json":
        try:
            j = json.loads(text)
        except (ValueError, RecursionError):
            return names
        if not isinstance(j, dict):
            return names
        for k in ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies"):
            if isinstance(j.get(k), dict):
                names.update(j[k])
    elif fn == "pyproject.toml":
        names.update(re.findall(r"[\"']([A-Za-z0-9][A-Za-z0-9_.\-]*)\s*(?:\[[^\]\"']*\])?\s*(?:[=<>~!;@][^\"']*)?[\"']", text))
        names.update(re.findall(r"(?m)^([A-Za-z0-9][A-Za-z0-9_.\-]*)\s*=", text))
    else:
        names.update(m.group(1) for m in re.finditer(r"(?m)^\s*([A-Za-z0-9][A-Za-z0-9_.\-]*)", text))
    return names


def project_files(dp, fns, root):
    """Services a project depends on, read from what it installs and how it is deployed. No values are read here, only names."""
    proj = tilde(canon(root))
    def use(sid, via):
        if sid:
            uses.setdefault((sid, proj), via)
    for fn in fns:
        p = os.path.join(dp, fn)
        if fn in SERVICE_FILES:
            use(CAT.from_file(os.path.join(os.path.basename(dp), fn)), fn)
        if fn in ("package.json", "pyproject.toml", "Pipfile") or re.match(r"^requirements.*\.txt$", fn):
            for name in dependencies(fn, read_text(p, 2_000_000) or ""):
                use(CAT.from_package(name), "package " + name)
        elif fn.endswith(".tf"):
            text = read_text(p, 2_000_000) or ""
            for name in re.findall(r"source\s*=\s*\"(?:[\w.-]+/)?[\w-]+/([\w-]+)\"", text) + re.findall(r"(?m)^\s*provider\s+\"([\w-]+)\"", text):
                use(TF.get(name) or CAT.find(name), "Terraform")
        elif re.match(r"^\.env.*(example|sample|template)", fn):
            for name in re.findall(r"(?m)^\s*(?:export\s+)?([A-Z][A-Z0-9_]{2,})\s*=", read_text(p, 500_000) or ""):
                if not PUBLIC.match(name):
                    use(CAT.from_env_name(name), fn)
        elif dp.replace(os.sep, "/").endswith(".github/workflows") and fn.endswith((".yml", ".yaml")):
            text = read_text(p, 1_000_000) or ""
            repo = remotes.get(canon(root))
            for owner, name, ref in re.findall(r"(?m)^\s*-?\s*uses:\s*['\"]?([\w-]+)/([\w.-]+)(?:/[^@\s'\"]*)?@([\w.\-/]+)", text):
                sight(actions, ("%s/%s" % (owner, name), proj), p, dict(kind="action", uses="%s/%s" % (owner, name), ref=ref[:60], pinned=bool(re.fullmatch(r"[0-9a-f]{40}", ref)), workflow=tilde(p), project=proj, repo=repo))
            for name in set(re.findall(r"\bsecrets\.([A-Za-z_][A-Za-z0-9_]*)", text)) - {"GITHUB_TOKEN"}:
                sight(refs, (name.upper(), proj), p, dict(kind="ci_ref", name=name.upper(), repo=repo, project=proj, workflow=tilde(p)))


def projects(roots, *, all_depths=False):
    count = 0
    unreadable = []
    outputs = {os.path.abspath(OUT), os.path.abspath(HOME / ".access-lens")}
    complete = True
    for root in roots:
        root = os.path.abspath(os.path.expanduser(root))
        if os.path.islink(root):
            linked["folders"].append(tilde(root))
        elif not os.path.isdir(root):
            notes.append("Project folder not found: " + tilde(root))
            complete = False
        else:
            scanned.append(root)                  # all of them before the first is walked: a copy in one may belong to a repository in another
    for root in scanned:
        base, gitroots = root.count(os.sep), []
        for dp, dns, files in os.walk(root, onerror=unreadable.append):
            if skip(dp):
                dns[:] = []
                continue
            fns, files = [], set(files)
            try:
                with os.scandir(dp) as listing:          # os.walk gives names only; this listing also says which are links, without a stat per file
                    for e in listing:
                        if e.name not in files or skip(e.path):
                            continue
                        if e.is_symlink():
                            linked["files"] += e.name.startswith(".env")
                        elif e.is_file(follow_symlinks=False):
                            fns.append(e.name)
            except OSError:
                pass
            while gitroots and not dp.startswith(gitroots[-1] + os.sep):
                gitroots.pop()
            if ".git" in dns:
                gitroots.append(dp)
                git_remote(dp)
            elif ".git" in fns and worktree(dp):
                gitroots.append(dp)
            project_files(dp, fns, gitroots[-1] if gitroots else dp)
            depth = dp.count(os.sep) - base
            if all_depths or depth < 6:
                dns[:] = [x for x in dns if x not in SKIP_DIRS and os.path.join(dp, x) not in outputs]
            else:
                dns.clear()
            if os.path.basename(dp) == ".claude":
                dns[:] = [x for x in dns if x != "worktrees"]          # copies of the same project, not separate ones
            proj, settings, auto = tilde(canon(dp)), agents.rules_for("project", dp), agents.rules_for("auto", dp)
            for fn in fns:
                p = os.path.join(dp, fn)
                if re.match(r"^\.env(\..+)?$|^\.dev\.vars$", fn) and not re.search(r"example|sample|template|dist$", fn) and os.path.realpath(p) not in settings_read:
                    count += 1
                    env_lines(p, read_text(p) or "", "project file", proj, git_tracked(p))
                hit = agents.match(settings, fn)
                if hit:
                    mcp_servers(p, "project config", None, tilde(canon(Path(dp).parents[hit[1] - 1] if hit[1] else dp)))
                hit = agents.match(auto, fn)
                text = read_text(p) or "" if hit else ""
                what = hit and agents.runs_by_itself(hit[0], fn, text)
                if what:
                    data = agents.load_json(text) if fn.endswith(".json") else None
                    runs = json.dumps(data["hooks"], sort_keys=True) if isinstance(data, dict) and data.get("hooks") else text
                    sight(autos, (canon(p), what, runs), p, dict(kind="auto_run", detail=what, path=tilde(p), modified=modified(p)))
    for _home, row, files in autos.values():
        also = sorted({tilde(f) for f in files} - {row["path"]})
        items.append(dict(row, copies=len(also), also=also) if also else row)
    for (sid, proj), via in sorted(uses.items()):
        items.append(dict(kind="project_use", service=sid, project=proj, via=via))
    workflows = [row for _home, row, _files in actions.values()]
    items.extend(workflows)
    items.extend(row for _home, row, _files in refs.values())
    notes.append("Read %d .env files in %d project folder(s)" % (count, len(roots)))
    extra = {c: main for c, main in reported_under.items() if c != main}
    if extra:
        n = len(set(extra.values()))
        notes.append("%d folder(s) are extra working copies of %d repositor%s, so each repository counts as one project" % (len(extra), n, "y" if n == 1 else "ies"))
    if unreadable:
        notes.append("Could not open %d folder(s) while looking for projects" % len(unreadable))
    if uses:
        by = {}
        for (sid, proj), _v in uses.items():
            by.setdefault(sid, []).append(os.path.basename(proj))
        notes.append("Your projects use %d services: %s" % (len(by), ", ".join("%s (%s)" % (CAT.services[s]["name"], ", ".join(sorted(set(v))[:3]) + ("..." if len(set(v)) > 3 else "")) for s, v in sorted(by.items()))))
    third = [a for a in workflows if a["uses"].split("/")[0] not in ("actions", "github")]
    if actions:
        notes.append("GitHub Actions in your workflows: %d from other publishers, %d of them not pinned to a commit" % (len(third), len([a for a in third if not a["pinned"]])))
    return complete and not unreadable and not linked["folders"] and not linked["files"]


def agent_logs():
    n, big, hits = 0, 0, {}
    for _agent, _svc, pat in agents.each("logs"):
        for f in glob.glob(str(HOME / pat), recursive=True):
            if skip(f) or not os.path.isfile(f):
                continue
            text = read_text(f, 200_000_000)
            if text is None:
                big += 1
                continue
            n += 1
            for rx, svc, label, level in TOKENS:
                if svc and level != "identity":
                    for v in set(rx.findall(text)):
                        hits.setdefault((svc, label, level, v), f)
    for (svc, label, level, v), f in hits.items():
        credential(f, svc, "%s %s in an AI chat transcript" % (CAT.services[svc]["name"], label), level, v, where="AI transcript")
    notes.append("Read %d AI transcripts%s" % (n, ", and skipped %d that were too large or locked" % big if big else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    scope = ap.add_mutually_exclusive_group()
    scope.add_argument("--projects", nargs="*", default=[])
    scope.add_argument("--all-projects", action="store_true")
    ap.add_argument("--projects-only", action="store_true")
    ap.add_argument("--exclude", action="append", default=[])
    ap.add_argument("--shell-history", action="store_true")
    ap.add_argument("--agent-logs", action="store_true")
    a = ap.parse_args()
    if a.projects_only and (not a.projects or a.agent_logs or a.shell_history):
        ap.error("--projects-only needs --projects and cannot include history or agent logs")
    for entry in a.exclude:
        path = os.path.abspath(os.path.expanduser(entry))
        for candidate in (path, os.path.realpath(path)):
            if candidate not in excluded:
                excluded.append(candidate)
    if not a.projects_only:
        scan_known(); ssh(); shell(a.shell_history); running_env()
        for client, svc, rel in agents.each("mcp"):
            p = HOME / rel
            if p.is_file() and not skip(p):
                mcp_servers(p, client, svc)
        for rel in agents.ENV_FILES:
            p = HOME / rel
            if p.is_file() and not skip(p):
                settings_read.add(os.path.realpath(p))
                text = read_text(p) or ""
                env_lines(p, re.sub(r"(?m)^([A-Za-z_]\w*)\s*:\s+", r"\1=", text) if rel.endswith(".yaml") else text, "file")
        extensions()
    roots = [str(HOME)] if a.all_projects else a.projects
    complete = bool(roots) and projects(roots, all_depths=a.all_projects)
    if a.agent_logs:
        agent_logs()
    if linked["folders"]:
        notes.append("NOT SCANNED, the folder is a link: %s. Name the real folder instead" % ", ".join(linked["folders"]))
    if linked["files"]:
        notes.append("NOT READ: %d .env file(s) in projects that are links to other files" % linked["files"])
    if BLOCKED:
        gone = sorted(set(BLOCKED))
        notes.append("NOT READ, permission denied: %s%s. What they hold is unknown, not absent. An agent's sandbox can cause this" % (", ".join(gone[:6]), " and %d more" % (len(gone) - 6) if len(gone) > 6 else ""))
    if not_the_real_computer():
        notes.append("This ran in %s, so files on the user's own computer may be missing here" % not_the_real_computer())
    uniq, out = set(), []
    for it in items:
        k = json.dumps(it, sort_keys=True, default=str)
        if k not in uniq:
            uniq.add(k); out.append(it)
    path = save_observation("local", dict(source="This computer", service="device", device=platform.node() or "this computer", method="local", complete=complete and not BLOCKED,
                                          projects=[tilde(os.path.abspath(os.path.expanduser(p))) for p in roots], excluded=[tilde(e) for e in excluded], notes=notes, items=out))
    lines = ["Saved %s" % tilde(path)]
    allc = [i for i in out if i["kind"] == "credential"]
    creds = [c for c in allc if c.get("role") != "own_app"]
    distinct = lambda cs: {c.get("fingerprint") or (c["path"], c["label"], c.get("name")) for c in cs}
    keys, own, open_ = distinct(creds), distinct(c for c in allc if c.get("role") == "own_app"), distinct(c for c in creds if not c["locked"])
    lines.append("%d keys that open an outside account (%d of them protected by a keychain or passphrase), plus %d secrets that belong to your own apps%s" % (
        len(keys), len(keys - open_), len(own), ", stored in %d places in all" % len(allc) if len(allc) > len(keys) + len(own) else ""))
    by = {}
    for c in creds:
        by.setdefault(c["path"], []).append(c)
    for pth, cs in by.items():
        names = []
        for c in cs:
            n = CAT.services[c["service"]]["name"] if c["service"] else (c.get("guess") or "unknown")
            if n not in names:
                names.append(n)
        lines.append("  - %s (%s)%s" % (pth, cs[0]["label"] if len(cs) == 1 else "%d keys" % len(cs), " " + ", ".join(names[:12]) + (" and more" if len(names) > 12 else "")))
    for k, t in (("mcp_server", "MCP servers"), ("auto_run", "auto-run hooks in projects"), ("code_runner", "extension sets"), ("browser_extensions", "browsers with all-site extensions")):
        n = [i for i in out if i["kind"] == k]
        if n:
            lines.append("%d %s: %s" % (len(n), t, ", ".join(i.get("name") or i.get("path") for i in n)))
    lines += notes
    if not roots:
        found = [h for h in PROJECT_HINTS if (HOME / h).is_dir()]
        lines.append("Projects were not scanned. Likely folders: %s" % (", ".join("~/" + f for f in found) or "none found"))
    options = dict(projects=[os.path.abspath(os.path.expanduser(x)) for x in a.projects], exclude=list(excluded),
                   projects_only=a.projects_only, agent_logs=a.agent_logs, shell_history=a.shell_history)
    if a.all_projects:
        options["all_projects"] = True
    remember_run("scan_local", options)
    print("\n".join(lines))


if __name__ == "__main__":
    run_cli(main)
