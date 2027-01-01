import Foundation

public struct ScanRequest: Sendable {
  public var agent: AgentInstall
  public var plan: ScanPlan
  public var language: Lang
  public var model: String?

  public init(agent: AgentInstall, plan: ScanPlan, language: Lang, model: String? = nil) {
    self.agent = agent
    self.plan = plan
    self.language = language
    self.model = model
  }
}

public enum ScanPhase: Sendable, Equatable {
  case preparing, selfTest, scanning
}

public enum ScanOutcome: String, Sendable, Codable {
  /// Every planned command ran and the map is new.
  case complete
  /// The map is new, but a command failed or did not run.
  case partial
  case failed
  case cancelled
}

public struct ScanRecord: Sendable, Codable, Equatable {
  public var agent: AgentKind
  public var model: String?
  public var started: Date
  public var ended: Date
  public var outcome: ScanOutcome
  public var summary: String?
  public var failure: String?
  public var costUSD: Double?
  public var steps: [ScanStep]
  public var approved: [ScanSource]
  public var strayCommands: Int
  public var refusedCommands: Int

  public init(
    agent: AgentKind, model: String?, started: Date, ended: Date, outcome: ScanOutcome, summary: String?, failure: String?,
    costUSD: Double?, steps: [ScanStep], approved: [ScanSource], strayCommands: Int = 0, refusedCommands: Int = 0
  ) {
    self.agent = agent
    self.model = model
    self.started = started
    self.ended = ended
    self.outcome = outcome
    self.summary = summary
    self.failure = failure
    self.costUSD = costUSD
    self.steps = steps
    self.approved = approved
    self.strayCommands = strayCommands
    self.refusedCommands = refusedCommands
  }

  public var unfinishedStages: [ScanStageKind] {
    var first = 0
    return ScanPlan(ScanSelection(Set(approved))).stages.compactMap { stage in
      defer { first += stage.commands.count }
      let own = steps.filter { (first..<first + stage.commands.count).contains($0.id) }
      return own.count == stage.commands.count && own.allSatisfy { $0.state == .done } ? nil : stage.kind
    }
  }

  public static func load(from url: URL) -> ScanRecord? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try? decoder.decode(ScanRecord.self, from: data)
  }

  func save(to url: URL) {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? encoder.encode(self) else { return }
    FileManager.default.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600])
  }
}

public enum ScanUpdate: Sendable {
  case phase(ScanPhase)
  case progress(ScanProgress)
}

public struct ScanEngine: Sendable {
  public let skill: SkillRunner
  var environment: AppEnvironment { skill.environment }

  public init(environment: AppEnvironment, toolchain: Toolchain) {
    skill = SkillRunner(environment: environment, toolchain: toolchain)
  }

  private final class Tracker: @unchecked Sendable {
    private let lock = NSLock()
    private var progress: ScanProgress

    init(_ plan: ScanPlan) { progress = ScanProgress(plan: plan) }

    func apply(_ events: [AgentEvent]) -> ScanProgress {
      lock.lock()
      defer { lock.unlock() }
      events.forEach { progress.apply($0) }
      return progress
    }

    var current: ScanProgress { apply([]) }
  }

  public static let activity = "Access Lens scan"

  public func run(_ request: ScanRequest, update: @escaping @Sendable (ScanUpdate) -> Void) async -> ScanRecord {
    let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: ScanEngine.activity)
    defer { ProcessInfo.processInfo.endActivity(awake) }
    let started = Date()
    func record(_ outcome: ScanOutcome, _ progress: ScanProgress, failure: String? = nil) -> ScanRecord {
      ScanRecord(
        agent: request.agent.kind, model: progress.model ?? request.model, started: started, ended: Date(), outcome: outcome,
        summary: progress.summary, failure: failure, costUSD: progress.finish?.costUSD, steps: progress.steps,
        approved: request.plan.selection.approved, strayCommands: progress.strayCommands,
        refusedCommands: progress.finish?.refusedCommands ?? 0)
    }
    let untouched = ScanProgress(plan: request.plan)

    update(.phase(.preparing))
    do {
      try FileManager.default.createDirectory(
        at: environment.inventory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let digest = try skill.install()
      update(.phase(.selfTest))
      try await skill.selfTestIfNeeded(digest: digest)
    } catch {
      return record(Task.isCancelled ? .cancelled : .failed, untouched, failure: "\(error)")
    }
    if Task.isCancelled { return record(.cancelled, untouched) }

    update(.phase(.scanning))
    update(.progress(untouched))
    func mapDate() -> Date? {
      (try? FileManager.default.attributesOfItem(atPath: environment.map.path)[.modificationDate]) as? Date
    }
    let mapBefore = mapDate()
    let tracker = Tracker(request.plan)
    let kind = request.agent.kind
    let prompt = ScanPrompt.text(for: request.plan, summaryLanguage: request.language)
    let result = await ProcessRunner.run(
      ProcessSpec(
        executable: request.agent.path,
        arguments: kind.arguments(
          prompt: prompt, plan: request.plan, skill: environment.skill, output: environment.inventory, model: request.model),
        environment: skill.variables.merging(kind.variables) { _, own in own },
        directory: environment.skill)
    ) { line in
      let events = kind.events(fromLine: line)
      if !events.isEmpty { update(.progress(tracker.apply(events))) }
    }

    // The agent may have been able to write to the scanner's folder. Nothing it left there outlives the scan.
    _ = try? skill.install()

    let progress = tracker.current
    if result.cancelled { return record(.cancelled, progress) }

    let mapAfter = mapDate()
    let mapWasRebuilt = mapAfter != nil && mapAfter != mapBefore
    guard mapWasRebuilt else {
      let stderr = result.errors.split(whereSeparator: \.isNewline).suffix(4).joined(separator: "\n")
      let why = result.launchFailure ?? progress.finish?.failure ?? progress.problems.last
        ?? (stderr.isEmpty ? "The agent stopped with code \(result.exitCode) before the map was built." : stderr)
      return record(.failed, progress, failure: why)
    }
    let clean = progress.unfinished.isEmpty && progress.finish?.succeeded == true
    let saved = record(clean ? .complete : .partial, progress, failure: clean ? nil : progress.finish?.failure ?? progress.problems.last)
    saved.save(to: environment.scanRecord)
    return saved
  }
}
