import AccessLensCore
import Foundation

let standInAgent = """
  #!/usr/bin/python3
  import json, os, subprocess, sys, time
  if "--version" in sys.argv:
      sys.exit(print("stand-in 1.0"))
  mode = sys.argv[0] + " --" + os.environ.get("STAND_IN_MODE", "")
  rules = [a[5:-1] for a in sys.argv if a.startswith("Bash(") and a.endswith(")")]
  say = lambda **event: print(json.dumps(event), flush=True)
  say(type="system", subtype="init", model="stand-in")
  if "--sleep" in mode:
      time.sleep(60)
  if "--refuse" in mode:
      sys.exit("Not signed in. Run the agent in a terminal first.")
  for i, command in enumerate(rules):
      say(type="assistant", message={"content": [{"type": "tool_use", "id": "t%d" % i, "name": "Bash", "input": {"command": command}}]})
      done = subprocess.run(command, shell=True, capture_output=True, text=True)
      say(type="user", message={"content": [{"type": "tool_result", "tool_use_id": "t%d" % i, "is_error": done.returncode != 0, "content": done.stdout + done.stderr}]})
  say(type="result", subtype="success", is_error=False, result="Stand-in summary.", total_cost_usd=0, permission_denials=[])
  """

func runScanChecks(_ checks: Checks, _ live: AppEnvironment) async {
  checks.section("A whole scan on the fake home")
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent("access-lens-mac-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
  defer { try? fm.removeItem(at: root) }
  guard let skill = live.bundledSkill else { return }
  let builder = skill.deletingLastPathComponent().appendingPathComponent("mac/scripts/demo-home.py")
  let python = URL(fileURLWithPath: "/usr/bin/python3")
  let made = await ProcessRunner.run(
    ProcessSpec(executable: python, arguments: [builder.path, root.path], environment: ["PATH": "/usr/bin:/bin"]), timeout: .seconds(60))
  guard made.succeeded else {
    checks.check("the fake home is built", false, made.errors + (made.launchFailure ?? ""))
    return
  }
  let home = root.appendingPathComponent("home"), bin = root.appendingPathComponent("bin")
  var environment = AppEnvironment(
    home: home, inventory: root.appendingPathComponent("out"), support: root.appendingPathComponent("support"),
    bundledSkill: skill, sampleMap: nil, isTestHome: true,
    variables: ["ACCESS_LENS_HOME": home.path, "PATH": "\(bin.path):/usr/bin:/bin", "HOME": home.path, "TMPDIR": root.path])
  let toolchain = await Toolchain.discover(environment)
  checks.check("Python is found and new enough", toolchain.python?.isSupported == true, "\(String(describing: toolchain.python))")
  checks.check("no real agent is picked up from a test PATH", toolchain.agents.isEmpty)
  var loosePath = environment
  loosePath.variables["PATH"] = ".:relative/bin:\(bin.path):/usr/bin:/bin"
  let strict = await Toolchain.discover(loosePath)
  checks.equal("a PATH entry that is not a full path is dropped", strict.searchPath, [bin.path, "/usr/bin", "/bin"])

  func agent(_ name: String) -> AgentInstall {
    let path = root.appendingPathComponent(name)
    fm.createFile(atPath: path.path, contents: Data(standInAgent.utf8), attributes: [.posixPermissions: 0o755])
    return AgentInstall(kind: .claudeCode, path: path)
  }
  var selection = ScanSelection.full
  selection.set(.publicLists, false)
  let plan = ScanPlan(selection)
  let engine = ScanEngine(environment: environment, toolchain: toolchain)

  final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var phases: [ScanPhase] = [], last: ScanProgress?
    func take(_ update: ScanUpdate) {
      lock.lock()
      defer { lock.unlock() }
      switch update {
      case .phase(let phase): phases.append(phase)
      case .progress(let progress): last = progress
      }
    }
    var value: ([ScanPhase], ScanProgress?) { lock.lock(); defer { lock.unlock() }; return (phases, last) }
  }
  let seen = Seen()
  let record = await engine.run(ScanRequest(agent: agent("stand-in"), plan: plan, language: .en)) { seen.take($0) }
  checks.equal("the scan completes", record.outcome, .complete)
  checks.equal("every planned command ran", record.steps.map(\.state), plan.commands.map { _ in .done })
  checks.equal("the phases come in order", seen.value.0, [.preparing, .selfTest, .scanning])
  checks.check("the last update shows the whole scan done", seen.value.1?.fraction == 1)
  checks.equal("the agent's summary is kept with the scan", ScanRecord.load(from: environment.scanRecord)?.summary, "Stand-in summary.")
  checks.check("the scan record is private", (try? fm.attributesOfItem(atPath: environment.scanRecord.path)[.posixPermissions] as? Int) == 0o600)
  checks.check("the skill is run from the app's own copy", fm.fileExists(atPath: environment.skill.appendingPathComponent("scripts/build_map.py").path))
  checks.check("the scripts leave no compiled files behind", (try? SkillRunner.digest(of: environment.skill)) == (try? SkillRunner.digest(of: skill)) && !fm.fileExists(atPath: environment.skill.appendingPathComponent("scripts/__pycache__").path))
  checks.check("the scan saw the fake home, not the real one", record.steps.first?.output.contains("~/.aws/credentials") == true)
  checks.check("the account step used the stand-in tools", record.steps.contains { $0.output.contains("demo-dev") } && fm.fileExists(atPath: bin.appendingPathComponent("calls.log").path))

  guard let data = try? Data(contentsOf: environment.map), let map = try? MapParser.parse(data) else {
    checks.check("the new map opens in the app", false)
    return
  }
  let report = Report(map)
  checks.check("the new map opens in the app", report.services.count > 10 && map.stats.services == report.services.count, "\(report.services.count) services")
  checks.check("the map has fixes and a worst case", !map.findings.isEmpty && !map.ranking.isEmpty)

  let marker = environment.support.appendingPathComponent("selftest-passed")
  let firstPass = try? fm.attributesOfItem(atPath: marker.path)[.modificationDate] as? Date
  let again = await engine.run(ScanRequest(agent: agent("stand-in"), plan: ScanPlan(ScanSelection([.computer])), language: .en)) { _ in }
  checks.check(
    "a second scan skips the self-test and still completes",
    again.outcome == .complete && firstPass != nil && firstPass == (try? fm.attributesOfItem(atPath: marker.path)[.modificationDate] as? Date))

  let old = root.appendingPathComponent("old-bin")
  try? fm.createDirectory(at: old, withIntermediateDirectories: true)
  let tooOld = "#!/bin/sh\nif [ \"$1\" = -c ]; then echo 3.8.0; exit 0; fi\necho 'this Python is too old' >&2\nexit 1\n"
  fm.createFile(atPath: old.appendingPathComponent("python3").path, contents: Data(tooOld.utf8), attributes: [.posixPermissions: 0o755])
  var oldFirst = environment
  oldFirst.variables["PATH"] = "\(old.path):\(bin.path):/usr/bin:/bin"
  let newer = await Toolchain.discover(oldFirst)
  let pastOld = await ScanEngine(environment: oldFirst, toolchain: newer)
    .run(ScanRequest(agent: agent("stand-in"), plan: ScanPlan(ScanSelection([.computer])), language: .en)) { _ in }
  checks.check(
    "a scan runs the Python the app checked, not an older one that comes first on PATH",
    newer.python?.path.path == "/usr/bin/python3" && pastOld.outcome == .complete,
    "\(newer.python?.path.path ?? "none") \(pastOld.outcome) \(pastOld.steps.first?.output.prefix(120) ?? "")")

  let odd = root.appendingPathComponent("odd folder's")
  try? fm.createDirectory(at: odd, withIntermediateDirectories: true)
  try? fm.createSymbolicLink(at: odd.appendingPathComponent("python3"), withDestinationURL: python)
  var oddTools = toolchain
  oddTools.python = PythonInstall(path: odd.appendingPathComponent("python3"), version: toolchain.python?.version ?? [3, 9])
  _ = try? SkillRunner(environment: environment, toolchain: oddTools).install()
  let throughOdd = await ProcessRunner.run(
    ProcessSpec(
      executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "./\(SkillRunner.launcher) -c 'print(6 * 7)'"],
      environment: ["PATH": "/usr/bin:/bin"], directory: environment.skill),
    timeout: .seconds(30))
  checks.equal("the launcher starts a Python whose path has a space and a quote", throughOdd.output.trimmingCharacters(in: .whitespacesAndNewlines), "42")
  _ = try? engine.skill.install()

  let refused = await engine.run(ScanRequest(agent: agent("stand-in --refuse"), plan: plan, language: .en)) { _ in }
  checks.check("an agent that cannot start fails with its own words", refused.outcome == .failed && refused.failure?.contains("Not signed in") == true, "\(refused.outcome) \(refused.failure ?? "")")
  checks.equal("a failed scan keeps the last good record", ScanRecord.load(from: environment.scanRecord)?.outcome, .complete)

  let sleeper = agent("stand-in --sleep")
  let started = Date()
  let task = Task { await engine.run(ScanRequest(agent: sleeper, plan: plan, language: .en)) { _ in } }
  try? await Task.sleep(for: .seconds(2))
  let held = await ProcessRunner.run(
    ProcessSpec(executable: URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["-g", "assertions"], environment: [:]), timeout: .seconds(20))
  task.cancel()
  let cancelled = await task.value
  // Another scan on this Mac holds the same marker, so only this process's own line counts.
  func holdsActivity(_ assertions: String) -> Bool {
    let own = "pid \(ProcessInfo.processInfo.processIdentifier)("
    return assertions.split(whereSeparator: \.isNewline).contains { $0.contains(own) && $0.contains(ScanEngine.activity) }
  }
  checks.check("a running scan keeps the Mac awake", holdsActivity(held.output), String(held.output.suffix(300)))
  let released = await ProcessRunner.run(
    ProcessSpec(executable: URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["-g", "assertions"], environment: [:]), timeout: .seconds(20))
  checks.check("a finished scan lets the Mac sleep again", !holdsActivity(released.output))
  checks.check("a cancelled scan stops soon and says so", cancelled.outcome == .cancelled && Date().timeIntervalSince(started) < 15, "\(cancelled.outcome) after \(Int(Date().timeIntervalSince(started))) s")

  environment.bundledSkill = nil
  let gone = await ScanEngine(environment: environment, toolchain: toolchain).run(ScanRequest(agent: sleeper, plan: plan, language: .en)) { _ in }
  checks.check("a missing skill fails before any agent starts", gone.outcome == .failed && gone.failure == SkillError.skillMissing.description)
  environment.bundledSkill = skill

  checks.section("Fixes on the fake home")
  let fixes = FixService(skill: engine.skill)
  guard let loose = map.findings.first(where: { $0.action?.kind == .chmod }), let file = loose.action?.path else {
    checks.check("the fake home has a file others can read", false)
    return
  }
  let target = file.hasPrefix("~/") ? home.appendingPathComponent(String(file.dropFirst(2))).path : file
  func mode() -> Int { (try? fm.attributesOfItem(atPath: target)[.posixPermissions] as? Int) ?? -1 }
  func reload() -> AccessMap? { (try? Data(contentsOf: environment.map)).flatMap { try? MapParser.parse($0) } }
  let before = mode()
  let planned = await fixes.plan(loose.id.raw)
  checks.check("a plan describes the change and changes nothing", (try? planned.get())?.isEmpty == false && mode() == before, "\(planned)")
  let ran = await fixes.run(loose.id.raw)
  checks.check("running the fix makes the file private", (try? ran.get()) != nil && mode() == 0o600 && before != 0o600, "\(ran) mode \(String(mode(), radix: 8))")
  checks.check("the rebuilt map marks the fix done", reload()?.findings.first { $0.id == loose.id }.map { $0.fixedOn != nil } ?? true)
  let undone = await fixes.undo(loose.id.raw)
  checks.check("undo puts the old permissions back", (try? undone.get()) != nil && mode() == before, "\(undone)")
  if let other = reload()?.findings.first(where: { $0.action == nil && $0.fixedOn == nil }) {
    let marked = await fixes.markDone(other.id.raw)
    checks.check("marking a fix done shows after the rebuild", (try? marked.get()) != nil && reload()?.findings.first { $0.id == other.id }?.fixedOn != nil, "\(marked)")
  }
  let nothing = await fixes.plan("--yes")
  checks.check("an id that looks like an option is refused", (try? nothing.get()) == nil)

  let hung = root.appendingPathComponent("hung-bin")
  try? fm.createDirectory(at: hung, withIntermediateDirectories: true)
  let wrapper = "#!/bin/sh\nif [ \"$1 $2\" = \"scripts/fix.py run\" ]; then sleep 30; fi\nexec /usr/bin/python3 \"$@\"\n"
  fm.createFile(atPath: hung.appendingPathComponent("python3").path, contents: Data(wrapper.utf8), attributes: [.posixPermissions: 0o755])
  var slowTools = toolchain
  slowTools.python = PythonInstall(path: hung.appendingPathComponent("python3"), version: toolchain.python?.version ?? [3, 9])
  let impatient = FixService(skill: SkillRunner(environment: environment, toolchain: slowTools), limit: .seconds(2))
  let stopped = await impatient.run(loose.id.raw)
  checks.check(
    "a fix stopped part way is reported as unknown, not as safe to try again",
    { if case .failure(let failure) = stopped { return failure.state == .unknown } else { return false } }(), "\(stopped)")

  await runModelChecks(checks, environment, root)
}
