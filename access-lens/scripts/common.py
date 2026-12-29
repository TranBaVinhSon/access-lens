"""Shared helpers for local files, credential detection, CLI output and service lookup."""
import contextlib, datetime, hashlib, hmac, io, json, os, re, secrets, stat, sys, tempfile
from pathlib import Path
from urllib.parse import urlparse

HOME = Path(os.environ.get("ACCESS_LENS_HOME") or Path.home())
OUT = Path(os.environ.get("ACCESS_LENS_OUT") or HOME / ".access-lens")
OBSERVED = OUT / "observed"
SKILL = Path(__file__).resolve().parent.parent
_KEY = secrets.token_bytes(32)   # new each run, so fingerprints can't be brute-forced later
BLOCKED = []                     # files this run was not allowed to read: a gap to report, never "nothing found"
_SEEN = set()                    # secret values met in this run, kept in memory for the leak guard

# (regex, service id, label, access level). Order matters: specific before general.
TOKENS = [
    (r"github_pat_[A-Za-z0-9_]{30,}", "github", "fine-grained token", "write"),
    (r"ghp_[A-Za-z0-9]{30,}", "github", "classic personal token", "write"),
    (r"gho_[A-Za-z0-9]{30,}", "github", "OAuth token", "write"),
    (r"gh[usr]_[A-Za-z0-9_]{30,}", "github", "app token", "write"),
    (r"glpat-[A-Za-z0-9_\-]{18,}", "gitlab", "personal token", "write"),
    (r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b", "aws", "access key", "admin"),
    (r"\bAIza[0-9A-Za-z_\-]{35}", "gcp", "Google API key", "write"),
    (r"\bya29\.[0-9A-Za-z_\-]{20,}", "google", "OAuth token", "write"),
    (r"sk-ant-[A-Za-z0-9_\-]{20,}", "anthropic", "API key", "write"),
    (r"sk-(?:proj|svcacct|admin)-[A-Za-z0-9_\-]{20,}", "openai", "API key", "write"),
    (r"\bxai-[A-Za-z0-9]{30,}", "xai", "API key", "write"),
    (r"\bgsk_[A-Za-z0-9]{30,}", "groq", "API key", "write"),
    (r"\bxox[abeoprs]-[A-Za-z0-9\-]{10,}", "slack", "token", "write"),
    (r"\bxapp-[A-Za-z0-9\-]{20,}", "slack", "app token", "write"),
    (r"\bnpm_[A-Za-z0-9]{30,}", "npm", "access token", "write"),
    (r"\bpypi-[A-Za-z0-9_\-]{40,}", "pypi", "API token", "write"),
    (r"\bhf_[A-Za-z0-9]{30,}", "huggingface", "access token", "write"),
    (r"\b(?:sk|rk)_live_[A-Za-z0-9]{16,}", "stripe", "live secret key", "admin"),
    (r"\b(?:sk|rk)_test_[A-Za-z0-9]{16,}", "stripe", "test key", "identity"),
    (r"\bwhsec_[A-Za-z0-9+/=]{16,}", "stripe", "webhook secret", "identity"),
    (r"\bSG\.[A-Za-z0-9_\-]{16,}\.[A-Za-z0-9_\-]{16,}", "sendgrid", "API key", "write"),
    (r"\bre_[A-Za-z0-9]{8,}_[A-Za-z0-9]{16,}", "resend", "API key", "write"),
    (r"\bdop_v1_[a-f0-9]{40,}", "digitalocean", "access token", "admin"),
    (r"\bdp\.(?:pt|st|ct|sa)\.[A-Za-z0-9_\-.]{20,}", "doppler", "token", "admin"),
    (r"\bsbp_[a-f0-9]{30,}", "supabase", "access token", "admin"),
    (r"\bsb_secret_[A-Za-z0-9_\-]{20,}", "supabase", "secret key", "admin"),
    (r"\bfigd_[A-Za-z0-9_\-]{20,}", "figma", "access token", "read"),
    (r"\blin_(?:api|oauth)_[A-Za-z0-9]{20,}", "linear", "API key", "write"),
    (r"\b(?:ntn_[A-Za-z0-9]{30,}|secret_[A-Za-z0-9]{40,})", "notion", "integration token", "write"),
    (r"\bshp(?:at|ca|pa|ss)_[a-fA-F0-9]{30,}", "shopify", "access token", "write"),
    (r"\bsntry[su]_[A-Za-z0-9_\-=+/]{20,}", "sentry", "auth token", "write"),
    (r"\bglsa_[A-Za-z0-9_]{20,}", "grafana", "service token", "write"),
    (r"\bphx_[A-Za-z0-9]{20,}", "posthog", "personal API key", "write"),
    (r"\br8_[A-Za-z0-9]{30,}", "replicate", "API token", "write"),
    (r"\btvly-[A-Za-z0-9\-]{16,}", "tavily", "API key", "read"),
    (r"\bpscale_(?:tkn|pw|oauth)_[A-Za-z0-9_\-.]{20,}", "planetscale", "token", "write"),
    (r"\bhvs\.[A-Za-z0-9_\-]{20,}", "vault", "token", "admin"),
    (r"\bsk-[A-Za-z0-9]{32,}", "openai", "API key", "write"),
    (r"\b(?:postgres(?:ql)?|cockroachdb)://[^\s:@/]+:[^\s@/]+@[^\s\"']+", "postgres", "connection string", "admin"),
    (r"\bmongodb(?:\+srv)?://[^\s:@/]+:[^\s@/]+@[^\s\"']+", "mongodb", "connection string", "admin"),
    (r"\brediss?://[^\s:@/]*:[^\s@/]+@[^\s\"']+", "redis", "connection string", "admin"),
    (r"\bmysql2?://[^\s:@/]+:[^\s@/]+@[^\s\"']+", "postgres", "MySQL connection string", "admin"),
    (r"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----", None, "private key", "admin"),
]
TOKENS = [(re.compile(p), s, l, a) for p, s, l, a in TOKENS]
GENERIC = {r"\bsk-[A-Za-z0-9]{32,}"}          # prefixes many vendors share: trust the variable name over the pattern
JWT = re.compile(r"\beyJ[A-Za-z0-9_\-]{10,}\.eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}")
# An event such as "Password: changed" or "Bearer token revoked" names a secret without holding one.
STATUS = r"(?:added|changed|created|deleted|disabled|enabled|expired|removed|reset|revoked|updated|used)\s*(?:$|[\"',;.)])"
AUTH_VALUE = re.compile(rf"(?i)\bbearer\s+(?!tokens?\s+{STATUS})\S+|https?://[^\s/?#@]+@")
SECRET_LABEL = (r"password|passwd|passphrase|api[ _-]?key|access[ _-]?key|secret|token|authorization|cookie|otp|"
                r"(?:backup|recovery|verification|one[ _-]?time)[ _-]?codes?|パスワード|認証コード|バックアップコード")
ASSIGNMENT = re.compile(
    rf"(?i)(?:^|[\s\"?&#_-])(?:{SECRET_LABEL})\s*[:=：](?!=)(?!\s*{STATUS})\s*\S|[?&#](?:code|sig|signature|key|session)=[^\s&]+"
)
FREE_TEXT_SECRET = re.compile(
    rf"""(?im)(?:^|[\s"'_-])(?:{SECRET_LABEL})["']\s*[:=]\s*\S|^[ \t]*(?:{SECRET_LABEL})[ \t]*\r?\n\s*\S"""
    rf"|--(?:[\w-]+-)?(?:{SECRET_LABEL})\s+\S|\b(?:otp|one.time code|verification code)\s+\d{{4,8}}\b"
)

LEVELS = {"identity": 0, "read": 1, "write": 2, "admin": 3, "full": 4}


def classify(value):
    """(service, label, level, generic) for a value that looks like a known kind of token, else None."""
    for rx, svc, label, level in TOKENS:
        if rx.search(value):
            return svc, label, level, rx.pattern in GENERIC
    return None


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def remember(value):
    """Register a secret value so the leak guard can block it from any output."""
    if isinstance(value, str) and len(value.strip()) >= 8:
        _SEEN.add(value.strip().strip("\"'"))


def fingerprint(value):
    """Short id that only says 'these two places hold the same secret' within one run."""
    remember(value)
    return hmac.new(_KEY, value.strip().encode("utf-8", "replace"), hashlib.sha256).hexdigest()[:10]


def find_leaks(text, *, free_text=False):
    """Describe secrets present in text, without repeating them."""
    hits = []
    for rx, _svc, label, _a in TOKENS:
        if rx.search(text):
            hits.append(label)
    if JWT.search(text):
        hits.append("signed token (JWT)")
    if AUTH_VALUE.search(text) or ASSIGNMENT.search(text) or (free_text and FREE_TEXT_SECRET.search(text)):
        hits.append("a possible password, code or credential")
    if any(v in text or json.dumps(v)[1:-1] in text for v in _SEEN):
        hits.append("a secret value read during this scan")
    return hits


def run_cli(main):
    """Check both channels before a tool can return any part of the response to a model."""
    out, err = io.StringIO(), io.StringIO()
    status = 0
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            main()
        except SystemExit as e:
            if isinstance(e.code, str):
                print(e.code, file=err)
                status = 1
            else:
                status = e.code or 0
        except Exception as e:
            # Input values and paths can appear in exception messages and tracebacks.
            raise SystemExit("STOPPED: %s. Private error details withheld." % type(e).__name__) from None
    if find_leaks(out.getvalue() + "\n" + err.getvalue(), free_text=True):
        sys.exit("STOPPED: possible secret in command output. Output withheld. Do not retry with a file reader.")
    sys.stdout.write(out.getvalue())
    sys.stderr.write(err.getvalue())
    if status:
        sys.exit(status)


def safe_write(path, text):
    leaks = find_leaks(text)
    if leaks:
        sys.exit("STOPPED: nothing was written. The output would have contained: %s. "
                 "This is a bug in the scanner; please report which step was running." % ", ".join(sorted(set(leaks))))
    path = Path(path)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            if OUT.exists():
                os.chmod(OUT, 0o700)
        except OSError:
            pass
        fd, tmp = tempfile.mkstemp(dir=str(path.parent))
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, 0o600)
        os.replace(tmp, str(path))
    except OSError as e:
        sys.exit("STOPPED: could not write to %s (%s). If your agent runs commands in a sandbox, ask the user to let this one write to %s, "
                 "then run it again. Don't save the results inside a project instead." % (tilde(path.parent), e.strerror or type(e).__name__, tilde(OUT)))
    return path


