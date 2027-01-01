import AccessLensCore
import SwiftUI

struct SignInList: View {
  @Environment(AppModel.self) private var model
  @State private var showsSmall = false
  let report: Report

  var body: some View {
    let l = model.l
    let rows = report.map.signIn
    let small = rows.filter(\.minor)
    let titles = [
      l.services.accountColumn, l.services.signInWith, l.services.secondStep,
      report.map.hasTwoFactorList ? l.services.offersColumn : "", l.lastUsed,
    ]
    if rows.isEmpty {
      Card { Note(l.services.emptyMap) }
    } else {
      VStack(alignment: .leading, spacing: Space.m) {
        ServicesTable(rows.filter { !$0.minor } + (showsSmall ? small : [])) {
          ServicesTableHeader(titles: titles, columns: SignInTableRow.columns)
        } row: {
          SignInTableRow(row: $0, report: report)
        }
        if !small.isEmpty && !showsSmall {
          TextLink(l.services.showSmall(small.count), symbol: "chevron.down") { showsSmall = true }
        }
      }
    }
  }
}

private struct SignInTableRow: View {
  @Environment(AppModel.self) private var model
  let row: SignInRow
  let report: Report

  static let columns = ServicesColumns(.share(1.45), .share(1.15), .share(1), .share(1.1), .fixed(84))

  var body: some View {
    let l = model.l
    let offers = report.map.hasTwoFactorList ? report.secondStepsOffered(row, l) : ""
    SignInTableRow.columns {
      HStack(spacing: Space.m) {
        if let node = report.node(row.id) { AvatarView(node) }
        Text(report.signInName(row).breakable).font(.body.weight(.medium))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(report.signInMethods(row, l)).frame(maxWidth: .infinity, alignment: .leading)
      SecondStepCell(row: row, report: report).frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 2) {
        if !offers.isEmpty { Text(offers) }
        if let page = row.doc {
          TextLink(report.map.hasTwoFactorList ? l.services.how : l.services.openSettings, symbol: "arrow.up.right") { model.open(page) }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(row.last == nil ? "" : report.clock.relative(row.last, l)).foregroundStyle(Theme.soft).frame(maxWidth: .infinity, alignment: .leading)
    }
    .font(.callout)
    .foregroundStyle(Theme.ink)
    .padding(.horizontal, Space.l)
    .padding(.vertical, Space.m)
  }
}

struct SecondStepCell: View {
  @Environment(AppModel.self) private var model
  let row: SignInRow
  let report: Report

  var body: some View {
    let step = report.secondStep(row, model.l)
    VStack(alignment: .leading, spacing: 2) {
      Text(step.title)
        .fontWeight(step.state == .unclear ? .regular : .semibold)
        .foregroundStyle(step.state == .off ? Theme.getsIn : Theme.ink)
      if !step.detail.isEmpty { Text(step.detail).font(.callout).foregroundStyle(Theme.soft) }
    }
  }
}
