import AccessLensCore
import AppKit
import Observation
import SwiftUI

public enum ReportSheet: Identifiable, Equatable {
  case service(NodeID)
  case removeConnection(EdgeID)
  case removeAccess(FindingID)
  case fix(FindingID)
  case closeAccount(NodeID)
  case privacy

  public var id: String {
    switch self {
    case .service(let id): "service:\(id.raw)"
    case .removeConnection(let id): "edge:\(id.raw)"
    case .removeAccess(let id): "access:\(id.raw)"
    case .fix(let id): "fix:\(id.raw)"
    case .closeAccount(let id): "close:\(id.raw)"
    case .privacy: "privacy"
    }
  }
}

public enum ServicesSection: String, CaseIterable, Sendable {
  case list, connections, signIn
}

public enum Route: Equatable, Sendable {
  case launching, welcome, agents, consent, scanning, report
}

@MainActor
@Observable
public final class AppModel {
  public private(set) var environment: AppEnvironment
  public private(set) var toolchain: Toolchain?
  private let defaults: UserDefaults?
  /// Snapshots draw the app with this off. Then nothing opens a browser, touches the clipboard, writes a file,
  /// or starts a script, a scan or an agent's session. Looking for tools still asks each one for its version.
  public var actsOutside = true

  public var lang: Lang { didSet { defaults?.set(lang.rawValue, forKey: "language") } }
  public var l: L { L(lang) }

  public var route: Route = .launching
  public private(set) var report: Report?
  public private(set) var isSample = false
  public private(set) var scanRecord: ScanRecord?

  public var tab: ReportTab = .overview
  public var sheet: ReportSheet?
  public var whatIfTarget: NodeID?
  public var servicesSection: ServicesSection = .list
  public var servicesFilter: Verdict?
  public var highlightedFix: FindingID?

  public var chosenAgent: AgentKind? { didSet { defaults?.set(chosenAgent?.rawValue, forKey: "agent") } }
  public var selection: ScanSelection = .full
  /// Where the next scan writes after the person asked for a fresh inventory. It becomes the inventory only once that scan gives a map.
  public private(set) var freshInventory: URL?
  public private(set) var phase: ScanPhase?
  public private(set) var progress: ScanProgress?
  public private(set) var scanStarted: Date?
  /// How the scan on screen ended. Nil while it runs.
  public private(set) var scanResult: ScanRecord?
  private var scanTask: Task<Void, Never>?

  public private(set) var busyFix: FindingID?
  /// Calls to `fix.py` that have not returned. A scan rebuilds the folder they run from, so no scan starts before they do.
  private var fixCalls = 0
  /// Fixes the app ran that the map does not show yet. They are not offered again until a map says where they stand.
  public private(set) var unsettledFixes: [FindingID: FixFailure.State] = [:]
  public var notice: String?

  public init(environment: AppEnvironment = .live(), defaults: UserDefaults? = .standard) {
    self.environment = environment
    self.defaults = defaults
    lang = defaults?.string(forKey: "language").flatMap(Lang.init(rawValue:)) ?? Lang.preferred()
    chosenAgent = defaults?.string(forKey: "agent").flatMap(AgentKind.init(rawValue:))
    if let folder = defaults?.string(forKey: "inventory"), !environment.isTestHome,
      FileManager.default.fileExists(atPath: folder)
    {
      self.environment.inventory = URL(fileURLWithPath: folder, isDirectory: true)
    }
  }

  public func start() async {
    if loadInventory() { route = .report } else { route = .welcome }
    await findTools()
  }

  public func findTools() async {
    let found = await Toolchain.discover(environment)
    toolchain = found
    if chosenAgent.flatMap(found.agent) == nil { chosenAgent = found.agents.first?.kind }
    if actsOutside { _ = try? SkillRunner(environment: environment, toolchain: found).install() }
  }

  public var hasInventory: Bool { FileManager.default.fileExists(atPath: environment.map.path) }

  @discardableResult
  public func loadInventory() -> Bool {
    guard let data = try? Data(contentsOf: environment.map), let map = try? MapParser.parse(data) else { return false }
    let loaded = Report(map)
    report = loaded
    isSample = false
    scanRecord = ScanRecord.load(from: environment.scanRecord)
    unsettledFixes = unsettledFixes.filter { id, _ in loaded.finding(id).map { !loaded.isDone($0) } ?? false }
    return true
  }

