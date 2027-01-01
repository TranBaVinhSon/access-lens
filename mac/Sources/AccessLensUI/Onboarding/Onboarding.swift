import AccessLensCore
import SwiftUI

struct SetupPage<Content: View, Footer: View>: View {
  let title: String
  let text: String?
  @ViewBuilder let content: Content
  @ViewBuilder let footer: Footer

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: Space.xl) {
          VStack(alignment: .leading, spacing: Space.s) {
            Text(title).font(.largeTitle.weight(.bold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if let text { Text(text).font(.body).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
          }
          content
        }
        .frame(maxWidth: 720, alignment: .leading)
        .padding(.horizontal, Space.xxl)
        .padding(.vertical, Space.xxl)
        .frame(maxWidth: .infinity)
      }
      Divider()
      HStack(spacing: Space.m) { footer }
        .frame(maxWidth: 720)
        .padding(.horizontal, Space.xxl)
        .padding(.vertical, Space.l)
        .frame(maxWidth: .infinity)
        .background(Theme.card)
    }
    .background(Theme.background)
  }
}

struct AppMark: View {
  var size: CGFloat = 72

  var body: some View {
    Image(systemName: "shield.lefthalf.filled")
      .font(.system(size: size * 0.5, weight: .semibold))
      .foregroundStyle(Theme.onAccent)
      .frame(width: size, height: size)
      .background(
        LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
      .accessibilityHidden(true)
  }
}

struct WelcomeView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let l = model.l
    VStack(spacing: Space.xxl) {
      Spacer(minLength: Space.xl)
      VStack(spacing: Space.l) {
        AppMark()
        Text(l.welcomeTitle).font(.system(size: 34, weight: .bold)).multilineTextAlignment(.center).foregroundStyle(Theme.ink)
        Text(l.welcomeText).font(.title3).foregroundStyle(Theme.soft).multilineTextAlignment(.center).frame(maxWidth: 620)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(alignment: .top, spacing: Space.l) {
        point("laptopcomputer", l.pointLocalTitle, l.pointLocalText)
        point("checklist", l.pointConsentTitle, l.pointConsentText)
        point("eye", l.pointReadOnlyTitle, l.pointReadOnlyText)
      }
      .frame(maxWidth: 820)
      VStack(spacing: Space.m) {
        Button { model.setUpScan() } label: { Text(l.getStarted).frame(minWidth: 220) }
          .buttonStyle(.primary)
          .controlSize(.extraLarge)
          .keyboardShortcut(.defaultAction)
        HStack(spacing: Space.l) {
          if model.hasInventory { TextLink(l.openLastReport) { model.openReport() } }
          if model.environment.sampleMap != nil { TextLink(l.seeSample) { model.openSample() } }
        }
      }
      Spacer(minLength: Space.xl)
      LanguagePicker().padding(.bottom, Space.l)
    }
    .padding(.horizontal, Space.xxl)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.background)
  }

  private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
    Card {
      VStack(alignment: .leading, spacing: Space.s) {
        Image(systemName: symbol).font(.title2).foregroundStyle(Theme.accent)
        Text(title).font(.headline).foregroundStyle(Theme.ink)
        Text(text).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

struct LanguagePicker: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Picker(model.l.language, selection: $model.lang) {
      Text("English").tag(Lang.en)
      Text("日本語").tag(Lang.ja)
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .fixedSize()
  }
}

struct AgentPickerView: View {
  @Environment(AppModel.self) private var model
  @State private var looking = false

  var body: some View {
    let l = model.l
    SetupPage(title: l.chooseAgentTitle, text: l.chooseAgentText) {
      if let toolchain = model.toolchain {
        VStack(spacing: Space.m) {
          ForEach(AgentKind.allCases) { kind in agentRow(kind, toolchain.agent(kind)) }
        }
        if toolchain.agents.isEmpty { GapNote { Text(l.noAgentFound) } }
        if let python = toolchain.python {
          Label(l.pythonFound(python.versionText), systemImage: "checkmark.circle").font(.callout).foregroundStyle(Theme.soft)
        } else {
          GapNote { Text(l.pythonMissing) }
        }
      } else {
        HStack(spacing: Space.s) {
          ProgressView().controlSize(.small)
          Text(l.looking).foregroundStyle(Theme.soft)
        }
      }
    } footer: {
      Button(l.back) { model.route = model.report == nil ? .welcome : .report }.buttonStyle(.secondary).controlSize(.large)
      Button(l.lookAgain) {
        looking = true
        Task {
          await model.findTools()
          looking = false
        }
      }
      .buttonStyle(.secondary)
      .controlSize(.large)
      .disabled(looking)
      Spacer()
      Button(l.continueLabel) { model.route = .consent }
        .buttonStyle(.primary)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .disabled(model.agent == nil || model.toolchain?.python == nil)
    }
  }

  private func agentRow(_ kind: AgentKind, _ install: AgentInstall?) -> some View {
    let l = model.l
    let chosen = model.chosenAgent == kind && install != nil
    return Button {
      if install != nil { model.chosenAgent = kind }
    } label: {
      HStack(spacing: Space.m) {
        Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
          .font(.title3)
          .foregroundStyle(chosen ? Theme.accent : Theme.line)
        VStack(alignment: .leading, spacing: 2) {
          Text(kind.displayName).font(.headline).foregroundStyle(install == nil ? Theme.soft : Theme.ink)
          Text(install.map { l.agentInstalled($0.version) } ?? l.agentMissing).font(.callout).foregroundStyle(Theme.soft)
          if install != nil { Text(l.outputGoesTo(kind.provider)).font(.caption).foregroundStyle(Theme.soft) }
        }
        Spacer()
        if install == nil { PageLink(l.howToInstall, url: kind.installPage) }
      }
      .padding(Space.l)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
          .strokeBorder(chosen ? Theme.accent : Theme.line.opacity(0.7), lineWidth: chosen ? 2 : 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

struct ConsentView: View {
  @Environment(AppModel.self) private var model

  private static let groups: [(KeyPath<L, String>, [ScanSource])] = [
    (\.groupMac, [.computer, .commandHistory, .aiConversations]),
    (\.groupBrowsers, [.browserHistory, .savedLogins]),
    (\.groupAccounts, [.accountProviders, .githubDetails, .onePassword, .mailSearch]),
    (\.groupOnline, [.publicLists, .siteIcons]),
  ]

  var body: some View {
    @Bindable var model = model
    let l = model.l
    let provider = model.chosenAgent?.provider ?? "your AI provider"
    let available = ScanSource.allCases.filter(\.runsInApp).count
    let text = [l.consentText(provider), model.chosenAgent.map(l.agentLimits)].compactMap { $0 }.joined(separator: "\n\n")
    SetupPage(title: l.consentTitle, text: text) {
      HStack {
        Chip(model.selection.isFull ? l.fullAudit : l.sourcesChosen(model.selection.approved.count, available), tone: model.selection.isFull ? .accent : .neutral)
        Spacer()
        if !model.selection.isFull { TextLink(l.selectAll, symbol: nil) { model.selection = .full } }
      }
      ForEach(Array(ConsentView.groups.enumerated()), id: \.offset) { _, group in
        VStack(alignment: .leading, spacing: Space.s) {
          Text(l[keyPath: group.0]).font(.headline).foregroundStyle(Theme.ink)
          Card(padding: 0) {
            VStack(spacing: 0) {
              ForEach(Array(group.1.enumerated()), id: \.element) { index, source in
                if index > 0 { Divider().overlay(Theme.faint) }
                sourceRow(source)
              }
            }
          }
        }
      }
      VStack(alignment: .leading, spacing: Space.s) {
        let path = model.scanInventoryLabel, fresh = model.freshInventory != nil
        Note(model.hasInventory && !fresh ? l.inventoryAdds(path) : l.inventoryNew(path))
        if model.hasInventory || fresh {
          Toggle(l.startFresh, isOn: Binding(get: { model.freshInventory != nil }, set: { model.useFreshInventory($0) }))
            .toggleStyle(.checkbox)
        }
      }
    } footer: {
      Button(l.back) { model.route = .agents }.buttonStyle(.secondary).controlSize(.large)
      Spacer()
      if let agent = model.agent { Text(l.scanningWith(agent.kind.displayName)).font(.callout).foregroundStyle(Theme.soft) }
      Button { model.beginScan() } label: { Label(l.startScan, systemImage: "play.fill") }
        .buttonStyle(.primary)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .disabled(!model.canScan)
    }
  }

  private func sourceRow(_ source: ScanSource) -> some View {
    let l = model.l
    let on = Binding(get: { model.selection.contains(source) }, set: { model.selection.set(source, $0) })
    return HStack(alignment: .top, spacing: Space.m) {
      Toggle("", isOn: on).toggleStyle(.appSwitch).labelsHidden().disabled(!source.runsInApp)
        .accessibilityLabel(source.title(l))
      VStack(alignment: .leading, spacing: 3) {
        Text(source.title(l)).font(.body.weight(.medium)).foregroundStyle(source.runsInApp ? Theme.ink : Theme.soft)
        Text(source.reads(l)).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        if source.runsInApp {
          Label(source.contacts(l).map(l.contactsLabel) ?? l.contactsNothing, systemImage: source.contactsNetwork ? "network" : "wifi.slash")
            .font(.caption)
            .foregroundStyle(source.contactsNetwork ? Theme.riskText : Theme.soft)
            .fixedSize(horizontal: false, vertical: true)
        } else {
          Text(l.mailNotInApp).font(.caption).foregroundStyle(Theme.riskText).fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.leading, source.parent == nil ? Space.l : Space.l + 28)
    .padding(.trailing, Space.l)
    .padding(.vertical, Space.m)
  }
}
