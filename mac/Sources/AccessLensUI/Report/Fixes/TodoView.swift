import AccessLensCore
import SwiftUI

struct TodoView: View {
  @Environment(AppModel.self) private var model
  @State private var filter: FixFilter = .all
  @State private var flashing: FindingID?

  var body: some View {
    let l = model.l
    if let report = model.report {
      let all = report.map.findings
      let shown = report.fixFilters.contains(filter) ? filter : .all
      ScrollViewReader { proxy in
        Page {
          if all.isEmpty {
            NothingToFix()
          } else {
            VStack(alignment: .leading, spacing: Space.l) {
              SectionHeader(ReportTab.todo.title(l), symbol: "shield.lefthalf.filled") {
                FixProgress(done: report.fixes(.done).count, all: all.count)
              }
              FixFilterBar(report: report, selection: shown) { filter = $0 }
            }
            VStack(spacing: Space.m) {
              ForEach(report.fixes(shown)) { finding in
                FixCard(finding: finding, isFlashing: flashing == finding.id).id(finding.id)
              }
            }
            Note(l.fixes.tickNote)
          }
        }
        .onChange(of: model.highlightedFix, initial: true) { _, id in
          if let id { reveal(id, proxy) }
        }
      }
    }
  }

  private func reveal(_ id: FindingID, _ proxy: ScrollViewProxy) {
    filter = .all
    model.highlightedFix = nil
    Task {
      try? await Task.sleep(for: .milliseconds(80))
      proxy.scrollTo(id, anchor: .center)
      flashing = id
      try? await Task.sleep(for: .seconds(1.7))
      if flashing == id { withAnimation(.easeOut(duration: 0.4)) { flashing = nil } }
    }
  }
}

private struct FixProgress: View {
  @Environment(AppModel.self) private var model
  let done: Int
  let all: Int

  var body: some View {
    HStack(spacing: Space.s) {
      Text(model.l.fixes.doneOf(done, all)).font(.callout).monospacedDigit().foregroundStyle(Theme.soft)
      Capsule().fill(Theme.line)
        .frame(width: 128, height: 6)
        .overlay(alignment: .leading) {
          Capsule().fill(Theme.accent).frame(width: 128 * CGFloat(done) / CGFloat(max(all, 1)), height: 6)
        }
        .accessibilityHidden(true)
    }
  }
}

private struct FixFilterBar: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let selection: FixFilter
  let select: (FixFilter) -> Void

  var body: some View {
    FixFlow(spacing: Space.s) {
      ForEach(report.fixFilters, id: \.self) { filter in
        let chosen = filter == selection
        Button { select(filter) } label: {
          HStack(spacing: 6) {
            Text(model.l.fixes.filter(filter))
            Text("\(report.fixes(filter).count)").fontWeight(.bold).monospacedDigit()
          }
          .font(.callout.weight(.medium))
          .foregroundStyle(chosen ? Theme.card : Theme.ink)
          .padding(.horizontal, Space.m)
          .padding(.vertical, 5)
          .background(chosen ? Theme.ink : Theme.card, in: Capsule())
          .overlay(Capsule().strokeBorder(chosen ? Color.clear : Theme.line, lineWidth: 1))
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
      }
    }
  }
}

private struct NothingToFix: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(spacing: Space.l) {
      Image(systemName: "checkmark.shield.fill").font(.system(size: 52)).foregroundStyle(Theme.good).accessibilityHidden(true)
      Text(model.l.fixes.nothingToFix).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, Space.xxl * 2)
  }
}
