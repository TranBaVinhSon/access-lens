import Foundation

public enum ConnectionKind: String, Sendable {
  case access, signIn = "signin", key, stored
}

/// Every edge between the same two services, of the same kind and scope, shown as one line.
public struct Connection: Identifiable, Sendable {
  public let key: String
  public let other: Node
  public let kind: ConnectionKind
  public internal(set) var level: AccessLevel
  public internal(set) var edges: [Edge]

  public var id: String { key }

  public var tone: AccessTone? { kind == .access ? level.tone : nil }

  public var scope: String? { edges.lazy.compactMap(\.scope).first }

  public var removal: (edge: Edge, at: Removal)? {
    let edge = edges.first { $0.removal != nil && $0.kind != .mail } ?? edges.first { $0.removal != nil }
    return edge.flatMap { e in e.removal.map { (e, $0) } }
  }
}

public struct Connections: Sendable {
  public var inbound: [Connection] = []
  public var outbound: [Connection] = []

  public var isEmpty: Bool { inbound.isEmpty && outbound.isEmpty }
}

public struct Report: Sendable {
  public let map: AccessMap
  public let clock: ReportClock
  public let nodes: [NodeID: Node]
  public let rankings: [NodeID: Ranking]
  /// Accounts and services, in map order.
  public let services: [Node]
  private let findingsByEdge: [EdgeID: Finding]
  private let edgesByID: [EdgeID: Edge]
  private let findingsByID: [FindingID: Finding]
  private let connections: [NodeID: Connections]
  private let sharedNames: Set<String>
  public var ticked: Set<FindingID> = []

  /// When a source was last read. Ticking a fix builds the map again and moves `generated`, so that is not the scan date.
  public var lastChecked: String {
    let read = map.coverage.compactMap { entry in entry.at.flatMap { at in MapDate(at).map { (at, $0) } } }
    return read.max { $0.1 < $1.1 }?.0 ?? map.generated
  }

