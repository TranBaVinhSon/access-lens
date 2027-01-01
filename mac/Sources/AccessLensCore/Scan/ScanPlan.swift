import Foundation

public struct ScanCommand: Sendable, Hashable, Codable {
  public let script: String
  public let arguments: [String]

  public init(_ script: String, _ arguments: [String] = []) {
    self.script = script
    self.arguments = arguments
  }

  public static let draftMap = ScanCommand("build_map.py", ["--draft"])

  /// Starts with the launcher that `SkillRunner.install()` writes, not with `python3`.
  /// An agent's shell decides what `python3` means, and Codex's login shell puts the system folders first.
  public var line: String { (["./\(SkillRunner.launcher)", "scripts/\(script)"] + arguments).joined(separator: " ") }
}

public enum ScanStageKind: String, Sendable, Codable, CaseIterable {
  case computer, browsers, accounts, icons, publicLists, map

  public func title(_ l: L) -> String {
    switch self {
    case .computer: l.pick("This computer", "このパソコン")
    case .browsers: l.pick("Browsers", "ブラウザ")
    case .accounts: l.pick("Accounts", "アカウント")
    case .icons: l.pick("Site icons", "サイトのアイコン")
    case .publicLists: l.pick("Public lists", "公開リスト")
    case .map: l.pick("Your map", "あなたのマップ")
    }
  }

  public func working(_ l: L) -> String {
    switch self {
    case .computer: l.pick("Looking for keys and connections on this computer", "このパソコンのキーと連携を調べています")
    case .browsers: l.pick("Reading which services your browsers signed in to", "ブラウザがサインインしたサービスを読み取っています")
    case .accounts: l.pick("Asking your accounts what is connected", "アカウントに連携先を問い合わせています")
    case .icons: l.pick("Collecting site icons from your browser", "ブラウザからサイトのアイコンを集めています")
    case .publicLists: l.pick("Matching your services against public lists", "サービスを公開リストと照合しています")
    case .map: l.pick("Putting your map together", "マップを組み立てています")
    }
  }
}

public struct ScanStage: Sendable, Identifiable, Equatable {
  public let kind: ScanStageKind
  public let commands: [ScanCommand]
  public var id: ScanStageKind { kind }
}

public struct ScanPlan: Sendable, Equatable {
  public let selection: ScanSelection
  public let stages: [ScanStage]

  public var commands: [ScanCommand] { stages.flatMap(\.commands) }

  public init(_ selection: ScanSelection) {
    self.selection = selection
    let has = selection.contains
    var stages: [ScanStage] = []

    if has(.computer) {
      var flags = ["--all-projects"]
      if has(.commandHistory) { flags.append("--shell-history") }
      if has(.aiConversations) { flags.append("--agent-logs") }
      stages.append(ScanStage(kind: .computer, commands: [ScanCommand("scan_local.py", flags)]))
    }
    if has(.browserHistory) {
      stages.append(ScanStage(kind: .browsers, commands: [ScanCommand("scan_history.py", has(.savedLogins) ? ["--logins"] : [])]))
    }
    if has(.accountProviders) {
      var flags: [String] = []
      if has(.githubDetails) { flags.append("--deep") }
      if has(.onePassword) { flags.append("--1password") }
      stages.append(ScanStage(kind: .accounts, commands: [ScanCommand("collect_cli.py", flags)]))
    } else if has(.onePassword) {
      stages.append(ScanStage(kind: .accounts, commands: [ScanCommand("collect_cli.py", ["--only", "1password"])]))
    }

    var draft: [ScanCommand] = [.draftMap]
    if has(.siteIcons) {
      stages.append(ScanStage(kind: .icons, commands: draft + [ScanCommand("fetch_icons.py", ["--offline"])]))
      draft = []
    }
    if has(.publicLists) {
      let checks = ["check_breaches.py", "check_2fa.py", "check_close.py"].map { ScanCommand($0) }
      stages.append(ScanStage(kind: .publicLists, commands: draft + checks))
    }
    stages.append(ScanStage(kind: .map, commands: [ScanCommand("build_map.py")]))
    self.stages = stages
  }
}
