# Access Lens for Mac

A native macOS app for [Access Lens](../README.md). You open it, choose the AI agent you already use, approve what it may read, and it scans this Mac and shows the report in its own window.

The app does not replace the skill. It ships the skill inside it, asks your agent to run the skill's scripts, and draws the report from the `map.json` those scripts write.

## Requirements

- macOS 14 or newer.
- Python 3.9 or newer. Apple's Command Line Tools include one.
- Claude Code or Codex, installed and signed in.

## Build

```bash
mac/scripts/build-app.sh
```

This writes `mac/dist/Access Lens.app` and `mac/dist/Access-Lens.dmg`. See the comments at the top of the script for signing and notarization.

## How a scan works

1. **You choose the sources.** The consent screen lists every source from the skill's table with what it reads and what it contacts. Everything the app can run is selected to start with.
2. **The app plans the commands.** `ScanPlan` turns the selection into the exact command lines, in the skill's order.
3. **The app checks the scanner.** It copies the shipped skill to `~/Library/Application Support/Access Lens/skill` and runs the skill's self-test once for each version.
4. **Your agent runs the plan.** The app starts the agent without a terminal. The prompt carries the approved sources and the commands. The agent may run those commands and nothing else:
   - Claude Code gets only the Bash tool, with one allow rule for each planned command. Anything else is refused.
   - Codex runs in its `workspace-write` sandbox. It can write only to the skill copy and the inventory folder, and it gets network access only when a selected source needs it.
5. **The app shows the result.** The agent's events drive the progress display. The map file decides whether the scan worked. The agent's closing summary is saved beside the map in `mac-app.json`.

The inventory is the skill's own folder, `~/.access-lens`, so the app and the skill see the same data. A scan never changes an account. A fix runs only from a button you press after reading its plan.

Mail search is listed on the consent screen but cannot run from the app yet. It needs a mail tool inside the agent. Results saved through the skill still appear in the app's report.

## Develop

No Xcode is needed. Everything builds with Swift Package Manager.

```bash
cd mac
swift build
swift run AccessLensSelfTest            # fast checks
swift run AccessLensSelfTest --scan     # also a whole scan of a fake home, through a stand-in agent
swift run AccessLens                    # the app, from the build folder
```

| Target | What it holds |
|---|---|
| `AccessLensCore` | No UI. The typed map and its parser, the report's logic and wording, the scan plan and prompt, the agent adapters, the scan engine and the fix service. |
| `AccessLensUI` | SwiftUI. The app model, the window shell, setup, the scan screen and one folder for each part of the report. |
| `AccessLens` | The app's entry point. |
| `AccessLensSelfTest` | The checks. It prints one line for each check and ends with "N of N checks passed". |
| `AccessLensSnapshots` | Draws any screen into a PNG from the sample data. |

### The HTML report is the reference

`access-lens/assets/report.html` decides what the report says and how it is worked out. The app ports that logic to Swift, and the self-test loads the report's own script in JavaScriptCore and compares answers.

- A sentence that exists in the report's word table `T` is ported with the same wording in English and Japanese, and gets a `WordCase` in the self-test. The check fails when the two differ.
- A sentence only the app has lives in `Strings/App.swift` or in the screen's own words file, in both languages.
- Logic goes in `AccessLensCore` as plain functions over `Report`, so the self-test can compare it with the script.
- Sentences about the person's data arrive from the map in both languages. Show them with `l(text)`. Names of services, files and keys are never translated.

### Look at a screen

```bash
swift run AccessLensSnapshots list
swift run AccessLensSnapshots overview --out /tmp/overview.png
swift run AccessLensSnapshots overview --lang ja --dark --size 1180x2400 --out /tmp/overview-ja.png
```

The tool draws into a window that is kept off screen, so nothing appears on the display and no permission is needed. System controls are drawn as in a background window, which is why the app's buttons and switches draw themselves.

### Try a real agent on fake data

```bash
swift run AccessLensSelfTest --agent claude
swift run AccessLensSelfTest --agent codex
```

This builds the skill's fake home, puts stand-in tools first on `PATH` and runs one scan through the real agent. Account providers and 1Password are never part of it, so no real account is asked anything. The agent's provider receives the fake data and the path of the temporary folder.

Never start the app or a script against real data to test a change. Set `ACCESS_LENS_HOME` to a fake home from `mac/scripts/demo-home.py`.

### Add an agent

Add a case to `AgentKind` in `Agents/AgentKind.swift` with its program name, its arguments for an unattended run and a reader for its event lines. Give it the least access that can run the plan. Then add its event shapes to `AgentChecks.swift`.

### Refresh the sample report

```bash
mac/scripts/make-sample.sh
```
