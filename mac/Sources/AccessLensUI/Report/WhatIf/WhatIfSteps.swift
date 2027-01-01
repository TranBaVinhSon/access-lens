import AccessLensCore
import SwiftUI

struct WhatIfSteps: View {
  @Environment(AppModel.self) private var model
  @State private var showAll = false
  let report: Report
  let answer: WhatIf

  private let shortLength = 4

  var body: some View {
    let l = model.l
    let steps = answer.ranking.steps
    VStack(alignment: .leading, spacing: Space.m) {
      SectionHeader(report.whatIfStepsTitle(answer, l), symbol: "list.number")
      RowList(Array((showAll ? steps : Array(steps.prefix(shortLength))).enumerated()).map { Numbered(id: $0.offset, value: $0.element) }) { item in
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
          Text("\(item.id + 1)")
            .font(.callout.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.accent)
            .frame(width: 24, height: 24)
            .background(Theme.accent.opacity(0.12), in: Circle())
          VStack(alignment: .leading, spacing: 2) {
            Text(l(item.value.action)).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
            let why = l(item.value.why)
            if !why.isEmpty { Text(why).font(.callout).foregroundStyle(Theme.soft) }
          }
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
          Spacer(minLength: Space.m)
          if let url = item.value.url { TextLink(l.openPageShort, symbol: "arrow.up.right") { model.open(url) } }
        }
        .padding(.vertical, Space.m)
      }
      if steps.count > shortLength && !showAll {
        TextLink(l.whatIf.allSteps(steps.count), symbol: "chevron.down") { showAll = true }
      }
    }
  }
}
