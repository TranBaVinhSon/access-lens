import AccessLensCore
import SwiftUI

struct TodoView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Page {
      Note(model.l.comingSoon)
      if let report = model.report {
        RowList(report.map.findings) { FixRow(finding: $0) }
      }
    }
  }
}

public struct FixRow: View {
  @Environment(AppModel.self) private var model
  private let finding: Finding

  public init(finding: Finding) { self.finding = finding }

  public var body: some View {
    let l = model.l
    Button { model.showFix(finding.id) } label: {
      HStack(spacing: Space.m) {
        Image(systemName: Theme.findingSymbol(finding.icon)).foregroundStyle(Theme.severity(finding.severity)).frame(width: 28)
        VStack(alignment: .leading, spacing: 2) {
          Text(l(finding.title)).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
          Text(l(finding.say) ?? l(finding.why)).font(.callout).foregroundStyle(Theme.soft).lineLimit(2)
        }
        Spacer(minLength: Space.m)
        Chip(severity: finding.severity, l)
        Image(systemName: "chevron.right").foregroundStyle(Theme.soft)
      }
      .padding(.vertical, Space.m)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

struct RemoveSheet: View {
  @Environment(AppModel.self) private var model
  let edge: EdgeID?
  let finding: FindingID?

  var body: some View {
    SheetFrame(model.l.remove) { EmptyView() } content: { Note(model.l.comingSoon) }
  }
}

struct FixSheet: View {
  @Environment(AppModel.self) private var model
  let id: FindingID

  var body: some View {
    SheetFrame(model.report?.finding(id).map { model.l($0.title) } ?? "") { EmptyView() } content: { Note(model.l.comingSoon) }
  }
}

struct CloseSheet: View {
  @Environment(AppModel.self) private var model
  let id: NodeID

  var body: some View {
    SheetFrame(model.report?.name(id, model.l) ?? "") { EmptyView() } content: { Note(model.l.comingSoon) }
  }
}
