import AccessLensCore
import SwiftUI

struct WhatIfWall: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let answer: WhatIf
  let explained: NodeID?
  let explain: (NodeID) -> Void

  private let columns = [GridItem(.adaptive(minimum: 200), spacing: Space.s)]

  var body: some View {
    let l = model.l
    let rows = report.whatIfWall(l)
    let minor = report.minorServices.count
    VStack(alignment: .leading, spacing: Space.l) {
      if !answer.hits.isEmpty { legend(l) }
      ForEach(rows) { row in
        group(l.whatIf.group(row.group)) {
          ForEach(row.services) { tile($0, l) }
          if minor > 0 && row.id == rows.last?.id { minorTile(minor, l) }
        }
      }
      if minor > 0 && rows.isEmpty { group(l.whatIf.group(.personal)) { minorTile(minor, l) } }
    }
  }

  private func group(_ title: String, @ViewBuilder tiles: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: Space.s) {
      Text(title).font(.callout.weight(.medium)).foregroundStyle(Theme.soft).accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: columns, alignment: .leading, spacing: Space.s, content: tiles)
    }
  }

  private func legend(_ l: L) -> some View {
    FlowLayout(spacing: Space.l, lineSpacing: Space.xs, alignment: .center) {
      if !answer.getsIn.isEmpty { LegendItem(count: answer.getsIn.count, text: l.whatIf.state(.getsIn), state: .getsIn) }
      if !answer.atRisk.isEmpty { LegendItem(count: answer.atRisk.count, text: l.whatIf.state(.atRisk), state: .atRisk) }
      LegendItem(count: report.whatIfUnaffected(answer), text: l.whatIf.plainMeans, state: nil)
    }
  }

  private func tile(_ node: Node, _ l: L) -> some View {
    let reach = answer.reach(node.id)
    let isHacked = node.id == answer.node.id
    let look: TileLook = isHacked ? .hacked : reach.map { .reached($0.state) } ?? .plain
    let why = isHacked ? l.whatIf.hacked : reach.map { l.whatIf.why(report.whatIfReason($0, in: answer, l)) }
    let said = [report.name(node, l), look.state.map(l.whatIf.state), why ?? l.whatIf.safe].compactMap { $0 }
    return Button { explain(node.id) } label: {
      WhatIfTile(title: report.name(node, l), detail: why, look: look, isExplained: node.id == explained, steps: reach?.path.count ?? 0) {
        AvatarView(node, size: 26)
      }
    }
    .buttonStyle(TileButtonStyle())
    .disabled(look.state == nil)
    .help(report.whatIfTip(node, l))
    .accessibilityLabel(said.joined(separator: l.comma))
    .accessibilityAddTraits(node.id == explained ? .isSelected : [])
  }

  private func minorTile(_ count: Int, _ l: L) -> some View {
    let reached = report.whatIfMinor(answer)
    let look: TileLook = reached.getsIn > 0 ? .reached(.getsIn) : reached.atRisk > 0 ? .reached(.atRisk) : .plain
    let detail = look == .plain ? nil : l.whatIf.count(getsIn: reached.getsIn, atRisk: reached.atRisk)
    return Button { model.showServices(.list) } label: {
      WhatIfTile(title: l.whatIf.otherAccounts(count), detail: detail, look: look, isDashed: true) {
        Image(systemName: "list.bullet").font(.body.weight(.medium)).frame(width: 26, height: 26)
      }
    }
    .buttonStyle(TileButtonStyle())
    .help(l.whatIf.otherAccountsNote)
  }
}

enum TileLook: Equatable {
  case plain, hacked, reached(ReachState)

  var state: ReachState? {
    if case .reached(let state) = self { return state }
    return nil
  }

  var fill: Color { self == .hacked ? Theme.ink : state?.fill ?? Theme.card.opacity(0.5) }
  var ink: Color { self == .hacked ? Theme.background : state?.ink ?? Theme.soft }
  var border: Color { self == .hacked ? Theme.ink : state?.border ?? Theme.line }
}

private struct WhatIfTile<Icon: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let title: String
  let detail: String?
  let look: TileLook
  var isExplained = false
  var isDashed = false
  var steps = 0
  @ViewBuilder let icon: Icon

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous)
    HStack(spacing: Space.s) {
      icon
      VStack(alignment: .leading, spacing: 1) {
        Text(title).font(.body.weight(.semibold)).minimumScaleFactor(0.85)
        if let detail { Text(detail).font(.caption) }
      }
      .lineLimit(1)
      Spacer(minLength: 0)
      if let symbol = look.state?.symbol { Image(systemName: symbol).font(.caption) }
    }
    .foregroundStyle(look.ink)
    .padding(.horizontal, 10)
    .frame(height: 48)
    .background(look.fill, in: shape)
    .overlay(shape.strokeBorder(look.border, style: StrokeStyle(lineWidth: 1, dash: isDashed ? [4, 3] : [])))
    .overlay {
      if isExplained {
        RoundedRectangle(cornerRadius: Theme.smallCorner + 3, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2).padding(-4)
      }
    }
    .contentShape(shape)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.3).delay(Double(min(3, max(0, steps - 1))) * 0.28), value: look)
  }
}

private struct TileButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
  }
}

private struct LegendItem: View {
  let count: Int
  let text: String
  let state: ReachState?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    HStack(spacing: 6) {
      Image(systemName: state?.symbol ?? "minus")
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(state?.ink ?? Theme.soft)
        .frame(width: 20, height: 20)
        .background(state?.fill ?? Theme.card, in: shape)
        .overlay(shape.strokeBorder(state?.border ?? Theme.line, lineWidth: 1))
      Text("\(Text("\(count)").fontWeight(.semibold).foregroundStyle(Theme.ink)) \(text)").font(.callout).foregroundStyle(Theme.soft)
    }
    .accessibilityElement(children: .combine)
  }
}
