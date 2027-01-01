import Foundation

public struct OverviewWords: Sendable {
  let l: L

  public func services(_ n: Int) -> String { l.pick(n == 1 ? "service or account" : "services and accounts", "個のサービスとアカウント") }
  public func used(_ n: Int) -> String {
    l.pick("You used \(n) of them in the last three months. ", "このうち \(n) 個を直近3か月以内に使っています。")
  }
  public func old(_ n: Int) -> String {
    l.pick("\(n)\(n == 1 ? " has" : " have") not been used for over two years.", "\(n) 個は2年以上使っていません。")
  }
  public var splitTitle: String { l.pick("What to do with them", "それぞれどうするか") }
  public func of(_ part: Int, _ whole: Int) -> String { l.pick("\(part) of \(whole)", "\(whole) 件中 \(part) 件") }

  public func fixes(_ n: Int) -> String { l.pick((n == 1 ? "thing" : "things") + " to fix", "対応が必要な項目") }
  public func fixesToday(_ n: Int) -> String {
    n == 0 ? l.pick("Nothing urgent", "急ぎの項目なし") : l.pick("\(n) to do today", "今日中に \(n) 件")
  }
  public func apps(_ n: Int) -> String {
    l.pick((n == 1 ? "app" : "apps") + " that can reach your accounts", "アカウントにアクセスできるアプリ")
  }
  public func keys(_ n: Int) -> String { l.pick((n == 1 ? "key" : "keys") + " on this computer", "このパソコン上のキー") }
  public func places(_ n: Int) -> String { l.pick("stored in \(n) places", "\(n) か所に保存") }
  public func changes(_ n: Int, first: Bool) -> String {
    first
      ? l.pick((n == 1 ? "change" : "changes") + " to confirm", "確認してほしい変更")
      : l.pick("new since the last check", "前回の確認以降の新規")
  }

  public var mapTitle: String { l.pick("Who can reach what", "誰が何にアクセスできるか") }
  public var mapNote: String {
    l.pick(
      "Pick an account. On the left is everything that can get into it; on the right, everything it opens. Select a line to see what it allows, and to remove it.",
      "アカウントを選んでください。左はそこに入れるもの、右はそこから開けるものです。線を選ぶと、許可されている内容の確認と解除ができます。")
  }
  public var mapEmpty: String { l.pick("Nothing on your map yet.", "マップにはまだ何もありません。") }
  public var focus: String { l.pick("Focus", "対象") }
  public func getsInto(_ name: String) -> String { l.pick("Can get into \(name)", "\(name) に入れるもの") }
  public func opens(_ name: String) -> String { l.pick("\(name) opens", "\(name) から開けるもの") }
  public var nothingGetsIn: String { l.pick("Nothing found that reaches it", "アクセスできるものは見つかりませんでした") }
  public var opensNothing: String { l.pick("It opens nothing else", "ここから開けるものはありません") }
  public var signInOrKey: String { l.pick("Sign-in or key", "サインイン・キー") }
  public var next: String { l.pick("Next", "次へ") }
  public var previous: String { l.pick("Back", "戻る") }

  public var access: String { l.pick("Access", "アクセス権") }
  public var scope: String { l.pick("Scope", "範囲") }
  public var wholeAccount: String { l.pick("Whole account", "アカウント全体") }
  public var added: String { l.pick("Added", "追加日") }
  public var proof: String { l.pick("How we know", "根拠") }
  public func proof(_ confidence: Confidence) -> String {
    switch confidence {
    case .confirmed: l.pick("Read from its settings", "設定ページで確認")
    case .likely: l.pick("Seen in browser history", "ブラウザ履歴で確認")
    }
  }
  public var itCan: String { l.pick("What it can do", "できること") }
  public var verdict: String { l.pick("What to do", "どうするか") }
  public var hint: String { l.pick("Select a line on the map to see what it allows.", "マップの線を選ぶと、許可されている内容を確認できます。") }
  public var details: String { l.pick("Service details", "サービスの詳細") }
  public func remove(_ kind: ConnectionKind) -> String {
    switch kind {
    case .signIn: l.pick("Remove this sign-in", "このサインインを解除")
    case .key: l.pick("Delete this key", "このキーを削除")
    case .access, .stored: l.removeAccess
    }
  }

  public var firstTitle: String { l.pick("Do these first", "最初に対応すること") }
  public var nothingFound: String { l.pick("Nothing found to fix so far", "今のところ対応が必要な項目はありません") }
  public func notChecked(_ list: String) -> String {
    l.pick("Not checked yet: \(list). There may be more connections. ", "未確認：\(list)。ほかにも連携があるかもしれません。")
  }
  public var seeWhatToCheck: String { l.pick("See what to check", "確認するものを見る") }

  public func statusToday(_ n: Int) -> String { l.pick("\(L.plural(n, "thing")) to fix today", "今日中の対応が \(n) 件あります") }
  public func statusOpen(_ n: Int) -> String { l.pick("\(L.plural(n, "thing")) left to fix", "対応が \(n) 件残っています") }
  public var statusAllDone: String { l.pick("Every fix is marked done", "すべて完了と記録されています") }
  public func statusUnread(_ n: Int) -> String {
    l.pick(
      "\(L.plural(n, "page")) not checked yet, so there may be more to find.",
      "まだ確認していないページが \(n) 件あるため、ほかにも見つかる可能性があります。")
  }
  public var seeWhatToFix: String { l.pick("See what to fix", "対応する項目を見る") }
}

extension L {
  public var overview: OverviewWords { OverviewWords(l: self) }
}