def not_the_real_computer():
    """Why this may be a sealed-off copy instead of the user's own computer, or None. An empty home folder there proves nothing."""
    if os.path.exists("/.dockerenv") or os.path.exists("/run/.containerenv"):
        return "a container"
    if any(os.environ.get(k) for k in ("SANDBOX", "CODEX_SANDBOX", "CODEX_SANDBOX_NETWORK_DISABLED")):
        return "an agent's sandbox"
    return None


def remember_run(script, options):
    """Keep the options of the last run (paths and flags only), so recheck.py can repeat it."""
    cfg = OUT / "config.json"
    try:
        data = json.loads(cfg.read_text(encoding="utf-8")) if cfg.exists() else {}
    except ValueError:
        data = {}
    data.setdefault("runs", {})[script] = options
    safe_write(cfg, json.dumps(data, ensure_ascii=False, indent=1))


def save_observation(name, obs):
    obs.setdefault("collected_at", now())
    return safe_write(OBSERVED / (re.sub(r"[^a-z0-9._-]+", "-", name.lower()) + ".json"),
                      json.dumps(obs, ensure_ascii=False, indent=1))


def tilde(path):
    p = str(path)
    h = str(HOME)
    return "~" + p[len(h):] if p.startswith(h) else p


def loose_mode(path):
    """Octal mode if other users on this computer can read the file, else None."""
    if os.name == "nt":
        return None
    try:
        m = stat.S_IMODE(os.stat(str(path)).st_mode)
        return oct(m)[2:] if m & 0o044 else None
    except OSError:
        return None


