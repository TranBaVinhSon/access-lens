import AccessLensCore
import SwiftUI

struct RemoveSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var opened: RemovalPlan?
  @State private var isRecording = false
  @State private var problem: String?
  let edge: EdgeID?
  let finding: FindingID?

  var body: some View {
    Group {
      if let report = model.report, let plan = opened ?? report.removalPlan(edge: edge, finding: finding) {
        panel(plan, report.removalText(plan, model.l), report)
      } else {
        FixGoneSheet()
      }
    }
    .onAppear { opened = model.report?.removalPlan(edge: edge, finding: finding) }
  }

  private func panel(_ plan: RemovalPlan, _ text: RemovalText, _ report: Report) -> some View {
    let l = model.l, w = l.fixes
    return SheetFrame(text.title, subtitle: text.why) { EmptyView() } content: {
      if let ends = plan.ends { ConnectionEnds(from: ends.from, to: ends.to) }
      if !text.canDoNow.isEmpty {
        VStack(alignment: .leading, spacing: Space.s) {
          Text(w.canDoNow).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink)
          FlowLayout(spacing: 6) {
            ForEach(text.canDoNow, id: \.self) { item in
              Text(item)
                .font(.callout)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Theme.faint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
          }
        }
      }
      Note(text.effect)
      FixWay(w.yourself, symbol: "hand.point.up.left") {
        FixSteps(steps: text.steps)
        HStack(spacing: Space.s) {
          PageLink(l.openPage, url: plan.page.url, prominent: true)
          Spacer(minLength: Space.s)
          tick(plan, report)
        }
        if let problem { FixRemark(text: problem, symbol: "exclamationmark.circle", color: Theme.getsIn) }
      }
      FixAgentWay(title: w.askAgent, note: w.agentExplains, request: text.request)
      Text(text.whyNotHere).font(.caption).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
  }

  @ViewBuilder private func tick(_ plan: RemovalPlan, _ report: Report) -> some View {
    if let finding = plan.finding {
      FixDoneTick(finding: report.finding(finding.id) ?? finding) { done in
        await model.setDone(finding, done)
        problem = model.takeNotice()
        if done && problem == nil { dismiss() }
      }
    } else if let edge = plan.edge {
      FixTick(isOn: false, busy: isRecording) { _ in
        isRecording = true
        Task {
          let recorded = await model.setRemoved(edge.id, true)
          isRecording = false
          problem = model.takeNotice()
          if recorded { dismiss() }
        }
      }
    }
  }
}

private struct ConnectionEnds: View {
  let from: Node
  let to: Node

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Space.m) { ends }
      VStack(alignment: .leading, spacing: Space.s) { ends }
    }
  }

  @ViewBuilder private var ends: some View {
    end(from)
    Image(systemName: "arrow.right").foregroundStyle(Theme.soft)
    end(to)
  }

  private func end(_ node: Node) -> some View { ConnectionEnd(node: node) }
}

private struct ConnectionEnd: View {
  @Environment(AppModel.self) private var model
  let node: Node

  var body: some View {
    HStack(spacing: Space.s) {
      AvatarView(node, size: 32)
      Text(model.report?.name(node, model.l) ?? "").font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
    }
  }
}
