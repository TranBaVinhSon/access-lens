"""Where the AI agents on this computer keep their settings, and how to read them. Used by scan_local.py.

One table for all of them, so covering another agent is one more entry. Paths are relative to the home folder (or to a project)
and one that doesn't exist is skipped, so a wrong or outdated path only means nothing is found there.

  mcp       the agent's own settings file, with the servers it connects to
  project   the same inside a project folder
  auto      files inside a project that make the agent run something by itself
  logs      what was said in earlier sessions (read only with --agent-logs)
"""
import fnmatch, json, os, re

DESKTOP = ("Library/Application Support/", ".config/", "AppData/Roaming/")                 # macOS, Linux, Windows
EDITORS = ("Code", "Code - Insiders", "VSCodium", "Cursor", "Windsurf")


def desktop(rel):
    return [d + rel for d in DESKTOP]


def in_editors(rel):
    """An editor extension keeps its files in the storage folder of whichever editor it was installed in."""
    return [d + e + "/User/globalStorage/" + rel for d in DESKTOP for e in EDITORS]


# name, service id in assets/services.json (None if it has no account there), files
AGENTS = [
    ("Claude Code", "anthropic", dict(mcp=[".claude.json", ".claude/settings.json"], project=[".mcp.json"], auto=[".claude/settings.json", ".claude/settings.local.json"],
                                      logs=[".claude/projects/**/*.jsonl"])),
    ("Claude desktop app", "anthropic", dict(mcp=desktop("Claude/claude_desktop_config.json"))),
    ("Codex", "openai", dict(mcp=[".codex/config.toml"], project=[".codex/config.toml"], auto=[".codex/hooks.json", ".codex/config.toml"], logs=[".codex/sessions/**/*.jsonl"])),
    ("Gemini CLI", "google", dict(mcp=[".gemini/settings.json"], project=[".gemini/settings.json"], auto=[".gemini/settings.json", ".gemini/settings.local.json"],
                                  logs=[".gemini/tmp/*/chats/**/*.json*", ".gemini/tmp/*/shell_history"])),
    ("Qwen Code", None, dict(mcp=[".qwen/settings.json"], project=[".qwen/settings.json"], auto=[".qwen/settings.json"], logs=[".qwen/projects/*/chats/*.jsonl"])),
    ("GitHub Copilot CLI", "github", dict(mcp=[".copilot/mcp-config.json"], project=[".github/mcp.json"], auto=[".github/hooks/*.json"],
                                          logs=[".copilot/session-store.db", ".copilot/session-state/**/*.jsonl"])),
    ("Cursor", "cursor", dict(mcp=[".cursor/mcp.json"], project=[".cursor/mcp.json"], auto=[".cursor/hooks.json"], logs=[".cursor/**/*.log"])),
    ("Windsurf", None, dict(mcp=[".codeium/windsurf/mcp_config.json"], auto=[".windsurf/hooks.json"])),
    ("VS Code", None, dict(mcp=desktop("Code/User/mcp.json") + desktop("Code - Insiders/User/mcp.json"), project=[".vscode/mcp.json"], auto=[".vscode/tasks.json"])),
    ("Zed", None, dict(mcp=[".config/zed/settings.json", "AppData/Roaming/Zed/settings.json"], project=[".zed/settings.json"])),
    ("OpenCode", None, dict(mcp=[".config/opencode/opencode.json", ".config/opencode/opencode.jsonc"], project=["opencode.json", "opencode.jsonc", ".opencode/opencode.json", ".opencode/opencode.jsonc"],
                            auto=[".opencode/plugins/*.ts", ".opencode/plugins/*.js"], logs=[".local/share/opencode/opencode.db", ".local/share/opencode/opencode.db-wal"])),
    ("Cline", None, dict(mcp=[".cline/data/settings/cline_mcp_settings.json"] + in_editors("saoudrizwan.claude-dev/settings/cline_mcp_settings.json"),
                         logs=[".cline/data/tasks/**/*.json"] + in_editors("saoudrizwan.claude-dev/tasks/**/*.json"))),
    ("Roo Code", None, dict(mcp=in_editors("rooveterinaryinc.roo-cline/settings/mcp_settings.json") + in_editors("rooveterinaryinc.roo-cline/settings/cline_mcp_settings.json"), project=[".roo/mcp.json"],
                            logs=in_editors("rooveterinaryinc.roo-cline/tasks/**/*.json"))),
    ("Continue", None, dict(mcp=[".continue/config.yaml", ".continue/config.json"], project=[".continue/mcpServers/*.yaml", ".continue/mcpServers/*.yml", ".continue/mcpServers/*.json"])),
    ("Goose", None, dict(mcp=[".config/goose/config.yaml", "AppData/Roaming/Block/goose/config/config.yaml"], logs=[".local/share/goose/sessions/*"])),
    ("Amp", None, dict(mcp=[".config/amp/settings.json", ".config/amp/settings.jsonc"], project=[".amp/settings.json", ".amp/settings.jsonc"])),
    ("Kiro", None, dict(mcp=[".kiro/settings/mcp.json"], project=[".kiro/settings/mcp.json"], auto=[".kiro/hooks/*"])),
    ("Factory Droid", None, dict(mcp=[".factory/mcp.json"], project=[".factory/mcp.json"])),
    ("Hermes Agent", None, dict(mcp=[".hermes/config.yaml"])),
    ("OpenClaw", None, dict(mcp=[".openclaw/openclaw.json"], logs=[".openclaw/agents/*/sessions/*.jsonl"])),
    ("LM Studio", None, dict(mcp=[".lmstudio/mcp.json"])),
]
# Files of NAME=value lines (or NAME: value) where an agent keeps the keys of the services it calls
ENV_FILES = [".gemini/.env", ".qwen/.env", ".hermes/.env", ".openclaw/.env", ".config/goose/secrets.yaml", "AppData/Roaming/Block/goose/config/secrets.yaml"]
# Editors whose extensions run with the user's full permissions
EXTENSIONS = [("VS Code", ".vscode"), ("VS Code Insiders", ".vscode-insiders"), ("VSCodium", ".vscode-oss"), ("Cursor", ".cursor"), ("Windsurf", ".windsurf"), ("Kiro", ".kiro"), ("Antigravity", ".antigravity")]