  public func openSample() {
    guard let url = environment.sampleMap, let data = try? Data(contentsOf: url), let map = try? MapParser.parse(data) else { return }
    show(map, sample: true)
  }

  public func show(_ map: AccessMap, sample: Bool, record: ScanRecord? = nil) {
    report = Report(map)
    isSample = sample
    scanRecord = record
    tab = .overview
    route = .report
  }

  public func openReport() {
    if loadInventory() { route = .report }
  }

  public func show(_ tab: ReportTab) {
    sheet = nil
    self.tab = tab
  }

  public func showFix(_ id: FindingID) {
    highlightedFix = id
    show(.todo)
  }

  public func showWhatIf(_ id: NodeID?) {
    if let id { whatIfTarget = id }
    show(.whatIf)
  }

  public func showServices(_ section: ServicesSection, filter: Verdict? = nil) {
    servicesSection = section
    servicesFilter = filter
    show(.services)
  }

  public func open(_ url: URL) {
    guard url.scheme == "https", actsOutside else { return }
    NSWorkspace.shared.open(url)
  }

  public func copy(_ text: String) {
    guard actsOutside else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }

  public var agent: AgentInstall? { chosenAgent.flatMap { toolchain?.agent($0) } }
  public var canScan: Bool { agent != nil && toolchain?.python != nil && !selection.isEmpty }

  public func setUpScan() {
    scanResult = nil
    route = agent == nil || toolchain?.python == nil ? .agents : .consent
  }

  public func useFreshInventory(_ fresh: Bool) {
    guard fresh else {
      freshInventory = nil
      return
    }
    let now = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
    let stamp = String(
      format: "%04d-%02d-%02d-%02d%02d%02d", now.year ?? 0, now.month ?? 0, now.day ?? 0, now.hour ?? 0, now.minute ?? 0, now.second ?? 0)
    freshInventory = environment.home.appendingPathComponent(".access-lens/audit-\(stamp)", isDirectory: true)
  }

  public func beginScan() {
    guard actsOutside, let agent, let toolchain, scanTask == nil else { return }
    guard fixCalls == 0 else {
      notice = l.fixStillRunning
      return
    }
    let request = ScanRequest(agent: agent, plan: ScanPlan(selection), language: lang)
    var target = environment
    if let freshInventory { target.inventory = freshInventory }
    let engine = ScanEngine(environment: target, toolchain: toolchain)
    phase = .preparing
    progress = ScanProgress(plan: request.plan)
    scanResult = nil
    scanStarted = Date()
    route = .scanning
    scanTask = Task { [weak self] in
      let record = await engine.run(request) { update in
        Task { @MainActor in self?.take(update) }
      }
      self?.finishScan(record, inventory: target.inventory)
    }
  }

  private func take(_ update: ScanUpdate) {
    guard scanTask != nil else { return }
    switch update {
    case .phase(let phase): self.phase = phase
    case .progress(let progress): self.progress = progress
    }
  }

  private func finishScan(_ record: ScanRecord, inventory: URL) {
    scanTask = nil
    phase = nil
    scanResult = record
    guard record.outcome == .complete || record.outcome == .partial else { return }
    if inventory != environment.inventory {
      environment.inventory = inventory
      defaults?.set(inventory.path, forKey: "inventory")
    }
    freshInventory = nil
    loadInventory()
  }

  public func cancelScan() { scanTask?.cancel() }

  public var isScanning: Bool { scanTask != nil }

  /// Returns once the agent has ended.
  public func stopScan() async {
    guard let scanTask else { return }
    scanTask.cancel()
    await scanTask.value
  }

  public func leaveScan() {
    scanResult = nil
    progress = nil
    if report != nil && !isSample || loadInventory() {
      tab = .overview
      route = .report
    } else {
      route = .consent
    }
  }

