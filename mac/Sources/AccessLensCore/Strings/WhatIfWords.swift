import Foundation

public struct WhatIfWords: Sendable {
  let l: L

  public var title: String { l.pick("What if one of these gets hacked?", "このうち1つが乗っ取られたら？") }
  public var other: String { l.pick("Something else", "ほかを選ぶ") }
  public var servicesGroup: String { l.pick("Services", "サービス") }
  public var keysGroup: String { l.pick("Keys", "キー") }
  public var softwareGroup: String { l.pick("Software and add-ons", "ソフトウェア・拡張機能") }
  public var empty: String { l.pick("Nothing on your map yet.", "マップにはまだ何もありません。") }

  public func group(_ group: ServiceGroup) -> String {
    switch group {
    case .money: l.pick("Money", "お金")
    case .code: l.pick("Code and servers", "コード・サーバー")
    case .work: l.pick("Work and AI", "仕事・AI")
    case .personal: l.pick("Personal and other", "個人・その他")
    }
  }

  public func otherAccounts(_ n: Int) -> String { l.pick("+ \(n) other accounts", "+ ほか \(n) 個のアカウント") }
  public var otherAccountsNote: String {
    l.pick(
      "Accounts with no connection of their own. They are in the list of your services.",
      "単独のアカウント（ほかとの連携なし）。サービス一覧に含まれています。")
  }
  public var guessed: String { l.pick("Guessed from a variable name", "変数名からの推測") }

  public func lead(_ called: String, _ verb: String, _ extra: String) -> String {
    l.pick("If \(called) \(verb)\(extra):", "\(called)が\(verb)と\(extra)：")
  }
  public func verb(_ type: NodeType) -> String {
    switch type {
    case .key: l.pick("leaks", "漏えいする")
    case .package: l.pick("is hijacked", "乗っ取られる")
    default: l.pick("is hacked", "乗っ取られる")
    }
  }
  public var runsInBuilds: String { l.pick(", it runs inside your builds", "（ビルド内で実行されます）") }
  public var runsHere: String { l.pick(", it can run code on this computer", "（このパソコンでコードを実行できます）") }
  public func calledOneOf(_ n: Int, _ kind: String) -> String { l.pick("one of your \(n) \(kind)", "\(n) 個の\(kind)のどれか") }
  public var calledDevice: String { l.pick("this computer", "このパソコン") }
  public func calledAccount(_ name: String) -> String { l.pick("your \(name) account", "\(name) アカウント") }

  public var getInto: String { l.pick("They also get into ", "") }
  public var afterGetInto: String { l.pick(". ", "にも侵入されます。") }
  public func atRiskEnding(_ n: Int) -> String { l.pick(" \(n == 1 ? "is" : "are") at risk.", "が危険にさらされます。") }
  public func more(_ n: Int) -> String { l.pick("\(n) more", "ほか \(n) 個") }
  public func services(_ n: Int) -> String { l.pick("\(n) services", "\(n) 個のサービス") }
  public var unknownYet: String { l.pick("Not known yet.", "まだ分かりません。") }
  public var nothingFalls: String { l.pick("Nothing else falls with it.", "ほかに影響を受けるものはありません。") }

  public func locked(_ storage: String) -> String {
    l.pick(
      "It is protected by a \(storage), so a copy of the file alone is not enough.",
      "\(storage)で保護されているため、ファイルをコピーされただけでは使えません。")
  }
  public func storage(_ raw: String?) -> String {
    switch raw {
    case nil, "passphrase": l.pick("passphrase", "パスフレーズ")
    case "system keychain": l.pick("system keychain", "システムのキーチェーン")
    case "credential helper": l.pick("credential helper", "認証情報ヘルパー")
    case .some(let name): name
    }
  }
  public var riskMeans: String {
    l.pick(
      "At risk means they could read or change part of it, or get in with one more step.",
      "「危険」とは、一部を読み書きされるか、あと1ステップで侵入される可能性があるという意味です。")
  }
  public var unreadNote: String {
    l.pick(
      "Its connections haven't been checked, so this doesn't mean you are safe.",
      "連携をまだ確認していないため、安全という意味ではありません。")
  }
  public func wouldHave(_ data: String) -> String { l.pick("What they would have: \(data).", "攻撃者の手に渡るもの：\(data)。") }

