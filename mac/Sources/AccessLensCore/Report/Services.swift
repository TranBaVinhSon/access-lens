import Foundation

public enum UseBucket: String, CaseIterable, Sendable, Identifiable {
  case month, quarter, year, two, old, none
  public var id: String { rawValue }
}

public struct UseCount: Sendable, Equatable, Identifiable {
  public let bucket: UseBucket
  public let count: Int
  /// The length of its bar, where the largest group is 1.
  public let share: Double
  public var id: String { bucket.rawValue }
}

public enum ServiceOrder: String, CaseIterable, Sendable, Identifiable {
  case recommended = "rec", longestUnused = "old", mostRecent = "new", name = "az"
  public var id: String { rawValue }
}

public struct ServiceQuery: Sendable, Equatable {
  public var verdict: Verdict?
  public var bucket: UseBucket?
  public var text: String
  public var order: ServiceOrder

  public init(verdict: Verdict? = nil, bucket: UseBucket? = nil, text: String = "", order: ServiceOrder = .recommended) {
    self.verdict = verdict
    self.bucket = bucket
    self.text = text
    self.order = order
  }
}

public enum ServiceAction: Sendable, Equatable {
  case removeAccess(EdgeID)
  case removeSignIn(EdgeID)
  case closeAccount
  case seeFix(FindingID)
  case openPage(URL, label: String)
}

public struct ServiceFact: Sendable, Equatable {
  public var title: String
  public var detail: String
}

public struct ConnectionLine: Identifiable, Sendable {
  public let id: Int
  public let edge: Edge
  public let from: Node
  public let fromName: String
  public let toName: String
  public let access: String
  /// Nil for a sign-in, which is not colored by how much it allows.
  public let tone: AccessTone?
  public let what: String
  public let lastUsed: String
}

public struct SecondStep: Sendable, Equatable {
  public enum State: Sendable { case on, off, unclear }
  public var state: State
  public var title: String
  public var detail: String
}

extension SignInRow: Identifiable {}

struct NameOrder {
  private let locale: Locale
  init(_ l: L) { locale = l.lang.locale }

  func compare(_ a: String, _ b: String) -> ComparisonResult { a.compare(b, locale: locale) }
}

extension Report {
  public func serviceCount(_ verdict: Verdict?) -> Int {
    verdict == nil ? services.count : services.filter { ($0.verdict ?? .unknown) == verdict }.count
  }

  public var serviceVerdicts: [Verdict] { Verdict.allCases.filter { serviceCount($0) > 0 } }

  public var useCounts: [UseCount] {
    let largest = max(1, map.stats.buckets.map(\.count).max() ?? 1)
    return map.stats.buckets.compactMap { entry in
      UseBucket(rawValue: entry.key).map { UseCount(bucket: $0, count: entry.count, share: Double(entry.count) / Double(largest)) }
    }
  }

  public func services(matching query: ServiceQuery, _ l: L) -> [Node] {
    let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let names = NameOrder(l)
    return services
      .filter { query.verdict == nil || ($0.verdict ?? .unknown) == query.verdict }
      .filter { query.bucket == nil || $0.bucket == query.bucket?.rawValue }
      .map { (node: $0, name: name($0, l)) }
      .filter { text.isEmpty || $0.name.lowercased().contains(text) || ($0.node.domain ?? "").contains(text) }
      .sorted { a, b in
        Report.precedes(a.node, b.node, query.order) ?? (names.compare(a.name, b.name) == .orderedAscending)
      }
      .map(\.node)
  }

  private static func precedes(_ a: Node, _ b: Node, _ order: ServiceOrder) -> Bool? {
    func urgency(_ node: Node) -> Int { Verdict.allCases.firstIndex(of: node.verdict ?? .unknown) ?? 0 }
    func longestUnused() -> Bool? {
      let first = a.last ?? "9", second = b.last ?? "9"
      return first == second ? nil : first < second
    }
    switch order {
    case .recommended:
      if urgency(a) != urgency(b) { return urgency(a) < urgency(b) }
      if a.crit != b.crit { return a.crit > b.crit }
      return longestUnused()
    case .longestUnused:
      return longestUnused()
    case .mostRecent:
      let first = a.last ?? "", second = b.last ?? ""
      return first == second ? nil : first > second
    case .name:
      return nil
    }
  }

  /// Where the last use sits between three years ago (0) and today (1).
  public func recency(of service: Node) -> Double? {
    clock.daysAgo(service.last).map { 1 - Double(min($0, 1095)) / 1095 }
  }

  public func lastUse(of service: Node, _ l: L) -> ServiceFact {
    guard service.last != nil else { return ServiceFact(title: l.noRecord, detail: l(service.trace) ?? "") }
    return ServiceFact(title: clock.relative(service.last, l), detail: l(service.lastHow) ?? "")
  }

  public func serviceSummary(_ service: Node, _ l: L) -> String {
    let facts = l(service.facts).joined(separator: " · ")
    return facts.isEmpty && service.guess ? l.services.guessed : facts
  }

