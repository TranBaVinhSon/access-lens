import AccessLensCore
import SwiftUI

struct ScanView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let l = model.l
    VStack(spacing: 0) {
      ScrollView {
        VStack(spacing: Space.xl) {
          if let result = model.scanResult { ScanResultView(record: result) } else { running }
        }
        .frame(maxWidth: 680)
        .padding(Space.xxl)
        .frame(maxWidth: .infinity)
      }
      Divider()
      HStack(spacing: Space.m) {
        if let result = model.scanResult {
          if result.outcome == .complete || result.outcome == .partial {
            Spacer()
            Button { model.leaveScan() } label: { Text(l.viewReport).frame(minWidth: 160) }
              .buttonStyle(.primary).controlSize(.large).keyboardShortcut(.defaultAction)
          } else {
            Button(l.back) { model.leaveScan() }.buttonStyle(.secondary).controlSize(.large)
            Spacer()
            Button(l.tryAgain) { model.beginScan() }.buttonStyle(.primary).controlSize(.large).keyboardShortcut(.defaultAction)
          }
        } else {
          Spacer()
          Button(l.cancelScan, role: .cancel) { model.cancelScan() }.buttonStyle(.secondary).controlSize(.large)
        }
      }
      .frame(maxWidth: 680)
      .padding(.horizontal, Space.xxl)
      .padding(.vertical, Space.l)
      .frame(maxWidth: .infinity)
      .background(Theme.card)
    }
    .background(Theme.background)
  }

  @ViewBuilder private var running: some View {
    let l = model.l
    let progress = model.progress
    let scanning = model.phase == .scanning
    VStack(spacing: Space.l) {
      ProgressRing(fraction: scanning ? progress?.fraction ?? 0 : nil)
      VStack(spacing: Space.xs) {
        Text(headline).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
        if !scanning { Text(l.checkingScannerNote).font(.callout).foregroundStyle(Theme.soft).multilineTextAlignment(.center) }
        if let agent = model.agent {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = Int(context.date.timeIntervalSince(model.scanStarted ?? context.date))
            Text("\(l.scanningWith(agent.kind.displayName)) · \(l.elapsed(max(0, seconds)))").font(.callout).foregroundStyle(Theme.soft).monospacedDigit()
          }
        }
      }
    }
    if let progress {
      StageList(progress: progress, finished: false)
      if let said = progress.messages.last {
        Card {
          HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: "sparkles").foregroundStyle(Theme.accent)
            Text(said).font(.callout).foregroundStyle(Theme.ink).lineLimit(4).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
  }

  private var headline: String {
    let l = model.l
    guard model.phase == .scanning else { return l.checkingScanner }
    guard let progress = model.progress, progress.model != nil || progress.fraction > 0 else { return l.startingAgent }
    return progress.currentStage?.kind.working(l) ?? l.startingAgent
  }
}

struct ProgressRing: View {
  let fraction: Double?
  @State private var turning = false

  var body: some View {
    ZStack {
      Circle().stroke(Theme.faint, lineWidth: 10)
      if let fraction {
        Circle().trim(from: 0, to: max(0.02, min(1, fraction)))
          .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .animation(.easeInOut(duration: 0.5), value: fraction)
        Text("\(Int((fraction * 100).rounded()))%").font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.ink)
      } else {
        Circle().trim(from: 0, to: 0.25)
          .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
          .rotationEffect(.degrees(turning ? 360 : 0))
          .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: turning)
          .onAppear { turning = true }
        Image(systemName: "shield.lefthalf.filled").font(.system(size: 34)).foregroundStyle(Theme.accent)
      }
    }
    .frame(width: 132, height: 132)
    .accessibilityElement()
    .accessibilityValue(fraction.map { "\(Int($0 * 100))%" } ?? "")
  }
}

struct StageList: View {
  @Environment(AppModel.self) private var model
  let progress: ScanProgress
  let finished: Bool

