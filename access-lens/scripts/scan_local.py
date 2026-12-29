#!/usr/bin/env python3
"""List the credentials and AI-tool connections stored on this computer. Read-only.

  python3 scan_local.py                              known credential files, SSH, shell files, AI tools, editor extensions
  python3 scan_local.py --projects ~/code ~/side     also .env files, MCP configs and auto-run hooks in those folders
  python3 scan_local.py --exclude ~/work             skip a folder (repeatable; also applies to known locations)
  python3 scan_local.py --agent-logs                 also look for secrets left in AI agent transcripts (slow)

Prints a summary with no secret values and saves it to ~/.access-lens/observed/local.json.
"""
import argparse, base64, configparser, glob, hashlib, json, os, platform, re, subprocess, sys
from pathlib import Path
from common import *

CAT = Catalog()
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
    (".continue/config.*", None, "Continue provider keys", "write", r"(?i)apiKey[\"']?\s*:\s*[\"']?(?P<v>[^\s\"',}$]{12,})"),
    (".aider.conf.yml", None, "Aider provider keys", "write", K),
    (".cache/huggingface/token", "huggingface", "Hugging Face login", "write", r"(?P<v>\S{12,})"),
    (".huggingface/token", "huggingface", "Hugging Face login", "write", r"(?P<v>\S{12,})"),
    (".netrc", None, "saved logins (.netrc)", "write", r"machine\s+(?P<host>\S+)[\s\S]*?password\s+(?P<v>\S{4,})"),
]
SHELL = [".zshrc", ".zshenv", ".zprofile", ".bashrc", ".bash_profile", ".profile", ".envrc", ".config/fish/config.fish"]
HISTORY = [".zsh_history", ".bash_history", ".local/share/fish/fish_history", ".python_history", ".node_repl_history", ".psql_history"]
MCP = [("Claude Code", "anthropic", ".claude.json"), ("Claude Code", "anthropic", ".claude/settings.json"),
       ("Claude desktop app", "anthropic", MAC + "/Claude/claude_desktop_config.json"), ("Claude desktop app", "anthropic", ".config/Claude/claude_desktop_config.json"),
       ("Cursor", "cursor", ".cursor/mcp.json"), ("Windsurf", None, ".codeium/windsurf/mcp_config.json"),
       ("Gemini CLI", "google", ".gemini/settings.json"), ("Codex", "openai", ".codex/config.toml"),
       ("VS Code", None, MAC + "/Code/User/mcp.json"), ("VS Code", None, ".config/Code/User/mcp.json")]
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
PLACEHOLDER = re.compile(r"(?i)^(|true|false|null|none|\d+|x{3,}.*|\*+|\.{3,}|<.*>|\$\{?.*|op://.*|your[-_ ]?.*|change[-_]?me.*|example.*|dummy.*|test|todo|replace.*|placeholder.*|sk-\.\.\..*)$")

items, notes, excluded = [], [], []


def skip(p):
    p = os.path.abspath(str(p))
    return any(p == e or p.startswith(e + os.sep) for e in excluded)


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
    for line in (read_text(d / "config") or "").splitlines():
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
    for f in sorted(d.iterdir()):
        if not f.is_file() or f.suffix == ".pub":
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
        pub = read_text(str(f) + ".pub") or ""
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


def shell():
    for rel in SHELL:
        p = HOME / rel
        if p.is_file() and not skip(p):
            env_lines(p, read_text(p) or "", "shell startup file")
    for rel in HISTORY:
        p = HOME / rel
        if not p.is_file() or skip(p):
            continue
        found = {}
        for rx, svc, label, level in TOKENS:
            for v in set(rx.findall(read_text(p, 50_000_000) or "")):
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


