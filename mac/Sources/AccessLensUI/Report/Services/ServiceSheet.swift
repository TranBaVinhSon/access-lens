import AccessLensCore
import SwiftUI

struct ServiceSheet: View {
  @Environment(AppModel.self) private var model
  let id: NodeID

  var body: some View {
    let l = model.l
    if let report = model.report, let service = report.node(id) {
      let links = report.connections(of: id)
      SheetFrame(report.name(service, l), subtitle: service.domain ?? l(service.note)) {
        AvatarView(service, size: 40)
      } content: {
        ServiceFacts(service: service, report: report)
        actions(service, report)
        connections(l.services.inbound, report.ordered(links.inbound, l), report)
        connections(l.services.outbound, report.ordered(links.outbound, l), report)
      }
    }
  }

  @ViewBuilder private func actions(_ service: Node, _ report: Report) -> some View {
    let l = model.l
    let opensOthers = report.opensOthers(id), canClose = report.canClose(service), fix = report.finding(service.fix)
    if opensOthers || canClose || fix != nil {
      ServicesFlow {
        if opensOthers {
          Button { model.showWhatIf(id) } label: { Label(l.whatIfQuestion(report.name(service, l)), systemImage: "scope") }
            .buttonStyle(.secondary)
        }
        if canClose {
          Button { model.sheet = .closeAccount(id) } label: { Label(l.closeAccount, systemImage: "rectangle.portrait.and.arrow.right") }
            .buttonStyle(AppButtonStyle(service.verdict == .stop ? .danger : .secondary))
        }
        if let fix { Button(l.seeFix) { model.showFix(fix.id) }.buttonStyle(.secondary) }
      }
    }
  }

  @ViewBuilder private func connections(_ title: String, _ list: [Connection], _ report: Report) -> some View {
    if !list.isEmpty {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(title).font(.headline).foregroundStyle(Theme.ink)
        ServicesTable(list) { LinkedServiceRow(connection: $0, report: report) }
      }
      .padding(.top, Space.s)
    }
  }
}

private struct ServiceFacts: View {
  @Environment(AppModel.self) private var model
  let service: Node
  let report: Report

  var body: some View {
    let l = model.l
    let use = report.lastUse(of: service, l)
    VStack(alignment: .leading, spacing: Space.m) {
      fact(l.services.whatToDo) {
        Chip(verdict: service.verdict ?? .unknown, l)
        detail(l(service.reason) ?? "")
      }
      fact(l.lastUsed) {
        Text(use.title).fontWeight(.medium)
        detail(use.detail)
      }
      if !l(service.data).isEmpty { fact(l.services.holds) { Text(l(service.data)) } }
      if let row = report.signInRow(service.id) {
        let methods = report.signInMethods(row, l)
        if !methods.isEmpty { fact(l.services.signInWith) { Text(methods) } }
        fact(l.services.secondStep) { SecondStepCell(row: row, report: report) }
      }
    }
    .foregroundStyle(Theme.ink)
    .textSelection(.enabled)
  }

  private func fact(_ title: String, @ViewBuilder value: () -> some View) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.l) {
      Text(title).foregroundStyle(Theme.soft).frame(width: 124, alignment: .leading)
      VStack(alignment: .leading, spacing: 3) { value() }
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder private func detail(_ text: String) -> some View {
    if !text.isEmpty { Text(text).font(.callout).foregroundStyle(Theme.soft) }
  }
}

private struct LinkedServiceRow: View {
  @Environment(AppModel.self) private var model
  let connection: Connection
  let report: Report

  var body: some View {
    let l = model.l
    HStack(spacing: Space.m) {
      AvatarView(connection.other)
      VStack(alignment: .leading, spacing: 2) {
        Text(report.name(connection.other, l).breakable).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
        Text(report.subtitle(connection, l).breakable).font(.callout).foregroundStyle(Theme.soft)
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Space.m)
      if let removal = connection.removal {
        Button(l.remove) { model.sheet = .removeConnection(removal.edge.id) }.buttonStyle(.secondary)
      } else if connection.other.type.isReal {
        Button(l.view) { model.sheet = .service(connection.other.id) }.buttonStyle(.secondary)
      }
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, 10)
  }
}
