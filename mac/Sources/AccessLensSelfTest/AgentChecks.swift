import AccessLensCore
import Foundation

private func replay(_ kind: AgentKind, _ plan: ScanPlan, _ lines: [String]) -> ScanProgress {
  var progress = ScanProgress(plan: plan)
  for line in lines { kind.events(fromLine: line).forEach { progress.apply($0) } }
  return progress
}

func runAgentChecks(_ checks: Checks) {
  checks.section("Reading the agents")
  let plan = ScanPlan(ScanSelection([.computer, .publicLists]))
  let scripts = plan.commands.map(\.line)

  func claudeCall(_ id: String, _ command: String) -> String {
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"\#(id)","name":"Bash","input":{"command":"\#(command)","timeout":600000}}]}}"#
  }
  func claudeResult(_ id: String, failed: Bool = false, _ output: String = "ok") -> String {
    #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)","is_error":\#(failed),"content":"\#(output)"}]}}"#
  }
  var claude = [#"{"type":"system","subtype":"init","model":"claude-sonnet-5-6","cwd":"/skill"}"#, "not json", ""]
  for (index, command) in scripts.enumerated() {
    claude += [claudeCall("t\(index)", command), claudeResult("t\(index)", "line \(index)")]
    if index == 0 { claude.append(#"{"type":"assistant","message":{"content":[{"type":"text","text":"The local scan is done."}]}}"#) }
  }
  claude.append(#"{"type":"result","subtype":"success","is_error":false,"result":"Worst hack: this computer.","total_cost_usd":0.12,"permission_denials":[]}"#)
  let done = replay(.claudeCode, plan, claude)
  checks.check("Claude Code: every step ends done", done.unfinished.isEmpty && done.fraction == 1)
  checks.equal("Claude Code: the summary is the result text", done.summary, "Worst hack: this computer.")
  checks.equal("Claude Code: the model and cost are read", "\(done.model ?? "") \(done.finish?.costUSD ?? 0)", "claude-sonnet-5-6 0.12")
  checks.equal("Claude Code: narration is kept", done.messages, ["The local scan is done."])
  checks.equal("the second build belongs to the last stage", done.steps(of: plan.stages.last!).map(\.output), ["line \(scripts.count - 1)"])

  let half = replay(.claudeCode, plan, Array(claude.prefix(6)) + [claudeCall("t1", scripts[1])])
  checks.equal("a started command shows its stage as running", half.currentStage?.kind, .publicLists)
  checks.check("progress moves when a command starts", half.fraction > 1 / Double(scripts.count) && half.fraction < 1)

  let stray = replay(.claudeCode, plan, [claudeCall("x", "cat ~/.ssh/id_rsa"), claudeResult("x", failed: true, "refused")])
  checks.check("a command outside the plan is counted and changes no step", stray.strayCommands == 1 && stray.steps.allSatisfy { $0.state == .waiting })

  let broken = replay(.claudeCode, plan, [
    claudeCall("a", scripts[0]), claudeResult("a", failed: true, "Traceback"), claudeCall("b", scripts[1]),
    #"{"type":"result","subtype":"error_max_budget_usd","is_error":true,"permission_denials":[{"tool_name":"Bash"}]}"#,
  ])
  checks.equal("a failed command and one cut short are both marked", broken.steps.prefix(2).map(\.state), [.failed, .failed])
  checks.check("a failed run has no summary and names its reason", broken.summary == nil && broken.finish?.failure == "error_max_budget_usd" && broken.finish?.refusedCommands == 1)

  func codexItem(_ event: String, _ id: String, _ command: String, exit: String = "null", output: String = "") -> String {
    #"{"type":"item.\#(event)","item":{"id":"\#(id)","type":"command_execution","command":"/bin/zsh -lc '\#(command)'","aggregated_output":"\#(output)","exit_code":\#(exit),"status":"\#(exit == "null" ? "in_progress" : "completed")"}}"#
  }
  var codex = [#"{"type":"thread.started","thread_id":"t"}"#, #"{"type":"turn.started"}"#]
  for (index, command) in scripts.enumerated() {
    codex += [codexItem("started", "item_\(index)", command), codexItem("completed", "item_\(index)", command, exit: index == 2 ? "1" : "0", output: "line \(index)")]
  }
  codex += [
    #"{"type":"item.completed","item":{"id":"item_m","type":"agent_message","text":"Worst hack: this computer."}}"#,
    #"{"type":"error","message":"stream reconnected"}"#,
    #"{"type":"turn.completed","usage":{"input_tokens":10,"output_tokens":5}}"#,
  ]
  let viaCodex = replay(.codex, plan, codex)
  checks.equal("Codex: a command wrapped in a login shell is matched", viaCodex.steps.map(\.state), scripts.indices.map { $0 == 2 ? .failed : .done })
  checks.equal("Codex: the summary is the last message", viaCodex.summary, "Worst hack: this computer.")
  checks.equal("Codex: problems are kept", viaCodex.problems, ["stream reconnected"])
  let failedTurn = replay(.codex, plan, [#"{"type":"turn.failed","error":{"message":"not signed in"}}"#])
  checks.equal("Codex: a failed turn names its reason", failedTurn.finish?.failure, "not signed in")
}

func runProcessChecks(_ checks: Checks) async {
  checks.section("Running programs")
  let shell = URL(fileURLWithPath: "/bin/sh")
  final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [String] = []
    func add(_ line: String) { lock.lock(); all.append(line); lock.unlock() }
    var value: [String] { lock.lock(); defer { lock.unlock() }; return all }
  }
  let lines = Lines()
  let result = await ProcessRunner.run(
    ProcessSpec(executable: shell, arguments: ["-c", "printf 'one\\ntwo\\nthree'; printf 'oops' >&2; exit 3"], environment: [:])
  ) { lines.add($0) }
  checks.equal("lines arrive whole, the last one too", lines.value, ["one", "two", "three"])
  checks.equal("the exit code and errors are kept", "\(result.exitCode) \(result.errors)", "3 oops")
  let missing = await ProcessRunner.run(ProcessSpec(executable: URL(fileURLWithPath: "/nonexistent/tool"), environment: [:]))
  checks.check("a program that is not there is reported, not thrown", missing.launchFailure != nil && !missing.succeeded)
  let started = Date()
  let slow = await ProcessRunner.run(ProcessSpec(executable: shell, arguments: ["-c", "sleep 30"], environment: [:]), timeout: .milliseconds(300))
  checks.check("a program past its time limit is stopped", slow.cancelled && Date().timeIntervalSince(started) < 10)
  let left = Date()
  let orphan = await ProcessRunner.run(ProcessSpec(executable: shell, arguments: ["-c", "(sleep 20 &) ; echo started"], environment: [:]))
  let waited = Date().timeIntervalSince(left)
  checks.check(
    "a child left running does not hold up the result", orphan.output.contains("started") && waited < 10,
    "waited \(waited) s, output \(orphan.output.debugDescription), code \(orphan.exitCode)")
}
