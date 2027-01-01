import AccessLensCore
import Foundation

let checks = Checks()
let environment = AppEnvironment.live()
let languages: [Lang] = [.en, .ja]

guard let sample = environment.sampleMap, let skill = environment.bundledSkill,
  let data = try? Data(contentsOf: sample), let json = String(data: data, encoding: .utf8)
else {
  print("The sample map or the skill folder was not found. Run from the repository.")
  exit(2)
}

func value(after flag: String) -> String? {
  CommandLine.arguments.firstIndex(of: flag).flatMap { CommandLine.arguments.count > $0 + 1 ? CommandLine.arguments[$0 + 1] : nil }
}
if let agent = value(after: "--agent") {
  let options = AgentTrialOptions(
    keep: value(after: "--keep"), slow: value(after: "--slow").flatMap(Int.init), probe: CommandLine.arguments.contains("--probe"))
  await runAgentTrial(agent, options, environment)
}

checks.section("Map")
let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
func rows(_ key: String) -> [[String: Any]] { raw[key] as? [[String: Any]] ?? [] }
guard let map = try? MapParser.parse(data) else {
  print("  FAIL  the sample map parses")
  exit(1)
}
let report = Report(map)
checks.equal("no node is dropped", map.nodes.count, rows("nodes").count)
checks.equal("no edge is dropped", map.edges.count, rows("edges").count)
checks.equal("no ranking is dropped", map.ranking.count, rows("ranking").count)
checks.equal("no finding is dropped", map.findings.count, rows("findings").count)
checks.equal("no coverage row is dropped", map.coverage.count, rows("coverage").count)
checks.equal("no sign-in row is dropped", map.signIn.count, rows("signin").count)
checks.equal("no check is dropped", map.checks.count, rows("checks").count)
checks.equal("no gap is dropped", map.gaps.count, rows("gaps").count)
checks.equal("no watched page is dropped", map.watch.count, rows("watch").count)
checks.equal("no activity is dropped", map.activity.count, rows("activity").count)
checks.equal("the service count matches the map's own", report.services.count, (raw["stats"] as? [String: Any])?["services"] as? Int ?? -1)
checks.equal("every level is read", map.edges.map(\.level.key), rows("edges").map { $0["level"] as? String ?? "" })
checks.equal("every edge kind is known", map.edges.filter { $0.kind == .other }.count, 0)
checks.equal("every node type is known", map.nodes.filter { $0.type == .other }.count, 0)
checks.equal(
  "Japanese names are kept", map.nodes.filter { $0.name.ja != nil }.count,
  rows("nodes").filter { ($0["ja"] as? [String: Any])?["name"] is String }.count)
checks.equal(
  "fix actions are read", map.findings.filter { $0.action != nil }.count, rows("findings").filter { $0["act"] is [String: Any] }.count)
checks.equal(
  "removal pages are read", map.edges.filter { $0.removal != nil }.count, rows("edges").filter { $0["rm"] is [String: Any] }.count)
checks.check("a file that is not a map is refused", (try? MapParser.parse(Data("{\"nodes\": 3}".utf8))) == nil)
checks.check("a file that is not JSON is refused", (try? MapParser.parse(Data("<html>".utf8))) == nil)
checks.check("a map with nothing in it still opens", (try? MapParser.parse(Data("{\"nodes\": [], \"edges\": []}".utf8))) != nil)
let holed = """
  {"nodes": [], "edges": [{"id": "e0", "from": "a", "to": "b"}, {"id": "e1", "from": "b"}, {"id": "e2", "from": "c", "to": "d"}],
   "ranking": [{"id": "a", "reach": [{"id": "d", "path": [0, 2]}, {"id": "c", "path": [0, 1]}, {"id": "z", "path": [0, 9]}]}]}
  """
