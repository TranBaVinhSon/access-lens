# Access lens

Access lens is a skill for AI agents that maps connections and stored credentials for your personal accounts. It shows what an attacker reaches if one of those services is breached, and it lists what to fix first.

The skill answers three questions for a person who has no security team:

- If this service is breached, what do I lose?
- Did anything already happen that wasn't me?
- What do I fix first?

The result is one offline HTML report in `~/.access-lens/` on your computer. You can audit a personal computer that you also use for work. Leave company-managed devices and shared infrastructure to your security team.

**Before you scan**

Access Lens has no backend of its own. A hosted AI provider can still receive command results, including service names, email addresses, permissions, file paths and recent activity. The scripts block recognized secrets before returning output. No filter can recognize every password, token or key. Keep credentials, screenshots and full settings pages out of chat.

It works with any AI agent that can run commands on your computer, such as Claude Code, Codex, Gemini CLI, GitHub Copilot, Cursor, OpenCode, or Goose. It follows the open [Agent Skills](https://agentskills.io) format, and the scripts are plain Python with no tie to any one agent. It also checks the AI agents it knows on your computer, not only the one that runs it.

## How Access Lens builds your security map

Access Lens combines the checks you approve with earlier observations in the same output folder to build an offline snapshot. [`build_map.py`](access-lens/scripts/build_map.py) follows each connection as far as its permissions allow, ranks fixes and embeds the results in `report.html`.

```mermaid
flowchart LR
    accTitle: How Access Lens builds the offline report
    accDescr: Local files, optional histories, signed-in tools, reviewed settings and mail search provide account evidence. Public lists add context to the offline report.
    subgraph sources["Sources you choose"]
        local["Computer and projects<br/>Keys, AI tools, workflows"]
        history["Optional histories<br/>Shell commands, AI chats"]
        browser["Browser profiles<br/>Visits, sign-ins, saved logins"]
        cli["Signed-in tools<br/>GitHub, AWS, Google Cloud<br/>npm, 1Password"]
        reviewed["Reviewed account settings<br/>and optional mail search"]
        lists["Public lists<br/>Breaches, 2FA, closure links"]
    end
    map("Access map<br/>build_map.py")
    local --> map
    history --> map
    browser --> map
    cli --> map
    reviewed --> map
    lists -.-> map
    subgraph report["Offline report · report.html"]
        overview["Overview and Services<br/>Connections and sign-ins"]
        impact["What if<br/>Accounts at risk"]
        fixes["To do<br/>What to fix first"]
        changes["Changes<br/>New and removed access"]
    end
    map --> overview
    map --> impact
    map --> fixes
    map --> changes
    style map fill:#155e59,stroke:#0d9488,color:#fff
```

The solid arrows show [where account evidence comes from](#choose-what-to-inspect). The dotted arrow shows optional [public lists](#public-lists) that add context to services already on the map.

**How current is the map?** Opening the report doesn't refresh it. Open **Coverage** to see when each source was checked and which checks were partial. **Changes** compares the current snapshot with the last one from an earlier day if the scan scope matches.

## Install the skill

The scripts need Python 3.9 or newer and no other packages.

### With one command

If you have Node.js, the [`skills`](https://github.com/vercel-labs/skills) installer finds the agents you have and puts the skill where each one looks:

```bash
npx skills add TranBaVinhSon/access-lens -g
```

### By hand

Most agents read skills from one shared folder, `~/.agents/skills`:

```bash
git clone https://github.com/TranBaVinhSon/access-lens.git
mkdir -p ~/.agents/skills
cp -r access-lens/access-lens ~/.agents/skills/access-lens
```

| Agent | Folder |
|---|---|
| Codex, Gemini CLI, GitHub Copilot, Cursor, OpenCode, Qwen Code, Goose, Cline, Roo Code, Amp, Windsurf, Zed | `~/.agents/skills` |
| Claude Code | `~/.claude/skills` |
| Continue | `~/.continue/skills` |
| Hermes Agent | `~/.hermes/skills` |

To use one copy for Claude Code too, link it: `mkdir -p ~/.claude/skills && ln -s ~/.agents/skills/access-lens ~/.claude/skills/access-lens`. If your agent is not in the table, look for "skills" in its documentation.

### In the Claude app

Go to **Customize > Skills** and upload `access-lens.skill`. The file is a ZIP archive of the `access-lens` folder. If the upload accepts only `.zip` files, rename the file to `access-lens.zip`. [Use skills in Claude](https://support.claude.com/en/articles/12512180-use-skills-in-claude) describes the upload.

### With an agent that has no skills

Any agent that can read a file and run a command will do. Start with this request:

> Read ~/.agents/skills/access-lens/SKILL.md and follow it. Which apps have access to my GitHub?

### If your agent runs in a sandbox

Some agents, such as Codex, keep commands from writing outside your project or from using the network. Allow read access to the sources you select and write access to `~/.access-lens`. Some optional checks need network access. Your agent asks you for this when it gets there. Allow it for these commands only. In a container or a cloud session the skill sees the files there, not yours, so run it on your own computer.

## Use the Mac app

The `mac` folder holds a native macOS app for people who would rather click than type requests to an agent. You open the app, choose Claude Code or Codex, and approve the sources. The app asks that agent to run the same scripts, then shows the report in its own window.

The app and the skill use the same folder, `~/.access-lens`. A scan from the app also writes `report.html`, and a scan through the skill appears in the app.

No download exists yet. Build the app from this repository:

```bash
mac/scripts/build-app.sh
```

[Access Lens for Mac](mac/README.md) lists the requirements and describes how to open the build and how a scan works.

## Ask your agent

Ask in your own words. Each of these requests starts the skill:

- "Which apps have access to my Google account?"
- "Audit my whole personal computer, including my work projects. Include browser history, GitHub, Google Cloud, AWS and npm."
- "What is connected to my GitHub?"
- "Rollbar got breached. Am I affected?"
- "Remove Rollbar from my GitHub."
- "Which of my accounts have no two-factor?"
- "Set up a daily security check."

The agent explains what each check covers and asks for your selection once. For a full audit it proposes every source in that one question, and you drop the ones you don't want. Work projects, browser profiles and account memberships can appear in the selected checks. Choose sources you're authorized to check and share with your AI provider. You can name exclusions, or proceed without sorting work and personal items first.

A GitHub check can use just GitHub. For private settings pages, review the page yourself and share only the relevant app names, permissions and dates.

## Read the report

The agent opens `~/.access-lens/report.html` in your browser when the audit finishes. It has five tabs and a switch between English and Japanese.

| Tab | What it shows |
|---|---|
| Overview | How many services you have, the connection map for one account, the first three fixes, and "Did you do this?" |
| To do | One card per fix. The button opens the provider's page or copies a request that you paste to your agent. |
| Services | Every service with its last sign of use, every connection, and how each account signs in |
| What if | The services that an attacker gets into, and the services at risk, if one service is breached |
| Changes | New access, what you removed, recent activity and known breaches of services you use |

### How to read a connection

In **Overview**, select an account to see what can reach it on the left and what it opens on the right. Select an app connection to see what it allows and whether settings confirm it or browser history suggests it.

Here's a GitHub example from the [self-test](access-lens/scripts/selftest.py). Each arrow points in the direction of access.

```mermaid
flowchart LR
    accTitle: Example connections for a GitHub account
    accDescr: Rollbar can change code in GitHub. GitHub stores an AWS key for builds and signs you in to Vercel.
    rollbar["Rollbar"] -->|can change code in| github("GitHub")
    github -->|stores a build key for| aws["AWS"]
    github -->|signs you in to| vercel["Vercel"]
    style github fill:#155e59,stroke:#0d9488,color:#fff
```

In **What if**, a Rollbar breach puts AWS at risk because Rollbar can change code that uses the stored key. That permission alone doesn't let someone sign in as you on GitHub, so the path to Vercel stops there.

## Choose what to inspect

The agent asks which sources you approve. Running a script yourself starts that check immediately. The scripts save observations under `~/.access-lens/observed/` by default.

For a separate audit, set `ACCESS_LENS_OUT` to a fresh private directory under `~/.access-lens/` for every command. The map combines earlier observations in the selected directory. Changing folder or history options starts a new comparison baseline. Old files remain on disk.

### Computer and projects

[`scan_local.py`](access-lens/scripts/scan_local.py) reads local files without contacting providers. A key stored in several files counts once, and a Git worktree counts as its repository.

| Source | What it can reveal |
|---|---|
| Credential stores, SSH keys, shell startup files and environment variables | Which services a key might open, where copies are stored and which files have overly broad permissions. |
| Project files | `.env` files can contain keys. Package manifests and Terraform files suggest which services a project uses. GitHub Actions workflows show which actions run and which secret names they reference. |
| [AI agent settings](access-lens/scripts/agents.py) and extensions | MCP servers, commands that run automatically, editor extensions and browser extensions that can read every site. |
| Command history (`--shell-history`) | Recognizable keys typed into commands, including Bash, Zsh and fish history. |
| AI conversations (`--agent-logs`) | Recognizable keys pasted into supported agents' past sessions. This check and command history require separate opt-ins. |

Choose one of these search scopes.

- **Computer only.** `scan_local.py` skips project discovery.
- **Computer and projects.** Add `--projects ~/code` to search up to six levels deep or `--all-projects` to search your home folder at any depth. Project discovery skips links and common dependency and build folders. Use `--exclude PATH` to skip a path.
- **One project only.** `scan_local.py --projects-only --projects ~/code/shop` skips computer-wide checks and cannot include command history or AI conversations.

### Browser profiles

[`scan_history.py`](access-lens/scripts/scan_history.py) checks local history in supported Chrome, Arc, Brave, Edge, Vivaldi, Chromium, Firefox and Safari profiles, including work profiles. Use `--db FILE` for one history database or `--exclude-site DOMAIN` to omit a site and its subdomains.

| Source | What it can reveal |
|---|---|
| Browsing history | Visits and dates suggest recent use. Sign-in redirects suggest app connections. A two-factor challenge shows that a second step appeared on that date. Account settings can confirm whether it is still enabled. |
| Saved logins (`--logins`) | Adds sites and dates from Chromium-based browsers and Firefox. Chromium can also supply email addresses. The query omits the password column, though a temporary copy can include the full database. Safari's saved logins are outside this check. |

### Signed-in account tools

[`collect_cli.py`](access-lens/scripts/collect_cli.py) uses existing command-line sign-ins. Run it with `--only` and one provider to limit requests. Without flags it checks GitHub, AWS, Google Cloud and npm. Results depend on the signed-in account's permissions.

| Provider option | What the tool checks |
|---|---|
| `--only github` | CLI permissions, two-factor status, SSH keys, visible app installations and recent activity such as repositories made public. It checks up to 30 organizations. Review GitHub settings for OAuth apps, personal installations and sign-in history. |
| `--only github --deep` | Adds deploy keys, webhook domains and GitHub Actions secret names for up to 100 repositories you own. A secret name can suggest a service without revealing the value. |
| `--only aws` | Up to 20 profiles, counting each AWS account once. Checks key status and last use, root and console user MFA, policy and group names, external role trust and selected CloudTrail events in `us-east-1`. |
| `--only gcloud` | Lists signed-in Google accounts and counts up to 50 projects visible to the active configuration. The same count appears for each account. It doesn't verify each account's project permissions. |
| `--only npm` | The signed-in username and two-factor status from the npm profile. |
| `--only 1password` | Login titles, sites and email addresses when available. Passwords stay out of the inventory. Use `--1password` to include this with the four default providers. |

### Reviewed settings and mail

- **Account settings.** Review [provider pages](access-lens/references/pages.md) privately. Share only the app names, permission labels, sign-in methods, devices or security events needed for the check. [`add_page.py`](access-lens/scripts/add_page.py) saves [reviewed facts](access-lens/references/data-format.md). Mark a list complete only after checking every entry.
- **Optional mail search.** With approval, your agent's mail tool searches senders and subjects for sign-ups from any date and security notices from the last 90 days. The agent records account hints and summarizes alerts without saving subjects or opening messages. A sign-up email alone can't confirm that an account is still active.

### Public lists

After the first map build, these optional checks download whole lists and match them locally against `map.json`. Rebuild the report to include the matches.

| Source and script | What a match means |
|---|---|
| Have I Been Pwned · [`check_breaches.py`](access-lens/scripts/check_breaches.py) | A service on the map has a published breach. Whether your own data was involved remains unknown. |
| 2FA Directory and its passkey list · [`check_2fa.py`](access-lens/scripts/check_2fa.py) | The service offers a sign-in method. Check your account settings to see whether you enabled it. |
| JustDeleteMe · [`check_close.py`](access-lens/scripts/check_close.py) | The directory lists account closure instructions and how difficult the process is. |

## Network requests

| Command | What goes over the network |
|---|---|
| `collect_cli.py` | Each [selected provider](#signed-in-account-tools) receives authenticated requests through its command-line tool. |
| `check_breaches.py`, `check_2fa.py`, `check_close.py` | Download public lists from Have I Been Pwned, 2FA Directory and JustDeleteMe on GitHub. Each host sees your request. The scripts match sites locally. |
| `fetch_icons.py` | Uses browser icon caches by default. With `--online`, sites, redirects, linked icon hosts and DuckDuckGo can learn your network address and sites of interest. Add `--no-lookup` to skip DuckDuckGo. Skip the command for letters. |
| `recheck.py` | Repeats saved local scans, including approved histories. Add `--cli` for the last account collection or `--online` for public lists. Scheduled icon refreshes use only local caches. If a public list can't be refreshed, the result says it is incomplete. |

A mail search goes through your agent's mail tool, so your AI provider receives the matching senders, subjects and dates. Subjects can contain sign-in codes. The agent skips those results, but your AI provider still receives them.

Opening a provider page also contacts that provider. The HTML report can open offline. Keep it, the JSON files, any copied excerpts and scheduled logs private. Deleting local files does not clear agent transcripts, provider records or backups.

## What the skill changes

Scans write local results. The skill changes a key or a file only when your own message names the item. Your agent shows the plan first and waits for your yes, one item at a time.

`access-lens/scripts/fix.py` is the only script that changes anything outside `~/.access-lens`. It can make a file private, turn off an AWS key, delete a GitHub deploy key, and delete a GitHub SSH key.

For actions on Google or GitHub settings pages, the agent explains the steps. You review the target, remove access and check the result in your own browser. If the page asks for a password or a code, you type it. When you close an account, you make the last click.

## Check the scripts yourself

Review the scripts before you run them. The self-test uses fake credentials, temporary home folders and stand-in account commands to check filtering and map behavior.

```bash
python3 access-lens/scripts/selftest.py
```

## Repository layout

| Path | Contents |
|---|---|
| `access-lens/SKILL.md` | The instructions that your agent follows |
| `access-lens/scripts/` | The scanners, the map builder, `fix.py`, and the self-test |
| `access-lens/scripts/agents.py` | The AI agents that the scan knows, and where each keeps its settings. Add an entry to cover another one. |
| `access-lens/references/` | The list of settings pages and the data format |
| `access-lens/assets/` | The report template and the service catalog |
| `access-lens.skill` | The packaged skill, built from the `access-lens` folder |
| `mac/` | The macOS app, which runs the skill through your agent and shows the report in a window |

After you change a file in `access-lens/`, rebuild the package:

```bash
rm -f access-lens.skill
zip -r -X -D access-lens.skill access-lens -x "*/__pycache__/*" "*.pyc" "*.DS_Store"
```