  var body: some View {
    let l = model.l
    Card(padding: 0) {
      VStack(spacing: 0) {
        ForEach(Array(progress.stages.enumerated()), id: \.element.id) { index, stage in
          if index > 0 { Divider().overlay(Theme.faint) }
          let state = progress.state(of: stage)
          HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            mark(state).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
              Text(stage.kind.title(l)).font(.body.weight(.medium)).foregroundStyle(state == .waiting && !finished ? Theme.soft : Theme.ink)
              if let line = result(stage, state) {
                Text(line).font(.callout).foregroundStyle(state == .failed ? Theme.getsIn : Theme.soft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
              }
            }
            Spacer(minLength: 0)
          }
          .padding(.horizontal, Space.l)
          .padding(.vertical, Space.m)
        }
      }
    }
  }

  @ViewBuilder private func mark(_ state: StepState) -> some View {
    switch state {
    case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
    case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.getsIn)
    case .running:
      if finished { Image(systemName: "minus.circle").foregroundStyle(Theme.riskText) } else { ProgressView().controlSize(.small) }
    case .waiting: Image(systemName: finished ? "minus.circle" : "circle").foregroundStyle(finished ? Theme.riskText : Theme.line)
    }
  }

  private func result(_ stage: ScanStage, _ state: StepState) -> String? {
    let l = model.l
    if finished && (state == .waiting || state == .running) { return l.didNotRun }
    if state == .running { return nil }
    let steps = progress.steps(of: stage)
    if state == .failed, let failed = steps.first(where: { $0.state == .failed }) {
      return StageList.news(failed.output) ?? l.stepFailed
    }
    return steps.last { $0.state == .done }.flatMap { StageList.news($0.output) }
  }

  static func news(_ output: String) -> String? {
    output.split(whereSeparator: \.isNewline).map(String.init)
      .first { !$0.hasPrefix("Saved /") && !$0.hasPrefix("Saved ~") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      .map { $0.components(separatedBy: " Report: ").first ?? $0 }
  }
}

private struct ScanResultView: View {
  @Environment(AppModel.self) private var model
  let record: ScanRecord

  var body: some View {
    let l = model.l
    let good = record.outcome == .complete
    VStack(spacing: Space.m) {
      Image(systemName: symbol)
        .font(.system(size: 52))
        .foregroundStyle(good ? Theme.good : record.outcome == .partial ? Theme.riskText : record.outcome == .cancelled ? Theme.soft : Theme.getsIn)
      Text(title).font(.title.weight(.semibold)).foregroundStyle(Theme.ink)
      Text(l.elapsed(Int(record.ended.timeIntervalSince(record.started)))).font(.callout).foregroundStyle(Theme.soft)
    }
    if record.outcome == .cancelled { Note(l.scanCancelledNote) }
    if record.outcome == .failed {
      Card {
        VStack(alignment: .leading, spacing: Space.s) {
          if let failure = record.failure { Text(failure).font(.callout.monospaced()).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
          Note(l.signInHint(record.agent.displayName, record.agent.signInHint))
        }
      }
    }
    if (record.outcome == .complete || record.outcome == .partial), let report = model.report {
      HStack(spacing: Space.m) {
        stat(report.services.count, l.statServices(report.services.count))
        stat(report.openFindings.count, l.statFixes(report.openFindings.count))
        stat(report.map.edges.count, l.statConnections(report.map.edges.count))
      }
      if let summary = record.summary, !summary.isEmpty {
        Card {
          VStack(alignment: .leading, spacing: Space.s) {
            Label(l.fromYourAgent, systemImage: "sparkles").font(.headline).foregroundStyle(Theme.ink)
            Text(summary).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
    if record.outcome != .complete, record.steps.contains(where: { $0.state != .waiting }) || record.outcome == .partial {
      StageList(progress: replayed, finished: true)
    }
    if record.strayCommands > 0 {
      Note(l.strayCommands(record.agent.displayName, tried: record.strayCommands, refused: record.refusedCommands))
    }
  }

  private var replayed: ScanProgress {
    var progress = ScanProgress(plan: ScanPlan(ScanSelection(Set(record.approved))))
    for step in record.steps where step.state != .waiting {
      let id = "step-\(step.id)"
      progress.apply(.commandStarted(id: id, command: step.command.line))
      if step.state != .running { progress.apply(.commandFinished(id: id, failed: step.state == .failed, output: step.output)) }
    }
    return progress
  }

  private var symbol: String {
    switch record.outcome {
    case .complete: "checkmark.shield.fill"
    case .partial: "exclamationmark.shield.fill"
    case .failed: "xmark.shield.fill"
    case .cancelled: "stop.circle"
    }
  }

  private var title: String {
    let l = model.l
    switch record.outcome {
    case .complete: return l.scanComplete
    case .partial: return l.scanPartial
    case .failed: return l.scanFailed
    case .cancelled: return l.scanCancelled
    }
  }

  private func stat(_ number: Int, _ label: String) -> some View {
    Card {
      VStack(spacing: 2) {
        Text("\(number)").font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.ink)
        Text(label).font(.callout).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
      }
      .frame(maxWidth: .infinity)
    }
  }
}
