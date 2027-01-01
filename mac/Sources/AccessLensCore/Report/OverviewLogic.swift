import Foundation

public enum OverviewStatus: Sendable, Equatable {
  case dueToday(Int)
  case open(Int)
  case clear
}

public struct OverviewShare: Identifiable, Sendable, Equatable {
  public let verdict: Verdict
  public let count: Int
  public let total: Int

  public var id: Verdict { verdict }
  public var fraction: Double { Double(count) / Double(total) }
  public var percent: Int { Int((100 * fraction).rounded()) }
}

public struct OverviewTile: Identifiable, Sendable, Equatable {
  public enum Kind: String, Sendable { case fixes, apps, keys, changes }

  public let kind: Kind
  public let count: Int
  public let label: String
  public var note: String?
  public var urgent = false

  public var id: Kind { kind }
}

public enum OverviewSide: String, Sendable { case inbound, outbound }

public struct OverviewLine: Identifiable, Sendable {
  public struct ID: Hashable, Sendable {
    public let side: OverviewSide
    public let key: String
  }

  public let side: OverviewSide
  public let connection: Connection

  public var id: ID { ID(side: side, key: connection.key) }
}

public struct OverviewMap: Sendable {
  public static let perPage = 5

  public let focus: Node
  public let inboundCount: Int
  public let outboundCount: Int
  public let page: Int
  public let pages: Int
  /// The lines of this page, most pressing first.
  public let inbound: [OverviewLine]
  public let outbound: [OverviewLine]

  public var lines: [OverviewLine] { inbound + outbound }
  public func line(_ id: OverviewLine.ID?) -> OverviewLine? { lines.first { $0.id == id } }
}

public struct OverviewFact: Sendable, Equatable {
  public let label: String
  public let value: String
}

extension Report {
  public var overviewStatus: OverviewStatus {
    let open = openFindings
    let today = open.filter { $0.severity == .high }.count
    return today > 0 ? .dueToday(today) : open.isEmpty ? .clear : .open(open.count)
  }

  public var overviewTotal: Int { map.stats.services > 0 ? map.stats.services : services.count }

  /// "You used 19 of them in the last three months. 10 have not been used for over two years."
  public func overviewUse(_ l: L) -> String {
    let counts = Dictionary(map.stats.buckets.map { ($0.key, $0.count) }, uniquingKeysWith: { _, last in last })
    let recent = counts["month", default: 0] + counts["quarter", default: 0], old = counts["old", default: 0]
    return (recent > 0 ? l.overview.used(recent) : "") + (old > 0 ? l.overview.old(old) : "")
  }

  public var overviewShares: [OverviewShare] {
    let counts = Verdict.allCases.map { ($0, map.stats.verdicts[$0] ?? 0) }.filter { $0.1 > 0 }
    let total = counts.reduce(0) { $0 + $1.1 }
    return counts.map { OverviewShare(verdict: $0.0, count: $0.1, total: total) }
  }

  public func overviewTiles(_ l: L) -> [OverviewTile] {
    let words = l.overview, stats = map.stats, open = openFindings
    let today = open.filter { $0.severity == .high }.count
    return [
      OverviewTile(
        kind: .fixes, count: open.count, label: words.fixes(open.count), note: today > 0 ? words.fixesToday(today) : nil, urgent: today > 0),
      OverviewTile(kind: .apps, count: stats.apps, label: words.apps(stats.apps)),
      OverviewTile(
        kind: .keys, count: stats.keys, label: words.keys(stats.keys), note: stats.places > stats.keys ? words.places(stats.places) : nil),
      OverviewTile(kind: .changes, count: newChecks, label: words.changes(newChecks, first: map.changes.first)),
    ]
  }

  public var overviewFixes: [Finding] {
    let open = openFindings
    return Array((open.isEmpty ? map.findings : open).prefix(3))
  }

  /// Names the sign-in accounts in use whose connections have not been read.
  public func overviewGap(_ l: L) -> String? {
    let names = map.gaps.filter { $0.signIn && $0.seen }.map(\.name)
    guard !names.isEmpty else { return nil }
    return l.overview.notChecked(l.and(names.count > 4 ? names.prefix(3) + [l.nMore(names.count - 3)] : names))
  }

  public func overviewReaches(_ id: NodeID) -> Bool { rankings[id].map { !hits($0).isEmpty } ?? false }
}

