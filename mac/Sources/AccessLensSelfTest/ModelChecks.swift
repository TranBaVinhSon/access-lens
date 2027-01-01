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
}
