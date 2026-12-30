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
| Changes | What is new since the last check, what you removed, and known breaches of services you use |

## Choose what to inspect

The following options are independent. The agent asks for consent in conversation. Running a script yourself starts that check immediately.

| Scope | What the script reads |
|---|---|
| Project only | `scan_local.py --projects-only --projects ~/code/shop` checks that project for credential files, dependencies, build workflows and agent settings. |
| Whole personal computer | `scan_local.py --all-projects` checks known credential stores, SSH keys, startup files, environment variables, AI settings and extensions. It also searches your home folder at any depth for supported project files. The project search skips links and common dependency and build folders. A key stored in several files counts once, and a git worktree counts as its repository. |
| Limited computer check | `scan_local.py` skips project discovery. Add `--projects ~/code` to search selected folders up to six levels deep. Use `--exclude PATH` with either computer check to skip a path. |
| Private histories | `--shell-history` and `--agent-logs` separately enable command history and AI transcripts. |
| Browser history | `scan_history.py` checks all supported profiles, including work profiles. Use `--db FILE` for a single profile or `--exclude-site` to filter domains. |
| Saved logins | `scan_history.py --logins` adds sites, emails and dates to the history check. The Chromium query omits the password column. A temporary copy can include the full database. |
| Mail search | No script reads mail. If your agent has a mail tool and you approve, it searches for sign-up emails and security notices and keeps the sender, subject and date. It does not open messages. |

For a separate audit, set `ACCESS_LENS_OUT` to a fresh private directory under `~/.access-lens/` for every command. The map combines earlier observations in the selected directory. Changing folder or history options starts a new comparison baseline. Old files remain on disk.

## Network requests

| Command | What goes over the network |
|---|---|
| `collect_cli.py --only github` | The selected provider receives authenticated requests. Other choices are `aws`, `gcloud`, `npm` and `1password`. GitHub can include organizations. AWS checks up to 20 profiles. Google Cloud can list multiple accounts. |
| `collect_cli.py` | Checks GitHub, AWS, Google Cloud and npm using existing sign-ins. Add `--deep` for repository details or `--1password` for 1Password login metadata. |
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

After you change a file in `access-lens/`, rebuild the package:

```bash
rm -f access-lens.skill
zip -r -X -D access-lens.skill access-lens -x "*/__pycache__/*" "*.pyc" "*.DS_Store"
```