def each(kind):
    """(agent, service, path) for one column of the table."""
    return [(name, svc, rel) for name, svc, files in AGENTS for rel in files.get(kind, [])]


def rules_for(kind, folder):
    """What to look for in this project folder: [(file pattern, agent, how many folders up the project is)]."""
    here = folder.replace(os.sep, "/")
    out = []
    for name, _svc, rel in each(kind):
        d, _slash, pattern = rel.rpartition("/")
        if not d or here.endswith("/" + d):
            out.append((pattern, name, d.count("/") + 1 if d else 0))
    return out


def match(rules, fn):
    return next(((name, up) for pattern, name, up in rules if fnmatch.fnmatchcase(fn, pattern)), None)


def runs_by_itself(agent, fn, text):
    """What the agent does without being asked because of this file, or None."""
    if fn == "tasks.json":
        return "VS Code runs a task as soon as the folder opens" if "folderOpen" in text else None
    if fn.endswith(".toml"):
        return "%s runs commands automatically through hooks" % agent if re.search(r"(?m)^\s*\[{1,2}\s*hooks\s*[.\]]", text) else None
    if fn.startswith("settings"):                                   # a settings file is only of interest when it has hooks in it
        data = load_json(text)
        return "%s runs commands automatically through hooks" % agent if isinstance(data, dict) and data.get("hooks") else None
    if fn.endswith((".ts", ".js")):
        return "%s loads this code when it starts" % agent
    return "%s runs commands automatically through hooks" % agent


# ---------- reading the settings ----------
_LOOSE = re.compile(r"""("(?:\\.|[^"\\])*")|'((?:\\.|[^'\\])*)'|//[^\n]*|/\*.*?\*/|([A-Za-z_$][\w$-]*)(?=\s*:)""", re.S)
_COMMA = re.compile(r"""("(?:\\.|[^"\\])*")|,(?=\s*[}\]])""", re.S)


def load_json(text):
    """JSON the way agents write it: comments, trailing commas, single quotes and bare names are fine. None if it still isn't JSON."""
    text = text.lstrip("\ufeff")
    try:
        return json.loads(text)
    except (ValueError, RecursionError):
        pass
    def plain(m):
        if m.group(1):
            return m.group(1)
        if m.group(2) is not None:
            return json.dumps(m.group(2).replace("\\'", "'"))
        return '"%s"' % m.group(3) if m.group(3) else " "
    try:
        return json.loads(_COMMA.sub(lambda m: m.group(1) or "", _LOOSE.sub(plain, text)), strict=False)
    except (ValueError, RecursionError):
        return None


