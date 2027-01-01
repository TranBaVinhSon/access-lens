import AccessLensCore
import SwiftUI

struct FixCard: View {
  @Environment(AppModel.self) private var model
  @State private var showsMore = false
  let finding: Finding
  let isFlashing: Bool

  var body: some View {
    let done = model.isDone(finding)
    Card {
      HStack(alignment: .top, spacing: Space.l) {
        FixIcon(finding: finding).opacity(done ? 0.5 : 1)
        VStack(alignment: .leading, spacing: Space.s) {
          header(done)
          facts.opacity(done ? 0.6 : 1)
          if let day = finding.fixedOn, let report = model.report {
            FixRemark(text: model.l.fixedOn(report.clock.day(day, model.l)), symbol: "checkmark.circle", color: Theme.good)
          }
          buttons(done).padding(.top, Space.xs)
        }
      }
    }
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
        .strokeBorder(Theme.accent, lineWidth: 3)
        .opacity(isFlashing ? 1 : 0))
  }

  private func header(_ done: Bool) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      Text(model.l(finding.title))
        .font(.headline)
        .strikethrough(done)
        .foregroundStyle(done ? Theme.soft : Theme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
      Spacer(minLength: 0)
      Chip(severity: finding.severity, model.l).opacity(done ? 0.5 : 1)
    }
  }

  private var facts: some View {
    let l = model.l, w = l.fixes
    let steps = l(finding.fix), more = l(finding.more)
    return VStack(alignment: .leading, spacing: Space.s) {
      Note(l(finding.why))
      if let effect = model.report?.fixEffect(finding) {
        Text(w.effect(model.report?.name(effect.node, l) ?? "", effect.before, effect.after))
          .font(.callout.weight(.medium)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
      }
      if !steps.isEmpty { FixInstruction(steps) }
      if let command = finding.command { FixCode(text: command) }
      if finding.careful { FixRemark(text: w.careful, symbol: "exclamationmark.triangle", color: Theme.riskText) }
      if !more.isEmpty {
        TextLink(w.showThe(more.count), symbol: showsMore ? "chevron.up" : "chevron.down") { showsMore.toggle() }
        if showsMore {
          VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(Array(more.enumerated()), id: \.offset) { _, item in
              HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text("•").font(.callout).foregroundStyle(Theme.soft)
                Note(item)
              }
            }
          }
        }
      }
    }
  }

  private func buttons(_ done: Bool) -> some View {
    let w = model.l.fixes
    let main = model.report?.fixMainAction(finding)
    return HStack(spacing: Space.s) {
      if let main { FixMainButton(finding: finding, action: main, prominent: !done) }
      if let command = finding.command, finding.action == nil {
        CopyButton(w.copyCommand, text: command, prominent: !done && main == nil)
      }
      if finding.removal == nil && finding.action == nil {
        CopyButton(
          w.copyForAgent, text: model.agentRequest(w.askToExplain(finding.id.raw)), symbol: "sparkles",
          prominent: !done && main == nil && finding.command == nil)
      }
      Spacer(minLength: Space.s)
      FixDoneTick(finding: finding) { done in await model.setDone(finding, done) }
    }
  }
}

private struct FixMainButton: View {
  @Environment(AppModel.self) private var model
  let finding: Finding
  let action: FixMainAction
  let prominent: Bool

  var body: some View {
    let l = model.l
    switch action {
    case .removeAccess: button(l.removeAccess, "minus.circle") { model.sheet = .removeAccess(finding.id) }
    case .fixIt: button(l.fixIt, "wrench.and.screwdriver") { model.sheet = .fix(finding.id) }
    case .closeAccount(let id): button(l.closeAccount, "rectangle.portrait.and.arrow.right") { model.sheet = .closeAccount(id) }
    case .showUnused: button(l.fixes.showThem, "arrow.right") { model.showServices(.list, filter: .stop) }
    case .openPage(let url): PageLink(l.openPage, url: url, prominent: prominent)
    }
  }

  private func button(_ title: String, _ symbol: String, _ press: @escaping () -> Void) -> some View {
    Button(action: press) { Label(title, systemImage: symbol) }.buttonStyle(prominent ? .primary : .secondary)
  }
}

public struct FixRow: View {
  @Environment(AppModel.self) private var model
  private let finding: Finding

  public init(finding: Finding) { self.finding = finding }

  public var body: some View {
    let l = model.l
    let done = model.isDone(finding)
    Button { model.showFix(finding.id) } label: {
      HStack(spacing: Space.l) {
        FixIcon(finding: finding, size: 36)
        VStack(alignment: .leading, spacing: 2) {
          Text(l(finding.title)).font(.body.weight(.medium)).strikethrough(done).foregroundStyle(done ? Theme.soft : Theme.ink)
          Text(l(finding.say) ?? l(finding.why)).font(.callout).foregroundStyle(Theme.soft).lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: Space.m)
        Chip(severity: finding.severity, l)
        Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(Theme.soft)
      }
      .padding(.vertical, Space.m)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