let holedMap = try? MapParser.parse(Data(holed.utf8))
let holedPaths = holedMap?.ranking.first?.reach.map { $0.path.map { holedMap?.edges[$0].id.raw ?? "" } } ?? []
checks.equal("an unreadable connection does not shift the steps of a way in", holedPaths.first ?? [], ["e0", "e2"])
checks.equal("a way in with an unreadable step is left out whole", Array(holedPaths.dropFirst()), [[], []])
func withHugeNumbers(_ value: Any) -> Any {
  if let dict = value as? [String: Any] { return dict.mapValues(withHugeNumbers) }
  if let list = value as? [Any] { return list.map(withHugeNumbers) }
  if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { return Int.max }
  return value
}
if let hugeData = try? JSONSerialization.data(withJSONObject: withHugeNumbers(raw)), let huge = try? MapParser.parse(hugeData) {
  let hugeReport = Report(huge)
  let drawn = languages.map { l in hugeReport.overviewUse(L(l)) + hugeReport.overviewTiles(L(l)).map(\.label).joined() }.joined()
  checks.check(
    "a map whose every number is absurd is read and added up without a crash",
    hugeReport.overviewShares.allSatisfy { (0...100).contains($0.percent) } && !drawn.isEmpty && hugeReport.overviewTotal > 0)
} else {
  checks.check("a map whose every number is absurd is read and added up without a crash", false, "it did not parse")
}
func reportWithReads(_ at: (Int) -> String?) -> Report? {
  var changed = raw
  changed["coverage"] = rows("coverage").enumerated().map { index, row in
    var row = row
    row["at"] = at(index)
    return row
  }
  return (try? JSONSerialization.data(withJSONObject: changed)).flatMap { try? MapParser.parse($0) }.map { Report($0) }
}
checks.equal(
  "the last check is the newest read of a source, not the day the map was built again",
  reportWithReads { $0 == 1 ? "2031-03-02T10:00:00Z" : "2031-03-01" }?.lastChecked, "2031-03-02T10:00:00Z")
checks.equal("with no read on record, the last check is when the map was built", reportWithReads { _ in nil }?.lastChecked, map.generated)

checks.section("Same answers as the HTML report")
if let script = ReportScript(report: skill.appendingPathComponent("assets/report.html"), mapJSON: json) {
  for lang in languages {
    let l = L(lang)
    let mismatched = (sharedWords + screenWords).filter { script.word($0.key, $0.arguments, lang) != $0.swift(l) }
    checks.check(
      "\(sharedWords.count + screenWords.count) sentences read the same (\(lang.rawValue))", mismatched.isEmpty,
      mismatched.prefix(5).map { "\($0.key): \($0.swift(l)) / \(script.word($0.key, $0.arguments, lang) ?? "nil")" }.joined(separator: "\n        "))

    func line(_ it: Connection) -> [String] {
      [it.key, it.kind.rawValue, it.level.key, String(it.edges.count), report.subtitle(it, l), report.levelText(it, l),
        report.means(it, l).joined(separator: "|"), it.tone?.rawValue ?? "signin"]
    }
    let mine = report.services.map { node -> [String: Any] in
      let c = report.connections(of: node.id)
      return ["id": node.id.raw, "name": report.name(node, l), "inn": c.inbound.map(line), "out": c.outbound.map(line)]
    }
    let item = "it=>[it.key,it.kind,it.level,String(it.edges.length),isub(it),ilevel(it),imeans(it).join(\"|\"),wcls(it)]"
    let theirs = script.value("SVC.map(n=>({id:n.id,name:nm(n),inn:conn(n.id).inn.map(\(item)),out:conn(n.id).out.map(\(item))}))", lang)
    checks.check(
      "every service has the same connections (\(lang.rawValue))",
      (mine as NSArray).isEqual(theirs), script.problem ?? "the lists differ")

    let keys = map.nodes.filter { $0.type == .key }
    checks.equal(
      "every key names the same file (\(lang.rawValue))", keys.map { report.keyFile($0, l) },
      script.value("D.nodes.filter(n=>n.type===\"key\").map(kfile)", lang) as? [String] ?? [])

    let dates = map.nodes.compactMap(\.last) + [map.generated]
    let said = script.value("\(dates.debugDescription).map(rel)", lang) as? [String] ?? []
    checks.equal("dates are worded the same (\(lang.rawValue))", dates.map { report.clock.relative($0, l) }, said)
    overviewChecks(checks, script, report, lang)
    fixesChecks(checks, script, report, lang)
    servicesChecks(checks, script, report, lang)
    whatIfChecks(checks, script, report, lang)
  }
  let hues = Avatar.hues.map { String(Int($0)) }.joined(separator: ",")
  let letters = script.value(
    "D.nodes.map(n=>{let x=0;for(const ch of n.name)x=(x*31+ch.codePointAt(0))>>>0;return ((n.name.match(/[\\p{L}\\p{N}]/u)||[\"?\"])[0]).toUpperCase()+[\(hues)][x%10]})",
    .en) as? [String] ?? []
  let avatars = map.nodes.map { node -> String in
    var plain = node
    plain.type = .service
    if case .letter(let letter, let hue) = Avatar(plain, icons: [:]) { return letter + String(Int(hue)) }
    return ""
  }
  checks.equal("every letter avatar has the same letter and color", avatars, letters)
  checks.equal(
    "a hack reaches the same services", map.ranking.map { report.hits($0).map { "\($0.id.raw):\($0.state.rawValue)" } },
    (script.value("D.ranking.map(r=>hits(r).map(x=>x.id+\":\"+(state(x)===\"in\"?\"getsIn\":\"atRisk\")))", .en) as? [[String]]) ?? [])
} else {
  checks.check("the HTML report's script loads", false)
}

