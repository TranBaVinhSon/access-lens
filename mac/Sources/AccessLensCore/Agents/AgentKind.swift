import Foundation

public enum AgentKind: String, CaseIterable, Sendable, Codable, Identifiable {
  case claudeCode = "claude"
  case codex

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .claudeCode: "Claude Code"
    case .codex: "Codex"
    }
  }

  public var provider: String {
    switch self {
    case .claudeCode: "Anthropic"
    case .codex: "OpenAI"
    }
  }

  public var executable: String { rawValue }

  public var installPage: URL {
    switch self {
    case .claudeCode: URL(string: "https://claude.com/claude-code")!
    case .codex: URL(string: "https://github.com/openai/codex")!
    }
  }

  public var signInHint: String {
    switch self {
    case .claudeCode: "claude"
    case .codex: "codex login"
    }
  }

  public func arguments(prompt: String, plan: ScanPlan, skill: URL, output: URL, model: String?) -> [String] {
    switch self {
    case .claudeCode:
      var rules: [String] = []
      for command in plan.commands where !rules.contains("Bash(\(command.line))") {
        rules.append("Bash(\(command.line))")
      }
      return ["-p", prompt, "--output-format", "stream-json", "--verbose", "--safe-mode", "--no-session-persistence",
        "--tools", "Bash", "--allowedTools"] + rules
        + ["--permission-prompts", "none", "--max-budget-usd", "5", "--model", model ?? "sonnet"]
    case .codex:
      var arguments = ["exec", "--json", "--skip-git-repo-check", "--ephemeral", "--sandbox", "workspace-write",
        "--add-dir", output.path, "-C", skill.path]
      if plan.selection.contactsNetwork {
        arguments += ["-c", "sandbox_workspace_write.network_access=true"]
      }
      if let model { arguments += ["-m", model] }
      return arguments + [prompt]
    }
  }

  public func events(fromLine line: String) -> [AgentEvent] {
    guard let event = AgentLine(line)?.object else { return [] }
    switch self {
    case .claudeCode: return AgentKind.claudeEvents(event)
    case .codex: return AgentKind.codexEvents(event)
    }
  }

  private static func claudeEvents(_ event: JSONObject) -> [AgentEvent] {
    switch event.string("type") {
    case "system":
      return event.string("subtype") == "init" ? [.started(model: event.string("model"))] : []
    case "assistant":
      return (event.object("message")?.objects("content") ?? []).compactMap { block in
        switch block.string("type") {
        case "tool_use":
          guard let id = block.string("id") else { return nil }
          return .commandStarted(id: id, command: block.object("input")?.string("command") ?? block.string("name") ?? "")
        case "text":
          return block.string("text").map { .message($0) }
        default:
          return nil
        }
      }
    case "user":
      return (event.object("message")?.objects("content") ?? []).compactMap { block in
        guard block.string("type") == "tool_result", let id = block.string("tool_use_id") else { return nil }
        return .commandFinished(id: id, failed: block.bool("is_error"), output: block.joinedText("content"))
      }
    case "result":
      let failed = event.bool("is_error") || event.string("subtype") != "success"
      return [
        .finished(
          AgentFinish(
            succeeded: !failed,
            summary: failed ? nil : event.string("result"),
            costUSD: event.number("total_cost_usd"),
            refusedCommands: event.objects("permission_denials").count,
            failure: failed ? (event.string("result") ?? event.string("subtype")) : nil))
      ]
    default:
      return []
    }
  }

  private static func codexEvents(_ event: JSONObject) -> [AgentEvent] {
    let item = event.object("item")
    switch event.string("type") {
    case "thread.started":
      return [.started(model: nil)]
    case "item.started":
      guard let item, item.string("type") == "command_execution", let id = item.string("id") else { return [] }
      return [.commandStarted(id: id, command: item.string("command") ?? "")]
    case "item.completed":
      guard let item, let id = item.string("id") else { return [] }
      switch item.string("type") {
      case "command_execution":
        let failed = (item.int("exit_code") ?? 0) != 0 || item.string("status") == "failed"
        return [.commandFinished(id: id, failed: failed, output: item.string("aggregated_output") ?? "")]
      case "agent_message":
        return item.string("text").map { [.message($0)] } ?? []
      case "error":
        return item.string("message").map { [.problem($0)] } ?? []
      default:
        return []
      }
    case "error":
      return event.string("message").map { [.problem($0)] } ?? []
    case "turn.completed":
      return [.finished(AgentFinish(succeeded: true))]
    case "turn.failed":
      let why = event.object("error")?.string("message")
      return [.finished(AgentFinish(succeeded: false, failure: why))]
    default:
      return []
    }
  }
}
