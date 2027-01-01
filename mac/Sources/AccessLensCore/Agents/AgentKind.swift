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

  public var signInCommand: String {
    switch self {
    case .claudeCode: "claude"
    case .codex: "codex login"
    }
  }

  public static let commandLimit: Duration = .seconds(1800)

  /// The arguments for one unattended scan.
  ///
  /// Claude Code gets one allow rule for each planned command, and is started without the person's own settings, so
  /// no allow rule or permission mode of theirs can widen that. Beyond the plan it can still run commands that only
  /// read inside the working folder, such as `ls scripts`. `AccessLensSelfTest --agent claude --probe` shows which.
  ///
  /// Codex cannot be held to a list of commands. Its sandbox lets it read this Mac and write only to the two folders.
  /// It is started without the person's own configuration, so nothing adds folders, tools or network access.
  public func arguments(prompt: String, plan: ScanPlan, skill: URL, output: URL, model: String?) -> [String] {
    switch self {
    case .claudeCode:
      var rules: [String] = []
      for command in plan.commands where !rules.contains("Bash(\(command.line))") {
        rules.append("Bash(\(command.line))")
      }
      return ["-p", prompt, "--output-format", "stream-json", "--verbose", "--restricted", "--safe-mode", "--strict-mcp-config",
        "--no-session-persistence", "--tools", "Bash", "--allowedTools"] + rules
        + ["--permission-mode", "manual", "--permission-prompts", "none", "--max-budget-usd", "5", "--model", model ?? "sonnet"]
    case .codex:
      var arguments = ["exec", "--json", "--skip-git-repo-check", "--ephemeral", "--ignore-user-config", "--ignore-rules",
        "--no-read-memories", "--no-subagents", "--web-search", "disabled", "--sandbox", "workspace-write",
        "--add-dir", output.path, "-C", skill.path,
        "-c", "sandbox_workspace_write.network_access=\(plan.selection.contactsNetwork)"]
      if let model { arguments += ["-m", model] }
      return arguments + [prompt]
    }
  }

  public var variables: [String: String] {
    switch self {
    case .claudeCode:
      // Claude Code moves a command that outlasts its time limit to the background and reports it as finished.
      // The step would then count as done while it still runs, so background runs are off and the limit is long.
      let limit = String(AgentKind.commandLimit.components.seconds * 1000)
      return ["CLAUDE_CODE_DISABLE_BACKGROUND_TASKS": "1", "BASH_DEFAULT_TIMEOUT_MS": limit, "BASH_MAX_TIMEOUT_MS": limit]
    case .codex:
      return [:]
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

  /// Codex reports a command inside the shell it started it with, as in `/bin/zsh -lc './python3 scripts/x.py'`.
  private static func typedCommand(inShell command: String) -> String {
    let parts = command.split(separator: " ", maxSplits: 2)
    guard parts.count == 3, ["sh", "bash", "zsh"].contains(parts[0].split(separator: "/").last ?? ""), parts[1] == "-lc" || parts[1] == "-c"
    else { return command }
    let typed = parts[2]
    for quote in ["'", "\""] where typed.count >= 2 && typed.hasPrefix(quote) && typed.hasSuffix(quote) {
      return String(typed.dropFirst().dropLast())
    }
    return String(typed)
  }

  private static func codexEvents(_ event: JSONObject) -> [AgentEvent] {
    let item = event.object("item")
    switch event.string("type") {
    case "thread.started":
      return [.started(model: nil)]
    case "item.started":
      guard let item, item.string("type") == "command_execution", let id = item.string("id") else { return [] }
      return [.commandStarted(id: id, command: typedCommand(inShell: item.string("command") ?? ""))]
    case "item.completed":
      guard let item, let id = item.string("id") else { return [] }
      switch item.string("type") {
      case "command_execution":
        let worked = item.string("status") == "completed" && item.int("exit_code") == 0
        return [.commandFinished(id: id, failed: !worked, output: item.string("aggregated_output") ?? "")]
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