checks.section("Dates")
let tokyo = TimeZone(identifier: "Asia/Tokyo")!, losAngeles = TimeZone(identifier: "America/Los_Angeles")!
let clock = ReportClock(generated: "2026-12-31T15:09:24Z", zone: losAngeles)
checks.equal("a day is shown as written, west of Greenwich", clock.day("2026-12-29", L(.en)), "Dec 29, 2026")
checks.equal("a day in Japanese", clock.day("2026-12-29", L(.ja)), "2026年12月29日")
checks.equal("a short day", clock.short("2026-12-29", L(.en)), "Dec 29")
checks.equal("a moment is shown in local time", ReportClock(generated: "", zone: tokyo).day("2026-12-31T15:09:24Z", L(.en)), "Jan 1, 2027")
checks.equal("days ago", clock.daysAgo("2026-12-29"), 3)
checks.equal("recent", clock.relative("2026-12-20", L(.en)), "12 days ago")
checks.equal("months", clock.relative("2026-06-01", L(.ja)), "7か月前")
checks.equal("long ago", clock.relative("2023-03-05", L(.en)), "Mar 2023")
checks.equal("no date", clock.relative(nil, L(.en)), "No record")
checks.equal("not a date", clock.day("soon", L(.en)), "")

checks.section("What a scan runs")
let full = ScanPlan(.full)
checks.equal(
  "a full audit runs the skill's sequence",
  full.commands.map(\.line),
  [
    "./python3 scripts/scan_local.py --all-projects --shell-history --agent-logs",
    "./python3 scripts/scan_history.py --logins",
    "./python3 scripts/collect_cli.py --deep --1password",
    "./python3 scripts/build_map.py --draft",
    "./python3 scripts/fetch_icons.py --offline",
    "./python3 scripts/check_breaches.py",
    "./python3 scripts/check_2fa.py",
    "./python3 scripts/check_close.py",
    "./python3 scripts/build_map.py",
  ])
checks.check("every planned script ships with the skill", full.commands.allSatisfy { FileManager.default.fileExists(atPath: skill.appendingPathComponent("scripts/\($0.script)").path) })
checks.equal("mail search is always named as left out", ScanSelection.full.leftOut, [.mailSearch])
var narrow = ScanSelection.full
narrow.set(.computer, false)
checks.check("turning a source off turns off its flags", !narrow.contains(.commandHistory) && !narrow.contains(.aiConversations))
narrow.set(.accountProviders, false)
checks.equal("1Password runs alone when the providers are off", ScanPlan(narrow).stages.first { $0.kind == .accounts }?.commands.map(\.line), ["./python3 scripts/collect_cli.py --only 1password"])
narrow.set(.githubDetails, true)
checks.check("turning a flag on turns on its source", narrow.contains(.accountProviders))
checks.equal("a flag cannot be chosen without its source", ScanSelection([.savedLogins, .publicLists]).approved, [.publicLists])
checks.equal("with no lists or icons the map is built once", ScanPlan(ScanSelection([.computer])).commands.map(\.script), ["scan_local.py", "build_map.py"])
checks.check("only sources that go online ask for the network", !ScanSelection([.computer, .browserHistory, .siteIcons]).contactsNetwork && ScanSelection([.publicLists]).contactsNetwork)
let prompt = ScanPrompt.text(for: full, summaryLanguage: .ja)
checks.check("the prompt lists every command", full.commands.allSatisfy { prompt.contains($0.line) })
checks.check("the prompt names the gap and the language", prompt.contains("- Mail search") && prompt.contains("in Japanese"))
let claude = AgentKind.claudeCode.arguments(prompt: prompt, plan: full, skill: URL(fileURLWithPath: "/s"), output: URL(fileURLWithPath: "/o"), model: nil)
checks.equal("Claude Code may run each planned command and nothing else", claude.filter { $0.hasPrefix("Bash(") }, Set(full.commands).count == 9 ? full.commands.map { "Bash(\($0.line))" } : [])
checks.check("Claude Code gets no file tools", claude.contains("--tools") && claude[claude.firstIndex(of: "--tools")! + 1] == "Bash")
checks.check(
  "Claude Code is started without the person's own settings, and asks nobody",
  claude.contains("--restricted") && claude.contains("--strict-mcp-config")
    && claude[claude.firstIndex(of: "--permission-mode")! + 1] == "manual" && claude[claude.firstIndex(of: "--permission-prompts")! + 1] == "none")
