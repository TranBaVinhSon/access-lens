import Foundation

public enum ScanSource: String, CaseIterable, Sendable, Codable, Identifiable {
  case computer, commandHistory, aiConversations
  case browserHistory, savedLogins
  case accountProviders, githubDetails, onePassword
  case publicLists, siteIcons, mailSearch

  public var id: String { rawValue }

  public var parent: ScanSource? {
    switch self {
    case .commandHistory, .aiConversations: .computer
    case .savedLogins: .browserHistory
    case .githubDetails: .accountProviders
    default: nil
    }
  }

  public var runsInApp: Bool { self != .mailSearch }
  public var isCosmetic: Bool { self == .siteIcons }

  public var contactsNetwork: Bool {
    switch self {
    case .accountProviders, .githubDetails, .onePassword, .publicLists, .mailSearch: true
    default: false
    }
  }

  public func title(_ l: L) -> String {
    switch self {
    case .computer: l.pick("This computer", "このパソコン")
    case .commandHistory: l.pick("Command history", "コマンド履歴")
    case .aiConversations: l.pick("AI conversations", "AI との会話")
    case .browserHistory: l.pick("Browser history", "ブラウザの履歴")
    case .savedLogins: l.pick("Saved logins", "保存されたログイン")
    case .accountProviders: l.pick("Account providers", "アカウント提供元")
    case .githubDetails: l.pick("GitHub repository details", "GitHub リポジトリの詳細")
    case .onePassword: "1Password"
    case .publicLists: l.pick("Public lists", "公開リスト")
    case .siteIcons: l.pick("Site icons", "サイトのアイコン")
    case .mailSearch: l.pick("Mail search", "メール検索")
    }
  }

  public func reads(_ l: L) -> String {
    switch self {
    case .computer:
      l.pick(
        "Known credential files, SSH keys, shell startup files, environment variables, AI settings, MCP, extensions and project files throughout your home folder.",
        "既知の認証情報ファイル、SSH キー、シェルの起動ファイル、環境変数、AI の設定、MCP、拡張機能、ホームフォルダ全体のプロジェクトファイル。")
    case .commandHistory:
      l.pick("Shell history, for keys typed into a command.", "シェルの履歴。コマンドに入力したキーを探します。")
    case .aiConversations:
      l.pick("Past agent sessions, for keys pasted into a chat. Slow.", "過去のエージェントのセッション。チャットに貼り付けたキーを探します。時間がかかります。")
    case .browserHistory:
      l.pick(
        "Every supported browser profile, including work profiles. It keeps sign-ins, services used and second-step pages.",
        "仕事用を含む、対応しているすべてのブラウザプロファイル。サインイン、使ったサービス、2 段階認証のページを記録します。")
    case .savedLogins:
      l.pick(
        "The site, email address and date of each login the browser saved. Never the password.",
        "ブラウザが保存した各ログインのサイト、メールアドレス、日付。パスワードは読みません。")
    case .accountProviders:
      l.pick(
        "Connections, two-factor status and recent activity at GitHub, Google Cloud, AWS and npm, through the command-line tools you are already signed in to.",
        "GitHub、Google Cloud、AWS、npm の連携、2 段階認証の状態、最近のアクティビティ。サインイン済みのコマンドラインツールを使います。")
    case .githubDetails:
      l.pick(
        "Deploy keys, webhook hosts and CI secret names for each repository you own.",
        "所有する各リポジトリのデプロイキー、Webhook の送信先、CI シークレットの名前。")
    case .onePassword:
      l.pick("The name and site of each login. Never the password.", "各ログインの名前とサイト。パスワードは読みません。")
    case .publicLists:
      l.pick(
        "Known breaches, which sites offer a second sign-in step, and where to close each account. Whole lists are downloaded and matched on this Mac.",
        "既知の情報漏えい、2 段階認証に対応するサイト、各アカウントの退会ページ。リスト全体をダウンロードし、この Mac 上で照合します。")
    case .siteIcons:
      l.pick(
        "The icons your browser already saved, to show each service's logo.",
        "ブラウザがすでに保存しているアイコン。各サービスのロゴ表示に使います。")
    case .mailSearch:
      l.pick(
        "The sender, subject and date of sign-up emails and security notices.",
        "登録メールとセキュリティ通知の送信者、件名、日付。")
    }
  }

  /// Who is contacted. Nil when the source only reads this Mac.
  public func contacts(_ l: L) -> String? {
    switch self {
    case .accountProviders: l.pick("GitHub, Google Cloud, AWS and npm", "GitHub、Google Cloud、AWS、npm")
    case .githubDetails: "GitHub"
    case .onePassword: "1Password"
    case .publicLists:
      l.pick(
        "Have I Been Pwned, 2FA Directory and JustDeleteMe on GitHub. Each host sees the request and your network address.",
        "Have I Been Pwned、2FA Directory、GitHub 上の JustDeleteMe。各ホストにはリクエストとネットワークアドレスが伝わります。")
    case .mailSearch:
      l.pick("Your mail tool. Your AI provider receives the search results.", "メールツール。検索結果は AI 提供元に送信されます。")
    default: nil
    }
  }
}

/// The sources the person approved. A flag never stays on without the command it belongs to.
public struct ScanSelection: Sendable, Equatable, Codable {
  public private(set) var sources: Set<ScanSource>

  public static let full = ScanSelection(Set(ScanSource.allCases))

  public init(_ sources: Set<ScanSource>) {
    self.sources = sources.filter { source in
      source.runsInApp && (source.parent.map(sources.contains) ?? true)
    }
  }

  public func contains(_ source: ScanSource) -> Bool { sources.contains(source) }
  public var isEmpty: Bool { sources.isEmpty }
  public var isFull: Bool { self == .full }
  public var contactsNetwork: Bool { sources.contains(where: \.contactsNetwork) }

  public mutating func set(_ source: ScanSource, _ on: Bool) {
    guard source.runsInApp else { return }
    if on {
      sources.insert(source)
      if let parent = source.parent { sources.insert(parent) }
    } else {
      sources.remove(source)
      for child in ScanSource.allCases where child.parent == source { sources.remove(child) }
    }
  }

  public var leftOut: [ScanSource] { ScanSource.allCases.filter { !sources.contains($0) && !$0.isCosmetic } }
  public var approved: [ScanSource] { ScanSource.allCases.filter(sources.contains) }
}