def modified(path):
    try:
        return datetime.date.fromtimestamp(os.stat(str(path)).st_mtime).isoformat()
    except OSError:
        return None


def read_text(path, limit=5_000_000):
    try:
        if os.path.getsize(str(path)) > limit:
            return None
        with open(str(path), encoding="utf-8", errors="replace") as f:
            return f.read()
    except PermissionError:
        BLOCKED.append(tilde(path))
        return None
    except OSError:
        return None


# ---------- service lookup ----------
_TWO = {"co", "com", "ne", "or", "ac", "go", "gov", "edu", "org", "net"}
HOSTED_LOGIN = ("auth0.com", "supabase.co", "firebaseapp.com", "clerk.accounts.dev", "amazoncognito.com",
                "okta.com", "workos.com", "stytch.com", "web.app", "vercel.app", "netlify.app", "herokuapp.com", "onrender.com",
                "workers.dev", "pages.dev", "fly.dev", "railway.app", "github.io", "replit.app", "lovable.app", "run.app", "azurewebsites.net", "ngrok.app", "ngrok-free.app")


def site(host):
    """example.co.jp from www.example.co.jp; keeps the subdomain on shared login hosts."""
    host = (host or "").lower().split(":")[0].strip(".")
    if not host or host == "localhost" or re.match(r"^[\d.]+$", host):
        return None
    if host.endswith(HOSTED_LOGIN):
        return host
    parts = host.split(".")
    if len(parts) >= 3 and len(parts[-1]) == 2 and parts[-2] in _TWO:
        return ".".join(parts[-3:])
    return ".".join(parts[-2:])