extension Report {
  /// What can stand in the middle of the map: sign-in accounts first, then the best connected. The first is the default.
  public var overviewFocusChoices: [Node] {
    services
      .map { node in
        let c = connections(of: node.id)
        return (node: node, count: c.inbound.count + c.outbound.count)
      }
      .filter { $0.count > 0 }
      .stablySorted { a, b in
        let accountA = a.node.type == .account, accountB = b.node.type == .account
        if accountA != accountB { return accountA }
        if a.count != b.count { return a.count > b.count }
        return a.node.crit > b.node.crit
      }
      .map(\.node)
  }

  /// Connections a fix is about come first, then the strongest, then the services that matter most.
  public func overviewOrder(_ connections: [Connection], _ l: L) -> [Connection] {
    connections
      .map { (connection: $0, hasFix: finding(for: $0) != nil, name: name($0.other, l)) }
      .stablySorted { a, b in
        if a.hasFix != b.hasFix { return a.hasFix }
        if a.connection.level != b.connection.level { return a.connection.level > b.connection.level }
        if a.connection.other.crit != b.connection.other.crit { return a.connection.other.crit > b.connection.other.crit }
        return a.name.compare(b.name, locale: l.lang.locale) == .orderedAscending
      }
      .map(\.connection)
  }

  /// The map around `focus`, or around the default account when that one is gone or has no connections.
  public func overviewMap(focus id: NodeID?, page: Int, _ l: L) -> OverviewMap? {
    let choices = overviewFocusChoices
    guard let focus = choices.first(where: { $0.id == id }) ?? choices.first else { return nil }
    let all = connections(of: focus.id), size = OverviewMap.perPage
    let pages = max(1, (max(all.inbound.count, all.outbound.count) + size - 1) / size)
    let page = min(max(page, 0), pages - 1)
    func lines(_ connections: [Connection], _ side: OverviewSide) -> [OverviewLine] {
      overviewOrder(connections, l).dropFirst(page * size).prefix(size).map { OverviewLine(side: side, connection: $0) }
    }
    return OverviewMap(
      focus: focus, inboundCount: all.inbound.count, outboundCount: all.outbound.count, page: page, pages: pages,
      inbound: lines(all.inbound, .inbound), outbound: lines(all.outbound, .outbound))
  }
}

extension Connection {
  public var overviewLastUsed: String? { edges.compactMap(\.lastUsed).max() }

  public var overviewAdded: String? {
    edges.compactMap(\.grantedAt).min().map { $0.count < 8 ? "\($0)-01" : $0 }
  }
}

extension Report {
  public func overviewFacts(_ map: OverviewMap, _ l: L) -> [OverviewFact] {
    let name = name(map.focus, l)
    return [
      OverviewFact(label: l.lastUsed, value: clock.relative(map.focus.last, l)),
      OverviewFact(label: l.overview.getsInto(name), value: String(map.inboundCount)),
      OverviewFact(label: l.overview.opens(name), value: String(map.outboundCount)),
    ]
  }

  public func overviewFacts(_ connection: Connection, _ l: L) -> [OverviewFact] {
    let words = l.overview
    var facts: [OverviewFact] = []
    if connection.kind == .access {
      facts.append(OverviewFact(label: words.scope, value: connection.scope ?? words.wholeAccount))
    }
    facts.append(OverviewFact(label: l.lastUsed, value: clock.relative(connection.overviewLastUsed, l)))
    if let added = connection.overviewAdded { facts.append(OverviewFact(label: words.added, value: clock.day(added, l))) }
    if connection.kind != .key {
      let sure = connection.edges.contains { $0.confidence == .confirmed }
      facts.append(OverviewFact(label: words.proof, value: words.proof(sure ? .confirmed : .likely)))
    }
    return facts
  }

  public func overviewTags(_ connection: Connection, _ l: L) -> [String] {
    switch connection.kind {
    case .access:
      return means(connection, l).map(\.capitalizedFirst)
    case .stored:
      var seen: Set<String> = []
      return Array(connection.edges.flatMap { l($0.labels) }.filter { seen.insert($0).inserted }.prefix(8))
    case .signIn, .key:
      return []
    }
  }
}

extension Array {
  fileprivate func stablySorted(_ before: (Element, Element) -> Bool) -> [Element] {
    enumerated()
      .sorted { a, b in before(a.element, b.element) || (!before(b.element, a.element) && a.offset < b.offset) }
      .map(\.element)
  }
}
