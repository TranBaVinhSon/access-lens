import AccessLensCore
import SwiftUI

public struct RootView: View {
  @Bindable private var model: AppModel

  public init(model: AppModel) { self.model = model }

  public var body: some View {
    Group {
      switch model.route {
      case .launching: Theme.background
      case .welcome: WelcomeView()
      case .agents: AgentPickerView()
      case .consent: ConsentView()
      case .scanning: ScanView()
      case .report: ReportShell()
      }
    }
    .frame(minWidth: 940, minHeight: 620)
    .background(Theme.background)
    .background(WindowBackground())
    .environment(model)
    .environment(\.locale, model.lang.locale)
    .tint(Theme.accent)
    .sheet(item: $model.sheet) { sheet in
      SheetHost(sheet: sheet).environment(model).environment(\.locale, model.lang.locale).tint(Theme.accent)
    }
    .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
      Button(model.l.close) { model.notice = nil }
    }
  }
}

struct ReportShell: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var model = model
    let l = model.l
    NavigationSplitView {
      VStack(spacing: 0) {
        List(selection: Binding(get: { model.tab }, set: { if let tab = $0 { model.show(tab) } })) {
          ForEach(ReportTab.allCases) { tab in
            Label {
              HStack {
                Text(tab.title(l))
                Spacer()
                if let count = badge(tab) {
                  Text("\(count)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(tab == .todo && hasUrgent ? Color.white : Theme.soft)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 1)
                    .background(tab == .todo && hasUrgent ? Theme.getsIn : Theme.faint, in: Capsule())
                }
              }
            } icon: {
              Image(systemName: ReportShell.symbol(tab))
            }
            .tag(tab)
          }
        }
        .listStyle(.sidebar)
        SidebarFooter()
      }
      .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 280)
    } detail: {
      VStack(spacing: 0) {
        if model.isSample { SampleBanner() }
        screen
      }
      .navigationTitle(model.tab.title(l))
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          Button { model.sheet = .privacy } label: { Label(l.privacyButton, systemImage: "lock") }
            .help(l.privacyTitle)
          Picker(l.language, selection: $model.lang) {
            Text("EN").tag(Lang.en)
            Text("日本語").tag(Lang.ja)
          }
          .pickerStyle(.segmented)
          .help(l.language)
        }
      }
    }
  }

  @ViewBuilder private var screen: some View {
    switch model.tab {
    case .overview: OverviewView()
    case .todo: TodoView()
    case .services: ServicesView()
    case .whatIf: WhatIfView()
    case .changes: ChangesView()
    case .coverage: CoverageView()
    }
  }

  private var hasUrgent: Bool { model.report?.openFindings.contains { $0.severity == .high } ?? false }

  private func badge(_ tab: ReportTab) -> Int? {
    guard let report = model.report else { return nil }
    let count: Int
    switch tab {
    case .todo: count = report.openFindings.count
    case .services: count = report.services.count
    case .changes: count = report.newChecks
    default: return nil
    }
    return count > 0 ? count : nil
  }

  static func symbol(_ tab: ReportTab) -> String {
    switch tab {
    case .overview: "square.grid.2x2"
    case .todo: "shield.lefthalf.filled"
    case .services: "list.bullet"
    case .whatIf: "scope"
    case .changes: "clock"
    case .coverage: "slider.horizontal.3"
    }
  }
}

private struct SidebarFooter: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let l = model.l
    VStack(alignment: .leading, spacing: Space.s) {
      Divider()
      if let report = model.report, !model.isSample {
        VStack(alignment: .leading, spacing: 2) {
          Text(l.lastScanned(report.clock.day(report.map.generated, l))).font(.caption).foregroundStyle(Theme.soft)
          if let record = model.scanRecord {
            Text(record.agent.displayName).font(.caption).foregroundStyle(Theme.soft)
          }
        }
        .padding(.horizontal, Space.l)
      }
      Button { model.setUpScan() } label: {
        Label(model.isSample ? l.newScan : l.scanAgain, systemImage: "arrow.triangle.2.circlepath")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.primary)
      .controlSize(.large)
      .padding(.horizontal, Space.l)
      .padding(.bottom, Space.l)
    }
  }
}