class Catalog:
    def __init__(self):
        with open(str(SKILL / "assets" / "services.json"), encoding="utf-8") as f:
            self.services = {s["id"]: s for s in json.load(f)["services"]}
        self.by_name, self.by_domain = {}, {}
        for s in self.services.values():
            for n in [s["name"], s["id"]] + s["aliases"]:
                self.by_name[self.norm(n)] = s["id"]
            for d in s["domains"]:
                self.by_domain[d] = s["id"]
            s.setdefault("watch", []); s.setdefault("watch_menu", ""); s.setdefault("packages", []); s.setdefault("files", [])

    @staticmethod
    def norm(n):
        n = re.sub(r"\(.*?\)", "", (n or "").lower())
        n = re.sub(r"\.(com|io|ai|dev|app|co|so|net|org)$", "", n.strip())
        n = re.sub(r"\b(inc|llc|ltd|app|for github|github app|integration|login|cli)\b\.?", "", n)
        return re.sub(r"[^\w]+", "", n)

    def find(self, name=None, domain=None):
        if domain:
            d = domain.lower()
            while "." in d:
                if d in self.by_domain:
                    return self.by_domain[d]
                d = d.split(".", 1)[1]
        return self.by_name.get(self.norm(name)) if name else None

    def from_package(self, name):
        """Service whose SDK this package is: 'stripe', '@supabase/supabase-js', 'google-cloud-storage'."""
        n, best = name.lower().replace("_", "-"), None
        for s in self.services.values():
            for p in s["packages"]:
                if n == p or (p[-1] in "/-" and n.startswith(p)):
                    if best is None or len(p) > best[1]:
                        best = (s["id"], len(p))
        return best[0] if best else None

    def from_file(self, rel):
        """Service a config file belongs to: 'fly.toml', '.vercel/project.json'."""
        rel = rel.replace(os.sep, "/")
        for s in self.services.values():
            for f in s["files"]:
                if rel == f or rel.endswith("/" + f):
                    return s["id"]
        return None

    def from_env_name(self, var):
        up = var.upper()
        best = None
        for s in self.services.values():
            for e in s["env"]:
                p = e.strip("_")      # short prefixes (MS_, DO_, OP_) only count at the start: TIMEOUT_MS is not Microsoft
                if up == p or up.startswith(p + "_") or (len(p) >= 5 and ("_" + p + "_") in "_" + up + "_"):
                    if best is None or len(p) > best[1]:
                        best = (s["id"], len(p))
        return best[0] if best else None

    def level_for(self, service_id, scopes):
        """(level, plain-English meanings, reaches_inbox, unknown) for a list of scopes or permission sentences."""
        rules = self.services.get(service_id, {}).get("scopes", [])
        level, words, basic, inbox, matched = "identity", [], [], False, False
        for sc in scopes or []:
            hit = False
            if re.match(r"(?i)^(offline[._]access|openid)$", sc.strip()):
                matched = True
                continue
            for r in rules:
                if re.search(r[0], sc, re.I):
                    if len(r) > 3:
                        inbox = True
                        continue
                    hit = True
                    if LEVELS[r[1]] > LEVELS[level]:
                        level = r[1]
                    bag = basic if r[1] == "identity" else words
                    if r[2] not in bag:
                        bag.append(r[2])
                    break
            if not hit:
                t = sc.lower()
                if re.search(r"admin|full (access|control)|manage (your )?(account|organi)", t): g = "admin"
                elif re.search(r"write|edit|delete|manage|send|create|change|update|modify|post\b|on your behalf", t): g = "write"
                elif re.search(r"openid|e-?mail address|^email$|^profile$|name and|basic (profile|info)", t): g = "identity"
                elif re.search(r"read|view|see|access|list|history", t): g = "read"
                else: g = None
                if g:
                    hit = True
                    if LEVELS[g] > LEVELS[level]:
                        level = g
                    plain = sc[:120] if " " in sc.strip() else {"admin": "control it", "write": "change data", "read": "read data"}.get(g, sc[:120])
                    if plain not in (basic if g == "identity" else words):
                        (basic if g == "identity" else words).append(plain)
            matched = matched or hit
        if inbox and LEVELS[level] < 1:
            level = "read"
        return level, words or basic, inbox, (not matched and not inbox)


