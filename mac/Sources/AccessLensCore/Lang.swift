import Foundation

public enum Lang: String, CaseIterable, Sendable {
  case en, ja

  public static func preferred(from languages: [String] = Locale.preferredLanguages) -> Lang {
    (languages.first ?? "").lowercased().hasPrefix("ja") ? .ja : .en
  }

  public var locale: Locale { Locale(identifier: self == .ja ? "ja_JP" : "en_US") }
  public var listSeparator: String { self == .ja ? "、" : ", " }
}

public struct Loc<Value: Sendable>: Sendable {
  public let en: Value
  public let ja: Value?

  public init(_ en: Value, ja: Value? = nil) {
    self.en = en
    self.ja = ja
  }

  public func callAsFunction(_ lang: Lang) -> Value {
    lang == .ja ? (ja ?? en) : en
  }
}

public typealias LocText = Loc<String>
public typealias LocList = Loc<[String]>

public struct ID<Tag>: Hashable, Sendable, CustomStringConvertible, ExpressibleByStringLiteral {
  public let raw: String
  public init(_ raw: String) { self.raw = raw }
  public init(stringLiteral value: String) { self.raw = value }
  public var description: String { raw }
}

public enum NodeTag {}
public enum EdgeTag {}
public enum FindingTag {}
public typealias NodeID = ID<NodeTag>
public typealias EdgeID = ID<EdgeTag>
public typealias FindingID = ID<FindingTag>

extension ID where Tag == NodeTag {
  /// An inbox is written as "google#inbox". Its owner is the account before the "#".
  public var owner: NodeID {
    guard let cut = raw.firstIndex(of: "#") else { return self }
    return NodeID(String(raw[..<cut]))
  }
}