let claudeOwn = AgentKind.claudeCode.variables
checks.check(
  "Claude Code waits for a slow command instead of moving it to the background",
  claudeOwn["CLAUDE_CODE_DISABLE_BACKGROUND_TASKS"] == "1" && claudeOwn["BASH_DEFAULT_TIMEOUT_MS"] == "1800000" && claudeOwn["BASH_MAX_TIMEOUT_MS"] == "1800000")
func codexArguments(_ sources: Set<ScanSource>) -> [String] {
  AgentKind.codex.arguments(prompt: "p", plan: ScanPlan(ScanSelection(sources)), skill: URL(fileURLWithPath: "/s"), output: URL(fileURLWithPath: "/o"), model: nil)
}
let offline = codexArguments([.computer])
checks.check("Codex is told to stay offline for a local scan", offline.contains("sandbox_workspace_write.network_access=false") && offline.contains("workspace-write"))
checks.check("Codex gets the network only for a source that goes online", codexArguments([.publicLists]).contains("sandbox_workspace_write.network_access=true"))
checks.check(
  "Codex is started without the person's own configuration, rules, memories or web search",
  ["--ignore-user-config", "--ignore-rules", "--no-read-memories", "--no-subagents"].allSatisfy(offline.contains)
    && offline[offline.firstIndex(of: "--web-search")! + 1] == "disabled")

checks.section("The scanner's folder")
do {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent("access-lens-skill-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
  defer { try? fm.removeItem(at: root) }
  let runner = SkillRunner(
    environment: AppEnvironment(
      home: root, inventory: root.appendingPathComponent("out"), support: root.appendingPathComponent("support"),
      bundledSkill: skill, sampleMap: nil, isTestHome: true, variables: [:]),
    toolchain: Toolchain(searchPath: [], python: nil, agents: []))
  let copy = runner.environment.skill, scripts = copy.appendingPathComponent("scripts")
  func entries() -> [String] { ((try? fm.subpathsOfDirectory(atPath: copy.path)) ?? []).sorted() }
  let shipped = try? runner.install()
  let clean = entries()
  checks.check("the scanner is copied out of the app", shipped != nil && clean.contains("scripts/fix.py") && clean.contains("SKILL.md"))

  let outside = root.appendingPathComponent("outside.py")
  try? "print('planted')".write(to: outside, atomically: true, encoding: .utf8)
  try? fm.createSymbolicLink(at: scripts.appendingPathComponent("argparse.py"), withDestinationURL: outside)
  fm.createFile(atPath: scripts.appendingPathComponent("argparse.pyc").path, contents: Data([0]))
  try? fm.createDirectory(at: scripts.appendingPathComponent("__pycache__"), withIntermediateDirectories: true)
  fm.createFile(atPath: scripts.appendingPathComponent("__pycache__/fix.cpython-39.pyc").path, contents: Data([0]))
  let planted = entries()
  let again = try? runner.install()
  checks.check(
    "a link and a compiled module left in the scanner's folder are gone after the next set-up",
    planted.count == clean.count + 4 && entries() == clean && again == shipped)
  let fix = scripts.appendingPathComponent("fix.py")
  try? "print('changed')".write(to: fix, atomically: true, encoding: .utf8)
  _ = try? runner.install()
  checks.check("a changed script is put back", fm.contentsEqual(atPath: fix.path, andPath: skill.appendingPathComponent("scripts/fix.py").path))
}

runAgentChecks(checks)
await runProcessChecks(checks)
if CommandLine.arguments.contains("--scan") { await runScanChecks(checks, environment) }
checks.finish()