def host_of(url):
    try:
        return urlparse(url).hostname
    except ValueError:
        return None


_TAIL = set("API KEY SECRET TOKEN ACCESS PRIVATE PASSWORD PASS PWD DSN URL URI ID AUTH MANAGEMENT ADMIN WRITE READ SERVICE ROLE CLIENT BOT APP PAT CREDENTIALS SIGNING WEBHOOK LIVE TEST PROD SK PK".split())
_NOT_A_SERVICE = set("""JWT NEXTAUTH AUTH SESSION COOKIE CSRF ENCRYPTION ENCRYPT SIGNING HASH SALT SECRET API APP ADMIN CRON WEBHOOK INTERNAL MASTER PRIVATE PUBLIC ACCESS REFRESH CLIENT SERVICE SERVER
BACKEND FRONTEND DB DATABASE PASSWORD TOKEN KEY MY NEXT VITE REACT NUXT EXPO NODE TEST DEV PROD LOCAL STAGING BASIC BEARER USER SMTP MAIL EMAIL S3 STORAGE BUCKET CACHE QUEUE SSH GIT CI DEPLOY SHARED OAUTH
SIGNATURE LICENSE HMAC RSA AES SECURE SECURITY DEFAULT MAIN ROOT SUPER UPDATE CREATE DELETE UPLOAD DOWNLOAD SYNC BACKUP RELEASE BUILD SIGN VERIFY CONFIG SETTINGS DATA FILE IMAGE MEDIA SEARCH MAP MAPS
PAYMENT BILLING ANALYTICS TRACKING LOG LOGGING MONITORING PROXY GATEWAY REMOTE EXTERNAL PARTNER VENDOR THIRD PARTY FEATURE FLAG FLAGS SYSTEM GLOBAL COMMON BASE CORE WEB SITE PROJECT ORG TEAM ACCOUNT""".split())


