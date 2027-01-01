import AccessLensCore
import SwiftUI

public enum Preview: String, CaseIterable, Sendable {
  case welcome, agents, consent
  case scanning, scanDone = "scan-done", scanPartial = "scan-partial", scanFailed = "scan-failed"
  case overview, todo, services, servicesConnections = "services-connections", servicesSignIn = "services-signin"
  case whatIf = "whatif", changes, coverage
  case sheetService = "sheet-service", sheetRemove = "sheet-remove", sheetFix = "sheet-fix", sheetClose = "sheet-close", sheetPrivacy = "sheet-privacy"

  public var isSheet: Bool { rawValue.hasPrefix("sheet-") }
  public var defaultSize: String? { isSheet ? nil : "1180x780" }

  private static let nonexistentHome = URL(fileURLWithPath: "/Users/you", isDirectory: true)

  @MainActor
  public func model(lang: Lang) -> AppModel? {
    let live = AppEnvironment.live()
    let home = Preview.nonexistentHome
    let environment = AppEnvironment(
      home: home, inventory: home.appendingPathComponent(".access-lens", isDirectory: true),
      support: home.appendingPathComponent("Library/Application Support/Access Lens", isDirectory: true),
      bundledSkill: live.bundledSkill, sampleMap: live.sampleMap, isTestHome: true, variables: [:])
    let model = AppModel(environment: environment, defaults: nil)
    model.actsOutside = false
    model.lang = lang
    guard let url = environment.sampleMap, let data = try? Data(contentsOf: url), let map = try? MapParser.parse(data) else { return nil }
    let plan = ScanPlan(.full)
    let install = AgentInstall(kind: .claudeCode, path: URL(fileURLWithPath: "/usr/local/bin/claude"), version: "2.1.0 (Claude Code)")
    let tools = Toolchain(
      searchPath: [], python: PythonInstall(path: URL(fileURLWithPath: "/usr/bin/python3"), version: [3, 12, 4]), agents: [install])
    let summary = lang == .ja
      ? "これはあなたの操作ですか？ 12 月 29 日に demo-dev/notes が公開されています。\n\n最も被害が大きいのはこのパソコンの侵害です。Stripe、Supabase、Vercel に入られ、さらに 23 件が危険にさらされます。\n\nまず Git に保存された 6 つのキーを交換してください。未確認：メール検索、1Password、Google Cloud。"
      : "Did you do this? On Dec 29, demo-dev/notes was made public and a deploy key named ci-box was added to demo-dev/shop.\n\nThe hack that would hurt most is this computer. It opens Stripe, Supabase and Vercel, and puts 23 more at risk.\n\nFix first: replace the 6 keys saved in Git, then the Stripe key in your command history.\n\nNot checked: mail search, 1Password and Google Cloud."
    func record(_ outcome: ScanOutcome, _ progress: ScanProgress, failure: String? = nil) -> ScanRecord {
      ScanRecord(
        agent: .claudeCode, model: "claude-sonnet-5-6", started: Date(timeIntervalSinceNow: -94), ended: Date(), outcome: outcome,
        summary: outcome == .failed ? nil : summary, failure: failure, costUSD: 0.06, steps: progress.steps, approved: plan.selection.approved)
    }
    func played(_ count: Int, failing: Int? = nil) -> ScanProgress {
      var progress = ScanProgress(plan: plan)
      progress.apply(.started(model: "claude-sonnet-5-6"))
      let outputs = [
        "Saved ~/.access-lens/observed/local.json\n19 keys that open an outside account (2 of them protected by a keychain or passphrase), stored in 24 places in all",
        "Saved logins: 6 sites (6 entries). Passwords were not read.", "GitHub (demo-dev): 12 items, 5 recent events, 5 to check.",
        "Map: 34 services and accounts, 19 keys on this computer stored in 20 places, 73 connections. Report: ~/.access-lens/report.html",
        "Icons: 2 of 26 sites have one.", "3 of the 1068 listed breaches involve services on your map (source: Have I Been Pwned)",
        "21 of your 42 sites are in the directories; 21 offer a second step or passkeys.", "21 of your 31 sites have a known page for closing the account.",
        "Map: 34 services and accounts, 19 keys on this computer stored in 20 places, 73 connections.",
      ]
      for (index, command) in plan.commands.enumerated() where index <= count {
        progress.apply(.commandStarted(id: "c\(index)", command: command.line))
        if index < count {
          progress.apply(.commandFinished(id: "c\(index)", failed: index == failing, output: index == failing ? "gh: not signed in" : outputs[index]))
        }
      }
      return progress
    }
    let done = record(.complete, played(plan.commands.count))

    switch self {
    case .welcome:
      model.route = .welcome
    case .agents, .consent:
      model.preview(tools: tools, route: self == .agents ? .agents : .consent)
    case .scanning:
      var progress = played(4)
      progress.apply(.message("The local, browser and account scans are done. Next are the site icons and the public lists."))
      model.preview(tools: tools, route: .scanning, phase: .scanning, progress: progress)
    case .scanDone:
      model.show(map, sample: false, record: done)
      model.preview(tools: tools, route: .scanning, result: done)
    case .scanPartial:
      var progress = played(plan.commands.count, failing: 2)
      progress.apply(.finished(AgentFinish(succeeded: true, summary: summary)))
      model.show(map, sample: false, record: done)
      model.preview(tools: tools, route: .scanning, result: record(.partial, progress))
    case .scanFailed:
      model.preview(tools: tools, route: .scanning, result: record(.failed, ScanProgress(plan: plan), failure: "Invalid API key · Please run /login"))
    default:
      model.show(map, sample: false, record: done)
      model.preview(tools: tools, route: .report)
      switch self {
      case .todo: model.tab = .todo
      case .services: model.tab = .services
      case .servicesConnections: model.showServices(.connections)
      case .servicesSignIn: model.showServices(.signIn)
      case .whatIf: model.tab = .whatIf
      case .changes: model.tab = .changes
      case .coverage: model.tab = .coverage
      default: break
      }
    }
    return model
  }

  @MainActor
  public func sheet(_ model: AppModel) -> ReportSheet? {
    guard let report = model.report else { return nil }
    switch self {
    case .sheetService:
      return (report.services.first { !report.connections(of: $0.id).isEmpty && $0.verdict == .stop } ?? report.services.first).map { .service($0.id) }
    case .sheetRemove:
      return report.map.findings.first { $0.removal != nil }.map { .removeAccess($0.id) }
    case .sheetFix:
      return report.map.findings.first { $0.action != nil }.map { .fix($0.id) }
    case .sheetClose:
      return report.services.first { $0.type == .service && $0.close != nil }.map { .closeAccount($0.id) }
    case .sheetPrivacy:
      return .privacy
    default:
      return nil
    }
  }

  @MainActor
  @ViewBuilder
  public func view(_ model: AppModel) -> some View {
    if let sheet = sheet(model) {
      SheetHost(sheet: sheet).environment(model).environment(\.locale, model.lang.locale).tint(Theme.accent)
    } else {
      RootView(model: model)
    }
  }
}

extension AppModel {
  func preview(tools: Toolchain, route: Route, phase: ScanPhase? = nil, progress: ScanProgress? = nil, result: ScanRecord? = nil) {
    previewState(tools: tools, phase: phase, progress: progress, result: result)
    chosenAgent = tools.agents.first?.kind
    self.route = route
  }
}