  public var hacked: String { l.pick("hacked", "侵害") }
  public var safe: String { l.pick("safe", "安全") }
  public func state(_ state: ReachState) -> String {
    switch state {
    case .getsIn: l.pick("they get in", "侵入される")
    case .atRisk: l.pick("at risk", "危険")
    }
  }
  public func count(getsIn: Int, atRisk: Int) -> String {
    if getsIn == 0 { return l.pick("\(atRisk) at risk", "\(atRisk) 個が危険") }
    return l.pick(
      "\(getsIn) they get in" + (atRisk > 0 ? ", \(atRisk) at risk" : ""),
      "\(getsIn) 個に侵入" + (atRisk > 0 ? "、\(atRisk) 個が危険" : ""))
  }
  public var plainMeans: String { l.pick("not affected, as far as was checked", "確認した範囲では影響なし") }

  public func why(_ reason: WhatIfReason) -> String {
    switch reason {
    case .signIn(let name): l.pick("\(name) sign-in", "\(name) サインイン")
    case .storedKey(let name): l.pick("key stored in \(name)", "\(name) にキーを保存")
    case .thisKey: l.pick("opened by this key", "このキーで開く")
    case .key: l.pick("key on this computer", "このパソコン上のキー")
    case .reset: l.pick("password reset", "パスワード再設定")
    case .savedPassword: l.pick("saved password", "保存済みパスワード")
    case .session: l.pick("open browser session", "開いているブラウザセッション")
    case .aiTool: l.pick("AI tool connection", "AIツールの接続")
    case .direct: l.pick("connected", "連携中")
    case .through(let name): l.pick("through \(name)", "\(name) 経由")
    }
  }

  public func howIn(_ name: String) -> String { l.pick("How would they get into \(name)?", "\(name) にはどうやって侵入される？") }
  public func howRisk(_ name: String) -> String { l.pick("Why is \(name) at risk?", "なぜ \(name) が危険？") }

  /// What one connection lets its owner do, for the kinds that need no more detail.
  public func link(_ kind: EdgeKind) -> String? {
    switch kind {
    case .login: l.pick("signs you in to", "サインイン")
    case .ci: l.pick("holds a key for", "キーを保持")
    case .holds: l.pick("stores", "保存")
    case .key: l.pick("opens", "開ける")
    case .mail: l.pick("can read", "メールを読める")
    case .owns: l.pick("includes", "含む")
    case .reset: l.pick("can reset your password at", "パスワードを再設定できる")
    case .saved: l.pick("has a saved password for", "パスワードを保存")
    case .session: l.pick("is signed in to", "サインイン中")
    case .runs: l.pick("runs code on", "コードを実行")
    case .mcp: l.pick("is connected to", "接続")
    case .grant, .webhook, .other: nil
    }
  }
  public var linkHas: String { l.pick("has access to", "アクセス可") }
  public func linkCan(_ means: String) -> String { l.pick("can \(means) in", means) }
  public func linkCan(_ means: String?, in scope: String) -> String {
    l.pick("\(means.map { "can \($0)" } ?? "has access") in \(scope) on", "\(means ?? "アクセス可")（\(scope)）")
  }

  public func stepsTitle(_ called: String, _ verb: String) -> String {
    l.pick("If \(called) \(verb), do this in order", "\(called)が\(verb)場合は、この順に対応")
  }
  public func allSteps(_ n: Int) -> String { l.pick("Show all \(n) steps", "全 \(n) ステップを表示") }
}

extension L {
  public var whatIf: WhatIfWords { WhatIfWords(l: self) }
}