def mcp_servers(path, client, client_svc, project=None):
    text = read_text(path, 60_000_000)
    if not text:
        return
    servers = {}
    if str(path).endswith(".toml"):
        for m in re.finditer(r"(?ms)^\[mcp_servers\.([^\].]+)\]\s*\n(.*?)(?=^\[(?!mcp_servers\.\1\.)|\Z)", text):
            body = m.group(2)
            cmd = re.search(r'(?m)^command\s*=\s*"([^"]+)"', body)
            url = re.search(r'(?m)^url\s*=\s*"([^"]+)"', body)
            args = re.search(r"(?s)^args\s*=\s*\[(.*?)\]", body, re.M)
            env = dict(re.findall(r'"?([A-Za-z_][A-Za-z0-9_]*)"?\s*=\s*"([^"]*)"', (re.search(r"(?s)(?:env\s*=\s*\{(.*?)\}|\[mcp_servers\.[^\]]+\.env\]\s*(.*))", body) or [""])[0]))
            servers[m.group(1).strip('"')] = dict(command=cmd and cmd.group(1), url=url and url.group(1), args=re.findall(r'"([^"]*)"', args.group(1)) if args else [], env=env)
    else:
        try:
            data = json.loads(re.sub(r"(?m)^\s*//.*$", "", text))
        except ValueError:
            notes.append("%s is not valid JSON, skipped" % tilde(path))
            return
        if not isinstance(data, dict):
            return
        blocks = [data.get("mcpServers"), data.get("servers")]
        for proj, pv in (data.get("projects") or {}).items() if isinstance(data.get("projects"), dict) else []:
            if isinstance(pv, dict) and not skip(proj):
                blocks.append(pv.get("mcpServers"))
        for b in blocks:
            if isinstance(b, dict):
                servers.update({k: v for k, v in b.items() if isinstance(v, dict)})
        env = data.get("env")
        if isinstance(env, dict):
            env_lines(path, "\n".join("%s=%s" % kv for kv in env.items()), "AI tool config", project)
    for name, sv in servers.items():
        args = [str(a) for a in sv.get("args") or []]
        cmd = os.path.basename(str(sv.get("command") or ""))
        url = sv.get("url") or next((a for a in args if a.startswith("http")), None)
        host = host_of(url) if url else None
        pkg, pinned = None, None
        if cmd in ("npx", "bunx", "pnpx", "uvx", "pipx", "npm", "pnpm", "yarn"):
            cand = [a for a in args if not a.startswith("-") and a not in ("run", "exec", "dlx", "x") and not a.startswith("http") and "=" not in a.split("==")[0]]
            pkg = cand[0] if cand else None
            if pkg:
                pinned = bool(re.search(r"(.@\d[\w.\-+]*$|==\d)", pkg))
                pkg = re.sub(r"(?<=.)@[^@/]*$|==.*$", "", pkg)
                if find_leaks(pkg):
                    pkg = None
        elif cmd == "docker":
            pkg = next((a for a in reversed(args) if "/" in a and not a.startswith(("-", "/", "http"))), None)
            pinned = "@sha256:" in (pkg or "")
            pkg = pkg and pkg.split("@")[0]
        env = {str(k): str(v) for k, v in (sv.get("env") or {}).items()} if isinstance(sv.get("env"), dict) else {}
        hdr = {str(k): str(v) for k, v in (sv.get("headers") or {}).items()} if isinstance(sv.get("headers"), dict) else {}
        svc = CAT.find(name, host) or (CAT.find(domain=host) if host else None) or next((x for x in (CAT.from_env_name(k) for k in env) if x), None)
        safe = name if not find_leaks(name) else "(unnamed)"
        items.append(dict(kind="mcp_server", client=client, client_service=client_svc, name=safe, service=svc, host=host, package=pkg, pinned=pinned,
                          runs_locally=bool(cmd), path=tilde(path), project=project))
        for k, v in list(env.items()) + list(hdr.items()):
            v2 = re.sub(r"(?i)^bearer\s+", "", v)
            c = classify(v2)
            if PLACEHOLDER.match(v2) or not (c or ((SECRETISH.search(k) or k.lower() == "authorization") and len(v2) >= 12)):
                continue
            credential(path, (c and c[0]) or CAT.from_env_name(k) or svc, "%s in MCP server '%s'" % (k, safe), c[2] if c else "write", v2, name=k, where="AI tool config", project=project)
        for a in args + ([url] if url else []):
            c = classify(a)
            if c:
                credential(path, c[0] or svc, "%s %s in MCP server '%s'" % (CAT.services[c[0]]["name"] if c[0] else "Unknown", c[1], safe), c[2], a, where="AI tool config", project=project)


def extensions():
    for app, rel in [("VS Code", ".vscode/extensions/extensions.json"), ("Cursor", ".cursor/extensions/extensions.json"), ("Windsurf", ".windsurf/extensions/extensions.json")]:
        try:
            data = json.loads(read_text(HOME / rel) or "[]")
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
remotes, uses, actions, refs = {}, {}, {}, {}


