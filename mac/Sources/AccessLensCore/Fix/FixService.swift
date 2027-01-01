import Foundation

public struct FixFailure: Error, Sendable, Equatable, CustomStringConvertible {
  public var message: String
  /// The change itself went through and only the map could not be built again. Doing it once more would be wrong.
  public var changed: Bool

  public init(message: String, changed: Bool = false) {
    self.message = message
    self.changed = changed
  }

  public var description: String { message }
}

public struct FixService: Sendable {
  public let skill: SkillRunner

  public init(skill: SkillRunner) { self.skill = skill }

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
    guard !id.isEmpty, !id.hasPrefix("-") else { return .failure(FixFailure(message: "No item was named.")) }
    do { try skill.install() } catch { return .failure(FixFailure(message: "\(error)")) }
    let result = await skill.script("fix.py", [verb, id] + flags, timeout: .seconds(120))
    guard result.succeeded else { return .failure(FixFailure(message: FixService.explain(result))) }
    if rebuild {
      let built = await skill.script("build_map.py", ["--draft"], timeout: .seconds(300))
      guard built.succeeded else { return .failure(FixFailure(message: FixService.explain(built), changed: true)) }
    }
    return .success(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  private static func explain(_ result: ProcessResult) -> String {
    if let failure = result.launchFailure { return failure }
    let text = (result.errors.isEmpty ? result.output : result.errors).trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? "The command stopped with code \(result.exitCode)." : text
  }
}
