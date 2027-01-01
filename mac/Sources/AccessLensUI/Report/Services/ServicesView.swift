import AccessLensCore
import SwiftUI

struct ServicesView: View {
  @Environment(AppModel.self) private var model
  @State private var search = ServiceSearch()
  @State private var compact = false

  var body: some View {
    let l = model.l
    Page {
      if let report = model.report {
        VStack(alignment: .leading, spacing: Space.m) {
          SectionHeader(l.services.title, symbol: "list.bullet") { SectionSwitch() }
          Note(intro(l.services))
        }
        switch model.servicesSection {
        case .list: ServicesList(report: report, compact: compact, search: $search)
        case .connections: ConnectionsList(report: report, compact: compact)
        case .signIn: SignInList(report: report)
        }
      }
    }
    .onGeometryChange(for: Bool.self) { $0.size.width < 820 } action: { compact = $0 }
  }

  private func intro(_ words: ServicesWords) -> String {
    switch model.servicesSection {
    case .list: words.note
    case .connections: words.connectionsNote
    case .signIn: words.signInNote
    }
  }
}

private struct SectionSwitch: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    HStack(spacing: 2) {
      ForEach(ServicesSection.allCases, id: \.self) { section in
        let chosen = model.servicesSection == section
        Button { model.servicesSection = section } label: {
          Text(title(section))
            .font(.callout.weight(chosen ? .semibold : .medium))
            .foregroundStyle(chosen ? Theme.onAccent : Theme.soft)
            .padding(.horizontal, Space.m)
            .padding(.vertical, 5)
            .background(chosen ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
      }
    }
    .padding(2)
    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    .fixedSize()
  }

  private func title(_ section: ServicesSection) -> String {
    let words = model.l.services
    switch section {
    case .list: return words.listSection
    case .connections: return words.connectionsSection
    case .signIn: return words.signInSection
    }
  }
}
