import Foundation

public enum StepState: String, Sendable, Codable {
  case waiting, running, done, failed
}

public struct ScanStep: Sendable, Equatable, Identifiable, Codable {
  public let id: Int
  public let command: ScanCommand
  public var state: StepState = .waiting
  public var output: String = ""
}

public struct ScanProgress: Sendable, Equatable {
  public let stages: [ScanStage]
  public private(set) var steps: [ScanStep]
  public private(set) var model: String?
  public private(set) var messages: [String] = []
  public private(set) var problems: [String] = []
  public private(set) var finish: AgentFinish?
  public private(set) var strayCommands = 0
  private var running: [String: Int] = [:]

  static let outputLimit = 2_000

  public init(plan: ScanPlan) {
    stages = plan.stages
    steps = plan.commands.enumerated().map { ScanStep(id: $0.offset, command: $0.element) }
  }

  public init(plan: ScanPlan, steps saved: [ScanStep]) {
    self.init(plan: plan)
    let fitsPlan = saved.count == steps.count && zip(saved, steps).allSatisfy { $0.id == $1.id && $0.command == $1.command }
    if fitsPlan { steps = saved }
  }

  public mutating func apply(_ event: AgentEvent) {
    switch event {
    case .started(let model):
      self.model = model ?? self.model
    case .commandStarted(let id, let command):
      let typed = command.trimmingCharacters(in: .whitespacesAndNewlines)
      guard let index = steps.firstIndex(where: { ($0.state == .waiting || $0.state == .failed) && $0.command.line == typed })
      else {
        strayCommands += 1
        return
      }
      steps[index].state = .running
      running[id] = index
    case .commandFinished(let id, let failed, let output):
      guard let index = running.removeValue(forKey: id) else { return }
      steps[index].state = failed ? .failed : .done
      steps[index].output = String(output.prefix(ScanProgress.outputLimit))
    case .message(let text):
      messages.append(text)
    case .problem(let text):
      problems.append(text)
    case .finished(let finish):
      self.finish = finish
      for index in steps.indices where steps[index].state == .running { steps[index].state = .failed }
    }
  }

  public func state(of stage: ScanStage) -> StepState {
    let own = steps(of: stage)
    if own.contains(where: { $0.state == .running }) { return .running }
    if own.contains(where: { $0.state == .failed }) { return .failed }
    if !own.isEmpty && own.allSatisfy({ $0.state == .done }) { return .done }
    return own.contains(where: { $0.state == .done }) ? .running : .waiting
  }

  public func steps(of stage: ScanStage) -> [ScanStep] {
    steps.filter { belongs($0, to: stage) }
  }

  private func belongs(_ step: ScanStep, to stage: ScanStage) -> Bool {
    var first = 0
    for candidate in stages {
      if candidate.kind == stage.kind { return (first..<first + candidate.commands.count).contains(step.id) }
      first += candidate.commands.count
    }
    return false
  }

  public var currentStage: ScanStage? {
    stages.first { state(of: $0) == .running } ?? stages.first { state(of: $0) == .waiting }
  }

  /// From 0 to 1. A running command counts as half done so the bar moves when it starts.
  public var fraction: Double {
    guard !steps.isEmpty else { return 0 }
    let score = steps.reduce(0.0) { $0 + ($1.state == .running ? 0.5 : $1.state == .waiting ? 0 : 1) }
    return score / Double(steps.count)
  }

  public var unfinished: [ScanStep] { steps.filter { $0.state != .done } }

  public var summary: String? { finish?.summary ?? (finish?.succeeded == true ? messages.last : nil) }
}