_KEY = re.compile(r"""^("[^"]*"|'[^']*'|[^\s:#\-"'\[{][^:#]*?|-[^\s:#][^:#]*?)\s*:(?:\s+(.*))?$""")


def _scalar(s):
    s = s.strip()
    m = re.match(r"""^"((?:\\.|[^"\\])*)"|^'((?:''|[^'])*)'""", s)
    if m:
        return m.group(1) if m.group(1) is not None else m.group(2).replace("''", "'")
    if s[:1] in ("[", "{"):
        body = s[1:s.rfind("]" if s[0] == "[" else "}")]
        parts = [p for p in re.findall(r"""((?:"(?:\\.|[^"\\])*"|'[^']*'|[^,"'])+)""", body) if p.strip()]
        if s[0] == "[":
            return [_scalar(p) for p in parts]
        pairs = [_KEY.match(p.strip()) for p in parts]
        return {_scalar(p.group(1)): _scalar(p.group(2) or "") for p in pairs if p}
    s = re.split(r"\s+#", " " + s)[0].strip()
    return {"true": True, "false": False, "null": None, "~": None, "": None}.get(s, s)


def load_yaml(text):
    """The part of YAML that agent settings use: nested names, lists, plain and quoted values. The rest is skipped, never guessed."""
    rows = [[len(l) - len(l.lstrip(" ")), l.strip()] for l in text.lstrip("\ufeff").splitlines() if l.strip() and not l.lstrip().startswith("#") and l.strip() not in ("---", "...")]
    item = lambda s: s == "-" or s.startswith("- ")

    def deeper(i, indent):
        while i < len(rows) and rows[i][0] > indent:
            i += 1
        return i

    def block(i, indent):
        out = [] if item(rows[i][1]) else {}
        while i < len(rows) and rows[i][0] >= indent:
            depth, s = rows[i]
            if depth > indent:
                i += 1
            elif isinstance(out, list):
                if not item(s):
                    break
                rest = s[1:].lstrip()
                if rest and _KEY.match(rest):                        # "- name: x" opens a map whose names line up with this one
                    rows[i] = [indent + len(s) - len(rest), rest]
                    v, i = block(i, rows[i][0])
                elif rest:
                    v, i = _scalar(rest), deeper(i + 1, indent)
                elif i + 1 < len(rows) and rows[i + 1][0] > indent:
                    v, i = block(i + 1, rows[i + 1][0])
                else:
                    v, i = None, i + 1
                out.append(v)
            else:
                if item(s):
                    break
                m, i = _KEY.match(s), i + 1
                if not m:
                    continue
                rest = (m.group(2) or "").strip()
                if rest and not rest.startswith("#"):
                    v, i = None if rest[0] in "|>" else _scalar(rest), deeper(i, indent)
                elif i < len(rows) and (rows[i][0] > indent or (rows[i][0] == indent and item(rows[i][1]))):
                    v, i = block(i, rows[i][0])
                else:
                    v = None
                out[_scalar(m.group(1))] = v
        return out, i
    try:
        return block(0, rows[0][0])[0] if rows else {}
    except RecursionError:
        return None


def load_toml_servers(text):
    """The [mcp_servers.name] tables of a Codex config.toml. (Python only reads TOML by itself from 3.11 on.)"""
    out = {}
    for m in re.finditer(r"(?ms)^\[mcp_servers\.([^\].]+)\]\s*\n(.*?)(?=^\[(?!mcp_servers\.\1\.)|\Z)", text):
        body = m.group(2)
        own = re.split(r"(?m)^\[", body)[0]
        one = lambda k: (re.search(r'(?m)^%s\s*=\s*"([^"]+)"' % k, own) or [None, None])[1]
        args = re.search(r"(?ms)^args\s*=\s*\[(.*?)\]", own)
        def table(k):
            t = re.search(r"(?ms)^%s\s*=\s*\{(.*?)\}" % k, own) or re.search(r"(?ms)^\[mcp_servers\.[^\]]+\.%s\]\s*\n(.*?)(?=^\[|\Z)" % k, body)
            return dict(re.findall(r'"?([A-Za-z_][A-Za-z0-9_\-]*)"?\s*=\s*"([^"]*)"', t.group(1))) if t else {}
        out[m.group(1).strip("\"'")] = dict(command=one("command"), url=one("url"), args=re.findall(r'"([^"]*)"', args.group(1)) if args else [], env=table("env"), headers=table("http_headers"),
                                            enabled=not re.search(r"(?m)^enabled\s*=\s*false", own))
    return {"mcp_servers": out}


