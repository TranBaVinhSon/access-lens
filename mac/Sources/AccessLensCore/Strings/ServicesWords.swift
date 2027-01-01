import Foundation

public struct ServicesWords: Sendable {
  let l: L

  public var title: String { l.pick("Your services", "あなたのサービス") }
  public var note: String {
    l.pick(
      "Every service and account that was found, the last sign that you used it, and what to do about it. Select a name for everything known about it.",
      "見つかったすべてのサービスとアカウント、最後に使った形跡、そしてどうするべきか。名前を選ぶと、分かっていることをすべて表示します。")
  }
  public var listSection: String { l.pick("Services", "サービス") }
  public var connectionsSection: String { l.pick("Connections", "連携") }
  public var signInSection: String { l.pick("Sign-in", "サインイン") }

  public var all: String { l.pick("All", "すべて") }
  public var find: String { l.pick("Find a service", "サービスを検索") }
  public var clearSearch: String { l.pick("Clear the search", "検索をクリア") }
  public var orderLabel: String { l.pick("Order", "並び順") }
  public func order(_ order: ServiceOrder) -> String {
    switch order {
    case .recommended: l.pick("Recommended order", "おすすめ順")
    case .longestUnused: l.pick("Longest unused first", "使っていない期間が長い順")
    case .mostRecent: l.pick("Most recently used first", "最近使った順")
    case .name: l.pick("By name", "名前順")
    }
  }
  public var serviceColumn: String { l.pick("Service", "サービス") }
  public var whatToDo: String { l.pick("What to do", "どうするか") }
  public var whenTitle: String { l.pick("When you last used them", "最後に使った時期") }
  public func bucket(_ bucket: UseBucket) -> String {
    switch bucket {
    case .month: l.pick("This month", "今月")
    case .quarter: l.pick("1 to 3 months ago", "1〜3か月前")
    case .year: l.pick("3 to 12 months ago", "3〜12か月前")
    case .two: l.pick("1 to 2 years ago", "1〜2年前")
    case .old: l.pick("Over 2 years ago", "2年以上前")
    case .none: l.pick("No record", "記録なし")
    }
  }
  public func whenNote(historyRead: Bool) -> String {
    let gap = l.pick(
      "Browser history wasn't scanned, so most services show no record. ",
      "ブラウザ履歴をスキャンしていないため、ほとんどのサービスが「記録なし」になります。")
    return (historyRead ? "" : gap)
      + l.pick(
        "Read from browser history (about 90 days), saved logins, what your sign-in accounts report for each app, and key use. A service you only use in a phone app can show as no record. On each line, the dot runs from three years ago on the left to today on the right.",
        "ブラウザ履歴（約90日分）、保存したログイン、サインイン用アカウントが報告する各アプリの利用状況、キーの使用履歴から判定しています。スマホアプリだけで使うサービスは「記録なし」になることがあります。各行の点は、左端が3年前、右端が今日です。")
  }
  public var nothingMatches: String { l.pick("Nothing matches.", "該当するものはありません。") }
  public var guessed: String { l.pick("Guessed from a variable name", "変数名からの推測") }
  public var removeSignIn: String { l.pick("Remove sign-in", "サインインを解除") }
  public func whatFalls(_ name: String) -> String {
    l.pick("Show what falls if \(name) is hacked", "\(name) が乗っ取られた場合の影響を表示")
  }

  public var connectionsNote: String {
    l.pick(
      "Every connection between two services, and every key that opens one. Remove is offered wherever the provider has a page for it.",
      "サービス同士のすべての連携と、サービスを開けるすべてのキーです。提供元に解除用のページがあるものには「解除」が表示されます。")
  }
  public var fromColumn: String { l.pick("This", "これが") }
  public var toColumn: String { l.pick("can reach", "ここに届く") }
  public var accessColumn: String { l.pick("Access", "アクセス権") }
  public var emptyMap: String { l.pick("Nothing on your map yet.", "マップにはまだ何もありません。") }

  public var signInNote: String {
    l.pick(
      "Accounts with a password of their own, and the accounts that sign you in elsewhere. \"Not seen\" means no second sign-in step showed up, which is not proof that it is off.",
      "独自のパスワードを持つアカウントと、ほかのサイトへのサインインに使うアカウントです。「未確認」は2段階目が見当たらなかったという意味で、オフだという証拠ではありません。")
  }
  public var accountColumn: String { l.pick("Account", "アカウント") }
  public var signInWith: String { l.pick("You sign in with", "サインイン方法") }
  public var secondStep: String { l.pick("Second step", "2段階目") }
  public var offersColumn: String { l.pick("It offers", "対応している方式") }
  /// The kind of second step an account has on. A kind this version does not know still counts as on.
  public func stepKind(_ kind: String) -> String {
    switch kind {
    case "passkey": l.pick("Passkey", "パスキー")
    case "key": l.pick("Security key", "セキュリティキー")
    case "app": l.pick("Authenticator app", "認証アプリ")
    case "prompt": l.pick("Phone prompt", "スマホへの通知")
    case "sms": l.pick("Text message", "SMS")
    default: l.pick("On", "オン")
    }
  }
  public var off: String { l.pick("Off", "オフ") }
  public var notSeen: String { l.pick("Not seen", "未確認") }
  public func sameAs(_ account: String) -> String { l.pick("Same as \(account)", "\(account) と同じ") }
  public func seenInHistory(_ day: String) -> String {
    l.pick("seen in browser history" + (day.isEmpty ? "" : ", \(day)"), "ブラウザ履歴で確認" + (day.isEmpty ? "" : "（\(day)）"))
  }
  public var password: String { l.pick("Password", "パスワード") }
  public var inVault: String { l.pick(" (in 1Password)", "（1Password）") }
  public var inBrowser: String { l.pick(" (saved in browser)", "（ブラウザに保存）") }
  public func through(_ account: String) -> String { l.pick("\(account) sign-in", "\(account) サインイン") }
  /// A way to take a second step, as the public directory names it.
  public func offer(_ kind: String) -> String {
    switch kind {
    case "totp": l.pick("app code", "認証アプリのコード")
    case "u2f": l.pick("security key", "セキュリティキー")
    case "sms": l.pick("text message", "SMS")
    case "call": l.pick("phone call", "電話")
    case "email": l.pick("email code", "メールのコード")
    case "custom-software": l.pick("its own app", "専用アプリ")
    case "custom-hardware": l.pick("its own device", "専用デバイス")
    default: kind
    }
  }
  public var offersNothing: String { l.pick("Nothing, per the directory", "ディレクトリ上は対応なし") }
  public func passkeyUse(_ use: String) -> String {
    switch use {
    case "instead of a password": l.pick("instead of a password", "パスワードの代わり")
    case "as the second step": l.pick("as the second step", "2段階目として")
    default: use
    }
  }
  public var how: String { l.pick("How", "方法") }
  public var openSettings: String { l.pick("Open settings", "設定を開く") }
  public func showSmall(_ n: Int) -> String { l.pick("Show \(n) small accounts", "小規模なアカウント \(n) 件を表示") }

  public var holds: String { l.pick("What it holds", "保持しているもの") }
  public var inbound: String { l.pick("Can get into it", "ここに入れるもの") }
  public var outbound: String { l.pick("It can reach", "ここから届く先") }
}

extension L {
  public var services: ServicesWords { ServicesWords(l: self) }
}
