import Foundation

public enum ReportTab: String, CaseIterable, Sendable, Identifiable {
  case overview, todo, services, whatIf, changes, coverage

  public var id: String { rawValue }

  public func title(_ l: L) -> String {
    switch self {
    case .overview: l.pick("Overview", "概要")
    case .todo: l.pick("To do", "やること")
    case .services: l.pick("Services", "サービス")
    case .whatIf: l.pick("What if", "もし侵害されたら")
    case .changes: l.pick("Changes", "変更")
    case .coverage: l.pick("Coverage", "確認範囲")
    }
  }
}

extension L {
  public func verdict(_ verdict: Verdict) -> String {
    switch verdict {
    case .stop: pick("Stop using", "利用をやめる")
    case .check: pick("Check", "要確認")
    case .keep: pick("Keep", "そのまま")
    case .unknown: pick("No record of use", "使用記録なし")
    }
  }

  public var verdictShortUnknown: String { pick("No record", "記録なし") }

  public func when(_ severity: Severity) -> String {
    switch severity {
    case .high: pick("Do today", "今日中に")
    case .medium: pick("This week", "今週中に")
    case .low: pick("When you can", "時間のあるときに")
    }
  }

  public var remove: String { pick("Remove", "解除") }
  public var view: String { pick("View", "表示") }
  public var done: String { pick("Done", "完了") }
  public var copied: String { pick("Copied", "コピーしました") }
  public var close: String { pick("Close", "閉じる") }
  public func viewAll(_ n: Int) -> String { pick("View all \(n)", "すべて表示（\(n)）") }
  public func showAll(_ n: Int) -> String { pick("Show all \(n)", "すべて表示（\(n)）") }
  public func fixedOn(_ day: String) -> String {
    pick("Marked done on \(day). The next check confirms it.", "\(day) に完了として記録。次回の確認で確定します。")
  }

  public var openPage: String { pick("Open the page", "ページを開く") }
  public var lastUsed: String { pick("Last used", "最終使用") }
  public var closeAccount: String { pick("Close account", "アカウントを閉じる") }
  public func whatIfQuestion(_ name: String) -> String { pick("What if \(name) is breached?", "\(name) が侵害されたら？") }
  public var seeFix: String { pick("See the fix", "対応を見る") }
  public var removeAccess: String { pick("Remove access", "アクセスを解除") }
  public var fixIt: String { pick("Fix it", "対応する") }

  public var askTitle: String { pick("Did you do this?", "これはあなたの操作ですか？") }
  public var askNote: String {
    pick(
      "Recent changes to your accounts. If one wasn't you, open What if, pick that service and follow its steps.",
      "アカウントの最近の変更です。心当たりがない場合は「もし侵害されたら」でそのサービスを選び、手順に従ってください。")
  }
  public var isNew: String { pick("New", "新規") }

  public var comma: String { pick(", ", "、") }
  public var dot: String { pick(", ", "・") }
}

public struct LogLine: Sendable, Equatable, Identifiable {
  public let id: Int
  public var time: String
  public var isNew: Bool
  public var title: String
  public var detail: String

  public init(id: Int, time: String, isNew: Bool, title: String, detail: String) {
    self.id = id
    self.time = time
    self.isNew = isNew
    self.title = title
    self.detail = detail
  }
}

extension Report {
  private func line(_ id: Int, _ event: ActivityEvent, isCheck: Check?, _ l: L) -> LogLine {
    let source = l(event.source) + (event.account.map { " (\($0))" } ?? "")
    let detail = [event.place, l(event.detail), source].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    return LogLine(
      id: id, time: isCheck?.kind == .new ? "" : clock.short(event.when, l),
      isNew: (isCheck?.isNew ?? false) && !map.changes.first, title: l(event.what), detail: detail)
  }

  public func askLines(_ l: L) -> [LogLine] {
    map.checks.enumerated().map { line($0.offset, $0.element.event, isCheck: $0.element, l) }
  }

  /// Activity that "Did you do this?" does not already ask about.
  public func otherActivity(_ l: L) -> [LogLine] {
    let asked = Set(map.checks.map { "\($0.event.what.en)|\($0.event.when ?? "")" })
    return map.activity
      .filter { !asked.contains("\($0.what.en)|\($0.when ?? "")") }
      .enumerated().map { line($0.offset, $0.element, isCheck: nil, l) }
  }
}
