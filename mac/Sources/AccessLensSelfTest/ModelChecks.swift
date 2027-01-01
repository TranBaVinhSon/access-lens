import AccessLensCore
import AccessLensUI
import Foundation

@MainActor
func runModelChecks(_ checks: Checks, _ scanned: AppEnvironment, _ root: URL) async {
  checks.section("The app model on the fake home")
  let fm = FileManager.default
  let agents = root.appendingPathComponent("model-agents")
  try? fm.createDirectory(at: agents, withIntermediateDirectories: true)
  fm.createFile(atPath: agents.appendingPathComponent("claude").path, contents: Data(standInAgent.utf8), attributes: [.posixPermissions: 0o755])

  func model(mode: String? = nil, python: URL? = nil) -> AppModel {
    var environment = scanned
    let path = [python?.path, agents.path, scanned.variables["PATH"]].compactMap { $0 }
    environment.variables["PATH"] = path.joined(separator: ":")
    environment.variables["STAND_IN_MODE"] = mode
    let model = AppModel(environment: environment, defaults: nil)
    model.selection = ScanSelection([.computer])
    return model
  }
  func finished(_ model: AppModel) async {
    while model.isScanning { try? await Task.sleep(for: .milliseconds(100)) }
  }

  let early = model()
  early.loadInventory()
  guard let noted = early.report?.openFindings.first(where: { $0.action == nil }) else {
    checks.check("the scanned inventory opens in the model", false)
    return
  }
  await early.setDone(noted, true)
  checks.check(
    "a tick made before the tools are found is refused out loud, not kept in memory",
    early.notice == early.l.stillStarting && !early.isDone(noted), "notice \(early.notice ?? "none")")

  let app = model()
  await app.findTools()
  app.loadInventory()
  let old = app.environment.inventory
  app.useFreshInventory(true)
  let fresh = app.freshInventory
  checks.check(
    "choosing a fresh inventory moves nothing until a scan has filled it",
    app.environment.inventory == old && fresh?.lastPathComponent.count == "audit-2027-01-01-000000".count && app.report != nil,
    "\(fresh?.lastPathComponent ?? "none")")

  let failing = model(mode: "refuse")
  await failing.findTools()
  failing.loadInventory()
  failing.useFreshInventory(true)
  failing.beginScan()
  await finished(failing)
  checks.check(
    "a fresh inventory whose scan failed leaves the old one open",
    failing.scanResult?.outcome == .failed && failing.environment.inventory == old && failing.report != nil, "\(String(describing: failing.scanResult?.outcome))")

  app.beginScan()
  await finished(app)
  checks.check(
    "a fresh inventory is adopted once its scan gives a map",
    app.scanResult?.outcome == .complete && app.environment.inventory == fresh && app.freshInventory == nil
      && fresh.map { fm.fileExists(atPath: $0.appendingPathComponent("map.json").path) } == true,
    "\(String(describing: app.scanResult?.outcome)) \(app.scanResult?.failure ?? "")")
  checks.check("the old inventory is left as it was", fm.fileExists(atPath: old.appendingPathComponent("map.json").path))

  let sleepy = model(mode: "sleep")
  await sleepy.findTools()
  sleepy.beginScan()
  try? await Task.sleep(for: .seconds(2))
  let asked = Date()
  await sleepy.stopScan()
  let left = await ProcessRunner.run(
    ProcessSpec(executable: URL(fileURLWithPath: "/usr/bin/pgrep"), arguments: ["-f", agents.path], environment: [:]), timeout: .seconds(10))
  checks.check(
    "stopping the scan for a quit ends the agent and waits for it",
    !sleepy.isScanning && sleepy.scanResult?.outcome == .cancelled && left.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && Date().timeIntervalSince(asked) < 15,
    "\(String(describing: sleepy.scanResult?.outcome)), still running: \(left.output)")

  let broken = root.appendingPathComponent("broken-bin"), breakMap = root.appendingPathComponent("break-map")
  let slowFix = root.appendingPathComponent("slow-fix")
  try? fm.createDirectory(at: broken, withIntermediateDirectories: true)
  let wrapper = """
    #!/bin/sh
    if [ "$1" = "scripts/build_map.py" ] && [ -e "\(breakMap.path)" ]; then echo "the map could not be built" >&2; exit 1; fi
    if [ "$1" = "scripts/fix.py" ] && [ -e "\(slowFix.path)" ]; then sleep 3; fi
    exec /usr/bin/python3 "$@"

    """
  fm.createFile(atPath: broken.appendingPathComponent("python3").path, contents: Data(wrapper.utf8), attributes: [.posixPermissions: 0o755])
  let fixer = model(python: broken)
  await fixer.findTools()
  fixer.loadInventory()
  guard let loose = fixer.report?.openFindings.first(where: { $0.action?.kind == .chmod }), let file = loose.action?.path else {
    checks.check("the fake home has a file others can read", false)
    return
  }
  let target = file.hasPrefix("~/") ? scanned.home.appendingPathComponent(String(file.dropFirst(2))).path : file
  func mode() -> Int { (try? fm.attributesOfItem(atPath: target)[.posixPermissions] as? Int) ?? -1 }
  func state(_ result: Result<String, FixFailure>) -> FixFailure.State? {
    if case .failure(let failure) = result { return failure.state }
    return nil
  }
  let before = mode()
  fm.createFile(atPath: breakMap.path, contents: nil)
  let first = await fixer.run(loose)
  checks.check(
    "a fix that went through without a new map is remembered as made",
    state(first) == .changed && fixer.unsettledFixes[loose.id] == .changed && mode() == 0o600 && before != 0o600, "\(first)")
  checks.check("the window says how a fix ended when its panel is closed", fixer.notice == fixer.l.recordedNotShown("the map could not be built"), fixer.notice ?? "none")
  let second = await fixer.run(loose)
  checks.check("it is not run a second time", state(second) == .unknown && fixer.unsettledFixes[loose.id] == .changed)

  try? fm.removeItem(at: breakMap)
  await fixer.setDone(noted, true)
  checks.check("a map that shows the fix as made settles it", fixer.unsettledFixes.isEmpty && fixer.report?.finding(loose.id).map(fixer.isDone) == true)
  if let made = fixer.report?.finding(loose.id) { await fixer.setDone(made, false) }
  checks.check("undo still knows the permissions from before the first run", mode() == before, "mode \(String(mode(), radix: 8)), before \(String(before, radix: 8))")

  fm.createFile(atPath: slowFix.path, contents: nil)
  fixer.notice = nil
  let reading = Task { await fixer.plan(for: loose) }
  try? await Task.sleep(for: .milliseconds(500))
  fixer.beginScan()
  checks.check(
    "a scan does not start while a call to fix.py is still out", !fixer.isScanning && fixer.notice == fixer.l.fixStillRunning, fixer.notice ?? "none")
  _ = await reading.value
  try? fm.removeItem(at: slowFix)
  fixer.beginScan()
  checks.check("it starts once that call has returned", fixer.isScanning)
  await fixer.stopScan()
}