private struct SampleBanner: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    HStack(spacing: Space.s) {
      Chip(model.l.sampleBadge, tone: .accent, symbol: "sparkles")
      Text(model.l.sampleNote).font(.callout).foregroundStyle(Theme.soft)
      Spacer()
    }
    .padding(.horizontal, Space.xl)
    .padding(.vertical, Space.s)
    .background(Theme.accent.opacity(0.08))
  }
}

public struct AgentSummaryCard: View {
  @Environment(AppModel.self) private var model
  @State private var expanded = false

  public init() {}

  public var body: some View {
    let l = model.l
    if let record = model.scanRecord, let summary = record.summary, !summary.isEmpty, let report = model.report {
      Card {
        VStack(alignment: .leading, spacing: Space.s) {
          HStack(spacing: Space.s) {
            Image(systemName: "sparkles").foregroundStyle(Theme.accent)
            Text(l.fromYourAgent).font(.headline)
            Spacer()
            Text(l.summaryBy(record.agent.displayName, report.clock.day(report.map.generated, l))).font(.caption).foregroundStyle(Theme.soft)
          }
          let paragraphs = summary.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
          Text((expanded ? paragraphs : Array(paragraphs.prefix(2))).joined(separator: "\n\n"))
            .font(.callout)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
          if paragraphs.count > 2 {
            TextLink(expanded ? l.showLess : l.showMore, symbol: expanded ? "chevron.up" : "chevron.down") { expanded.toggle() }
          }
        }
      }
    }
  }
}

public struct SheetFrame<Icon: View, Content: View>: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(AppModel.self) private var model
  private let title: String
  private let subtitle: String?
  private let icon: Icon
  private let content: Content

  public init(_ title: String, subtitle: String? = nil, @ViewBuilder icon: () -> Icon, @ViewBuilder content: () -> Content) {
    self.title = title
    self.subtitle = subtitle
    self.icon = icon()
    self.content = content()
  }

  public var body: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: Space.m) {
        icon
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
          if let subtitle, !subtitle.isEmpty {
            Text(subtitle).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: Space.m)
        Button { dismiss() } label: { Image(systemName: "xmark").font(.body.weight(.medium)) }
          .buttonStyle(.borderless)
          .keyboardShortcut(.cancelAction)
          .help(model.l.close)
          .accessibilityLabel(model.l.close)
      }
      .padding(Space.xl)
      Divider()
      ViewThatFits(in: .vertical) {
        body(of: content)
        ScrollView { body(of: content) }
      }
      .frame(maxHeight: 540)
    }
    .frame(width: 560)
    .background(Theme.card)
  }

  private func body(of content: Content) -> some View {
    VStack(alignment: .leading, spacing: Space.l) { content }
      .padding(Space.xl)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

public struct SheetHost: View {
  private let sheet: ReportSheet
  public init(sheet: ReportSheet) { self.sheet = sheet }

  public var body: some View {
    switch sheet {
    case .service(let id): ServiceSheet(id: id)
    case .removeConnection(let id): RemoveSheet(edge: id, finding: nil)
    case .removeAccess(let id): RemoveSheet(edge: nil, finding: id)
    case .fix(let id): FixSheet(id: id)
    case .closeAccount(let id): CloseSheet(id: id)
    case .privacy: PrivacySheet()
    }
  }
}

struct PrivacySheet: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SheetFrame(model.l.privacyTitle) {
      Image(systemName: "lock").font(.title2).foregroundStyle(Theme.accent).frame(width: 40, height: 40).background(Theme.accent.opacity(0.12), in: Circle())
    } content: {
      ForEach(Array(model.l.privacyPoints.enumerated()), id: \.offset) { _, point in
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
          Image(systemName: "checkmark").font(.callout.weight(.semibold)).foregroundStyle(Theme.accent)
          Text(point).fixedSize(horizontal: false, vertical: true)
        }
      }
      Text(model.inventoryLabel).font(.callout.monospaced()).foregroundStyle(Theme.soft).textSelection(.enabled)
    }
  }
}
