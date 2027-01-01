import AccessLensCore
import SwiftUI

struct WhatIfShortlist: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let chosen: NodeID

  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 3), spacing: Space.s) {
      ForEach(report.whatIfShortlist, id: \.id) { ranking in
        if let option = report.whatIf(ranking.id) { card(option) }
      }
    }
  }

  private func card(_ option: WhatIf) -> some View {
    let l = model.l
    let isChosen = option.node.id == chosen
    let shape = RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
    return Button { model.whatIfTarget = option.node.id } label: {
      HStack(alignment: .top, spacing: Space.m) {
        AvatarView(option.node, size: 32)
        VStack(alignment: .leading, spacing: 6) {
          Text(report.name(option.node, l)).font(.body.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
          ReachBar(getsIn: option.getsIn.count, atRisk: option.atRisk.count, total: report.services.count)
          Text(l.whatIf.count(getsIn: option.getsIn.count, atRisk: option.atRisk.count))
            .font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
        }
      }
      .padding(Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.card, in: shape)
      .overlay(shape.strokeBorder(isChosen ? Theme.accent : Theme.line.opacity(0.7), lineWidth: isChosen ? 2 : 1))
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

private struct ReachBar: View {
  let getsIn: Int
  let atRisk: Int
  let total: Int

  var body: some View {
    GeometryReader { space in
      let unit = space.size.width / CGFloat(max(1, total))
      HStack(spacing: 0) {
        Theme.getsIn.frame(width: unit * CGFloat(getsIn))
        Theme.riskLine.frame(width: unit * CGFloat(atRisk))
        Spacer(minLength: 0)
      }
    }
    .frame(height: 6)
    .background(Theme.none)
    .clipShape(Capsule())
    .accessibilityHidden(true)
  }
}

struct WhatIfOtherMenu: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let chosen: Node

  var body: some View {
    let l = model.l
    let others = report.whatIfOthers(l)
    let isOther = !report.whatIfShortlist.contains { $0.id == chosen.id }
    if !others.isEmpty {
      Menu {
        ForEach(others) { group in
          Menu(group.title(l)) {
            Picker(group.title(l), selection: Binding(get: { chosen.id }, set: { model.whatIfTarget = $0 })) {
              ForEach(group.choices) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
          }
        }
      } label: {
        HStack(spacing: 6) {
          Text(isOther ? report.name(chosen, l) : l.whatIf.other).lineLimit(1).truncationMode(.middle)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: 260)
        .fixedSize()
      }
      .menuStyle(.button)
      .menuIndicator(.hidden)
      .buttonStyle(.secondary)
      .overlay {
        if isOther { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2).allowsHitTesting(false) }
      }
      .fixedSize()
      .accessibilityLabel(l.whatIf.other)
      .accessibilityValue(isOther ? report.name(chosen, l) : "")
    }
  }
}
