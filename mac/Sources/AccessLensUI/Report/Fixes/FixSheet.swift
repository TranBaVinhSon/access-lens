import AccessLensCore
import SwiftUI

struct FixSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var opened: Finding?
  @State private var plan: Result<String, FixFailure>?
  @State private var outcome: Result<String, FixFailure>?
  @State private var problem: String?
  let id: FindingID

  var body: some View {
    Group {
      if let finding = model.report?.finding(id) ?? opened { panel(finding) } else { FixGoneSheet() }
    }
    .onAppear { opened = model.report?.finding(id) }
    .task(id: needsPlan) {
      guard needsPlan, let finding = model.report?.finding(id) else { return }
      let text = await model.planText(for: finding)
      if !Task.isCancelled { plan = text }
    }
  }

  private var needsPlan: Bool {
    guard plan == nil, model.canRunFixes, model.unsettledFixes[id] == nil, let finding = model.report?.finding(id) else { return false }
    return !model.isDone(finding)
  }

  private func panel(_ finding: Finding) -> some View {
    let l = model.l, w = l.fixes
    return SheetFrame(l(finding.title), subtitle: l(finding.why)) { FixIcon(finding: finding) } content: {
      if let action = finding.action {
        Text(w.willDo(action.kind, path: action.path)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
      }
      if finding.careful { FixRemark(text: w.careful, symbol: "exclamationmark.triangle", color: Theme.riskText) }
      FixWay(w.letAppDoIt, symbol: "wrench.and.screwdriver") { inApp(finding) }
      if !isFinished {
        FixWay(w.yourself, symbol: "hand.point.up.left") { byHand(finding) }
        FixAgentWay(title: w.letAgent, note: w.agentRuns, request: w.requestFix(finding.id.raw))
      }
    }
  }

  private var isFinished: Bool {
    if case .success = outcome { return true }
    return model.unsettledFixes[id] != nil
  }

  @ViewBuilder private func inApp(_ finding: Finding) -> some View {
    let l = model.l, w = l.fixes
    if model.busyFix == finding.id {
      working(w.running)
    } else if case .success(let text) = outcome {
      FixRemark(text: w.runDone, symbol: "checkmark.circle.fill", color: Theme.good)
      FixCode(text: text)
      Note(w.runAfter(canBeUndone: finding.action?.kind.canBeUndone ?? false))
      Button(l.close) { dismiss() }.buttonStyle(.primary)
    } else if let state = model.unsettledFixes[finding.id] {
      FixRemark(text: state == .changed ? w.changedNotShown : w.mayHaveChanged, symbol: "exclamationmark.triangle.fill", color: Theme.riskText)
      if case .failure(let failure) = outcome { FixCode(text: failure.message) }
      Button(l.close) { dismiss() }.buttonStyle(.primary)
    } else if case .failure(let failure) = outcome {
      FixRemark(text: w.runFailed, symbol: "exclamationmark.circle.fill", color: Theme.getsIn)
      FixCode(text: failure.message)
      runButton(finding, l.tryAgain)
    } else if model.isDone(finding) {
      FixRemark(text: doneText(finding), symbol: "checkmark.circle.fill", color: Theme.good)
    } else if !model.canRunFixes {
      unavailable(finding)
    } else {
      switch plan {
      case nil:
        working(w.loadingPlan)
      case .failure(let failure):
        FixRemark(text: w.planFailed, symbol: "exclamationmark.circle.fill", color: Theme.getsIn)
        FixCode(text: failure.message)
        Button(l.tryAgain) { plan = nil }.buttonStyle(.secondary)
      case .success(let text):
        VStack(alignment: .leading, spacing: Space.s) {
          Note(w.planTitle)
          FixCode(text: text)
        }
        runButton(finding, w.runFix)
      }
    }
  }

  @ViewBuilder private func unavailable(_ finding: Finding) -> some View {
    let l = model.l
    if model.isSample {
      Note(l.sampleNote)
      runButton(finding, l.fixes.runFix)
    } else if model.toolchain == nil {
      working(l.fixes.loadingPlan)
    } else {
      Note(l.pythonMissing)
      runButton(finding, l.fixes.runFix)
    }
  }

  private func working(_ text: String) -> some View {
    HStack(spacing: Space.s) {
      ProgressView().controlSize(.small)
      Note(text)
    }
  }

  private func runButton(_ finding: Finding, _ title: String) -> some View {
    Button { Task { await run(finding) } } label: { Label(title, systemImage: "play.fill") }
      .buttonStyle(finding.action?.kind.canBeUndone == false ? .danger : .primary)
      .disabled(!model.canRunFixes || model.busyFix != nil)
  }

  private func run(_ finding: Finding) async {
    problem = nil
    outcome = await model.run(finding)
  }

  private func doneText(_ finding: Finding) -> String {
    guard let day = finding.fixedOn, let report = model.report else { return model.l.done }
    return model.l.fixedOn(report.clock.day(day, model.l))
  }

  @ViewBuilder private func byHand(_ finding: Finding) -> some View {
    let l = model.l, steps = l(finding.fix)
    if let command = finding.command {
      FixCode(text: command)
    } else if !steps.isEmpty {
      FixInstruction(steps)
    }
    HStack(spacing: Space.s) {
      if let command = finding.command {
        CopyButton(l.fixes.copyCommand, text: command)
      } else if let url = finding.url {
        PageLink(l.openPage, url: url)
      }
      Spacer(minLength: Space.s)
      FixDoneTick(finding: finding) { done in
        await model.setDone(finding, done)
        problem = model.takeNotice()
        if done && problem == nil { dismiss() }
      }
    }
    if let problem { FixRemark(text: problem, symbol: "exclamationmark.circle", color: Theme.getsIn) }
  }
}