  /// The one way to `fix.py`, so that every call is counted. Nil when there is no inventory to fix or the tools are not found yet.
  private func fixing<T>(_ call: (FixService) async -> T) async -> T? {
    guard actsOutside, !isSample, let toolchain else { return nil }
    fixCalls += 1
    defer { fixCalls -= 1 }
    return await call(FixService(skill: SkillRunner(environment: environment, toolchain: toolchain)))
  }

  public func isDone(_ finding: Finding) -> Bool { report?.isDone(finding) ?? false }

  /// The sample and a drawing of the app have no inventory to write to.
  private var hasNoInventory: Bool { isSample || !actsOutside }

  /// Ticks a fix as done or not. On a real inventory this is recorded by `fix.py` and the map is rebuilt.
  /// Taking the tick off a fix that `fix.py` made also puts back what that fix changed.
  public func setDone(_ finding: Finding, _ done: Bool) async {
    if hasNoInventory {
      if done { report?.ticked.insert(finding.id) } else { report?.ticked.remove(finding.id) }
      return
    }
    busyFix = finding.id
    defer { busyFix = nil }
    await record(id: finding.id.raw, done: done)
  }

  /// Records that the person removed one connection on the provider's page, or takes that record back.
  /// Returns whether it was recorded. The sample report records nothing.
  @discardableResult
  public func setRemoved(_ edge: EdgeID, _ removed: Bool) async -> Bool {
    if hasNoInventory {
      notice = l.sampleNote
      return false
    }
    return await record(id: edge.raw, done: removed)
  }

  private var whyNoFixes: String { hasNoInventory ? l.sampleNote : l.stillStarting }

  private func words(for failure: FixFailure) -> String {
    switch failure.state {
    case .unchanged: failure.message
    case .changed: l.recordedNotShown(failure.message)
    case .unknown: l.fixes.mayHaveChanged
    }
  }

  @discardableResult
  private func record(id: String, done: Bool) async -> Bool {
    guard let result = await fixing({ done ? await $0.markDone(id) : await $0.undo(id) }) else {
      notice = whyNoFixes
      return false
    }
    loadInventory()
    if case .failure(let failure) = result {
      notice = words(for: failure)
      return failure.state == .changed
    }
    return true
  }

  /// What `fix.py` would do for this fix. Changes nothing.
  public func plan(for finding: Finding) async -> Result<String, FixFailure> {
    await fixing { await $0.plan(finding.id.raw) } ?? .failure(FixFailure(message: whyNoFixes))
  }

  /// Runs the fix. Screens call this only from a button the person pressed after reading the plan.
  public func run(_ finding: Finding) async -> Result<String, FixFailure> {
    guard unsettledFixes[finding.id] == nil else { return .failure(FixFailure(message: l.fixes.mayHaveChanged, state: .unknown)) }
    busyFix = finding.id
    defer { busyFix = nil }
    guard let result = await fixing({ await $0.run(finding.id.raw) }) else { return .failure(FixFailure(message: whyNoFixes)) }
    loadInventory()
    if case .failure(let failure) = result {
      if failure.state != .unchanged { unsettledFixes[finding.id] = failure.state }
      if sheet != .fix(finding.id) { notice = failure.state == .unchanged ? "\(l.fixes.runFailed)\n\n\(failure.message)" : words(for: failure) }
    }
    return result
  }

  public var canRunFixes: Bool { !isSample && toolchain?.python != nil }

  func previewState(tools: Toolchain, phase: ScanPhase?, progress: ScanProgress?, result: ScanRecord?) {
    toolchain = tools
    self.phase = phase
    self.progress = progress
    scanResult = result
    scanStarted = Date(timeIntervalSinceNow: -47)
  }

  public func agentRequest(_ text: String) -> String {
    let standard = environment.home.appendingPathComponent(".access-lens", isDirectory: true)
    let inventory = environment.inventory.standardizedFileURL == standard.standardizedFileURL ? nil : environment.inventory.path
    return [text, l.skillIsAt(environment.skill.path), inventory.map(l.inventoryIsAt)].compactMap { $0 }.joined(separator: " ")
  }

  public var inventoryLabel: String { label(environment.inventory) }

  public var scanInventoryLabel: String { label(freshInventory ?? environment.inventory) }

  private func label(_ folder: URL) -> String {
    let path = folder.path, home = environment.home.path
    return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
  }
}
