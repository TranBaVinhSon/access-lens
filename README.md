# Access lens

Access lens is a skill for AI agents that maps every app, sign-in, and stored key that can reach your accounts. It shows what an attacker reaches if one of those services is breached, and it lists what to fix first.

The skill answers three questions for a person who has no security team:

- If this service is breached, what do I lose?
- Did anything already happen that wasn't me?
- What do I fix first?

The result is one offline HTML report in `~/.access-lens/` on your computer. Use the skill for your own accounts and your own computer only.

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

Some agents, such as Codex, keep commands from writing outside your project or from using the network. The skill needs to read your home folder and write to `~/.access-lens`, and a few optional steps need the network. Your agent asks you for this when it gets there. Allow it for these commands only. In a container or a cloud session the skill sees the files there, not yours, so run it on your own computer.

## Ask your agent

Ask in your own words. Each of these requests starts the skill:

- "Which apps have access to my Google account?"
- "What is connected to my GitHub?"
- "Rollbar got breached. Am I affected?"
- "Remove Rollbar from my GitHub."
- "Which of my accounts have no two-factor?"
- "Set up a daily security check."

Before your agent scans anything, it asks which project folders it may scan and which folders and sites belong to an employer. Employer folders and sites stay out of the scan. It then runs the scripts, reads your account settings pages in your own browser, and opens the report. If it has no tool for your browser, it opens each page for you and asks you to copy the text.

## Read the report

`~/.access-lens/report.html` has five tabs and a switch between English and Japanese.

| Tab | What it shows |
|---|---|
| Overview | How many services you have, the connection map for one account, the first three fixes, and "Did you do this?" |
| To do | One card per fix. The button opens the provider's page or copies a request that you paste to your agent. |
| Services | Every service with its last sign of use, every connection, and how each account signs in |
| What if | The services that an attacker gets into, and the services at risk, if one service is breached |
| Changes | What is new since the last check, what you removed, and known breaches of services you use |

## What the skill reads

- Project folders that you name. The scripts find `.env` files, package lists, and deploy configs.
- The settings of the AI agents on your computer. The scripts list what each agent connects to and which keys sit in its settings. They read past conversations only if you ask for `--agent-logs`.
- Browser history, only after you say yes. The scripts keep the sign-ins with Google and other accounts, with the site, the permissions, and the dates. They drop every other address.
- The sites that your browser has a saved login for, only after you say yes. The scripts read the site, the username, and the date. They never read the passwords.
- The `gh`, `aws`, `gcloud`, and `npm` tools. The scripts use the logins that those tools already have, with read-only commands.
- The 1Password command-line tool, only after you say yes. It lists login names and sites, never passwords.
- Account settings pages that only you can open, such as the connected apps and the security log. Your agent reads them in your own browser, where you are already signed in.
- Your mail, only if you connected a mail tool to your agent. It searches for security notices and sign-up mails by sender, subject, and date. It does not open the messages.

## What stays on your computer

- Secret values never leave your computer. The scripts read key files and report only names, places, and types. Your agent is told not to open those files.
- Service names, account emails, permissions, and file paths do pass through your conversation with your agent, and so reach the company that runs its model. With a model that runs on your own computer, they stay there.
- The skill stores no logins and no tokens. You sign in yourself. Your agent never types a password or a code.
- Three optional checks download whole public lists and match them on your computer, so no one learns which services you have. The lists come from Have I Been Pwned, 2FA Directory, and JustDeleteMe.
- `access-lens/scripts/fetch_icons.py` asks each site for its icon once, and it asks a public icon service about well-known services. It sends only site names, but someone who watches the network can see which sites it contacted. Run it with `--offline` to use only the icons that your browser already stored.
- The map would help an attacker. Keep `~/.access-lens` out of repositories, shared folders, and cloud notes. `rm -r ~/.access-lens` removes every trace.

## What the skill changes

Scans change nothing. The skill removes an app's access or an unused key only when your own message names the item. Your agent shows the plan first and waits for your yes, one item at a time.

`access-lens/scripts/fix.py` is the only script that changes anything outside `~/.access-lens`. It can make a file private, turn off an AWS key, delete a GitHub deploy key, and delete a GitHub SSH key.

To remove an app's access to Google or GitHub, your agent opens the provider's own page in your browser and presses the one control that the plan names, or tells you what to press. If the page asks for a password or a code, you type it. When you close an account, you make the last click.

## Check the scripts yourself

The scripts see every key on your computer, so read them before you run them. The self-test checks the safety promises on a fake home folder, with stand-in `gh` and `aws` commands. It touches nothing of yours.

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
