import AccessLensCore
import SwiftUI

struct CloseSheet: View {
  @Environment(AppModel.self) private var model
  let id: NodeID

  var body: some View {
    if let report = model.report, let node = report.node(id) {
      panel(node, report)
    } else {
      FixGoneSheet()
    }
  }

  private func panel(_ node: Node, _ report: Report) -> some View {
    let l = model.l, w = l.fixes
    return SheetFrame(w.closeTitle(report.name(node, l)), subtitle: l(node.reason)) { AvatarView(node, size: 40) } content: {
      FixWay(w.yourself, symbol: "hand.point.up.left") {
        if let close = node.close { known(close) } else { unknown(node, report) }
        Note(w.closeAfterwards)
      }
      leftovers(report.leftoverSignIns(node), report)
      FixAgentWay(title: w.letAgent, note: w.closeWithAgent, request: w.requestClosing)
    }
  }

  @ViewBuilder private func known(_ close: Closing) -> some View {
    let w = model.l.fixes
    if let level = close.level.flatMap(w.howHard) {
      HStack(alignment: .firstTextBaseline, spacing: Space.m) {
        Text(w.howHard).foregroundStyle(Theme.soft)
        Text(level).fontWeight(.medium).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
      }
      .font(.callout)
    }
    if let note = close.note {
      VStack(alignment: .leading, spacing: 2) {
        Note(w.closeSource)
        FixInstruction(note)
      }
    }
    PageLink(w.openClosingPage, url: close.url, prominent: true)
  }

  @ViewBuilder private func unknown(_ node: Node, _ report: Report) -> some View {
    let w = model.l.fixes
    FixInstruction(w.noClosingLink)
    if let site = report.site(node) { PageLink(w.openSite, url: site, prominent: true) }
    if !report.map.hasClosingList { Note(w.lookUpClosing) }
  }

  @ViewBuilder private func leftovers(_ signIns: [LeftoverSignIn], _ report: Report) -> some View {
    let l = model.l
    if !signIns.isEmpty {
      VStack(alignment: .leading, spacing: Space.s) {
        Note(l.fixes.closeAlsoRemove)
        RowList(signIns) { signIn in
          HStack(spacing: Space.m) {
            AvatarView(signIn.account, size: 32)
            VStack(alignment: .leading, spacing: 2) {
              Text(report.name(signIn.account, l)).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
              Text(l.signsYouIn).font(.callout).foregroundStyle(Theme.soft)
            }
            Spacer(minLength: Space.m)
            Button(l.remove) { model.sheet = .removeConnection(signIn.edge) }.buttonStyle(.secondary)
          }
          .padding(.vertical, Space.s)
        }
      }
    }
  }
}
