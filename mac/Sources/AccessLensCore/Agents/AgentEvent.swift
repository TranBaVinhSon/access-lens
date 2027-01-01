import Foundation

public enum AgentEvent: Sendable, Equatable {
  case started(model: String?)
  case commandStarted(id: String, command: String)
  case commandFinished(id: String, failed: Bool, output: String)
  /// Something the agent said. The last one before the end is its summary.
  case message(String)
  case problem(String)
  case finished(AgentFinish)
}

public struct AgentFinish: Sendable, Equatable {
  public var succeeded: Bool
  /// The closing text, when the agent reports it apart from its messages.
  public var summary: String?
  public var costUSD: Double?
  public var refusedCommands: Int
  public var failure: String?

  public init(succeeded: Bool, summary: String? = nil, costUSD: Double? = nil, refusedCommands: Int = 0, failure: String? = nil) {
    self.succeeded = succeeded
    self.summary = summary
    self.costUSD = costUSD
    self.refusedCommands = refusedCommands
    self.failure = failure
  }
}

struct AgentLine {
  let object: JSONObject

  init?(_ line: String) {
    guard let data = line.data(using: .utf8),
      let object = JSONObject(try? JSONSerialization.jsonObject(with: data))
    else { return nil }
    self.object = object
  }
}

extension JSONObject {
  /// Tool output arrives as one string or as a list of text blocks.
  func joinedText(_ key: String) -> String {
    if let text = dict[key] as? String { return text }
    return objects(key).compactMap { $0.string("text") }.joined(separator: "\n")
  }
}