def load(path, text):
    """The settings as Python values, or None when they can't be read."""
    p = str(path).lower()
    return load_toml_servers(text) if p.endswith(".toml") else load_yaml(text) if p.endswith((".yaml", ".yml")) else load_json(text)


def servers(data, agent=None, skip=lambda project: False):
    """[(name, server)] from any agent's settings. They all describe the same thing under different names."""
    out = []
    def add(block):
        if isinstance(block, dict):
            out.extend((str(k), v) for k, v in block.items() if isinstance(v, dict))
        elif isinstance(block, list):                                                         # Continue
            out.extend((str(v.get("name") or "server %d" % n), v) for n, v in enumerate(block, 1) if isinstance(v, dict))
    for key in ("mcpServers", "servers", "mcp_servers", "context_servers", "amp.mcpServers"):  # most of them; VS Code; Codex and Hermes; Zed; Amp
        add(data.get(key))
    m = data.get("mcp")                                                                        # OpenCode, and OpenClaw one level further down
    if isinstance(m, dict):
        add(m["servers"] if isinstance(m.get("servers"), dict) else m)
    if agent == "Goose":
        add(data.get("extensions"))
    if isinstance(data.get("projects"), dict):                                                 # Claude Code keeps a list per project
        for project, v in data["projects"].items():
            if isinstance(v, dict) and not skip(project):
                add(v.get("mcpServers"))
    return [(name, plain_server(sv)) for name, sv in out]


def plain_server(sv):
    """One shape for all of them: cmd, args, url, env, headers, names (variables it needs), on."""
    text = lambda d: {str(k): str(v) for k, v in d.items() if isinstance(v, (str, int, float))} if isinstance(d, dict) else {}
    cmd, args, env = sv.get("command") or sv.get("cmd"), sv.get("args"), {}
    if isinstance(cmd, dict):                                                                  # Zed, older versions
        cmd, args, env = cmd.get("path"), cmd.get("args"), text(cmd.get("env"))
    args = [str(a) for a in args] if isinstance(args, list) else []
    if isinstance(cmd, list):                                                                  # OpenCode: the command and its arguments in one list
        cmd, args = (str(cmd[0]) if cmd else None), [str(a) for a in cmd[1:]] + args
    name = re.sub(r"(?i)\.(cmd|exe|bat|ps1)$", "", re.split(r"[\\/]", str(cmd or ""))[-1])
    if name.lower() == "cmd" and len(args) > 1 and args[0].lower() == "/c":                    # Windows: cmd /c npx ...
        name, args = args[1], args[2:]
    for k in ("env", "environment", "envs"):
        env.update(text(sv.get(k)))
    options = sv.get("requestOptions") if isinstance(sv.get("requestOptions"), dict) else {}
    url = next((sv[k] for k in ("url", "serverUrl", "httpUrl", "uri") if isinstance(sv.get(k), str)), None) or next((a for a in args if a.startswith("http")), None)
    return dict(cmd=name, args=args, url=url, env=env, headers=dict(text(options.get("headers")), **text(sv.get("headers"))),
                names=[str(x) for x in sv.get("env_keys") or []] if isinstance(sv.get("env_keys"), list) else [], on=sv.get("enabled") is not False and sv.get("disabled") is not True)


_KEYNAME = re.compile(r"(?i)(^|[a-z_\-])(api_?key|auth_?token|access_?token|refresh_?token|bearer_?token|client_?secret|password)$")
_SERVERS = {"mcpServers", "servers", "mcp_servers", "context_servers", "amp.mcpServers", "mcp", "env"}


def loose_keys(data, above=()):
    """[(name, value, names above it)] for keys written straight into the settings, such as a model provider's apiKey."""
    out = []
    if len(above) > 12:
        return out
    if isinstance(data, dict):
        for k, v in data.items():
            if isinstance(v, str):
                if _KEYNAME.search(str(k)) and len(v) >= 16 and not re.search(r"\s|^(/|~|\./|https?://)|^[A-Z][A-Z0-9_]+$", v):      # not a path, an address or the name of a variable
                    out.append((str(k), v, above))
            elif k not in _SERVERS:
                out += loose_keys(v, above + (str(k),))
    elif isinstance(data, list):
        for v in data:
            out += loose_keys(v, above + ((str(v["name"]),) if isinstance(v, dict) and isinstance(v.get("name"), str) else ()))
    return out