  public func opensOthers(_ id: NodeID) -> Bool { rankings[id].map { !hits($0).isEmpty } ?? false }

  public func serviceAction(_ service: Node, _ l: L) -> ServiceAction? {
    if service.verdict == .stop {
      let links = connections(of: service.id)
      let unwanted = (links.outbound + links.inbound).first { $0.kind == .access && $0.removal != nil && finding(for: $0) != nil }
      if let edge = unwanted?.removal?.edge { return .removeAccess(edge.id) }
      if service.password == nil, let edge = links.inbound.first(where: { $0.kind == .signIn && $0.removal != nil })?.removal?.edge {
        return .removeSignIn(edge.id)
      }
      if service.type == .service { return .closeAccount }
    }
    if let fix = finding(service.fix) { return .seeFix(fix.id) }
    if let action = service.act, let url = action.url { return .openPage(url, label: l(action.label)) }
    return nil
  }

  /// The strongest access first, then by name.
  public func ordered(_ connections: [Connection], _ l: L) -> [Connection] {
    let names = NameOrder(l)
    return connections.sorted { a, b in
      a.level == b.level ? names.compare(name(a.other, l), name(b.other, l)) == .orderedAscending : a.level > b.level
    }
  }

  public func canClose(_ service: Node) -> Bool {
    service.type == .service && (service.close != nil || service.verdict == .stop)
  }

  public func signInRow(_ id: NodeID) -> SignInRow? { map.signIn.first { $0.id == id } }

  /// Every connection between two services and every key that opens one. Those that can be removed come first.
  public func connectionLines(_ l: L) -> [ConnectionLine] {
    let names = NameOrder(l)
    return map.edges.enumerated()
      .compactMap { index, edge -> (line: ConnectionLine, to: String)? in
        guard [.login, .grant, .mail, .ci, .key].contains(edge.kind), edge.level != .identity,
          let from = nodes[edge.from] ?? nodes[edge.from.owner], let to = nodes[edge.to.owner]
        else { return nil }
        let toName = name(to, l)
        let line = ConnectionLine(
          id: index, edge: edge, from: from, fromName: name(from, l),
          toName: toName + (edge.scope.map { " (\($0))" } ?? ""),
          access: edge.kind == .login ? l.signsYouIn : edge.unknown ? l.notChecked : l.level(edge.level),
          tone: edge.kind == .login ? nil : edge.level.tone,
          what: allowance(of: edge, from: from, l),
          lastUsed: edge.lastUsed == nil ? "" : clock.relative(edge.lastUsed, l))
        return (line, toName)
      }
      .sorted { a, b in
        let first = a.line.edge.removal != nil, second = b.line.edge.removal != nil
        if first != second { return first }
        let target = names.compare(a.to, b.to)
        return (target == .orderedSame ? names.compare(a.line.fromName, b.line.fromName) : target) == .orderedAscending
      }
      .map(\.line)
  }

  private func allowance(of edge: Edge, from: Node, _ l: L) -> String {
    if edge.kind == .mail { return l.readMail.capitalizedFirst }
    let means = l(edge.means).map(\.capitalizedFirst).joined(separator: l.pick("; ", "、"))
    if !means.isEmpty { return means }
    let labels = l(edge.labels).joined(separator: ", ")
    return labels.isEmpty && from.type == .key ? keyFile(from, l) : labels
  }

  public func signInName(_ row: SignInRow) -> String { row.name + (row.note.map { " (\($0))" } ?? "") }

  /// "Password (saved in browser), Google sign-in".
  public func signInMethods(_ row: SignInRow, _ l: L) -> String {
    let words = l.services
    let password = row.password.map { words.password + ($0 == .vault ? words.inVault : words.inBrowser) }
    return [password, row.also.map(words.through)].compactMap { $0 }.joined(separator: l.comma)
  }

  public func secondStep(_ row: SignInRow, _ l: L) -> SecondStep {
    let words = l.services
    switch row.second {
    case "off":
      return SecondStep(state: .off, title: words.off, detail: "")
    case "unknown":
      return SecondStep(state: .unclear, title: words.notSeen, detail: l(row.hint) ?? "")
    case "covered":
      return SecondStep(state: .unclear, title: words.sameAs(row.also ?? ""), detail: "")
    default:
      return SecondStep(
        state: .on, title: words.stepKind(row.second), detail: row.sure ? "" : words.seenInHistory(clock.day(row.seen, l)))
    }
  }

  /// What the public directory says the site offers. Empty when it was not looked up or is not listed.
  public func secondStepsOffered(_ row: SignInRow, _ l: L) -> String {
    let words = l.services
    if let use = row.passkey {
      return words.stepKind("passkey") + l.pick(", \(words.passkeyUse(use))", "（\(words.passkeyUse(use))）")
    }
    guard let offers = row.offers else { return "" }
    return offers.isEmpty ? words.offersNothing : offers.map(words.offer).joined(separator: l.comma)
  }
}