def git_remote(dp):
    """Which repository a project folder is a copy of. A token written into the address is reported like any other key."""
    cfg = read_text(os.path.join(dp, ".git", "config"), 500_000) or ""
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
                credential(os.path.join(dp, ".git", "config"), (c and c[0]) or sid, "token written into a git address", (c and c[2]) or "write", secret, name="remote address", where="project file", project=tilde(dp))
        if sid == "github" and path.count("/") == 1 and dp not in remotes:
            remotes[dp] = path
        items.append(dict(kind="repo", service=sid, host=site(host), repo=path if sid in ("github", "gitlab", "bitbucket") else None, project=tilde(dp)))


def dependencies(fn, text):
    names = set()
    if fn == "package.json":
        try:
            j = json.loads(text)
        except ValueError:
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
    proj = tilde(root)
    def use(sid, via):
        if sid:
            uses.setdefault((sid, proj), via)
    for fn in fns:
        p = os.path.join(dp, fn)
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
            repo = remotes.get(root)
            for owner, name, ref in re.findall(r"(?m)^\s*-?\s*uses:\s*['\"]?([\w-]+)/([\w.-]+)(?:/[^@\s'\"]*)?@([\w.\-/]+)", text):
                actions.setdefault(("%s/%s" % (owner, name), proj), dict(kind="action", uses="%s/%s" % (owner, name), ref=ref[:60], pinned=bool(re.fullmatch(r"[0-9a-f]{40}", ref)), workflow=tilde(p), project=proj, repo=repo))
            for name in set(re.findall(r"\bsecrets\.([A-Za-z_][A-Za-z0-9_]*)", text)) - {"GITHUB_TOKEN"}:
                refs.setdefault((name.upper(), proj), dict(kind="ci_ref", name=name.upper(), repo=repo, project=proj, workflow=tilde(p)))


def projects(roots):
    count = 0
    for root in roots:
        root = os.path.abspath(os.path.expanduser(root))
        if not os.path.isdir(root):
            notes.append("Project folder not found: " + tilde(root))
            continue
        base, gitroots = root.count(os.sep), []
        for dp, dns, fns in os.walk(root):
            if skip(dp):
                dns[:] = []
                continue
            if ".git" in dns:
                gitroots.append(dp)
                git_remote(dp)
            inside = [g for g in gitroots if dp == g or dp.startswith(g + os.sep)]
            project_files(dp, fns, max(inside, key=len) if inside else dp)
            depth = dp.count(os.sep) - base
            dns[:] = [x for x in dns if x not in SKIP_DIRS] if depth < 6 else []
            if os.path.basename(dp) == ".claude":
                dns[:] = [x for x in dns if x != "worktrees"]          # copies of the same project, not separate ones
            proj = tilde(dp)
            for fn in fns:
                p = os.path.join(dp, fn)
                if re.match(r"^\.env(\..+)?$|^\.dev\.vars$", fn) and not re.search(r"example|sample|template|dist$", fn):
                    count += 1
                    env_lines(p, read_text(p) or "", "project file", proj, git_tracked(p))
                elif fn == ".mcp.json" or (fn == "mcp.json" and os.path.basename(dp) in (".cursor", ".vscode")):
                    mcp_servers(p, "project config", None, tilde(os.path.dirname(dp) if fn == "mcp.json" else dp))
                hook = None
                try:
                    if fn in ("settings.json", "settings.local.json") and os.path.basename(dp) in (".claude", ".gemini"):
                        j = json.loads(read_text(p) or "{}")
                        if j.get("hooks"):
                            hook = "%s runs commands automatically through hooks" % ("Claude Code" if ".claude" in dp else "Gemini CLI")
                    elif fn == "hooks.json" and os.path.basename(dp) == ".cursor":
                        hook = "Cursor runs commands automatically through hooks"
                    elif fn == "tasks.json" and os.path.basename(dp) == ".vscode" and "folderOpen" in (read_text(p) or ""):
                        hook = "VS Code runs a task as soon as the folder opens"
                except ValueError:
                    pass
                if hook:
                    items.append(dict(kind="auto_run", detail=hook, path=tilde(p), modified=modified(p)))
    for (sid, proj), via in sorted(uses.items()):
        items.append(dict(kind="project_use", service=sid, project=proj, via=via))
    items.extend(actions.values())
    items.extend(refs.values())
    notes.append("Read %d .env files in %d project folder(s)" % (count, len(roots)))
    if uses:
        by = {}
        for (sid, proj), _v in uses.items():
            by.setdefault(sid, []).append(os.path.basename(proj))
        notes.append("Your projects use %d services: %s" % (len(by), ", ".join("%s (%s)" % (CAT.services[s]["name"], ", ".join(sorted(set(v))[:3]) + ("..." if len(set(v)) > 3 else "")) for s, v in sorted(by.items()))))
    third = [a for a in actions.values() if a["uses"].split("/")[0] not in ("actions", "github")]
    if actions:
        notes.append("GitHub Actions in your workflows: %d from other publishers, %d of them not pinned to a commit" % (len(third), len([a for a in third if not a["pinned"]])))


