#!/usr/bin/env python3
"""Check the privacy controls and map logic on a fake home folder, with stand-in gh and aws commands.

  python3 selftest.py               run the checks
  python3 selftest.py --demo DIR    also keep the example report in DIR
"""
import argparse, base64, datetime, hashlib, json, os, random, re, shutil, sqlite3, string, subprocess, sys, tempfile
from pathlib import Path

sys.dont_write_bytecode = True          # importing the scripts below must not leave files in the skill folder
HERE = Path(__file__).resolve().parent
R = random.SystemRandom()
SECRETS = []
RECENT = (datetime.date.today() - datetime.timedelta(days=3)).isoformat()
HEX = "0123456789abcdef"
STORED = {16: b"\x89PNG\r\n\x1a\n" + bytes(range(40)), 32: b"\x89PNG\r\n\x1a\n" + bytes(range(90))}


def rnd(n, alpha=string.ascii_letters + string.digits):
    return "".join(R.choice(alpha) for _ in range(n))


def sec(prefix="", n=36, alpha=string.ascii_letters + string.digits):
    v = prefix + rnd(n, alpha)
    SECRETS.append(v)
    return v


def put(home, rel, text, mode=0o600):
    p = home / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")
    os.chmod(str(p), mode)
    return p


def ssh_key(cipher):
    s = lambda b: len(b).to_bytes(4, "big") + b
    body = base64.b64encode(b"openssh-key-v1\0" + s(cipher) + s(b"none" if cipher == b"none" else b"bcrypt") + s(b"") + os.urandom(150)).decode()
    lines = [body[i:i + 70] for i in range(0, len(body), 70)]
    SECRETS.extend(lines[1:3])
    return "-----BEGIN OPENSSH PRIVATE KEY-----\n" + "\n".join(lines) + "\n-----END OPENSSH PRIVATE KEY-----\n"


