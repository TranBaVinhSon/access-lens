import Foundation

extension L {
  public func changesNew(_ day: String) -> String { pick("New since \(day)", "\(day) 以降の新規") }
  public var changesFirst: String {
    pick(
      "This was the first check, so everything is new. The next check will list what changed.",
      "今回が初回の確認のため、すべてが新規です。次回の確認から、変わった点を表示します。")
  }
  public func changesNone(_ day: String) -> String { pick("Nothing new since \(day).", "\(day) 以降、新しい変更はありません。") }
  public func changesGone(_ day: String) -> String { pick("Gone since \(day)", "\(day) 以降になくなったもの") }
  public var removedByYou: String { pick("Removed by you", "あなたが解除したもの") }
  public var removedByYouNote: String {
    pick(
      "Left off the map since you removed it. It is confirmed for good when that provider's page is read again.",
      "解除したのでマップから外しています。その提供元のページをもう一度読み取ると確定します。")
  }
  public var otherActivityTitle: String { pick("Other recent activity", "そのほかの最近の操作") }
  public var watchNotRead: String { pick("Sign-in history not read yet: ", "サインイン履歴が未読み取り：") }
  public var pastBreachesTitle: String { pick("Past breaches of services you use", "利用中のサービスの過去の漏えい") }
  public var pastSome: String {
    pick("If your password there is older than the breach, change it. ", "そのサービスのパスワードが漏えいより前のものなら、変更してください。")
  }
  public func pastNone(_ n: Int) -> String {
    pick("None of the \(n) listed breaches involve these services. ", "掲載されている \(n) 件の漏えいに、該当するサービスはありません。")
  }
  public var pastSource: String { pick("Source: Have I Been Pwned", "出典：Have I Been Pwned") }
  public var pastMiss: String {
    pick(
      ". It often misses incidents where only a vendor's integration tokens were stolen.",
      "。ベンダーの連携トークンだけが盗まれた事例は、掲載されないことがよくあります。")
  }

  public var notCheckedYet: String { pick("Not checked yet", "まだ確認していないもの") }
  public var checkedTitle: String { pick("Checked", "確認済み") }
  public var openPageShort: String { pick("Open page", "ページを開く") }
  public func method(_ method: String) -> String {
    switch method {
    case "page": pick("settings page", "設定ページ")
    case "cli": pick("command line", "コマンドライン")
    case "local": pick("local files", "ローカルファイル")
    case "history": pick("browser history", "ブラウザ履歴")
    case "mail": pick("email search", "メール検索")
    default: method
    }
  }
  public func items(_ n: Int) -> String { pick(L.plural(n, "item"), "\(n) 件") }
  public var partial: String { pick(", partial", "・一部のみ") }
  public func usedElsewhere(_ list: String) -> String {
    pick(
      "Used by your code, with no key found on this computer or in your build secrets: \(list). If one needs a key, it lives somewhere that wasn't read, such as a hosting dashboard.",
      "あなたのコードが使っているのに、このパソコンにもビルドのシークレットにもキーが見つからないもの：\(list)。キーが必要な場合、ホスティングのダッシュボードなど、読み取っていない場所にあります。")
  }
  public func notOnMap(_ list: String) -> String {
    pick(
      "Not on your map. If you sign in to other sites with any of these, check them too: \(list).",
      "マップにないもの。これらでほかのサイトにサインインしている場合は、あわせて確認してください：\(list)。")
  }
  public func droppedList(_ list: String) -> String {
    pick(
      "Seen in browser history but no longer connected, so left out: \(list).",
      "ブラウザ履歴にはあるものの、現在は連携していないため除外：\(list)。")
  }
}

public struct CoverageLine: Sendable, Equatable, Identifiable {
  public let id: Int
  public var title: String
  public var detail: String
  public var notes: [String]
  public var complete: Bool
}

extension Report {
  public var unreadPages: [Gap] { map.gaps.filter(\.seen) }
  public var unreadPagesShown: Int {
    let signIns = unreadPages.filter(\.signIn).count
    return signIns == 0 ? 6 : signIns
  }
  public var notOnMapNames: [String] { map.gaps.filter { !$0.seen }.map(\.name) }

  public func coverageLines(_ l: L) -> [CoverageLine] {
    map.coverage.enumerated().map { index, row in
      let page = row.page.flatMap { $0 == "main" ? nil : ", \($0)" } ?? ""
      let title = l(row.source) + (row.account.map { " (\($0))" } ?? "") + page
      let detail = [clock.day(row.at, l), l.method(row.method), l.items(row.items)].joined(separator: l.dot) + (row.complete ? "" : l.partial)
      return CoverageLine(id: index, title: title, detail: detail, notes: l(row.notes), complete: row.complete)
    }
  }

  public func elsewhereText(_ l: L) -> String? {
    guard !map.elsewhere.isEmpty else { return nil }
    return l.usedElsewhere(map.elsewhere.map { "\($0.name) (\($0.by.joined(separator: ", ")))" }.joined(separator: l.comma))
  }

  /// "Gone since …: a; b; c 3 more". At most fourteen are listed.
  public func goneText(_ l: L) -> String? {
    let gone = l(map.changes.removed)
    guard !gone.isEmpty else { return nil }
    let more = map.changes.removed.en.count > 14 ? " " + l.nMore(map.changes.removed.en.count - 14) : ""
    return l.changesGone(clock.day(map.changes.since, l)) + l.pick(": ", "：") + gone.prefix(14).joined(separator: l.pick("; ", "、")) + more
  }
}
