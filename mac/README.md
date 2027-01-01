# Access Lens for Mac

A native macOS app for [Access Lens](../README.md). You open it, choose the AI agent you already use, approve what it may read, and it scans this Mac and shows the report in its own window.

The app does not replace the skill. It ships the skill inside it, asks your agent to run the skill's scripts, and draws the report from the `map.json` those scripts write. The app and the skill use the same folder, `~/.access-lens`, so a scan from one appears in the other.

## Requirements

- macOS 14 or newer.
- Python 3.9 or newer. Apple's Command Line Tools include one.
- Claude Code or Codex, installed and signed in. A scan starts the agent without your own settings for it, so a sign-in that lives only in a settings file does not carry over.

## Install

No download exists yet, so [build the disk image](#build-the-app) first.

1. Open `Access-Lens-<version>.dmg`.
2. Drag **Access Lens** to **Applications**.
3. Open **Access Lens** from **Applications**.

### Open a build that Apple has not notarized

The build script signs the app ad hoc unless you give it a Developer ID. An ad hoc build opens normally on the Mac that built it. macOS blocks a downloaded copy of that build, because Apple has not checked it.

To open a blocked copy that you trust:

- On macOS 15 or newer, try to open the app once. Then go to **System Settings > Privacy & Security**, scroll to **Security**, and click **Open Anyway**.
- On macOS 14, Control-click the app, choose **Open**, then click **Open**.

## Build the app

```bash
mac/scripts/build-app.sh
```

The script needs Apple's Command Line Tools, not Xcode. It writes `mac/dist/Access Lens.app` and `mac/dist/Access-Lens-<version>.dmg`. The version comes from `mac/Packaging/Info.plist`.

Three environment variables change the build:

| Variable | What it sets | Default |
|---|---|---|
| `ACCESS_LENS_ARCHS` | The processor types to build for. | `arm64 x86_64` |
| `ACCESS_LENS_SIGN_IDENTITY` | A "Developer ID Application" identity. The script signs the app with the hardened runtime, then signs the disk image. | An ad hoc signature |
| `ACCESS_LENS_NOTARY_PROFILE` | A `notarytool` keychain profile. The script sends the disk image to Apple and staples the ticket to it. Without a signing identity, the script ignores this variable. | No notarization |

The Developer ID and notarization steps have never run, and the Intel half of the build has never started on an Intel Mac. Every build so far is ad hoc and was tried on Apple silicon only.

## How a scan works

1. **You choose the sources.** The consent screen lists every source from the skill's table with what it reads and what it contacts. Everything the app can run is selected to start with.
2. **The app plans the commands.** `ScanPlan` turns the selection into the exact command lines, in the skill's order. Each line starts with `./python3`. That file is a launcher the app writes into its copy of the skill, and it starts the Python the app checked. A plain `python3` is whatever the agent's shell finds first, and the login shell that Codex uses puts the system folders ahead of yours.
3. **The app checks the scanner.** It copies the shipped skill to `~/Library/Application Support/Access Lens/skill` and runs the skill's self-test once for each version. The copy is rebuilt before every scan and every fix, and again after every scan, so nothing an agent leaves in that folder is ever run.
4. **Your agent runs the plan.** The app starts the agent without a terminal and without your own settings for it. The prompt carries the approved sources and the commands. The two agents are held in different ways:
   - Claude Code gets only the Bash tool, with one allow rule for each planned command. Beyond the plan it can run only commands that read inside the skill copy, such as `ls scripts`. That folder holds the scripts and none of your data. Every other command is refused.
   - Codex cannot be held to a list of commands. It runs in its `workspace-write` sandbox, so it can read this Mac and run other commands, but it can write only to the skill copy, the inventory folder, and temporary folders. It gets network access only when a selected source needs it. The prompt tells it to run only the planned commands. The skill notices the sandbox and says in its output that files may be missing.
5. **The app shows the result.** A step counts as done only when the agent ran that exact command line and the command ended without an error. The map file decides whether the scan worked. The agent's closing summary is saved beside the map in `mac-app.json`, with the number of commands the agent tried outside the plan.

The Mac stays awake until the scan ends. Quitting the app stops the scan and the agent.

macOS protects some folders. During a scan it can ask whether Access Lens may open your Desktop, Documents and Downloads folders. If you refuse, the scan does not see what is in them. Safari's history stays closed unless you give Access Lens Full Disk Access in **System Settings > Privacy & Security**, and the scan's output then says that it could not read Safari. Nobody has tried these prompts with a packaged build yet.

A scan never changes an account. A fix runs only from a button you press after reading its plan, and only for the four changes `fix.py` can make. For every other fix, the app opens the provider's page or gives you a request to paste into your agent.

The app cannot run a mail search, because a mail search needs a mail tool inside the agent. The consent screen lists the source and says so. To include mail, ask your agent to run the mail search through the skill. Its results join the app's report at the next scan.

## Develop

No Xcode is needed. Everything builds with Swift Package Manager. Run the commands in this section from the `mac` folder.

```bash
swift build
swift run AccessLensSelfTest            # fast checks
swift run AccessLensSelfTest --scan     # also a whole scan of a fake home, through a stand-in agent
```

On battery, macOS can put the Mac to sleep in the middle of a long run. The time limits in the checks keep counting while the Mac sleeps, so a check can fail when the code is right. Start a long run with `caffeinate -i`, as in `caffeinate -i swift run AccessLensSelfTest --scan`.

| Target | What it holds |
|---|---|
| `AccessLensCore` | No UI. The typed map and its parser, the report's logic and wording, the scan plan and prompt, the agent adapters, the scan engine and the fix service. |
| `AccessLensUI` | SwiftUI. The app model, the window shell, setup, the scan screen and one folder for each part of the report. |
| `AccessLens` | The app's entry point. |
| `AccessLensSelfTest` | The checks. It prints one line for each check and ends with "N of N checks passed". |
| `AccessLensSnapshots` | Draws any screen into a PNG from the sample data. |

### Run the app on fake data

Never start the app or a script against real data to test a change. `swift run AccessLens` with no variables reads your own home folder.

```bash
python3 scripts/demo-home.py /tmp/access-lens-demo
python3 ../access-lens/scripts/selftest.py --demo /tmp/access-lens-demo/out
ACCESS_LENS_HOME=/tmp/access-lens-demo/home ACCESS_LENS_OUT=/tmp/access-lens-demo/out \
  PATH=/tmp/access-lens-demo/bin:/usr/bin:/bin swift run AccessLens
```

`ACCESS_LENS_HOME` is the home folder a scan covers. `ACCESS_LENS_OUT` is the inventory folder, here an example report. With `ACCESS_LENS_HOME` set, the app keeps the `PATH` you give it, so the stand-in tools in `bin` stay in front of real ones. That `PATH` holds no agent, so the app shows the report but cannot scan.

### Try a real agent on fake data

```bash
swift run AccessLensSelfTest --agent claude
swift run AccessLensSelfTest --agent codex
swift run AccessLensSelfTest --agent claude --slow 150    # holds the first command back for 150 s
swift run AccessLensSelfTest --agent claude --probe       # no scan: which commands outside the plan run?
```

This builds the skill's fake home, puts stand-in tools first on `PATH` and runs one scan through the real agent. Account providers and 1Password are never part of it, so no real account is asked anything.

The agent's provider receives the fake data and the path of the temporary folder. Before the agent starts, the trial runs the plan by itself and stops if the output or the agent's arguments name this Mac, your account or your home folder.

Run `--slow` after you change how a command is started. It shows that the agent waits for a long command, and it prints whether the first command went through the Python the app chose.

Run `--probe` after you change an agent's arguments in `AgentKind`, and after the agent itself changes how it handles permissions. It asks the agent for 15 harmless commands that are not in the plan and prints which of them ran.

### The HTML report is the reference

`access-lens/assets/report.html` decides what the report says and how it is worked out. The app ports that logic to Swift, and the self-test loads the report's own script in JavaScriptCore and compares answers.

- A sentence that exists in the report's word table `T` is ported with the same wording in English and Japanese, and gets a `WordCase` in the self-test. The check fails when the two differ.
- A sentence only the app has lives in `Strings/App.swift` or in the screen's own words file, in both languages.
- Logic goes in `AccessLensCore` as plain functions over `Report`, so the self-test can compare it with the script.
- Sentences about the person's data arrive from the map in both languages. Show them with `l(text)`. Names of services, files and keys are never translated.

Swift Package Manager refuses two files with the same name in one target. Name a screen's logic file `Report/<Screen>.swift` and its words file `Strings/<Screen>Words.swift`.

### Look at a screen

```bash
swift run AccessLensSnapshots list
swift run AccessLensSnapshots overview --out /tmp/overview.png
swift run AccessLensSnapshots overview --lang ja --dark --size 1180x2400 --out /tmp/overview-ja.png
scripts/snapshots.sh /tmp/shots                 # every screen, both languages, light and dark
scripts/snapshots.sh /tmp/shots todo whatif     # only the named screens
```

The tool draws into a window that is kept off screen, so nothing appears on the display and no permission is needed. System controls are drawn as in a background window, which is why the app's buttons and switches draw themselves.

Those screens come from the sample data. To draw what the app shows when it opens on a folder, use `launch`. It runs only on a fake home.

```bash
ACCESS_LENS_HOME=/tmp/access-lens-demo/home ACCESS_LENS_OUT=/tmp/access-lens-demo/out \
  swift run AccessLensSnapshots launch --out /tmp/launch.png
```

### Add an agent

Add a case to `AgentKind` in `Agents/AgentKind.swift` with its program name, its arguments and variables for an unattended run, and a reader for its event lines. Give it the least access that can run the plan, and start it without the person's own settings. Say what it can still do in `agentLimits` in `Strings/App.swift`. Then add its event shapes to `AgentChecks.swift` and run `--probe` against it.

### Refresh the sample report

After the map format changes, rebuild `Resources/sample-map.json` from the skill's fake home:

```bash
scripts/make-sample.sh
```