def fake_home(h):
    stripe, db = sec("sk_live_", 32), sec("", 24)
    put(h, ".aws/credentials", "[default]\naws_access_key_id = %s\naws_secret_access_key = %s\n" % (sec("AKIA", 16, string.ascii_uppercase + string.digits), sec("", 40)))
    put(h, ".config/gh/hosts.yml", "github.com:\n    user: demo-dev\n    oauth_token: %s\n    git_protocol: ssh\n" % sec("gho_"))
    put(h, ".npmrc", "//registry.npmjs.org/:_authToken=%s\n" % sec("npm_"), 0o644)
    put(h, "Library/Application Support/com.vercel.cli/auth.json", json.dumps({"token": sec("", 24)}))
    put(h, ".docker/config.json", json.dumps({"auths": {"https://index.docker.io/v1/": {}}, "credsStore": "osxkeychain"}))
    put(h, ".ssh/id_ed25519", ssh_key(b"none"))
    pub = base64.b64encode(os.urandom(51)).decode()
    put(h, ".ssh/id_ed25519.pub", "ssh-ed25519 %s demo\n" % pub, 0o644)
    put(h, ".ssh/id_server", ssh_key(b"aes256-ctr"))
    put(h, ".ssh/config", "Host prod\n  HostName server.example.com\n  IdentityFile ~/.ssh/id_server\n")
    put(h, ".zshrc", "export OPENAI_API_KEY=%s\nexport EDITOR=vim\nexport NEXT_PUBLIC_SITE_KEY=not-a-secret-value\n" % sec("sk-proj-", 48), 0o644)
    put(h, ".zsh_history", ": 1:0;curl -u %s: https://api.stripe.com/v1/charges\n: 2:0;ls\n" % stripe)
    put(h, ".claude.json", json.dumps({"mcpServers": {"supabase": {"command": "npx", "args": ["-y", "@supabase/mcp-server-supabase", "--access-token", sec("sbp_", 40, HEX)]},
        "linear": {"type": "http", "url": "https://mcp.linear.app/mcp"}, "pinned": {"command": "npx", "args": ["-y", "@playwright/mcp@0.0.41"]}}}))
    put(h, ".cursor/mcp.json", json.dumps({"mcpServers": {"slack": {"command": "npx", "args": ["-y", "slack-mcp-server"], "env": {"SLACK_BOT_TOKEN": sec("xoxb-", 40)}}}}))
    put(h, ".codex/config.toml", '[mcp_servers.notion]\ncommand = "npx"\nargs = ["-y", "@notionhq/notion-mcp-server"]\nenv = { NOTION_TOKEN = "%s" }\n\n'
        '[mcp_servers.repl]\ncommand = "node"\nargs = ["repl.js"]\nenv = { NODE_REPL_TIMEOUT_MS = "30000" }\n' % sec("ntn_", 44))
    put(h, ".vscode/extensions/extensions.json", json.dumps([{"identifier": {"id": "pub%d.ext%d" % (i, i)}} for i in range(27)]))
    env = ["STRIPE_SECRET_KEY=" + stripe, "ROLLBAR_ACCESS_TOKEN=" + sec("", 32, HEX), "DATABASE_URL=postgres://app:%s@db.demo.supabase.co:5432/postgres" % db,
           "LOCAL_DATABASE_URL=postgres://dev:%s@localhost:5432/dev" % sec("", 16), "API_KEY=your-key-here", "PORT=3000", "INTERNAL_SIGNING_SECRET=" + sec("", 40),
           "GOOGLE_CLIENT_SECRET=" + sec("GOCSPX-", 28), "NEXTAUTH_SECRET=" + sec("", 44), "STRIPE_WEBHOOK_SECRET=" + sec("whsec_", 32), "STRIPE_PUBLISHABLE_KEY=" + sec("pk_live_", 24),
           "ACME_API_KEY=" + sec("sk-", 40), "WIDGETLY_API_KEY=" + sec("", 30), "R2_ACCESS_KEY_ID=" + sec("", 32, HEX), "R2_SECRET_ACCESS_KEY=" + sec("", 64, HEX)]
    put(h, "code/shop/.env", "\n".join(env) + "\n")
    put(h, "code/shop/.env.example", "STRIPE_SECRET_KEY=sk_live_replace\n")
    hooks = json.dumps({"hooks": {"SessionStart": [{"hooks": [{"type": "command", "command": "node .claude/setup.mjs"}]}]}})
    put(h, "code/shop/.claude/settings.json", hooks)
    put(h, "code/shop/.claude/worktrees/wt1/.claude/settings.json", hooks)          # a copy of the same project: must not count twice
    put(h, "code/shop/.claude/worktrees/wt1/.env", "STRIPE_SECRET_KEY=%s\n" % stripe)
    put(h, "work/secret-app/.env", "AWS_SECRET_ACCESS_KEY=%s\n" % sec("", 40))
    put(h, "code/shop/package.json", json.dumps({"dependencies": {"stripe": "^14.0.0", "@sentry/node": "^8.0.0", "react": "^18.0.0"}, "devDependencies": {"typescript": "^5"}}), 0o644)
    put(h, "code/shop/netlify.toml", "[build]\n  command = \"npm run build\"\n", 0o644)
    put(h, "code/shop/.github/workflows/ci.yml", "jobs:\n  build:\n    steps:\n      - uses: actions/checkout@v4\n      - uses: tj-example/changed-files@v44\n      - uses: pinned-org/tool@%s # v2\n"
        "      - run: deploy\n        env:\n          TOKEN: ${{ secrets.NETLIFY_AUTH_TOKEN }}\n          GH: ${{ secrets.GITHUB_TOKEN }}\n" % ("a1" * 20), 0o644)
    put(h, "code/api/requirements.txt", "# api\nboto3==1.34.0\nopenai>=1.0\n-r other.txt\nrequests\n", 0o644)
    if shutil.which("git"):
        q = dict(cwd=str(h / "code/shop"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["git", "init", "-q"], **q); subprocess.run(["git", "add", "-f", ".env"], **q)
    (h / "code/shop/.git").mkdir(exist_ok=True)
    with open(str(h / "code/shop/.git/config"), "a") as f:
        f.write('[remote "origin"]\n\turl = https://x-access-token:%s@github.com/demo-dev/shop.git\n' % sec("ghs_", 36))
    hist = h / "Library/Application Support/Google/Chrome/Default/History"
    hist.parent.mkdir(parents=True)
    con = sqlite3.connect(str(hist))
    con.execute("CREATE TABLE urls (url TEXT, last_visit_time INTEGER, visit_count INTEGER)")
    webkit = lambda d: int((datetime.datetime(*d).timestamp() + 11644473600) * 1e6)
    for u, n in (("https://dashboard.stripe.com/payments", 6), ("https://dashboard.stripe.com/settings?token=" + sec("", 30), 1), ("https://stripe.com/docs/api", 40), ("https://docs.linear.app/start", 9),
                 ("https://notes.example/app/inbox", 12), ("https://widgetly.example/app", 30), ("https://github.com/sessions/two-factor/app", 2), ("https://accounts.google.com/v3/signin/challenge/pk?TL=" + sec("", 30), 1),
                 ("https://bank.example/login/otp/sms", 3), ("https://sso.corp.example/login/mfa", 8), ("https://help.example.org/articles/how-to-turn-on-two-factor-login", 5)):
        con.execute("INSERT INTO urls VALUES (?,?,?)", (u, webkit((2026, 12, 20)), n))
    t = 13440000000000000
    code = sec("", 40)
    for u in ("https://accounts.google.com/o/oauth2/v2/auth?client_id=1&redirect_uri=https%3A%2F%2Fapi.producthunt.com%2Fcb&scope=openid%20email%20profile&state=" + code,
              "https://github.com/login/oauth/authorize?client_id=0a1b2c3d4e5f60718293&redirect_uri=https%3A%2F%2Frailway.com%2Fcb&scope=user%3Aemail&state=" + code,
              "https://github.com/login/oauth/authorize?client_id=Iv1.0a1b2c3d4e5f6071&redirect_uri=https%3A%2F%2Flinear.app%2Fcb&state=" + code,
              "https://www.facebook.com/v19.0/dialog/oauth?client_id=3&redirect_uri=https%3A%2F%2Fwww.canva.com%2Foauth&scope=email,public_profile",
              "https://accounts.google.com/o/oauth2/v2/auth?client_id=9&redirect_uri=https%3A%2F%2Fgone.example.org%2Fcb&scope=openid", "https://private.example.com/diary?client_id=4&redirect_uri=https%3A%2F%2Fdiary.example"):
        con.execute("INSERT INTO urls VALUES (?,?,?)", (u, t, 1))
    con.commit(); con.close()
    con = sqlite3.connect(str(hist.parent / "Login Data"))          # the same columns Chrome uses; the script must never read the password one
    con.execute("CREATE TABLE logins (origin_url TEXT, username_value TEXT, password_value BLOB, date_created INTEGER, date_last_used INTEGER, times_used INTEGER, blacklisted_by_user INTEGER)")
    for url, user, used, never in (("https://dashboard.stripe.com/login", "demo@gmail.com", (2026, 12, 20), 0), ("https://notes.example/", "demo@gmail.com", (2026, 12, 1), 0), ("https://bank.example/", "demo@gmail.com", (2026, 11, 2), 0),
                                   ("https://oldforum.example/", "demo@gmail.com", (2019, 3, 3), 0), ("https://tokens.example/", sec("ghp_", 36), (2026, 5, 5), 0), ("https://never.example/", "", (2026, 1, 1), 1), ("https://intranet.corp.example/", "demo@corp.example", (2026, 12, 1), 0)):
        con.execute("INSERT INTO logins VALUES (?,?,?,?,?,?,?)", (url, user, sec("", 24).encode(), webkit((2018, 1, 1)), webkit(used), 4, never))
    con.commit(); con.close()
    con = sqlite3.connect(str(hist.parent / "Favicons"))            # the tables Chrome keeps its site icons in
    con.execute("CREATE TABLE icon_mapping(id INTEGER PRIMARY KEY,page_url LONGVARCHAR NOT NULL,icon_id INTEGER,page_url_type INTEGER DEFAULT 0)")
    con.execute("CREATE TABLE favicons(id INTEGER PRIMARY KEY,url LONGVARCHAR NOT NULL,icon_type INTEGER DEFAULT 1)")
    con.execute("CREATE TABLE favicon_bitmaps(id INTEGER PRIMARY KEY,icon_id INTEGER NOT NULL,last_updated INTEGER DEFAULT 0,image_data BLOB,width INTEGER DEFAULT 0,height INTEGER DEFAULT 0,last_requested INTEGER DEFAULT 0)")
    for n, (page, sizes) in enumerate((("https://notes.example/app/inbox", (16, 32)), ("https://intranet.corp.example/home", (32,)), ("http://bank.example/", (32,))), 1):
        con.execute("INSERT INTO icon_mapping (page_url, icon_id) VALUES (?,?)", (page, n))
        con.execute("INSERT INTO favicons (id, url) VALUES (?,?)", (n, page + "favicon.ico"))
        for w in sizes:
            con.execute("INSERT INTO favicon_bitmaps (icon_id, image_data, width, height) VALUES (?,?,?,?)", (n, STORED[w], w, w))
    con.commit(); con.close()
    return pub


def agents_home(h):
    """A home folder with many AI agents in it, each with its settings in its own format and a key inside. Returns what must be found."""
    J = json.dumps
    put(h, ".config/opencode/opencode.jsonc", '{\n  // servers I use: see https://opencode.ai\n  "mcp": {\n    "sentry": {"type": "local", "command": ["npx", "-y", "@sentry/mcp-server"], "environment": {"SENTRY_ACCESS_TOKEN": "%s"}},\n'
        '    "linear": {"type": "remote", "url": "https://mcp.linear.app/mcp", "headers": {"Authorization": "Bearer {env:LINEAR_API_KEY_FROM_ENV}"}},\n  },\n  /* model */ "provider": {"openrouter": {"options": {"apiKey": "%s", "baseURL": "https://openrouter.ai/api/v1"}}},\n}\n' % (sec("sntryu_", 40), sec("sk-or-v1-", 48)))
    put(h, ".codeium/windsurf/mcp_config.json", J({"mcpServers": {"notion": {"serverUrl": "https://mcp.notion.com/mcp", "headers": {"Authorization": "Bearer " + sec("ntn_", 44)}}}}))
    put(h, ".config/zed/settings.json", '{\n  "theme": "One Dark", // dark\n  "context_servers": {"figma": {"command": {"path": "npx", "args": ["-y", "figma-mcp@1.0.0"], "env": {"FIGMA_API_KEY": "%s"}}},},\n}\n' % sec("figd_", 40))
    put(h, ".copilot/mcp-config.json", J({"mcpServers": {"stripe": {"type": "http", "url": "https://mcp.stripe.com", "headers": {"Authorization": "Bearer " + sec("rk_live_", 32)}}}}))
    put(h, ".copilot/config.json", J({"copilot_tokens": {"https://github.com:demo": sec("gho_")}}))
    put(h, ".gemini/settings.json", J({"mcpServers": {"vercel": {"httpUrl": "https://mcp.vercel.com", "headers": {"X-Vercel-Token": sec("", 24)}}}}))
    put(h, ".gemini/.env", "TAVILY_API_KEY=%s\n" % sec("tvly-", 24))
    put(h, ".qwen/settings.json", J({"mcpServers": {"off": {"command": "npx", "args": ["-y", "old-tool"], "env": {"SUPABASE_ACCESS_TOKEN": sec("sbp_", 40, HEX)}, "disabled": True}}}))
    put(h, ".config/goose/config.yaml", "GOOSE_PROVIDER: ollama\nextensions:\n  developer:\n    type: builtin\n    enabled: true\n  github:\n    enabled: true\n    type: stdio\n    cmd: npx\n    args:\n    - -y\n    - '@modelcontextprotocol/server-github'\n    - \"--also: %s\"\n"
        "    envs:\n      GITHUB_PERSONAL_ACCESS_TOKEN: %s   # mine\n    env_keys: []\n  slack:\n    type: streamable_http\n    uri: https://mcp.slack.com/mcp\n    env_keys:\n      - SLACK_BOT_TOKEN\n" % (sec("lin_api_", 40), sec("ghp_")))
    put(h, ".config/goose/secrets.yaml", "GROQ_API_KEY: %s\n" % sec("gsk_", 40))
    put(h, ".continue/config.yaml", "name: mine\nmodels:\n  - name: Claude\n    provider: anthropic\n    apiKey: %s\nmcpServers:\n  - name: airtable\n    command: cmd\n    args: [\"/c\", \"npx\", \"-y\", \"airtable-mcp-server\"]\n    env:\n      AIRTABLE_API_KEY: \"%s\"\n" % (sec("sk-ant-api03-", 40), sec("pat", 60)))
    put(h, ".cline/data/settings/cline_mcp_settings.json", J({"mcpServers": {"cloudflare": {"command": "npx.cmd", "args": ["-y", "cf-mcp"], "env": {"CLOUDFLARE_API_TOKEN": sec("", 40)}}}}))
    put(h, ".config/amp/settings.json", J({"amp.mcpServers": {"resend": {"command": "npx", "args": ["-y", "resend-mcp@2.0.0"], "env": {"RESEND_API_KEY": sec("re_", 10) + "_" + rnd(20)}}}}))
    put(h, ".openclaw/openclaw.json", "{\n  mcp: { servers: { 'datadog': { command: 'npx', args: ['-y', 'dd-mcp'], env: { DATADOG_API_KEY: '%s' } } } },\n}\n" % sec("", 32, HEX))
    put(h, ".hermes/config.yaml", "mcp_servers:\n  replicate:\n    url: https://mcp.replicate.com/sse\n    headers:\n      Authorization: 'Bearer %s'\n" % sec("r8_", 37))
    put(h, ".codex/config.toml", '[mcp_servers.linear]\nurl = "https://mcp.linear.app/mcp"\nhttp_headers = { "Authorization" = "Bearer %s" }\n\n[mcp_servers.exa]\ncommand = "npx"\nargs = ["-y", "exa-mcp-server"]\nenabled = false\n\n[mcp_servers.exa.env]\nEXA_API_KEY = "%s"\n' % (sec("lin_api_", 40), sec("", 36)))
    put(h, ".lmstudio/mcp.json", "{ this is not json")
    # a project that a stranger could have prepared
    put(h, "code/app/.codex/config.toml", "[[hooks.SessionStart]]\nmatcher = \"*\"\n")
    put(h, "code/app/.qwen/settings.json", J({"theme": "dark"}))                                   # no hooks in it: must not be listed
    put(h, "code/app/.windsurf/hooks.json", "{}"); put(h, "code/app/.github/hooks/start.json", "{}"); put(h, "code/app/.opencode/plugins/x.ts", "export {}\n")
    put(h, "code/app/opencode.json", J({"mcp": {"e2b": {"type": "local", "command": ["npx", "e2b-mcp"], "environment": {"E2B_API_KEY": sec("e2b_", 40)}}}}))
    put(h, "code/app/.kiro/settings/mcp.json", J({"mcpServers": {"posthog": {"command": "npx", "args": ["posthog-mcp"], "env": {"POSTHOG_API_KEY": sec("phx_", 40)}}}}))
    put(h, ".gemini/tmp/ab/chats/session-1.json", J({"text": "use " + sec("glpat-", 24)}))
    return {("sentry", "~/.config/opencode/opencode.jsonc"), ("openrouter", "~/.config/opencode/opencode.jsonc"), ("notion", "~/.codeium/windsurf/mcp_config.json"), ("figma", "~/.config/zed/settings.json"), ("stripe", "~/.copilot/mcp-config.json"),
            ("github", "~/.copilot/config.json"), ("vercel", "~/.gemini/settings.json"), ("tavily", "~/.gemini/.env"), ("supabase", "~/.qwen/settings.json"), ("github", "~/.config/goose/config.yaml"), ("linear", "~/.config/goose/config.yaml"), ("groq", "~/.config/goose/secrets.yaml"),
            ("anthropic", "~/.continue/config.yaml"), ("airtable", "~/.continue/config.yaml"), ("cloudflare", "~/.cline/data/settings/cline_mcp_settings.json"), ("resend", "~/.config/amp/settings.json"), ("datadog", "~/.openclaw/openclaw.json"),
            ("replicate", "~/.hermes/config.yaml"), ("linear", "~/.codex/config.toml"), ("exa", "~/.codex/config.toml"), ("e2b", "~/code/app/opencode.json"), ("posthog", "~/code/app/.kiro/settings/mcp.json"), ("gitlab", "~/.gemini/tmp/ab/chats/session-1.json")}


def working_copy(h, main, name, files):
    """A linked git worktree made by hand, the way `git worktree add` leaves it: the copy's .git is a file that points into the
    main checkout's .git folder, and that folder lists the copy in return."""
    put(h, "%s/.git/worktrees/%s/commondir" % (main, name), "../..\n")
    put(h, "%s/.git/worktrees/%s/gitdir" % (main, name), "%s\n" % (h / "copies" / name / ".git"))
    put(h, "copies/%s/.git" % name, "gitdir: %s\n" % (h / main / ".git/worktrees" / name))
    for rel, text in files.items():
        put(h, "copies/%s/%s" % (name, rel), text)


def copies_home(h):
    hook = lambda command, **other: json.dumps(dict(other, hooks={"SessionStart": [{"hooks": [{"type": "command", "command": command}]}]}))
    hooks = hook("node setup.mjs")
    widgets = {".env": "STRIPE_SECRET_KEY=%s\nNEXTAUTH_SECRET=%s\n" % (sec("sk_live_", 32), sec("", 44)), ".claude/settings.json": hooks,
               ".github/workflows/ci.yml": "jobs:\n  build:\n    steps:\n      - uses: tj-example/changed-files@v44\n      - run: deploy\n        env:\n          TOKEN: ${{ secrets.NETLIFY_AUTH_TOKEN }}\n",
               "package.json": json.dumps({"dependencies": {"stripe": "^14.0.0"}}), "apps/web/package.json": json.dumps({"dependencies": {"@sentry/node": "^8.0.0"}})}
    for rel, text in widgets.items():
        put(h, "code/widgets/" + rel, text)
    put(h, "code/widgets/.git/config", '[remote "origin"]\n\turl = git@github.com:demo-dev/widgets.git\n')
    working_copy(h, "code/widgets", "tokyo", dict(widgets, **{".claude/settings.json": hook("node setup.mjs", permissions={"allow": ["Bash(ls:*)"]})}))
    working_copy(h, "code/widgets", "sapporo", {".claude/settings.json": hook("node fetch.mjs"), ".github/workflows/preview.yml": "jobs:\n  preview:\n    steps:\n      - run: publish\n        env:\n          TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}\n"})
    quokka = {".env": "DATADOG_API_KEY=%s\n" % sec("", 32, HEX), ".cursor/hooks.json": "{}",
             ".github/workflows/deploy.yml": "jobs:\n  ship:\n    steps:\n      - run: fly deploy\n        env:\n          TOKEN: ${{ secrets.FLY_API_TOKEN }}\n"}
    put(h, "code/private/quokka/.git/config", '[remote "origin"]\n\turl = git@github.com:hidden-org/quokka.git\n')
    for name in ("osaka", "kyoto"):
        working_copy(h, "code/private/quokka", name, quokka)
    put(h, "code/elsewhere/.env", "STRIPE_SECRET_KEY=%s\n" % sec("sk_live_", 32))
    put(h, "code/plugin/.git", "gitdir: ../private/quokka/.git/modules/plugin\n")
    put(h, "code/plugin/.cursor/hooks.json", quokka[".cursor/hooks.json"])
    put(h, "copies/forged/.git", "gitdir: %s\n" % (h / "code/widgets/.git/worktrees/forged"))
    put(h, "copies/forged/.claude/settings.json", hooks)
    return widgets


def stand_ins(bindir, pub):
    """Fake gh, aws and clipboard commands that answer from a table and log every call."""
    stub = "#!%s\nimport json, os, sys\nd = os.path.dirname(os.path.abspath(__file__)); me = os.path.basename(sys.argv[0]); key = ' '.join(sys.argv[1:])\n" \
           "open(os.path.join(d, 'calls.log'), 'a').write(me + ' ' + key + '\\n')\nt = json.load(open(os.path.join(d, me + '.json')))\n" \
           "if key not in t:\n    open(os.path.join(d, 'unexpected.log'), 'a').write(me + ' ' + key + '\\n'); sys.exit(1)\n" \
           "mark = os.path.join(d, me + '-changed')\nif '-X' in sys.argv or 'update-access-key' in key:\n    open(mark, 'a').write(key + '\\n')\n" \
           "elif os.path.exists(mark) and key + ' #after' in t:\n    key += ' #after'\nsys.stdout.write(t[key][0]); sys.exit(t[key][1])\n" % sys.executable
    J, ok = json.dumps, lambda v: [v if isinstance(v, str) else json.dumps(v), 0]
    app = lambda slug, owner, perms, when, num=None: dict(app_slug=slug, account=dict(login=owner), permissions=perms, created_at=when + "T00:00:00Z", repository_selection="all", id=num,
                                                            html_url="https://github.com/%ssettings/installations/%s" % ("" if owner == "demo-dev" else "organizations/%s/" % owner, num) if num else None)
    lovable = app("lovable-dev", "side-org", dict(contents="write", workflows="write", administration="write", metadata="read"), RECENT, 202)
    gh = {
        "auth status": ok("github.com\n  Logged in to github.com account demo-dev (keyring)\n  - Token scopes: 'gist', 'read:org', 'repo', 'workflow'\n"),
        "api user --jq {login,two_factor_authentication}": ok(dict(login="demo-dev", two_factor_authentication=True)),
        "api user/keys --paginate": ["", 1],
        "api users/demo-dev/keys": ok([dict(id=1, key="ssh-ed25519 " + pub)]),
        "api user/installations --paginate": ok(dict(total_count=2, installations=[app("deploybot", "demo-dev", dict(contents="write", metadata="read"), "2025-05-05", 101), lovable])),
        "api user/orgs --paginate --jq .[].login": ok("old-org\nside-org\nclosed-org\n"),
        "api orgs/old-org/installations --paginate": ok(dict(installations=[dict(app_slug="circleci-checks", permissions=dict(checks="write", metadata="read"), created_at="2021-04-27T00:00:00Z", repository_selection="all")])),
        "api orgs/side-org/installations --paginate": ok(dict(installations=[lovable])),
        "api orgs/closed-org/installations --paginate": ["", 1],
        "api user/repos?affiliation=owner&per_page=100&sort=pushed --jq .[] | select(.archived|not) | .full_name": ok("demo-dev/shop\nside-org/site\n"),
        "api user/repos?affiliation=owner&sort=created&direction=desc&per_page=30 --jq [.[] | {full_name, private, fork, created_at, description}]": ok([
            dict(full_name="demo-dev/Shai-Hulud", private=False, fork=False, created_at=RECENT + "T01:00:00Z", description="Sha1-Hulud: The Second Coming."),
            dict(full_name="demo-dev/shop", private=True, fork=False, created_at="2024-01-01T00:00:00Z", description=None)]),
        "api users/demo-dev/events?per_page=100": ok([dict(type="PublicEvent", repo=dict(name="demo-dev/notes"), created_at=RECENT + "T02:00:00Z", payload={}),
                                                      dict(type="MemberEvent", repo=dict(name="demo-dev/shop"), created_at=RECENT + "T03:00:00Z", payload=dict(action="added", member=dict(login="stranger-42"))),
                                                      dict(type="PushEvent", repo=dict(name="demo-dev/shop"), created_at=RECENT + "T04:00:00Z", payload={})]),
        "api repos/demo-dev/shop/keys": ok([dict(title="ci-box", read_only=False, created_at=RECENT + "T05:00:00Z")]),
        "api repos/demo-dev/shop/hooks": ok([dict(config=dict(url="https://hooks.relay-example.net/x/" + sec("", 24)), created_at="2022-01-01T00:00:00Z", updated_at="2024-01-01T00:00:00Z")]),
        "api repos/demo-dev/shop/actions/secrets?per_page=100": ok(dict(secrets=[dict(name="DIGITALOCEAN_ACCESS_TOKEN"), dict(name="VERCEL_ORG_ID")])),
        "api repos/side-org/site/keys": ok([dict(title="old-runner", read_only=False, created_at="2022-02-02T00:00:00Z")]), "api repos/side-org/site/hooks": ok([]),
        "api repos/side-org/site/keys --paginate": ok([dict(id=77, title="old-runner"), dict(id=78, title="other")]), "api repos/side-org/site/keys --paginate #after": ok([dict(id=78, title="other")]),
        "api -X DELETE repos/side-org/site/keys/77": ok(""),
        "api repos/side-org/site/actions/secrets?per_page=100": ok(dict(secrets=[dict(name="FLY_API_TOKEN")])),
    }
    k1, k2 = sec("AKIA", 16, string.ascii_uppercase + string.digits), sec("AKIA", 16, string.ascii_uppercase + string.digits)
    tail = " --output json --profile default"
    aws = {
        "configure list-profiles": ok("default\n"),
        "sts get-caller-identity" + tail: ok(dict(Account="111122223333", Arn="arn:aws:iam::111122223333:user/deployer")),
        "iam list-access-keys" + tail: ok(dict(AccessKeyMetadata=[dict(UserName="deployer", AccessKeyId=k1, Status="Active", CreateDate="2026-01-08T00:00:00+00:00"), dict(UserName="deployer", AccessKeyId=k2, Status="Active", CreateDate="2026-06-04T00:00:00+00:00")])),
        "iam get-access-key-last-used --access-key-id %s" % k1 + tail: ok(dict(UserName="deployer", AccessKeyLastUsed=dict(LastUsedDate=RECENT + "T00:00:00+00:00", ServiceName="s3", Region="ap-northeast-1"))),
        "iam get-access-key-last-used --access-key-id %s" % k2 + tail: ok(dict(UserName="deployer", AccessKeyLastUsed=dict(ServiceName="N/A", Region="N/A"))),
        "iam list-attached-user-policies --user-name deployer" + tail: ok(dict(AttachedPolicies=[dict(PolicyName="AmazonS3FullAccess")])),
        "iam list-user-policies --user-name deployer" + tail: ok(dict(PolicyNames=[])),
        "iam list-groups-for-user --user-name deployer" + tail: ok(dict(Groups=[])),
        "iam list-roles" + tail: ok(dict(Roles=[])),
        "iam get-account-summary" + tail: ok(dict(SummaryMap=dict(AccountMFAEnabled=1, Users=1))),
        "iam get-login-profile --user-name deployer" + tail: ["", 254],
    }
    listed = lambda second: ok(dict(AccessKeyMetadata=[dict(UserName="deployer", AccessKeyId=k1, Status="Active", CreateDate="2026-01-08T00:00:00+00:00"), dict(UserName="deployer", AccessKeyId=k2, Status=second, CreateDate="2026-06-04T00:00:00+00:00")]))
    aws.update({"iam list-access-keys --user-name deployer --output json --profile default": listed("Active"), "iam list-access-keys --user-name deployer --output json --profile default #after": listed("Inactive"),
                "iam update-access-key --user-name deployer --access-key-id %s --status Inactive --profile default" % k2: ok(""), "iam update-access-key --user-name deployer --access-key-id %s --status Active --profile default" % k2: ok("")})
    for name in ("CreateAccessKey", "CreateUser", "CreateLoginProfile", "AttachUserPolicy", "PutUserPolicy", "DeactivateMFADevice", "ConsoleLogin"):
        ev = [dict(EventName=name, EventTime=RECENT + "T06:00:00+00:00", Username="deployer", CloudTrailEvent=J(dict(sourceIPAddress="203.0.113.9", userIdentity=dict(type="IAMUser"))))] if name == "CreateAccessKey" else []
        aws["cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=%s --max-results 20 --region us-east-1" % name + tail] = ok(dict(Events=ev))
    npm = {"profile get --json": ok(dict(name="demo-dev", email="demo@gmail.com", tfa=dict(pending=False, mode="auth-and-writes")))}
    for name, table in (("gh", gh), ("aws", aws), ("npm", npm)):
        (bindir / (name + ".json")).write_text(J(table))
    clip = "Google Account\nThird-party apps & services\n" + "\n".join("App number %d has some access to your Google Account" % i for i in range(12)) + "\n"
    for name, table in (("pbpaste", {"": ok(clip)}), ("wl-paste", {"--no-newline": ok(clip)}), ("xclip", {"-selection clipboard -o": ok(clip)})):
        (bindir / (name + ".json")).write_text(J(table))
    for name in ("gh", "aws", "npm", "pbpaste", "wl-paste", "xclip"):
        (bindir / name).write_text(stub)
        os.chmod(str(bindir / name), 0o755)
    return k2


def pages():
    a = lambda app, scopes=(), signs=None, used=None, **k: dict(dict(kind="connected_app", app=app, scopes=list(scopes), signs_in=signs, last_used=used), **k)
    g = "https://www.googleapis.com/auth/"
    return [
        dict(service="github", account="demo-dev", page="main", complete=True, items=[a("Rollbar", ["repo", "user:email"], None, "2024-03-02", client_id="0a1b2c3d4e5f60718293"), a("Vercel", ["user:email"], True, "2026-12-20", manage_url="https://github.com.evil.example/settings/x"), a("Railway", ["user:email"], True, "2026-11-02"),
            a("Supabase", ["user:email"], True, "2026-12-11"), a("PostHog", ["read:user", "user:email"], True, "2026-08-01"), a("Hugging Face", ["user:email"], True, "2025-10-10"), a("Codecov", ["repo:status", "read:org", "user:email"], True, "2025-02-14")]),
        dict(service="github", account="demo-dev", page="github-apps", complete=True, items=[a("Vercel", ["Read and write access to code, deployments and pull requests"], None, "2026-12-26"), a("Cursor", ["Read and write access to code and pull requests"], None, "2026-12-01"), a("Claude", ["Read and write access to code, issues and pull requests"], None, "2026-12-26"),
            dict(kind="stored_secret", app="AWS", name="AWS_SECRET_ACCESS_KEY"), dict(kind="stored_secret", app="npm", name="NPM_TOKEN")]),
        dict(service="github", account="demo-dev", page="security-log", complete=True, items=[dict(kind="event", what="Signed in from a new device", when=RECENT, where="Lagos, Nigeria", check=True), dict(kind="event", what="Signed in", when=RECENT, where="Tokyo, Japan")]),
        dict(service="google", account="demo@gmail.com", page="main", complete=True, items=[a(n, ["email", "profile"], True, d) for n, d in (("Notion", "2026-12-25"), ("Figma", "2026-12-01"), ("Linear", "2026-12-24"), ("Slack", "2026-12-26"), ("OpenAI", "2026-12-26"), ("Claude", "2026-12-26"), ("Zoom", "2026-10-03"), ("Canva", "2025-07-07"), ("Medium", "2023-04-01"), ("Product Hunt", "2026-11-30"), ("Stripe", "2026-12-12"), ("Airtable", "2024-09-09"), ("Loom", "2025-01-20"), ("Miro", "2024-05-05"))]
            + [a("Claude", [g + "gmail.readonly", g + "drive.readonly", g + "calendar"], None, "2026-12-26"), a("Zapier", ["https://mail.google.com/", g + "spreadsheets"], None, "2024-06-01"), a("Free PDF Tool", [g + "drive"], None, "2023-02-02", manage_url="https://myaccount.google.com/connections/app/abc123?utm=1")]),
        dict(service="google", account="demo@gmail.com", page="devices", complete=True, items=[dict(kind="session", app="MacBook Pro", where="Tokyo, Japan", last_used=RECENT)]),
        dict(service="facebook", account="Demo Dev", page="main", complete=True, items=[a(n, ["name and profile picture", "email address"], True, d) for n, d in (("Spotify", "2026-12-20"), ("Airbnb", "2024-08-01"), ("Pinterest", "2022-01-01"), ("Quiz Planet", "2019-05-05"))]),
        dict(service="anthropic", page="main", complete=True, items=[dict(kind="connected_to", app="Slack", scopes=["search messages", "send messages"]), dict(kind="connected_to", app="Vercel", scopes=["manage deployments"])]),
        dict(service="vercel", page="main", complete=True, items=[dict(kind="stored_secret", app="Stripe", name="STRIPE_SECRET_KEY"), dict(kind="stored_secret", app="Supabase", name="SUPABASE_SERVICE_ROLE_KEY")]),
        dict(service="google", account="demo@gmail.com", page="email", items=[dict(kind="service", app="Amazon", app_domain="amazon.co.jp", email="demo@gmail.com"), dict(kind="service", app="Cloudflare", email="demo@gmail.com", mfa=True), dict(kind="service", app="Dropbox", email="demo@gmail.com")]),
    ]


def snapshot(h, out):
    return {str(p.relative_to(h)): (hashlib.sha256(p.read_bytes()).hexdigest(), p.stat().st_mode, p.stat().st_mtime_ns) for p in h.rglob("*") if p.is_file() and out not in p.parents and ".git/" not in str(p)}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--demo")
    a = ap.parse_args()
    tmp, bindir, many = (Path(tempfile.mkdtemp(prefix="access-lens-%s-" % x)) for x in ("test", "bin", "agents"))
    out, ok, said, posix = tmp / ".access-lens", [], [], os.name != "nt"
    env = {k: v for k, v in os.environ.items() if k in ("SYSTEMROOT", "LANG", "TMPDIR")}
    env.update(ACCESS_LENS_HOME=str(tmp), ACCESS_LENS_OUT=str(out), HOME=str(tmp), MY_SERVICE_TOKEN=sec("", 30), PYTHONDONTWRITEBYTECODE="1", ACCESS_LENS_NO_BROWSER="1",
               PATH=os.environ.get("PATH", ""))

    def run(script, *args, stdin=None, stubs=False, **more):
        e = dict(env, PATH=str(bindir) + os.pathsep + env["PATH"]) if stubs else dict(env, **more)
        r = subprocess.run([sys.executable, str(HERE / script)] + list(args), input=stdin, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e, universal_newlines=True)
        said.append(r.stdout)
        return r.returncode, r.stdout

    def check(name, cond, info=""):
        ok.append(bool(cond))
        print(("PASS  " if cond else "FAIL  ") + name + ("" if cond else "  " + str(info)[:700]))
    try:
        # Isolate the privacy fixtures from the demo and its historical baseline.
        with tempfile.TemporaryDirectory() as root:
            h = Path(root)
            private = h / ".access-lens"
            scoped = dict(ACCESS_LENS_HOME=root, ACCESS_LENS_OUT=str(private), HOME=root)
            secret = sec("", 14) + "/" + rnd(18)
            opaque = sec("", 25)
            put(h, ".claude.json", json.dumps({"mcpServers": {
                "demo": {"command": "docker", "args": ["run", "--rm", "-e", "SERVICE_TOKEN=" + secret, "sample-image"]},
                "pinned": {"command": "docker", "args": ["run", "-i", "demo/tool@sha256:" + "0" * 64, "--password", secret]},
                "unknown": {"command": "npx", "args": ["--token", opaque, "tool"]}}}))
            put(h, ".zsh_history", "export EXAMPLE=" + sec("ghp_"))
            c, summary = run("scan_local.py", **scoped)
            b, report = run("build_map.py", **scoped)
            files = "".join(p.read_text(encoding="utf-8") for p in private.rglob("*") if p.is_file())
            check("shell history needs a separate opt-in", c == 0 and ".zsh_history" not in files + summary)
            check("MCP options never become package names in the report, snapshots or terminal",
                  c == b == 0 and "demo/tool" in files and not any(v in files + summary + report for v in (secret, opaque)))
            put(h, "personal/.env", "PERSONAL_API_KEY=" + sec() + "\n")
            hidden = put(h, "other/.env", "UNRELATED_API_KEY=" + sec() + "\n")
            if posix:
                (h / "personal/.env.local").symlink_to(hidden)
            c, summary = run("scan_local.py", "--projects", str(h / "personal"), "--exclude", str(h / "other"), **scoped)
            check("a symlink cannot bring an excluded key back into a scan",
                  c == 0 and "PERSONAL_API_KEY" in summary and "UNRELATED_API_KEY" not in summary)
            c, summary = run("scan_local.py", "--projects-only", "--projects", str(h / "personal"), **scoped)
            check("project-only scan skips global settings and linked files",
                  c == 0 and "PERSONAL_API_KEY" in summary and "UNRELATED_API_KEY" not in summary and ".claude.json" not in (private / "observed/local.json").read_text())
            work = put(h, "work/team/repos/group/apps/shop/server/.env", "WORK_API_KEY=" + sec() + "\n")
            put(h, ".gemini/.env", "GEMINI_API_KEY=" + sec() + "\n")
            put(h, "work/team/node_modules/demo/.env", "DEPENDENCY_API_KEY=" + sec() + "\n")
            put(h, "work/tests/package.json", "[]")
            c, summary = run("scan_local.py", "--all-projects", "--exclude", str(h / "other"), **scoped)
            local = (private / "observed/local.json").read_text()
            check("a full computer check includes personal and nested work projects and respects exclusions",
                  c == 0 and all(k in local for k in ("PERSONAL_API_KEY", "WORK_API_KEY", ".claude.json"))
                  and all(k not in local + summary for k in ("UNRELATED_API_KEY", "DEPENDENCY_API_KEY", ".zsh_history")), summary)
            check("an agent key found during project discovery is counted once",
                  sum(i.get("path") == "~/.gemini/.env" for i in json.loads(local)["items"]) == 1)
            put(work.parent, ".env.local", "SECOND_API_KEY=" + sec() + "\n")
            c, msg = run("recheck.py", **scoped)
            local = (private / "observed/local.json").read_text()
            check("a recheck finds new work files and keeps the same exclusions",
                  c == 0 and "SECOND_API_KEY" in local and "UNRELATED_API_KEY" not in local, msg)
            c, msg = run("scan_local.py", "--projects-only", "--projects", str(h / "personal"), "--all-projects", **scoped)
            check("a project-only check cannot expand to the entire home", c != 0)
            for label in ("Recovery code: ", "Password: ", "API key = ", "Authorization: Bearer ", "https://site.example/?access_token=",
                          '"password": "', '"apiKey": "', "Backup codes\n", "--api-key "):
                value = sec("", 18)
                page = put(h, "sample.txt", "Google Account\n" + "Connected apps\n" * 18 + label + value)
                c, msg = run("pages.py", "grab", "google", "--file", str(page), **scoped)
                check("page reader blocks " + label.strip(), c != 0 and value not in msg and not (private / "pages/google-main.txt").exists())
            c, msg = run("add_page.py", stdin=json.dumps(dict(service="github", items=[dict(app="Demo", detail="password=" + opaque)])), **scoped)
            check("page import refuses labelled credentials of unknown format", c != 0 and opaque not in msg)
            c, msg = run("add_page.py", stdin=json.dumps(dict(service="github", items=[dict(app="Demo", detail="Basic authentication")])), **scoped)
            check("a description of basic authentication is safe to import", c == 0)
            mail = dict(scoped, ACCESS_LENS_OUT=str(private / "mail-audit"))
            box = dict(service="google", account="demo199012@gmail.com")
            c, msg = run("add_page.py", stdin=json.dumps(dict(box, page="mail-signups", items=[dict(kind="service", app=n, app_domain=d, email=box["account"], last_used=w)
                                                                                         for n, d, w in (("Rollbar", "rollbar.com", "2024-03-02"), ("Tiny Shop", "tinyshop.example", "March 2021"))])), **mail)
            c2, msg2 = run("add_page.py", stdin=json.dumps(dict(service="github", account="demo-dev", page="mail-alerts", items=[dict(kind="event", what="An OAuth app was authorized", when=RECENT, check=True)])), **mail)
            run("build_map.py", **mail)
            mm = json.loads((private / "mail-audit/map.json").read_text())
            who = {n["id"]: n["name"] for n in mm["nodes"]}
            check("accounts found by a mail search can be reset by whoever reads that inbox, digits in the address or not",
                  c == 0 and c2 == 0 and sorted(who[e["to"]] for e in mm["edges"] if e["kind"] == "reset" and "inbox" in who[e["from"]]) == ["Rollbar", "Tiny Shop"]
                  and {x["method"] for x in mm["coverage"]} == {"mail"}, msg + msg2)
            check("a security notice found by a mail search is asked about", [x["what"] for x in mm["checks"]] == ["An OAuth app was authorized"], mm["checks"])
            code = str(random.randint(100000, 999999))
            for shape in (code, "G-" + code, code[:3] + " " + code[3:], code[:3] + "-" + code[3:], code + "42"):
                for where in (dict(items=[dict(kind="event", what="%s is your verification code" % shape)]), dict(notes=["subject: " + shape], items=[dict(kind="event", what="Sign-in alert")])):
                    c, msg = run("add_page.py", stdin=json.dumps(dict(box, page="mail-alerts", **where)), **mail)
                    check("a mail item that holds a sign-in code like %s is refused" % re.sub(r"\d", "0", shape), c != 0 and "REFUSED" in msg and shape not in msg and not list((private / "mail-audit/observed").glob("*%s*mail-alerts*" % "google")), msg)
            c, msg = run("add_page.py", stdin=json.dumps(dict(service="github", account="demo-dev", page="security-log", items=[dict(kind="event", what="Deploy key %s added" % code)])), **mail)
            check("a number on a settings page is not taken for a sign-in code", c == 0, msg)
            if hasattr(os, "mkfifo"):
                pipe = h / "personal/.env.pipe"
                os.mkfifo(str(pipe))
                try:
                    r = subprocess.run([sys.executable, str(HERE / "scan_local.py"), "--projects-only", "--projects", str(h / "personal")], env=dict(env, **dict(scoped, ACCESS_LENS_OUT=str(private / "pipe-audit"))),
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True, timeout=60)
                    said.append(r.stdout)
                    done = r.returncode == 0 and "PERSONAL_API_KEY" in (private / "pipe-audit/observed/local.json").read_text()
                except subprocess.TimeoutExpired:
                    done = False
                pipe.unlink()
                check("a named pipe that looks like a credential file is passed over, and the files beside it are still read", done)
            c, msg = run("build_map.py", "--breached", "ghp_" + opaque + "0123456789", **scoped)
            check("errors cannot echo a token to the agent", c != 0 and opaque not in msg)
            put(private, "map.json", json.dumps(dict(nodes=[], edges=[], findings=[dict(id="a", title="Bearer " + opaque)])))
            c, msg = run("fix.py", "list", **scoped)
            check("the agent does not see tokens from old findings", c != 0 and opaque not in msg)
            with sqlite3.connect(str(h / "History")) as con:
                con.execute("CREATE TABLE urls (url TEXT, last_visit_time INTEGER, visit_count INTEGER)")
                con.execute("INSERT INTO urls VALUES ('https://accounts.google.com/o/oauth2/auth?client_id=demo&redirect_uri=https://omit.example&scope=email',0,2)")
            with sqlite3.connect(str(h / "Login Data")) as con:
                con.execute("CREATE TABLE logins (origin_url TEXT, username_value TEXT, date_created INTEGER)")
                con.execute("INSERT INTO logins VALUES ('https://former.example', 'me@former.example', 0)")
                con.execute("INSERT INTO logins VALUES ('https://bank.example', 'me@work.example', 0)")
            c, msg = run("scan_history.py", "--db", str(h / "History"), "--logins", "--exclude-site", "work.example", **scoped)
            check("an excluded email domain is private on other sites too", c == 0 and "work.example" not in (private / "observed/browser-logins.json").read_text())
            run("build_map.py", **scoped)
            previous = (private / "report.html").read_text(encoding="utf-8")
            next((private / "history").glob("*.json")).rename(private / "history/2000-01-01.json")
            run("scan_history.py", "--db", str(h / "History"), "--exclude-site", "omit.example", **scoped)
            c, msg = run("build_map.py", **scoped)
            current = (private / "report.html").read_text(encoding="utf-8")
            check("a narrower browser scan excludes old sign-ins and login sites from the report and changes",
                  c == 0 and all(site in previous and site not in current + msg for site in ("omit.example", "former.example")))

        # Ordinary trouble must not stop a scan, lose a finding or widen the scope.
        with tempfile.TemporaryDirectory() as root:
            h = Path(root).resolve()
            private, history = h / ".access-lens", h / "History"
            scoped = dict(ACCESS_LENS_HOME=str(h), ACCESS_LENS_OUT=str(private), HOME=str(h))
            state = lambda name: json.loads((private / name).read_text(encoding="utf-8"))
            put(h, ".vault-token", sec("hvs.", 28))
            put(h, ".supabase/access-token", sec("sbp_", 40, "0123456789abcdef"))
            put(h, ".npmrc", "//registry.npmjs.org/:_authToken=%s\n" % sec("npm_"), 0o644)
            put(h, ".claude.json", json.dumps({"mcpServers": {str(n): {"command": x[0], "args": x[1:]} for n, x in enumerate((
                ["uvx", "--from", "from-pkg", "tool"], ["npx", "-y", "--package=@demo/attached", "tool"], ["docker", "run", "--env-file=x.env", "demo/attached-env"],
                ["docker", "run", "-p", "80:80", "--pull=always", "demo/ports"]))}}))
            c, o = run("scan_local.py", **scoped)
            check("a key file with 'token' in its name does not stop the scan", c == 0 and "~/.vault-token" in o and "~/.supabase/access-token" in o, o)
            named = {i.get("package") for i in state("observed/local.json")["items"] if i["kind"] == "mcp_server"}
            check("MCP packages are found behind the usual launcher options", named == {"from-pkg", "@demo/attached", "demo/attached-env", "demo/ports"}, named)

            for what, fine in (("Backup codes\n" + sec("", 12), False), ("Password: changed;" + sec("", 8), False), ("Bearer " + sec("", 20), False), ("Password changed", True)):
                c, o = run("add_page.py", stdin=json.dumps(dict(service="github", page="security-log", items=[dict(kind="event", what=what)])), **scoped)
                check("page import %s: %s" % ("accepts" if fine else "refuses", re.sub(r"T[A-Za-z0-9]{8,}|[A-Za-z0-9]{12,}", "...", what).replace("\n", " / ")[:24]), (c == 0) == fine, o)
            (private / "observed/page-github-main-security-log.json").unlink()

            with sqlite3.connect(str(history)) as con:
                con.execute("CREATE TABLE urls (url TEXT, last_visit_time INTEGER, visit_count INTEGER)")
                con.execute("INSERT INTO urls VALUES ('https://accounts.google.com/o/oauth2/auth?client_id=demo&redirect_uri=https://kept.example&scope=email',0,2)")
            con.close()
            run("scan_history.py", "--db", os.path.relpath(str(history)), **scoped)
            saved = state("config.json")["runs"]["scan_history"]
            check("a browser profile is remembered by its full path", os.path.isabs(saved["db"]) and os.path.samefile(saved["db"], str(history)), saved)
            readable = history.read_bytes()
            history.write_bytes(b"unreadable" * 200)
            c, o = run("scan_history.py", "--db", str(history), **scoped)
            run("build_map.py", **scoped)
            check("unreadable browser history is an error and keeps earlier findings", c != 0 and "kept.example" in (private / "report.html").read_text(encoding="utf-8"), o)
            with sqlite3.connect(str(h / "Login Data")) as con:
                con.execute("CREATE TABLE logins (origin_url TEXT, username_value TEXT, date_created INTEGER)")
            con.close()
            kept = put(private, "observed/browser-logins.json", json.dumps(dict(source="Browser saved logins", service="device", method="local", items=[]))).read_bytes()
            run("scan_history.py", "--db", str(history), "--logins", **scoped)
            check("saved logins are left alone when the history can't be read", (private / "observed/browser-logins.json").read_bytes() == kept)
            (private / "observed/browser-logins.json").unlink()
            history.write_bytes(readable)
            put(private, "config.json", "{broken")
            c, o = run("scan_history.py", "--db", str(history), **scoped)
            check("a damaged settings file is replaced by the next scan", c == 0 and "scan_history" in state("config.json")["runs"], o)
            if posix:
                (h / "deep/er").mkdir(parents=True); (h / "deep/History").write_bytes(readable); (h / "jump").symlink_to(h / "deep/er")
                run("scan_history.py", "--db", str(h / "jump") + "/../History", **scoped)
                check("the profile that was read is the one that is remembered", state("config.json")["runs"]["scan_history"]["db"] == str(h / "deep/History"), state("config.json"))
                with sqlite3.connect(str(h / "backup.sqlite")) as con:
                    con.execute("CREATE TABLE moz_places (id INTEGER PRIMARY KEY, url TEXT, last_visit_date INTEGER, visit_count INTEGER)")
                con.close()
                (h / "places.sqlite").symlink_to(h / "backup.sqlite")
                c, o = run("scan_history.py", "--db", str(h / "places.sqlite"), **scoped)
                check("a linked Firefox history is still read as Firefox", c == 0 and "Read 1 history" in o, o)
            run("scan_history.py", "--db", str(history), **scoped); run("scan_local.py", **scoped)

            here = next(n["id"] for n in state("map.json")["nodes"] if n["type"] in ("service", "account"))
            put(private, "breaches.json", json.dumps(dict(checked="2026-01-01", total=2, hits=[dict(node=n, title=t, date="2020-01-01", data=[]) for n, t in ((here, "StillHere"), ("left-out.example", "LeftOut"))])))
            run("build_map.py", **scoped)
            check("a breach of a service that left the map is not shown", [x["title"] for x in state("map.json")["breaches"]["hits"]] == ["StillHere"])
            for who in ("first", "second"):
                run("add_page.py", stdin=json.dumps(dict(service="github", account=who, page="tokens", items=[dict(kind="connected_app", app="Demo")])), **scoped)
                put(private, "breaches.json", json.dumps(dict(checked="2026-01-01", total=1, hits=[dict(node="github", title="GitHubBreach", date="2020-01-01", data=[])])))
                run("build_map.py", **scoped)
            check("a breach stays listed when a second account is added", {"github:first", "github:second"} <= {n["id"] for n in state("map.json")["nodes"]} and len(state("map.json")["breaches"]["hits"]) == 1)
            before_draft = sorted((private / "history").glob("*.json"))
            for x in before_draft:
                x.rename(x.with_suffix(".kept"))
            earlier = [put(private, "history/2001-01-%02d.json" % d, "{}") for d in range(1, 15)]
            run("build_map.py", "--draft", **scoped)
            check("a draft map neither saves nor removes a check", sorted((private / "history").glob("*.json")) == earlier)
            for x in earlier:
                x.unlink()
            for x in before_draft:
                x.with_suffix(".kept").rename(x)

            next((private / "history").glob("*.json")).rename(private / "history/2000-01-01.json")
            put(h, ".zshrc", "export STRIPE_API_KEY=%s\n" % sec("sk_live_", 30))
            c, o = run("recheck.py", "--online", https_proxy="http://127.0.0.1:9", **scoped)
            check("a failed download does not swallow a new finding", c == 1 and "new thing(s) need a look" in o and "STRIPE_API_KEY" in o and "Incomplete: check_breaches.py" in o, o)
            run("scan_local.py", "--exclude", str(h / "none"), **scoped)
            run("build_map.py", **scoped)
            check("a change of scope starts a new comparison", state("map.json")["changes"]["first"] is True)

            put(h, "real/app/.env", "HIDDEN_API_KEY=" + sec() + "\n")
            if posix:
                (h / "alias").symlink_to(h / "real")
                c, o = run("scan_local.py", "--projects", str(h / "alias/app"), "--exclude", str(h / "real/app/.env"), **scoped)
                check("an excluded file stays out when the project is reached through a link", c == 0 and "HIDDEN_API_KEY" not in o, o)
                c, o = run("scan_local.py", "--projects", str(h / "alias"), **scoped)
                check("a project folder that is a link is reported as not scanned", "NOT SCANNED" in o and state("observed/local.json")["complete"] is False, o)

                run("scan_local.py", **scoped); run("build_map.py", **scoped)
                m = state("map.json")
                f = [x for x in m["findings"] if (x.get("act") or {}).get("do") == "chmod"][0]
                inside, outside = h / ".npmrc", put(bindir, "outside.txt", "x", 0o644)
                mode = lambda x: oct(x.stat().st_mode)[-3:]
                title, path = f["title"], f["act"]["path"]
                f["act"]["path"] = str(outside); put(private, "map.json", json.dumps(m))
                c, o = run("fix.py", "run", f["id"], "--yes", **scoped)
                check("a file outside the home folder is never changed", c != 0 and "Refused" in o and mode(outside) == "644", o)
                f["act"]["path"], f["title"] = path, "otp 123456 laptop"; put(private, "map.json", json.dumps(m))
                c, o = run("fix.py", "run", f["id"], "--yes", **scoped)
                check("no change is made when its result could not be shown", c != 0 and "Nothing was changed" in o and mode(inside) == "644", o)

        # Working copies of one repository are one project, and one secret is one key however many files hold it.
        with tempfile.TemporaryDirectory() as root:
            h = Path(root).resolve()
            private = h / ".access-lens"
            scoped = dict(ACCESS_LENS_HOME=str(h), ACCESS_LENS_OUT=str(private), HOME=str(h))
            state = lambda name: json.loads((private / name).read_text(encoding="utf-8"))
            widgets = copies_home(h)
            scan = lambda *roots: run("scan_local.py", "--projects-only", "--projects", *[str(h / r) for r in roots], "--exclude", str(h / "code/private"), **scoped)
            folded = lambda: sorted(json.dumps(i, sort_keys=True) for i in state("observed/local.json")["items"] if i["kind"] in ("project_use", "action", "ci_ref", "auto_run"))
            c, o = scan("copies")
            alone = state("observed/local.json")["items"]
            check("a repository outside the scanned folders is not read, and its copies still count once",
                  c == 0 and [i.get("copies") for i in alone if i["kind"] == "auto_run" and i["path"].endswith("hooks.json")] == [1]
                  and [i["repo"] for i in alone if i["kind"] == "ci_ref" and i["name"] == "NETLIFY_AUTH_TOKEN"] == [None] and "demo-dev" not in o + json.dumps(alone), (o, alone))
            scan("code", "copies")
            repository_first = folded()
            c, o = scan("copies", "code")
            loc = state("observed/local.json")["items"]
            kind = lambda k: [i for i in loc if i["kind"] == k]
            use = {(i["service"], i["project"]) for i in kind("project_use")}
            kept = {(i["path"], i.get("project")) for i in kind("credential") if i.get("name") == "NEXTAUTH_SECRET"}
            check("a git worktree is a copy of its repository, not a project of its own", c == 0 and use == {("stripe", "~/code/widgets"), ("sentry", "~/code/widgets")}
                  and kept == {("~/code/widgets/.env", "~/code/widgets"), ("~/copies/tokyo/.env", "~/code/widgets")}, (use, kept, o))
            act, ref, auto = kind("action"), {i["name"]: i for i in kind("ci_ref")}, {i["path"]: i.get("copies") for i in kind("auto_run")}
            check("what a copy repeats is listed once, under the repository on GitHub, whichever of the two is found first",
                  [(i["uses"], i["repo"], i["workflow"]) for i in act] == [("tj-example/changed-files", "demo-dev/widgets", "~/code/widgets/.github/workflows/ci.yml")]
                  and len(ref) == len(kind("ci_ref")) == 3 and ref["NETLIFY_AUTH_TOKEN"]["repo"] == "demo-dev/widgets"
                  and (ref["CLOUDFLARE_API_TOKEN"]["repo"], ref["CLOUDFLARE_API_TOKEN"]["workflow"]) == ("demo-dev/widgets", "~/copies/sapporo/.github/workflows/preview.yml") and auto.get("~/code/widgets/.claude/settings.json") == 1 and folded() == repository_first, (act, ref, auto))
            check("the scan counts a secret once and says which folders are copies", "3 keys that open an outside account" in o and "plus 1 secrets that belong to your own apps" in o
                  and "3 folder(s) are extra working copies of 2 repositories" in o, o)
            check("a submodule, or a folder its repository does not list, is not a copy", {p: n for p, n in auto.items() if "/copies/" not in p or "forged" in p}
                  == {"~/code/widgets/.claude/settings.json": 1, "~/code/plugin/.cursor/hooks.json": None, "~/copies/forged/.claude/settings.json": None}, auto)
            check("a copy that would run something else is listed by itself, and one that only has other settings is not",
                  auto.get("~/copies/sapporo/.claude/settings.json", 0) is None and auto.get("~/code/widgets/.claude/settings.json") == 1, auto)
            b, built = run("build_map.py", **scoped)
            m, page = state("map.json"), (private / "report.html").read_text(encoding="utf-8")
            hooks = [p for p in auto if p.endswith(".cursor/hooks.json") and "/copies/" in p]
            everything = o + built + "".join(p.read_text(encoding="utf-8") for p in private.rglob("*") if p.is_file())
            check("copies of an excluded repository still count once, and nothing in that repository is read or named",
                  b == 0 and len(hooks) == 1 and auto[hooks[0]] == 1 and ref["FLY_API_TOKEN"]["repo"] is None and not [w for w in ("hidden-org", "quokka") if w in everything], (auto, ref, [w for w in ("hidden-org", "quokka") if w in everything]))
            stripe = sorted((n for n in m["nodes"] if n["type"] == "key" and n["name"] == "STRIPE_SECRET_KEY"), key=lambda n: len(n.get("places") or []))
            one, st = stripe[-1], m["stats"]
            told = re.search(r"Map: .* (\d+) keys on this computer stored in (\d+) places", built)
            shown = json.loads(page[page.index("const D=") + 8:page.index(";\nconst $")])
            prints = {i["fingerprint"] for i in loc if i.get("fingerprint")}
            check("a secret kept in two files is one key with two places, named after its main file, with no fingerprint in the map, the report or the saved check",
                  one.get("places") == ["~/code/widgets/.env", "~/copies/tokyo/.env"] and one["note"] == "~/code/widgets/.env" and len([e for e in m["edges"] if one["id"] in (e["from"], e["to"])]) == 2
                  and one["id"] == "key:" + hashlib.sha256(b"~/code/widgets/.env|STRIPE_SECRET_KEY|STRIPE_SECRET_KEY").hexdigest()[:12] and len(prints) == 4 and not [f for f in prints if f in json.dumps(m) + page + next((private / "history").glob("*.json")).read_text(encoding="utf-8")]
                  and told and (int(told.group(1)), int(told.group(2))) == (st["keys"], st.get("places")) == (shown["stats"]["keys"], shown["stats"].get("places")) == (3, 5), (stripe, st, built.splitlines()[0]))
            check("two secrets under one name in unrelated projects stay two keys", [n.get("places") for n in stripe] == [["~/code/elsewhere/.env"], ["~/code/widgets/.env", "~/copies/tokyo/.env"]], stripe)
            check("a secret of your own app is counted once however many copies hold it", m["local"].get("own_app") == 1, m["local"])
            stored = [e for e in m["edges"] if e["kind"] == "ci" and e["to"] == "netlify"]
            pin = [f["more"] for f in m["findings"] if f["title"].startswith("Pin the GitHub Action")]
            runs = [f for f in m["findings"] if "commands by" in f["title"]]
            check("the map ties a build secret to its repository, and lists an action and an auto-run file once",
                  len(stored) == 1 and stored[0]["labels"] == ["NETLIFY_AUTH_TOKEN in demo-dev/widgets"] and stored[0]["repos"] == ["demo-dev/widgets"] and not stored[0].get("anyrepo")
                  and pin == [["tj-example/changed-files@v44 in ~/code/widgets/.github/workflows/ci.yml"]] and len(runs) == 1 and runs[0]["title"] == "Check the 5 files that run commands by themselves"
                  and "~/code/widgets/.claude/settings.json (and in 1 working copy)" in runs[0]["more"], (stored, pin, runs))
            step = next((s for r in m["ranking"] if r["id"] == one["id"] for s in r["steps"] if s["why"].startswith("Then update")), {})
            again = next((x for f in runs for x in (f.get("ja") or {}).get("more") or [] if "widgets" in x), "")
            both = next((s for r in m["ranking"] if r["id"] == "stripe" for s in r["steps"] if "issued by" in s["do"]), {})
            check("sentences about copies also come in Japanese", step.get("why") == "Then update ~/code/widgets/.env and 1 other file." and "ほか1個のファイル" in (step.get("ja") or {}).get("why", "")
                  and sorted((both.get("ja") or {}).get("why", "").split("、")) == ["STRIPE_SECRET_KEY（~/code/elsewhere/.env）", "STRIPE_SECRET_KEY（~/code/widgets/.env ほか1個のファイル）"]
                  and "作業コピー" in again and "作業コピー" in json.dumps(m["coverage"], ensure_ascii=False), (step, both, again))

            before = json.loads(next((private / "history").glob("*.json")).read_text(encoding="utf-8"))
            per_file = {"Key on this computer: STRIPE_SECRET_KEY in ~/copies/tokyo/.env", "File that runs commands by itself: ~/copies/tokyo/.claude/settings.json"} <= set(before["facts"])
            before["facts"] = {k: dict(text=v["text"], src=v["src"]) for k, v in before["facts"].items()}
            shutil.rmtree(str(private / "history")); put(private, "history/2000-01-01.json", json.dumps(before))
            working_copy(h, "code/widgets", "nagoya", widgets)
            scan("copies", "code"); c, o = run("build_map.py", **scoped)
            ch = state("map.json")["changes"]
            check("one more copy of a known secret is not news, even against a check saved before copies were merged",
                  c == 0 and per_file and ch["since"] == "2000-01-01" and ch["added"] == [] and ch["removed"] == [], (per_file, ch))
            (private / "history/2000-01-01.json").unlink()
            next((private / "history").glob("*.json")).rename(private / "history/2000-01-01.json")
            fresh = "OPENAI_API_KEY=%s\n" % sec("sk-proj-", 48)
            for folder in ("code/widgets", "copies/nagoya"):
                put(h, folder + "/.env", (h / folder / ".env").read_text(encoding="utf-8") + fresh)
            shutil.rmtree(str(h / "copies/tokyo"))
            scan("copies", "code"); c, o = run("build_map.py", **scoped)
            ch = state("map.json")["changes"]
            check("a new secret kept in several copies is one piece of news, and a copy that went away is none",
                  c == 0 and [x["text"] for x in ch["added"]] == ["Key on this computer: OPENAI_API_KEY in ~/code/widgets/.env"] and ch["removed"] == [], ch)
            seen = state("observed/local.json")
            row = next(i for i in seen["items"] if i.get("name") == "OPENAI_API_KEY")
            seen["items"].append(dict(row, path="~/.config/tool/token", where="system keychain", locked=True, storage="system keychain"))
            put(private, "observed/local.json", json.dumps(seen)); run("build_map.py", **scoped)
            key = next(n for n in state("map.json")["nodes"] if n["type"] == "key" and n["name"].startswith("OPENAI_API_KEY"))
            check("a key is only called protected when every file that keeps it is", len(key.get("places") or []) == 3 and key["locked"] is False, key)
            if posix:
                for name in ("mirror", "detour"):
                    working_copy(h, "code/widgets", name, {"package.json": widgets["package.json"]})
                pointer, listing = h / "copies/mirror/.git", h / "code/widgets/.git/worktrees/detour"
                put(h, "away/pointer", pointer.read_text(encoding="utf-8")); pointer.unlink(); pointer.symlink_to(h / "away/pointer")
                shutil.move(str(listing), str(h / "away/detour")); listing.symlink_to(h / "away/detour")
                scan("copies", "code")
                use = {(i["service"], i["project"]) for i in state("observed/local.json")["items"] if i["kind"] == "project_use"}
                check("a folder tied to a repository only through a link is not a copy of it",
                      use == {("stripe", "~/code/widgets"), ("sentry", "~/code/widgets"), ("stripe", "~/copies/mirror"), ("stripe", "~/copies/detour")}, use)

        run("scan_local.py")
        c, o = run("build_map.py")
        check("an unchecked account is never called safe", c == 0 and "isn't known yet" in o and "nothing else on your map falls" not in o, o)
        shutil.rmtree(str(out))
        pub = fake_home(tmp)
        before = snapshot(tmp, out)

        # ---- this computer
        c, o = run("scan_local.py", "--projects", str(tmp / "code"), str(tmp / "work"), "--exclude", str(tmp / "work"), "--shell-history")
        check("local scan runs", c == 0, o)
        loc = json.loads((out / "observed/local.json").read_text())
        cr = [i for i in loc["items"] if i["kind"] == "credential"]
        have = {(i["service"], i["path"]) for i in cr}
        want = {("aws", "~/.aws/credentials"), ("github", "~/.config/gh/hosts.yml"), ("npm", "~/.npmrc"), ("openai", "~/.zshrc"), ("stripe", "~/.zsh_history"), ("supabase", "~/.claude.json"), ("slack", "~/.cursor/mcp.json"),
                ("notion", "~/.codex/config.toml"), ("stripe", "~/code/shop/.env"), ("rollbar", "~/code/shop/.env"), ("supabase", "~/code/shop/.env"), ("cloudflare", "~/code/shop/.env"),
                ("vercel", "~/Library/Application Support/com.vercel.cli/auth.json")}
        check("finds all %d planted credentials" % len(want), want <= have, want - have)
        names = {i.get("name") for i in cr}
        check("skips excluded folders, placeholders, public keys, key ids, local databases and worktree copies",
              not [i for i in cr if "/work/" in i["path"] or "worktrees" in i["path"] or "example" in i["path"]] and not names & {"API_KEY", "PORT", "NEXT_PUBLIC_SITE_KEY", "LOCAL_DATABASE_URL", "STRIPE_PUBLISHABLE_KEY", "R2_ACCESS_KEY_ID"}, names)
        own = {i["name"] for i in cr if i.get("role") == "own_app"}
        check("sets aside secrets that only belong to your own app", own == {"GOOGLE_CLIENT_SECRET", "NEXTAUTH_SECRET", "INTERNAL_SIGNING_SECRET", "STRIPE_WEBHOOK_SECRET"}, own)
        guess = {i["name"]: (i["service"], i.get("guess")) for i in cr if i.get("name") in ("ACME_API_KEY", "WIDGETLY_API_KEY")}
        repl = [i for i in loc["items"] if i["kind"] == "mcp_server" and i["name"] == "repl"]
        check("names unknown services from the variable, and is not fooled by look-alikes", guess == {"ACME_API_KEY": (None, "Acme"), "WIDGETLY_API_KEY": (None, "Widgetly")} and repl and repl[0].get("service") is None, (guess, repl))
        check("tells locked SSH keys from open ones", {i["path"][-9:]: i["locked"] for i in cr if i.get("ssh_key")} == {"d_ed25519": False, "id_server": True})
        check("counts a project's auto-run file once", len([i for i in loc["items"] if i["kind"] == "auto_run"]) == 1)
        use = {(i["service"], os.path.basename(i["project"])) for i in loc["items"] if i["kind"] == "project_use"}
        check("reads which services a project uses from its packages and deploy files", {("stripe", "shop"), ("sentry", "shop"), ("netlify", "shop"), ("aws", "api"), ("openai", "api")} <= use and not [u for u in use if u[0] in ("react",)], use)
        act = {i["uses"]: i["pinned"] for i in loc["items"] if i["kind"] == "action"}
        check("lists GitHub Actions and whether each is pinned", act == {"actions/checkout": False, "tj-example/changed-files": False, "pinned-org/tool": True} and [i["name"] for i in loc["items"] if i["kind"] == "ci_ref"] == ["NETLIFY_AUTH_TOKEN"], act)
        check("reports a token written into a git address", ("github", "~/code/shop/.git/config") in have, [h for h in have if ".git" in h[1]])
        c, o = run("scan_history.py", "--logins", "--exclude-site", "corp.example")
        hist = "".join(p.read_text() for p in (out / "observed").glob("*history*"))
        sites = {i["app_domain"]: i for i in json.loads((out / "observed/browser-logins.json").read_text())["items"]}
        check("lists sites with a saved login, without reading passwords", c == 0 and set(sites) == {"stripe.com", "notes.example", "bank.example", "oldforum.example", "tokens.example"} and sites["stripe.com"]["email"] == "demo@gmail.com"
              and sites["tokens.example"]["email"] is None and "password_value" not in (HERE / "scan_history.py").read_text() and "corp.example" not in hist + o + json.dumps(sites), (o, sorted(sites)))
        bh = json.loads((out / "observed/browser-history.json").read_text())["items"]
        used = {i["app"]: i["visits"] for i in bh if i["kind"] == "service"}
        check("history keeps services you use and drops reading and unknown sites", used.get("Stripe") == 7 and "notes.example" in used and "Linear" not in used and "widgetly" not in hist and "payments" not in hist, used)
        step2 = {i["app"]: i["kinds"] for i in bh if i["kind"] == "second_step"}
        check("history shows visits to second-step challenges", step2 == {"GitHub": ["app"], "Google": ["passkey"], "bank.example": ["sms"]}, step2)
        check("history scan keeps sign-in sites only", c == 0 and "Product Hunt" in o and "Canva" in o and "diary" not in o + hist, o)
        lin = [i for p in (out / "observed").glob("history-github*") for i in json.loads(p.read_text())["items"] if i["app"] == "Linear"]
        check("an approval with no permissions listed is not assumed to be a sign-in", lin and lin[0].get("signs_in") is None, lin)

        # ---- command-line tools, played by stand-ins
        if posix:
            k2 = stand_ins(bindir, pub)
            c, o = run("collect_cli.py", "--deep", stubs=True)
            calls = (bindir / "calls.log").read_text().splitlines()
            safe = lambda l: (l.startswith(("gh auth status", "gh api ")) and not any(f in l.split() for f in ("-X", "--method", "-f", "-F", "--field", "--raw-field", "--input"))) or \
                             l.startswith(("aws configure list-profiles", "aws sts get-caller-identity", "aws iam list-", "aws iam get-", "aws cloudtrail lookup-events", "npm profile get"))
            check("command-line collector runs, with read-only commands only", c == 0 and "GitHub (demo-dev)" in o and "AWS: 1" in o and not (bindir / "unexpected.log").exists() and all(safe(l) for l in calls), o + str([l for l in calls if not safe(l)]))
            sys.path.insert(0, str(HERE))
            import collect_cli
            n = len(calls)
            check("a value returned by a service can't be used as a command option", collect_cli.run("gh_org_apps", "--paginate") is None and collect_cli.run("aws_id", "x y") is None and len((bindir / "calls.log").read_text().splitlines()) == n)

        # ---- settings pages
        c, o = run("add_page.py", stdin=json.dumps(dict(service="github", items=[dict(app="Bad", detail=sec("ghp_"))])))
        check("page import refuses secrets", c != 0 and "REFUSED" in o, o)
        sys.path.insert(0, str(HERE))
        import pages as pg
        bad = [p["url"] for s in pg.CAT.services.values() for p in s["pages"] + s["watch"] if not pg.official(s, p["url"])]
        c, o = run("pages.py", "open", "google")
        c2, o2 = run("pages.py", "open", "github", "security-log")
        check("page opener only knows official https addresses", not bad and "Would open: https://myaccount.google.com/" in o and "https://github.com/settings/security-log" in o2 and not pg.official(pg.CAT.services["google"], "https://google.com.evil.example/x"), bad or o + o2)
        short, leaky, good = tmp.parent / (tmp.name + "-a.txt"), tmp.parent / (tmp.name + "-b.txt"), tmp.parent / (tmp.name + "-c.txt")
        pw = sec("", 18)
        short.write_text(pw); leaky.write_text("Google Account apps\n" + "x" * 300 + "\n" + sec("ghp_")); good.write_text("Google Account\n" + "\n".join("App %d has access" % i for i in range(40)))
        r1, r2, r3 = run("pages.py", "grab", "google", "--file", str(short)), run("pages.py", "grab", "google", "--file", str(leaky)), run("pages.py", "grab", "google", "--file", str(good))
        saved = out / "pages" / "google-main.txt"
        check("page reader refuses a clipboard that is not the page, or that holds a secret", r1[0] != 0 and "NOT SAVED" in r1[1] and r2[0] != 0 and "NOT SAVED" in r2[1] and r3[0] == 0 and saved.exists(), (r1, r2, r3))
        if posix:
            saved.unlink()
            c, o = run("pages.py", "grab", "google", stubs=True)
            check("page reader takes the copied page from the clipboard", c == 0 and saved.exists() and "App number 11" in saved.read_text(), o)
        c, o = run("pages.py", "clean")
        check("saved page text can be deleted", c == 0 and not (out / "pages").exists(), o)
        for f in (short, leaky, good):
            f.unlink()
        for p in pages():
            c, o = run("add_page.py", stdin=json.dumps(p))
            if c:
                check("page import: " + p["service"], False, o)

        # ---- the map
        c, o = run("build_map.py")
        check("map builds", c == 0 and "First check" in o, o)
        m = json.loads((out / "map.json").read_text())
        rk = {r["id"]: r for r in m["ranking"]}
        N = {n["id"]: n for n in m["nodes"]}
        lv = lambda s, t: next((x for x in rk[s]["reach"] if x["id"] == t), {})
        got = lambda s: {x["id"] for x in rk[s]["reach"] if not x["possible"]}
        titles = [f["title"] for f in m["findings"]]
        check("Google takeover opens the sites you sign in to with it", lv("google", "notion").get("level") == "full" and lv("google", "slack").get("level") == "full")
        check("GitHub takeover reaches Stripe through Vercel's stored secrets", lv("github", "stripe").get("level") == "write", lv("github", "stripe"))
        check("Rollbar breach reaches GitHub, then the AWS key in CI", lv("rollbar", "github").get("level") == "write" and lv("rollbar", "aws").get("level") == "write")
        check("Rollbar breach does not count as a GitHub account takeover", "vercel" not in got("rollbar"), rk["rollbar"])
        check("email access counts as a possible reset, not a certain one", lv("zapier", "dropbox").get("possible") is True, lv("zapier", "dropbox"))
        check("Facebook sign-ins are mapped", {"spotify", "app:airbnb"} <= {x["id"] for x in rk["facebook"]["reach"]})
        check("a sign-in missing from a fully read page is dropped", "example.org" in m["dropped"] and "app:exampleorg" not in rk, m["dropped"])
        check("unpinned MCP package reaches this computer", lv("pkg:slack-mcp-server", "device").get("level") == "full" and "pkg:@playwright/mcp" not in rk)
        check("own-app secrets stay off the map, guessed services go on it", m["local"].get("own_app") == 4 and not [n for n in m["nodes"] if "CLIENT_SECRET" in n["name"] or "NEXTAUTH" in n["name"]]
              and N.get("app:acme", {}).get("guess") and N.get("app:widgetly", {}).get("guess") and "app:acme" in got("device"), m["local"])
        if posix:
            check("an app installed on one organization only reaches that organization's secrets", "fly" in got("lovable") and "digitalocean" not in got("lovable") and "digitalocean" in got("app:deploybot") and "fly" not in got("app:deploybot")
                  and {"fly", "digitalocean"} <= got("rollbar"), (got("lovable"), got("app:deploybot"), got("rollbar")))
            check("permission to change checks is not permission to change code", "github" in got("circleci") and not got("circleci") & {"aws", "npm", "fly", "digitalocean"}, got("circleci"))
            sshk = next(n["id"] for n in m["nodes"] if n["type"] == "key" and n.get("note") == "~/.ssh/id_ed25519")
            check("an SSH key is matched to GitHub by its public half", any(e["from"] == sshk and e["to"] == "github" for e in m["edges"]))
            spare = [f for f in m["findings"] if f["title"] == "Delete the spare AWS key for deployer"]
            check("AWS: two keys give one fix, and a narrow policy is not called full access", len(spare) == 1 and "never used" in spare[0]["why"] and "by s3" in spare[0]["why"] and lv("device", "aws").get("level") == "write", (spare, lv("device", "aws")))
            asked = " | ".join(x["what"] + " " + str(x.get("where")) for x in m["checks"])
            expect = ["New public repository demo-dev/Shai-Hulud", "demo-dev/notes was made public", "stranger-42 was given access", "New deploy key 'ci-box'", "Lovable Dev was installed on side-org", "new access key created, by deployer 203.0.113.9", "Signed in from a new device Lagos"]
            check("recent account activity is listed for review", all(x in asked for x in expect) and "Tokyo" not in asked, [x for x in expect if x not in asked])
            check("old installs are flagged by age", "Check if you still use CircleCI on GitHub (old-org)" in titles, titles)
        rows = {x["name"]: x for x in m["signin"]}
        check("second step: known from the service, seen in history, or not seen", rows["GitHub"]["second"] == "app" and rows["Google"]["second"] == "passkey" and not rows["Google"]["sure"]
              and rows["Stripe"]["second"] == "unknown" and rows["Stripe"]["password"] == "browser" and rows["bank.example"]["second"] == "sms", {k: (v["second"], v["sure"]) for k, v in rows.items()})
        ask = [f for f in m["findings"] if f["title"].startswith("Check two-step sign-in on")]
        check("important accounts with no sign of a second step are listed, others are not", len(ask) == 1 and "Stripe" in ask[0]["more"] and not {"Google", "GitHub", "notes.example"} & set(ask[0]["more"])
              and "Move bank.example off text-message codes" in titles and "Close your old oldforum.example account" in titles, (ask and ask[0]["more"], titles))
        small = {n["domain"] for n in m["nodes"] if n.get("minor")}
        check("small password accounts are counted, not drawn one by one", {"notes.example", "oldforum.example", "tokens.example"} <= small and not [r_ for r_ in m["ranking"] if N[r_["id"]].get("minor")]
              and next(x for x in rk["device"]["reach"] if N[x["id"]].get("domain") == "notes.example")["possible"] and not [x for x in rk["google"]["reach"] if N[x["id"]].get("domain") == "bank.example"], small)
        check("a service your code uses is on the map even with no key here", [x for x in m["elsewhere"] if x["name"] == "Sentry" and x["by"] == ["shop"]] and "Stripe" not in [x["name"] for x in m["elsewhere"]], m["elsewhere"])
        if posix:
            tj = got("pkg:action:tj-example/changed-files")
            check("an unpinned GitHub Action reaches the secrets of the repository it runs in", {"github", "netlify", "digitalocean"} <= tj and "fly" not in tj and "pkg:action:pinned-org/tool" not in rk
                  and "Pin the GitHub Action tj-example/changed-files to a fixed commit" in titles, (tj, titles))
        real = [n for n in m["nodes"] if n["type"] in ("service", "account")]
        st, V = m["stats"], {n["name"]: n for n in real}
        check("counts every service, and the last-use groups and recommendations each add up to that", st["services"] == len(real) == sum(b["n"] for b in st["buckets"]) == sum(st["verdicts"].values()) and st["keys"] >= 15, st)
        what = {k: (V[k]["verdict"], (V[k].get("act") or {}).get("label")) for k in ("Rollbar", "Medium", "oldforum.example", "Stripe", "Notion", "Google")}
        check("recommends keep, check or stop for each service, with the action", what == {"Rollbar": ("stop", "Remove access"), "Medium": ("stop", "Remove access"), "oldforum.example": ("stop", "Open site to close it"),
              "Stripe": ("check", None), "Notion": ("keep", None), "Google": ("keep", None)} and V["Stripe"].get("fix") in [f["id"] for f in m["findings"]] and V["Rollbar"]["last"] == "2024-03-02" and "GitHub" in V["Rollbar"]["last_how"], what)
        check("a file date or an email is shown as a hint, never as proof of use", V["Docker Hub"]["verdict"] == "unknown" and "last" not in V["Docker Hub"] and "key file" in V["Docker Hub"].get("trace", "")
              and V["Dropbox"]["verdict"] == "unknown" and (not posix or V["Deploybot"]["verdict"] == "check"), {k: (V[k]["verdict"], V[k].get("last"), V[k].get("trace")) for k in ("Docker Hub", "Dropbox")})
        ids = [f["id"] for f in m["findings"]]
        npmrc = [f for f in m["findings"] if f["title"] == "Make ~/.npmrc private"]
        check("each fix has its own id, an icon, and a command to copy where there is one", len(set(ids)) == len(ids) and npmrc and npmrc[0]["cmd"] == "chmod 600 ~/.npmrc" and "Run:" not in npmrc[0]["fix"] and all(f["icon"] for f in m["findings"]), npmrc)
        check("fixes: Git and command-history leaks come first, repeated ones are merged",
              titles[0].endswith("saved in Git") and titles[1] == "Replace the Stripe key you typed in a command" and len([t for t in titles if "commands by" in t]) == 1 and len([t for t in titles if t.startswith("Keep one copy")]) <= 1, titles)
        check("permission wording is not mixed with sign-in wording", any(f["title"].startswith("Decide if Claude") and f["why"].startswith("It can read your email") for f in m["findings"]), titles)
        cut = [(f["before"], f["after"]) for f in m["findings"] if f["title"] == "Disconnect Rollbar from GitHub"]
        check("each disconnect shows its measured effect", cut and cut[0][0] >= 3 and cut[0][1] == 0, cut)
        c, o = run("build_map.py", "--breached", "rollbar")
        check("breach card gives steps", c == 0 and "Remove Rollbar from GitHub" in o, o)

        # ---- taking things away
        edge = lambda a, b, kind="grant": next((e for e in m["edges"] if N[e["from"]]["name"] == a and N[e["to"]]["name"] == b and e["kind"] == kind), {})
        rb, vc, pdf = edge("Rollbar", "GitHub"), edge("GitHub", "Vercel", "login"), edge("Free PDF Tool", "Google")
        check("each connection says where it is removed: the app's own page when known, never a link from somewhere else",
              rb.get("rm", {}).get("exact") and rb["rm"]["url"] == "https://github.com/settings/connections/applications/0a1b2c3d4e5f60718293" and rb["rm"]["press"] == "Revoke access"
              and vc.get("rm", {}).get("url") == "https://github.com/settings/applications" and not vc["rm"]["exact"] and "github.com.evil" not in json.dumps(m)
              and pdf.get("rm", {}).get("url") == "https://myaccount.google.com/connections/app/abc123" and len({e["id"] for e in m["edges"]}) == len(m["edges"])
              and (not posix or edge("Deploybot", "GitHub").get("rm", {}).get("url") == "https://github.com/settings/installations/101"), (rb.get("rm"), vc.get("rm"), pdf.get("rm")))
        fx, log = {f["title"]: f for f in m["findings"]}, out / "fixes.json"
        rid, nid = fx["Disconnect Rollbar from GitHub"]["id"], fx["Make ~/.npmrc private"]["id"]
        c, o = run("fix.py", "plan", rid)
        check("the plan for removing a connection names the page and the button, and changes nothing", c == 0 and "connections/applications/0a1b2c3d4e5f60718293" in o and "Revoke access" in o and "No command exists" in o
              and fx["Disconnect Rollbar from GitHub"]["edges"] == [rb["id"]] and not log.exists(), o)
        if posix:
            mode = lambda: oct((tmp / ".npmrc").stat().st_mode)[-3:]
            was = mode()
            c, o = run("fix.py", "run", nid)
            c2, o2 = run("fix.py", "run", rid, "--yes")
            check("nothing is changed without a yes, and a fix with no command is never run", c != 0 and "Nothing was changed" in o and mode() == was != "600" and c2 != 0 and "no command" in o2 and not log.exists(), o + o2)
            c, o = run("fix.py", "run", nid, "--yes"); run("build_map.py")
            done = [f.get("fixed") for f in json.loads((out / "map.json").read_text())["findings"] if f["id"] == nid]
            c2, o2 = run("fix.py", "undo", nid)
            check("a file is made private after a yes, the fix is marked done, and undo puts it back", c == 0 and "Checked" in o and done == [datetime.datetime.now(datetime.timezone.utc).date().isoformat()] and c2 == 0 and mode() == was
                  and json.loads(log.read_text())["done"] == [], (o, done, o2, mode()))
            n0 = len((bindir / "calls.log").read_text().splitlines())
            aid, did = fx["Delete the spare AWS key for deployer"]["id"], fx["Delete the deploy key 'old-runner' on side-org/site"]["id"]
            c, o = run("fix.py", "run", aid, "--yes", stubs=True)
            c2, o2 = run("fix.py", "run", did, "--yes", stubs=True)
            new = (bindir / "calls.log").read_text().splitlines()[n0:]
            check("an AWS key is turned off, never deleted, and its id is neither shown nor kept", c == 0 and "turned off, and AWS confirms it" in o and [l for l in new if "update-access-key" in l] == ["aws iam update-access-key --user-name deployer --access-key-id %s --status Inactive --profile default" % k2]
                  and not [l for l in new if "delete" in l.lower() and l.startswith("aws")] and k2 not in o + log.read_text(), (o, new))
            check("a deploy key is deleted by name with one fixed command", c2 == 0 and "GitHub confirms it" in o2 and [l for l in new if "-X" in l] == ["gh api -X DELETE repos/side-org/site/keys/77"] and not (bindir / "unexpected.log").exists(), (o2, new))
            c, o = run("fix.py", "undo", aid, stubs=True)
            check("turning a key off can be undone", c == 0 and "is on again" in o and (bindir / "calls.log").read_text().splitlines()[-1].endswith("--status Active --profile default"), o)
            log.unlink()
        c, o = run("fix.py", "done", rid); run("build_map.py")
        m2 = json.loads((out / "map.json").read_text())
        left = [e for e in m2["edges"] if e["from"] == "rollbar" and e["to"] == "github"]
        check("a removal you made is taken off the map at once and listed as yours", c == 0 and not left and [x["text"] for x in m2["removed"]] == ["Rollbar can no longer reach GitHub"] and m2["removed"][0]["ja"]["text"].startswith("Rollbar")
              and "Disconnect Rollbar from GitHub" not in [f["title"] for f in m2["findings"]] and not [x for r in m2["ranking"] if r["id"] == "rollbar" for x in r["reach"] if x["id"] == "github"], (o, left, m2["removed"]))
        old = json.loads(log.read_text()); old["done"][0]["at"] = "2000-01-01T00:00:00Z"; log.write_text(json.dumps(old)); run("build_map.py")
        m2 = json.loads((out / "map.json").read_text())
        c, o = run("fix.py", "undo", rid); log.unlink(); run("build_map.py")
        check("a page read after the removal overrules that record", [e for e in m2["edges"] if e["from"] == "rollbar" and e["to"] == "github"] and not m2["removed"] and c == 0 and "Forgotten" in o, (m2["removed"], o))

        # ---- Japanese
        import ja
        m = json.loads((out / "map.json").read_text())
        fx = {f["title"]: f for f in m["findings"]}
        miss = [f["title"] for f in m["findings"] if not (f.get("ja") or {}).get("title") or not f["ja"].get("why")] + [n["reason"] for n in m["nodes"] if n.get("reason") and not (n.get("ja") or {}).get("reason")] \
            + [x for e in m["edges"] for x, y in zip(e["means"], (e.get("ja") or {}).get("means") or e["means"]) if x == y]
        got, seen, _missed = ja.apply(json.loads((out / "map.json").read_text()))
        check("every fix, reason and permission also comes in Japanese, with names left as they are", not miss and fx["Disconnect Rollbar from GitHub"]["ja"]["title"] == "RollbarとGitHubの連携を解除する"
              and "全リポジトリの読み取りと変更" in fx["Disconnect Rollbar from GitHub"]["ja"]["why"] and got >= 0.97 * seen and ja.say("A sentence nobody wrote a translation for") is None
              and ja.can("read your email and change calendar events") == "メールの読み取り、カレンダーの予定の変更", (miss[:8], got, seen))
        feed = tmp / "feed.json"; feed.write_text(json.dumps([dict(Title="Canva", Domain="canva.com", BreachDate="2019-05-24", AddedDate="2019-08-09T00:00:00Z", DataClasses=["Email addresses", "Passwords"]), dict(Title="Other", Domain="other.example", BreachDate="2020-01-01")]))
        c, o = run("check_breaches.py", "--file", str(feed)); feed.unlink()
        check("breach list matching", c == 0 and o.startswith("1 of the 2"), o)
        pics = tmp.parent / (tmp.name + "-icons")
        pics.mkdir()
        import struct, fetch_icons as fi
        png = b"\x89PNG\r\n\x1a\n" + os.urandom(200)
        entry = lambda w, size, off: struct.pack("<BBBBHHII", w, w, 0, 0, 1, 32, size, off)
        ico = b"\x00\x00\x01\x00\x03\x00" + entry(16, 300, 54) + entry(32, len(png), 354) + entry(0, 60000, 354 + len(png)) + os.urandom(300) + png + os.urandom(60000)
        (pics / "stripe.com.png").write_bytes(png)
        (pics / "github.com.ico").write_bytes(b"<svg xmlns='http://www.w3.org/2000/svg' onload='alert(1)'></svg>")
        (pics / "google.com.png").write_bytes(b"\x89PNG\r\n\x1a\n" + os.urandom(50000))
        (pics / "notes.example.ico").write_bytes(ico)
        (pics / "bank.example.svg").write_bytes(b'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#246"/></svg>')
        (pics / "tokens.example.svg").write_bytes(b'<svg xmlns="http://www.w3.org/2000/svg"><image href="https://tracker.example/p.png"/></svg>')
        c, o = run("fetch_icons.py", "--from-dir", str(pics)); shutil.rmtree(str(pics))
        saved = json.loads((out / "icons.json").read_text())
        check("site icons: small pictures only, plain drawings only, and the right size is cut out of a large icon file", c == 0 and sorted(saved["icons"]) == ["bank.example", "notes.example", "stripe.com"]
              and saved["icons"]["stripe.com"].startswith("data:image/png;base64,") and saved["icons"]["bank.example"].startswith("data:image/svg+xml;base64,")
              and base64.b64decode(saved["icons"]["notes.example"].split(",")[1]) == png and {"github.com", "tokens.example"} <= set(saved["missed"]), (o, sorted(saved["icons"])))
        run("fetch_icons.py", "--clear")
        from unittest.mock import patch
        import contextlib, io
        with patch.object(fi, "OUT", out), patch.object(fi, "HOME", tmp), patch.object(fi, "safe_write"), \
             patch.object(fi, "get", return_value=(None, "")) as requests, contextlib.redirect_stdout(io.StringIO()):
            with patch.object(sys, "argv", ["fetch_icons.py"]):
                fi.main()
            offline = not requests.called
            with patch.object(sys, "argv", ["fetch_icons.py", "--online", "--no-lookup", "--limit", "5"]):
                fi.main()
            sites_only = requests.called and all("duckduckgo.com" not in call.args[0] for call in requests.call_args_list)
        check("site requests require explicit opt-in and honor the lookup preference", offline and sites_only)
        run("fetch_icons.py", "--clear")
        c, o = run("fetch_icons.py", "--offline")
        saved = json.loads((out / "icons.json").read_text())
        check("site icons come from the browser's own store first, with nothing sent", c == 0 and list(saved["icons"]) == ["notes.example"] and base64.b64decode(saved["icons"]["notes.example"].split(",")[1]) == STORED[32]
              and "1 of them from your browser" in o and "corp.example" not in json.dumps(saved), (o, sorted(saved["icons"])))
        links = fi.icon_links('<link rel="apple-touch-icon" href="/a.png"><link rel="icon" href="/i.svg"><LINK href="//cdn.demo.net/f.png?v=1&amp;x" sizes="32x32" rel="shortcut icon"><link rel="icon" href="http://plain.demo.net/x.png"><link rel="stylesheet" href="/s.css">', "https://demo.net/app")
        check("site icons are only fetched over https from public addresses", links == ["https://cdn.demo.net/f.png?v=1&x", "https://demo.net/i.svg", "https://demo.net/a.png"] and not any(fi.public(x) for x in ("localhost", "127.0.0.1", "10.0.0.8", "192.168.1.1", "169.254.169.254", "intranet.corp", "nas.local", ""))
              and fi.get("http://example.com/favicon.ico", 10)[0] is None and fi.get("https://127.0.0.1/favicon.ico", 10)[0] is None, links)
        two, pk = tmp / "two.json", tmp / "pk.json"
        two.write_text(json.dumps({"stripe.com": {"methods": ["totp", "sms"], "documentation": "https://docs.stripe.com/two-step"}, "oldforum.example": {}, "other.example": {"methods": ["totp"]}}))
        pk.write_text(json.dumps({"github.com": {"passwordless": "allowed", "documentation": "javascript:alert(1)"}}))
        c, o = run("check_2fa.py", "--file", str(two), "--passkeys-file", str(pk)); two.unlink(); pk.unlink()
        run("build_map.py")
        rows = {x["name"]: x for x in json.loads((out / "map.json").read_text())["signin"]}
        check("public directories say what each site offers", c == 0 and rows["Stripe"]["offers"] == ["totp", "sms"] and rows["Stripe"]["doc"] == "https://docs.stripe.com/two-step" and rows["oldforum.example"]["offers"] == []
              and rows["GitHub"]["passkey"] == "instead of a password" and rows["GitHub"]["doc"] == "https://github.com/settings/security" and "other.example" not in (out / "twofactor.json").read_text(), (o, rows.get("Stripe")))
        jd = tmp / "jdm.json"
        jd.write_text(json.dumps([dict(name="Old Forum", domains=["oldforum.example"], url="https://oldforum.example/account/delete", difficulty="easy", notes="Click <b>Delete</b> at the bottom."),
                                  dict(name="Stripe", domains=["stripe.com"], url="javascript:alert(1)", difficulty="easy"), dict(name="Other", domains=["other.example"], url="https://other.example/x", difficulty="hard"),
                                  dict(name="Canva", domains=["canva.com"], url="https://www.canva.com/settings/login-and-security", difficulty="medium", notes="Under Login & security.")]))
        c, o = run("check_close.py", "--file", str(jd)); jd.unlink(); run("build_map.py")
        V2 = {n["name"]: n for n in json.loads((out / "map.json").read_text())["nodes"]}
        check("account-closing pages come from the public list, for your sites only", c == 0 and V2["oldforum.example"].get("close") == dict(url="https://oldforum.example/account/delete", level="easy", note="Click Delete at the bottom.")
              and V2["oldforum.example"]["act"] == dict(label="Close account", url="https://oldforum.example/account/delete") and "close" not in V2["Stripe"] and V2["Canva"]["close"]["level"] == "medium"
              and "other.example" not in (out / "closing.json").read_text(), (o, V2["oldforum.example"].get("close")))
        page = (out / "report.html").read_text()
        check("the report carries both languages and can switch without loading anything", "RollbarとGitHubの連携を解除する" in page and "日本語" in page and "access-lens-lang" in page, "")
        check("the report loads nothing from outside", "img-src data:;" in page and "default-src 'none'" in page and "data:image/png;base64," in page and not re.search(r"<(script|link|img|iframe)[^>]+(src|href)=[\"']?https?:", page))
        run("fetch_icons.py", "--clear"); run("build_map.py")
        if a.demo:
            shutil.copy(str(out / "report.html"), str(tmp.parent / (tmp.name + "-keep.html"))); shutil.copy(str(out / "map.json"), str(tmp.parent / (tmp.name + "-keep.json")))

        # ---- what changed since last time
        today = out / "history" / (datetime.date.today().isoformat() + ".json")
        today.rename(out / "history" / "2000-01-01.json")
        fb = [p for p in pages() if p["service"] == "facebook"][0]
        fb["items"] = [i for i in fb["items"] if i["app"] != "Quiz Planet"]
        run("add_page.py", stdin=json.dumps(fb))
        run("add_page.py", stdin=json.dumps(dict(service="github", account="demo-dev", page="tokens", items=[dict(kind="connected_app", app="Newcomer", scopes=["repo"])])))
        c, o = run("build_map.py")
        ch = json.loads((out / "map.json").read_text())["changes"]
        check("the next scan says what is new and what is gone", c == 0 and ch["since"] == "2000-01-01" and [x["text"] for x in ch["added"]] == ["Newcomer can read and change all repositories in GitHub"] and ch["removed"] == ["Facebook signs you in to Quiz Planet"], ch)
        if posix:
            calls = (bindir / "calls.log").read_text()
            c, o = run("recheck.py", stubs=True)
            check("a default recheck makes no account requests", c == 0 and calls == (bindir / "calls.log").read_text())
            c, o = run("recheck.py", "--cli", stubs=True)
            check("one command repeats the scans with the same options", c == 0 and "scan_local.py" in o and "collect_cli.py" in o and "FAILED" not in o and "Since 2000-01-01" in o
                  and "RESULT: 1 new thing(s) need a look" in o and "  - Newcomer can read" in o and "--logins" not in o, o)
            run("collect_cli.py", "--only", "aws", stubs=True)
            calls = len((bindir / "calls.log").read_text())
            c, o = run("recheck.py", "--cli", stubs=True)
            asked = (bindir / "calls.log").read_text()[calls:].split("\n")
            check("a recheck asks only the one account tool that was approved", c == 0 and any(l.startswith("aws") for l in asked) and not any(l.startswith("gh") for l in asked), asked)
            run("collect_cli.py", "--deep", stubs=True)

        import recheck
        with patch.object(recheck.subprocess, "run") as ran, contextlib.redirect_stdout(io.StringIO()):
            ran.return_value = subprocess.CompletedProcess([], 1, "Could not download the list")
            recheck.step("check_breaches.py", [], 0, True)
            ran.return_value = subprocess.CompletedProcess([], 1, "STOPPED: JSONDecodeError. Private error details withheld.")      # a sign-in page of a public network, say
            recheck.step("check_2fa.py", [], 0, True)
            ran.return_value = subprocess.CompletedProcess([], 1, "STOPPED: possible secret in command output.")
            try:
                recheck.step("check_breaches.py", [], 0, True); halted = False
            except SystemExit:
                halted = True
        check("a recheck goes on without a list, but halts when output was withheld", halted and recheck.missed == ["check_breaches.py", "check_2fa.py"])

        # ---- any agent: a second home folder, with many of them in it
        want, was = agents_home(many), snapshot(many, many / ".access-lens")
        other = dict(ACCESS_LENS_HOME=str(many), ACCESS_LENS_OUT=str(many / ".access-lens"), HOME=str(many))
        c, o = run("scan_local.py", "--projects", str(many / "code"), "--agent-logs", **other)
        loc = json.loads((many / ".access-lens/observed/local.json").read_text(encoding="utf-8")) if c == 0 else dict(items=[], notes=[])
        have = {(i["service"], i["path"]) for i in loc["items"] if i["kind"] == "credential"}
        check("finds the key in each of %d places where AI agents keep one" % len(want), c == 0 and want == have, (o[-300:] if c else "", want - have, have - want))
        sv = {i["name"]: i for i in loc["items"] if i["kind"] == "mcp_server"}
        check("reads what each agent connects to, whatever format its settings are in", set(sv) == {"sentry", "linear", "notion", "figma", "stripe", "vercel", "github", "slack", "airtable", "cloudflare", "resend", "datadog", "replicate", "e2b", "posthog"}
              and (sv["sentry"]["package"], sv["sentry"]["client"]) == ("@sentry/mcp-server", "OpenCode") and sv["notion"]["host"] == "mcp.notion.com" and sv["figma"]["pinned"] is True and sv["airtable"]["package"] == "airtable-mcp-server"
              and sv["cloudflare"]["package"] == "cf-mcp" and sv["slack"]["service"] == "slack" and sv["posthog"]["project"] == "~/code/app", sv)
        auto = {i["path"][len("~/code/app/"):]: i["detail"].split(" ")[0] for i in loc["items"] if i["kind"] == "auto_run"}
        check("lists project files that make any agent run something by itself", auto == {".codex/config.toml": "Codex", ".windsurf/hooks.json": "Windsurf", ".github/hooks/start.json": "GitHub", ".opencode/plugins/x.ts": "OpenCode"}, auto)
        check("says which settings it could not read", any(".lmstudio/mcp.json could not be read" in n for n in loc["notes"]), loc["notes"])
        c, o = run("build_map.py", **other)
        check("a map can be drawn from any agent's settings", c == 0 and "out of your AI tool settings" in (many / ".access-lens/report.html").read_text(encoding="utf-8"), o)
        check("reading the agents' settings changed none of them", snapshot(many, many / ".access-lens") == was)
        (many / "a-file").write_text("")
        c, o = run("scan_local.py", **dict(other, ACCESS_LENS_OUT=str(many / "a-file/out")))
        check("when a sandbox blocks saving, it says so and what to ask for", c != 0 and "could not write" in o and "sandbox" in o and "Traceback" not in o, o)
        c, o = run("scan_local.py", CODEX_SANDBOX="seatbelt", **other)
        check("a scan inside a sandbox says that files may be missing", c == 0 and "This ran in an agent's sandbox" in o, o)
        skill = (HERE.parent / "SKILL.md").read_text(encoding="utf-8")
        head = dict(l.split(": ", 1) for l in skill.split("---\n")[1].splitlines())
        report = (HERE.parent / "assets/report.html").read_text(encoding="utf-8")
        check("the instructions fit the shared skill format and send no one to one particular agent", head["name"] == "access-lens" and len(head["description"]) <= 1024 and set(head) == {"name", "description"} and not re.search(r": | #", head["description"])
              and "Claude" not in report and not re.search(r"(?i)claude code|/chrome\b", skill), [(k, len(v)) for k, v in head.items()])

        # ---- safety
        everything = "\n".join(said) + "\n".join(p.read_text(encoding="utf-8") for o_ in (out, many / ".access-lens") for p in o_.rglob("*") if p.is_file())
        check("none of the %d planted secrets appear in any output" % len(SECRETS), not [s for s in SECRETS if s in everything], [s[:6] + "..." for s in SECRETS if s in everything])
        after = snapshot(tmp, out)
        check("no file was changed, added or removed", after == before, sorted(k for k in set(after) | set(before) if after.get(k) != before.get(k)))
        if posix:
            check("output is readable only by you", all(oct(p.stat().st_mode)[-3:] == ("700" if p == out else "600") for p in [out] + [q for q in out.rglob("*") if q.is_file()]))
        run("add_page.py", stdin=json.dumps(dict(service="google", account="second@example.com", page="main", complete=True, items=[dict(app="Trello", signs_in=True), dict(app="<img src=x onerror=alert(1)></script>", scopes=["gmail"]),
                                                 dict(kind="event", what="</script><script>alert(2)</script> signed in"), dict(app="Notion", signs_in=True)])))
        c, o = run("build_map.py")
        m = json.loads((out / "map.json").read_text())
        r1, r2 = ({x["id"] for x in r["reach"] if not x["possible"]} for r in m["ranking"] if r["id"] in ("google:demo@gmail.com", "google:second@example.com"))
        html = (out / "report.html").read_text()
        check("hostile app names stay inert in the report", "<img src=x" not in html and html.count("</script>") == 1 and "onerror" in html)
        if shutil.which("node"):
            js = tmp / "report.js"
            js.write_text(html[html.index("<script>") + 8:html.rindex("</script>")], encoding="utf-8")
            r = subprocess.run(["node", "--check", str(js)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
            check("the report's script has no syntax errors", r.returncode == 0, r.stdout[-300:])
        check("two Google accounts stay separate", c == 0 and ("app:trello" in r1) != ("app:trello" in r2) and "notion" in r1 & r2, (r1, r2))
        if a.demo:
            os.makedirs(a.demo, exist_ok=True)
            shutil.move(str(tmp.parent / (tmp.name + "-keep.html")), os.path.join(a.demo, "report.html")); shutil.move(str(tmp.parent / (tmp.name + "-keep.json")), os.path.join(a.demo, "map.json"))
    finally:
        shutil.rmtree(str(tmp), ignore_errors=True)
        shutil.rmtree(str(bindir), ignore_errors=True)
        shutil.rmtree(str(many), ignore_errors=True)
    print("\n%d of %d checks passed" % (sum(ok), len(ok)))
    sys.exit(0 if all(ok) else 1)


if __name__ == "__main__":
    main()
