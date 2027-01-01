import AccessLensCore
import SwiftUI

struct ServiceRow: View {
  @Environment(AppModel.self) private var model
  @State private var hovered = false
  let service: Node
  let report: Report
  let compact: Bool

  static func columns(_ compact: Bool) -> ServicesColumns {
    compact ? ServicesColumns(.share(1), .fixed(118), .share(1)) : ServicesColumns(.share(1.15), .fixed(140), .share(1), .fixed(170))
  }

  var body: some View {
    let columns = ServiceRow.columns(compact)
    columns {
      name
      LastUse(use: report.lastUse(of: service, model.l), recency: report.recency(of: service))
      verdict
      if !compact {
        HStack(spacing: 0) {
          ServiceActionButton(service: service, report: report)
          Spacer(minLength: 0)
          WhatFallsButton(service: service, report: report)
        }
      }
    }
    .padding(.horizontal, Space.m)
    .padding(.vertical, Space.s)
    .background(hovered ? Theme.faint.opacity(0.6) : .clear, in: RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous))
    .padding(Space.xs)
    .contentShape(Rectangle())
    .onTapGesture(perform: open)
    .onHover { hovered = $0 }
  }

  private func open() { model.sheet = .service(service.id) }

  private var name: some View {
    let l = model.l
    let summary = report.serviceSummary(service, l)
    return HStack(spacing: Space.m) {
      AvatarView(service)
      VStack(alignment: .leading, spacing: 2) {
        Button(action: open) {
          Text(report.name(service, l).breakable).font(.body.weight(.medium)).foregroundStyle(Theme.ink).underline(hovered)
        }
        .buttonStyle(.plain)
        if !summary.isEmpty { Text(summary).font(.callout).foregroundStyle(Theme.soft) }
      }
      .multilineTextAlignment(.leading)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var verdict: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      HStack(spacing: 0) {
        Chip(verdict: service.verdict ?? .unknown, model.l)
        if compact {
          Spacer(minLength: 0)
          WhatFallsButton(service: service, report: report)
        }
      }
      if let reason = model.l(service.reason) { Text(reason).font(.callout).foregroundStyle(Theme.soft) }
      if compact { ServiceActionButton(service: service, report: report).padding(.top, 2) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct LastUse: View {
  let use: ServiceFact
  let recency: Double?

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(use.title).font(.callout).foregroundStyle(Theme.ink)
      if let recency {
        GeometryReader { space in
          Capsule().fill(Theme.line).frame(height: 2).frame(maxHeight: .infinity)
          Circle().fill(Theme.ink).frame(width: 8, height: 8).offset(x: (space.size.width - 8) * recency)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
      }
      if !use.detail.isEmpty { Text(use.detail).font(.callout).foregroundStyle(Theme.soft) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct ServiceActionButton: View {
  @Environment(AppModel.self) private var model
  let service: Node
  let report: Report

  var body: some View {
    let l = model.l
    Group {
      switch report.serviceAction(service, l) {
      case .removeAccess(let edge):
        Button(l.removeAccess) { model.sheet = .removeConnection(edge) }
      case .removeSignIn(let edge):
        Button(l.services.removeSignIn) { model.sheet = .removeConnection(edge) }
      case .closeAccount:
        Button(l.closeAccount) { model.sheet = .closeAccount(service.id) }
      case .seeFix(let fix):
        Button(l.seeFix) { model.showFix(fix) }
      case .openPage(let url, let label):
        PageLink(label, url: url)
      case nil:
        EmptyView()
      }
    }
    .buttonStyle(.secondary)
    .fixedSize()
  }
}

private struct WhatFallsButton: View {
  @Environment(AppModel.self) private var model
  let service: Node
  let report: Report

  var body: some View {
    if report.opensOthers(service.id) {
      let title = model.l.services.whatFalls(report.name(service, model.l))
      Button { model.showWhatIf(service.id) } label: { Image(systemName: "scope") }
        .buttonStyle(.secondary)
        .help(title)
        .accessibilityLabel(title)
    }
  }
}
