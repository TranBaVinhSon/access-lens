import Foundation

public struct L: Sendable, Equatable {
  public let lang: Lang

  public init(_ lang: Lang) { self.lang = lang }

  public func pick(_ en: @autoclosure () -> String, _ ja: @autoclosure () -> String) -> String {
    lang == .ja ? ja() : en()
  }

  public func callAsFunction(_ text: LocText) -> String { text(lang) }
  public func callAsFunction(_ text: LocText?) -> String? { text.map { $0(lang) } }
  public func callAsFunction(_ list: LocList) -> [String] { list(lang) }

  public func and(_ items: [String]) -> String {
    if lang == .ja { return items.joined(separator: "、") }
    guard items.count > 1 else { return items.joined() }
    return items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
  }

  /// "1 service", "3 services". English only: Japanese has no plural.
  public static func plural(_ n: Int, _ word: String) -> String {
    "\(n) \(word)\(n == 1 ? "" : "s")"
  }
}

extension String {
  public var capitalizedFirst: String { isEmpty ? self : prefix(1).uppercased() + dropFirst() }
  public var lowercasedFirst: String { isEmpty ? self : prefix(1).lowercased() + dropFirst() }
}

extension L {
  public func level(_ level: AccessLevel) -> String {
    switch level {
    case .full, .admin: pick("Full access", "フルアクセス")
    case .write: pick("Can change", "変更できる")
    case .read: pick("Can read", "読み取りのみ")
    case .identity: pick("Name only", "名前のみ")
    }
  }

  public var notChecked: String { pick("Not checked", "未確認") }
  public var signsYouIn: String { pick("Signs you in", "サインインに使用") }
  public var keyHere: String { pick("Key on this computer", "このパソコン上のキー") }
  public var keyStored: String { pick("A key is stored there", "キーが保存されている") }
  public var readMail: String { pick("read your email", "メールの読み取り") }
  public var noRecord: String { pick("No record", "記録なし") }
  public func alsoIn(_ place: String, _ more: Int) -> String { pick("\(place) and \(more) more", "\(place) ほか \(more) か所") }
  public func nMore(_ n: Int) -> String { pick("\(n) more", "ほか \(n) 件") }
}