def guess_service(var):
    """'Exa' from EXA_API_KEY. A guess from the name alone, for services the catalog does not know; None for an app's own secrets."""
    parts = [x for x in re.split(r"_+", var.upper()) if x]
    while parts and parts[-1] in _TAIL:
        parts.pop()
    if not parts or parts[-1] in _NOT_A_SERVICE or len(parts[-1]) < 3 or not re.match(r"^[A-Z][A-Z0-9]+$", parts[-1]):
        return None
    w = parts[-1]
    return w if len(w) <= 3 else w.title()


_CODE = ("contents", "workflows", "administration", "code")


def github_access(scopes):
    """(level, plain meanings, can_change_code, unknown) for OAuth scopes ('repo'), GitHub App permissions ('contents: write')
    or the sentences on the settings page ('Read and write access to code and pull requests')."""
    rank, code, known, writes, reads, words = 0, False, False, [], [], []
    def say(w):
        if w not in words:
            words.append(w)
    for sc in scopes or []:
        s = sc.strip().lower()
        perm = re.match(r"^([a-z_ ]+?):\s*(read|write|admin)$", s)
        sent = re.match(r"^(read and write|read|write|admin(?:istrative)?) access to (.+?)\.?$", s)
        if perm or sent:
            known = True
            names = [perm.group(1).replace("_", " ")] if perm else [x.strip() for x in re.split(r",\s*|\s+and\s+", sent.group(2)) if x.strip()]
            lv = perm.group(2) if perm else ("read" if sent.group(1) == "read" else "write")
            for n in names:
                if lv == "read":
                    if n != "metadata":
                        reads.append(n)
                else:
                    writes.append(n)
                    code = code or n in _CODE
        elif s in ("repo", "public_repo", "workflow"):
            known, code, rank = True, True, max(rank, 2)
            say({"repo": "read and change all repositories", "public_repo": "change public repositories", "workflow": "change CI workflows"}[s])
        elif s in ("delete_repo", "admin:org", "admin:enterprise") or s.startswith("admin:"):
            known, rank = True, 3
            say("delete repositories" if s == "delete_repo" else "manage organizations" if s in ("admin:org", "admin:enterprise") else "manage keys and webhooks")
        elif s in ("read:user", "user:email", "user:follow", "read:email"):
            known = True
        elif s.startswith("write:") or s in ("gist", "user", "codespace", "project", "notifications", "manage_billing:copilot"):
            known, rank = True, max(rank, 2)
            say("create gists" if s == "gist" else "change your profile" if s == "user" else "change " + s.split(":")[-1].replace("_", " "))
        elif s.startswith("read:") or s in ("repo:status", "repo_deployment", "security_events", "repo:invite"):
            known, rank = True, max(rank, 1)
            say("read " + s.split(":")[-1].replace("_", " "))
    if writes:
        rank = max(rank, 2)
        if "contents" in writes or "code" in writes:
            say("read and change code")
        if "workflows" in writes:
            say("change CI workflows")
        if "administration" in writes:
            say("change repository settings")
        rest = [w for w in writes if w not in _CODE]
        if rest:
            say("change " + (rest[0] if len(rest) == 1 else rest[0] + " and " + rest[1] if len(rest) == 2 else ", ".join(rest[:2]) + " and more"))
    if reads and not ("contents" in writes or "code" in writes):
        rank = max(rank, 1)
        say("read code" if ("contents" in reads or "code" in reads) else "read " + reads[0])
    level = {v: k for k, v in LEVELS.items()}[rank]
    return level, words or (["name and email"] if known else []), code, not known
