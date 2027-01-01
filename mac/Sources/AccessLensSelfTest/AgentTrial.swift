import AccessLensCore
import Foundation

func runAgentTrial(_ name: String, keep: String?, _ live: AppEnvironment) async -> Never {
  let fm = FileManager.default
  guard let kind = AgentKind(rawValue: name), let skill = live.bundledSkill else {
    print("Unknown agent. Use one of: \(AgentKind.allCases.map(\.rawValue).joined(separator: ", "))")
    exit(2)
  }
  let root = keep.map { URL(fileURLWithPath: $0, isDirectory: true) }
    ?? fm.temporaryDirectory.appendingPathComponent("access-lens-trial-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
  try? fm.removeItem(at: root)
  defer { if keep == nil { try? fm.removeItem(at: root) } }

  let realHome = fm.homeDirectoryForCurrentUser
  let realPath = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
  guard let program = Toolchain.find(kind.executable, in: realPath + ["\(realHome.path)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]) else {
    print("\(kind.displayName) is not installed.")
    exit(2)
  }
  let builder = skill.deletingLastPathComponent().appendingPathComponent("mac/scripts/demo-home.py")
  let made = await ProcessRunner.run(
    ProcessSpec(executable: URL(fileURLWithPath: "/usr/bin/python3"), arguments: [builder.path, root.path], environment: ["PATH": "/usr/bin:/bin"]),
    timeout: .seconds(60))
  guard made.succeeded else {
    print("The fake home could not be built.\n\(made.errors)")
    exit(1)
  }
  let home = root.appendingPathComponent("home"), bin = root.appendingPathComponent("bin")
  let only = root.appendingPathComponent("agent-bin")
  try? fm.createDirectory(at: only, withIntermediateDirectories: true)
  try? fm.createSymbolicLink(at: only.appendingPathComponent(kind.executable), withDestinationURL: program)

  var variables = [
    "ACCESS_LENS_HOME": home.path, "PATH": "\(bin.path):\(only.path):/usr/bin:/bin", "TMPDIR": root.path, "LANG": "en_US.UTF-8",
    "USER": NSUserName(), "MY_SERVICE_TOKEN": "demo-" + UUID().uuidString, "HOME": realHome.path,
  ]
  if kind == .codex {
    // Codex runs commands in a login shell. With the fake home as HOME, that shell loads no real profile.
    variables["HOME"] = home.path
    variables["CODEX_HOME"] = realHome.appendingPathComponent(".codex").path
  }
  let environment = AppEnvironment(
    home: home, inventory: root.appendingPathComponent("out"), support: root.appendingPathComponent("support"),
    bundledSkill: skill, sampleMap: nil, isTestHome: true, variables: variables)
  var toolchain = await Toolchain.discover(environment)
  toolchain.agents = [AgentInstall(kind: kind, path: only.appendingPathComponent(kind.executable))]

  var selection = ScanSelection.full
  for source in [ScanSource.accountProviders, .onePassword] { selection.set(source, false) }
  let plan = ScanPlan(selection)
  print("Scanning the fake home with \(kind.displayName). Sources: \(selection.approved.map(\.rawValue).joined(separator: ", "))")
  let started = Date()
  let record = await ScanEngine(environment: environment, toolchain: toolchain).run(
    ScanRequest(agent: toolchain.agents[0], plan: plan, language: .en)
  ) { update in
    if case .phase(let phase) = update { print("  phase: \(phase)") }
  }
  for step in record.steps {
    print("  \(step.state.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0))\(step.command.line)")
    for line in step.output.split(whereSeparator: \.isNewline).prefix(2) { print("            \(line.prefix(150))") }
  }
  print("\nOutcome: \(record.outcome.rawValue) in \(Int(Date().timeIntervalSince(started))) s, model \(record.model ?? "?"), cost \(record.costUSD.map { String(format: "$%.3f", $0) } ?? "not reported")")
  if let failure = record.failure { print("Failure: \(failure)") }
  if let summary = record.summary { print("\nSummary:\n\(summary)") }
  if let data = try? Data(contentsOf: environment.map), let map = try? MapParser.parse(data) {
    print("\nMap: \(map.stats.services) services, \(map.findings.count) fixes, \(map.edges.count) connections")
  }
  if keep != nil { print("Kept: \(root.path)") }
  exit(record.outcome == .complete ? 0 : 1)
}