  public init(_ map: AccessMap, zone: TimeZone = .current) {
    self.map = map
    clock = ReportClock(generated: map.generated, zone: zone)
    let nodes = Dictionary(map.nodes.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    self.nodes = nodes
    rankings = Dictionary(map.ranking.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    services = map.nodes.filter { $0.type.isReal }

    var byEdge: [EdgeID: Finding] = [:]
    for finding in map.findings {
      for edge in finding.edges where byEdge[edge] == nil { byEdge[edge] = finding }
    }
    findingsByEdge = byEdge
    edgesByID = Dictionary(map.edges.filter { !$0.id.raw.isEmpty }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    findingsByID = Dictionary(map.findings.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    var seen: Set<String> = [], shared: Set<String> = []
    for node in map.nodes where !seen.insert(node.name.en).inserted { shared.insert(node.name.en) }
    sharedNames = shared

    connections = Report.index(map.edges, nodes)
  }

  private static func index(_ edges: [Edge], _ nodes: [NodeID: Node]) -> [NodeID: Connections] {
    var out: [NodeID: Connections] = [:]
    var slots: [String: Int] = [:]

    func add(_ id: NodeID, inbound: Bool, _ other: Node, _ edge: Edge, _ kind: ConnectionKind) {
      let key = "\(other.id.raw)|\(kind.rawValue)|\(edge.kind == .mail ? "" : edge.limited ?? "")"
      let slot = "\(id.raw)|\(inbound)|\(key)"
      var entry = out[id] ?? Connections()
      var list = inbound ? entry.inbound : entry.outbound
      if let index = slots[slot] {
        list[index].edges.append(edge)
        list[index].level = max(list[index].level, edge.level)
      } else {
        slots[slot] = list.count
        list.append(Connection(key: key, other: other, kind: kind, level: edge.level, edges: [edge]))
      }
      if inbound { entry.inbound = list } else { entry.outbound = list }
      out[id] = entry
    }

    for edge in edges {
      let a = edge.from.owner, b = edge.to.owner
      guard a != b, let from = nodes[a], let to = nodes[b] else { continue }
      switch edge.kind {
      case .grant, .mail:
        if edge.kind == .grant && edge.level == .identity { continue }
        add(b, inbound: true, from, edge, .access)
        if from.type.isReal { add(a, inbound: false, to, edge, .access) }
      case .login:
        add(a, inbound: false, to, edge, .signIn)
        add(b, inbound: true, from, edge, .signIn)
      case .key where from.type == .key:
        add(b, inbound: true, from, edge, .key)
      case .ci:
        add(a, inbound: false, to, edge, .stored)
        add(b, inbound: true, from, edge, .stored)
      default:
        continue
      }
    }
    return out
  }

  public func node(_ id: NodeID) -> Node? { nodes[id] }
  public func finding(_ id: FindingID?) -> Finding? { id.flatMap { findingsByID[$0] } }
  public func edge(_ id: EdgeID) -> Edge? { edgesByID[id] }
  public func finding(covering edge: EdgeID) -> Finding? { findingsByEdge[edge] }
  public func connections(of id: NodeID) -> Connections { connections[id] ?? Connections() }

  public func hits(_ ranking: Ranking) -> [Reach] {
    ranking.reach.filter { nodes[$0.id]?.type.isReal == true }
  }

  /// Two services with one name are told apart by their note: "GitHub (work)".
  public func name(_ node: Node, _ l: L) -> String {
    guard node.type.isReal, let note = node.note?.en, sharedNames.contains(node.name.en) else { return l(node.name) }
    return "\(l(node.name)) (\(note))"
  }

  public func name(_ id: NodeID, _ l: L) -> String { nodes[id].map { name($0, l) } ?? id.raw }

  public func keyFile(_ node: Node, _ l: L) -> String {
    let place = l(node.note) ?? ""
    let more = node.places.count - 1
    return !place.isEmpty && more > 0 ? l.alsoIn(place, more) : place
  }

  public func isDone(_ finding: Finding) -> Bool { finding.fixedOn != nil || ticked.contains(finding.id) }
  public var openFindings: [Finding] { map.findings.filter { !isDone($0) } }
  public var newChecks: Int { map.checks.filter(\.isNew).count }

  public func finding(for connection: Connection) -> Finding? {
    connection.edges.lazy.compactMap { findingsByEdge[$0.id] }.first
  }

  public func means(_ connection: Connection, _ l: L) -> [String] {
    var seen: Set<String> = []
    return connection.edges
      .flatMap { $0.kind == .mail ? [l.readMail] : l($0.means) }
      .filter { seen.insert($0).inserted }
  }

  public func levelText(_ connection: Connection, _ l: L) -> String {
    if connection.kind == .signIn { return l.signsYouIn }
    return connection.edges.allSatisfy(\.unknown) ? l.notChecked : l.level(connection.level)
  }

  public func subtitle(_ connection: Connection, _ l: L) -> String {
    switch connection.kind {
    case .signIn:
      return l.signsYouIn
    case .key:
      let file = keyFile(connection.other, l)
      return file.isEmpty ? l.keyHere : file
    case .stored:
      return connection.edges.first.flatMap { l($0.labels).first } ?? l.keyStored
    case .access:
      let what = means(connection, l).first?.capitalizedFirst ?? levelText(connection, l)
      return (connection.scope.map { "\($0) · " } ?? "") + what
    }
  }
}

public enum Avatar: Sendable, Equatable {
  case symbol(NodeType)
  /// The site's own icon, saved in the map as a data address.
  case image(String)
  case letter(String, hue: Double)

  public static let hues: [Double] = [205, 165, 28, 280, 340, 95, 48, 235, 5, 130]

  public init(_ node: Node, icons: [String: String]) {
    switch node.type {
    case .device, .key, .package, .inbox:
      self = .symbol(node.type)
      return
    default:
      break
    }
    if let domain = node.domain, let source = icons[domain] {
      self = .image(source)
      return
    }
    var hash: UInt32 = 0
    for scalar in node.name.en.unicodeScalars {
      hash = UInt32(truncatingIfNeeded: UInt64(hash) * 31 + UInt64(scalar.value))
    }
    let first = node.name.en.unicodeScalars.first { CharacterSet.alphanumerics.contains($0) }
    let letter = first.map { String(Character($0)).uppercased() } ?? "?"
    self = .letter(letter, hue: Avatar.hues[Int(hash % UInt32(Avatar.hues.count))])
  }
}
