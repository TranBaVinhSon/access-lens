import Foundation

public struct FixFailure: Error, Sendable, Equatable, CustomStringConvertible {
  public enum State: Sendable, Equatable {
    /// Nothing was changed, so trying again is safe.
    case unchanged
    /// The change went through and only the map could not be built again. Doing it once more would be wrong.
    case changed
    /// The command was stopped part way, so the change may or may not have been made.
    case unknown
  }

  public var message: String
  public var state: State

  public init(message: String, state: State = .unchanged) {
    self.message = message
    self.state = state
  }

  public var description: String { message }
}

public struct FixService: Sendable {
  public let skill: SkillRunner
  /// How long `fix.py` may run. It waits up to a minute for each provider call, and one change can take three:
  /// find it, change it, check it.
  public let limit: Duration

  public init(skill: SkillRunner, limit: Duration = .seconds(240)) {
    self.skill = skill
    self.limit = limit
  }

  /// What would happen, what could break and how to undo it. Changes nothing.
  public func plan(_ id: String) async -> Result<String, FixFailure> {
    await fix("plan", id, rebuild: false)
  }

  /// Makes the change. Call only after the person agreed to the plan for this id.
  public func run(_ id: String) async -> Result<String, FixFailure> {
    await fix("run", id, ["--yes"], rebuild: true)
  }

  public func markDone(_ id: String) async -> Result<String, FixFailure> {
    await fix("done", id, rebuild: true)
  }

  public func undo(_ id: String) async -> Result<String, FixFailure> {
    await fix("undo", id, rebuild: true)
  }

  private func fix(_ verb: String, _ id: String, _ flags: [String] = [], rebuild: Bool) async -> Result<String, FixFailure> {
    guard !id.isEmpty, !FixService.looksLikeOption(id) else { return .failure(FixFailure(message: "No item was named.")) }
    do { try skill.install() } catch { return .failure(FixFailure(message: "\(error)")) }
    let result = await skill.script("fix.py", [verb, id] + flags, timeout: limit)
    guard result.succeeded else {
      // Every other way `fix.py` fails, it says that nothing was changed. Stopped part way, it may have changed the key already.
      let stopped = result.cancelled && verb != "plan"
      return .failure(FixFailure(message: FixService.explain(result), state: stopped ? .unknown : .unchanged))
    }
    if rebuild {
      let built = await skill.script(ScanCommand.draftMap.script, ScanCommand.draftMap.arguments, timeout: .seconds(300))
      guard built.succeeded else { return .failure(FixFailure(message: FixService.explain(built), state: .changed)) }
    }
    return .success(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  private static func looksLikeOption(_ id: String) -> Bool { id.hasPrefix("-") }

  private static func explain(_ result: ProcessResult) -> String {
    if let failure = result.launchFailure { return failure }
    let text = (result.errors.isEmpty ? result.output : result.errors).trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? "The command stopped with code \(result.exitCode)." : text
  }
}