def agent_logs():
    n, hits = 0, {}
    for pat in (".claude/projects/**/*.jsonl", ".codex/sessions/**/*.jsonl", ".cursor/**/*.log"):
        for f in glob.glob(str(HOME / pat), recursive=True):
            if skip(f):
                continue
            n += 1
            text = read_text(f, 200_000_000) or ""
            for rx, svc, label, level in TOKENS:
                if svc and level != "identity":
                    for v in set(rx.findall(text)):
                        hits.setdefault((svc, label, level, v), f)
    for (svc, label, level, v), f in hits.items():
        credential(f, svc, "%s %s in an AI chat transcript" % (CAT.services[svc]["name"], label), level, v, where="AI transcript")
    notes.append("Read %d AI transcripts" % n)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--projects", nargs="*", default=[])
    ap.add_argument("--exclude", action="append", default=[])
    ap.add_argument("--agent-logs", action="store_true")
    a = ap.parse_args()
    excluded.extend(os.path.abspath(os.path.expanduser(e)) for e in a.exclude)
    scan_known(); ssh(); shell(); running_env()
    for client, svc, rel in MCP:
        p = HOME / rel
        if p.is_file() and not skip(p):
            mcp_servers(p, client, svc)
    extensions()
    if a.projects:
        projects(a.projects)
    if a.agent_logs:
        agent_logs()
    uniq, out = set(), []
    for it in items:
        k = json.dumps(it, sort_keys=True, default=str)
        if k not in uniq:
            uniq.add(k); out.append(it)
    path = save_observation("local", dict(source="This computer", service="device", device=platform.node() or "this computer", method="local", complete=bool(a.projects),
                                          projects=[tilde(os.path.abspath(os.path.expanduser(p))) for p in a.projects], excluded=[tilde(e) for e in excluded], notes=notes, items=out))
    lines = ["Saved %s" % tilde(path)]
    allc = [i for i in out if i["kind"] == "credential"]
    creds = [c for c in allc if c.get("role") != "own_app"]
    lines.append("%d keys that open an outside account (%d of them protected by a keychain or passphrase), plus %d secrets that belong to your own apps" % (
        len(creds), len([c for c in creds if c["locked"]]), len(allc) - len(creds)))
    by = {}
    for c in creds:
        by.setdefault(c["path"], []).append(c)
    for pth, cs in by.items():
        names = []
        for c in cs:
            n = CAT.services[c["service"]]["name"] if c["service"] else (c.get("guess") or "unknown")
            if n not in names:
                names.append(n)
        lines.append("  - %s: %s%s" % (pth, cs[0]["label"] if len(cs) == 1 else "%d keys" % len(cs), " (%s)" % ", ".join(names[:12]) + (" and more" if len(names) > 12 else "")))
    for k, t in (("mcp_server", "MCP servers"), ("auto_run", "auto-run hooks in projects"), ("code_runner", "extension sets"), ("browser_extensions", "browsers with all-site extensions")):
        n = [i for i in out if i["kind"] == k]
        if n:
            lines.append("%d %s: %s" % (len(n), t, ", ".join(i.get("name") or i.get("path") for i in n)))
    lines += notes
    if not a.projects:
        found = [h for h in PROJECT_HINTS if (HOME / h).is_dir()]
        lines.append("Projects were not scanned. Likely folders: %s" % (", ".join("~/" + f for f in found) or "none found"))
    remember_run("scan_local", dict(projects=[os.path.abspath(os.path.expanduser(x)) for x in a.projects], exclude=list(excluded), agent_logs=bool(a.agent_logs)))
    text = "\n".join(lines)
    leak = find_leaks(text)
    print(text if not leak else "Summary withheld: it contained a secret value.")


if __name__ == "__main__":
    main()
