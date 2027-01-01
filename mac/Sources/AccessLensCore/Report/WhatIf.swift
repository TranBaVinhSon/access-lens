import Foundation

public struct WhatIf: Sendable {
  public let node: Node
  public let ranking: Ranking
  /// The services it reaches, in the map's order.
  public let hits: [Reach]
  public let getsIn: [Reach]
  public let atRisk: [Reach]
  private let byService: [NodeID: Reach]

  init(node: Node, ranking: Ranking, hits: [Reach]) {
    self.node = node
    self.ranking = ranking
    self.hits = hits
    getsIn = hits.filter { $0.state == .getsIn }
    atRisk = hits.filter { $0.state == .atRisk }
    byService = Dictionary(hits.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
  }

  public func reach(_ service: NodeID) -> Reach? { byService[service] }
}

public struct WhatIfChoice: Identifiable, Sendable {
  public let id: NodeID
  public let name: String
}

public struct WhatIfChoices: Identifiable, Sendable {
  public enum Kind: String, CaseIterable, Sendable { case services, keys, software }
  public let kind: Kind
  public let choices: [WhatIfChoice]
  public var id: Kind { kind }

  public func title(_ l: L) -> String {
    switch kind {
    case .services: l.whatIf.servicesGroup
    case .keys: l.whatIf.keysGroup
    case .software: l.whatIf.softwareGroup
    }
  }
}

/// One row of the wall: the services of one kind, most important first.
public struct WhatIfRow: Identifiable, Sendable {
  public let group: ServiceGroup
  public let services: [Node]
  public var id: ServiceGroup { group }
}

public struct AnswerPart: Sendable, Equatable {
  public let text: String
  public let state: ReachState?
}

public enum WhatIfReason: Sendable, Equatable {
  case signIn(String), storedKey(String), through(String)
  case thisKey, key, reset, savedPassword, session, aiTool, direct
}

public struct ChainStep: Identifiable, Sendable, Equatable {
  public let id: Int
  public let how: String
  public let name: String
  /// Where the key is stored, when this step passes through one.
  public let file: String?
}

extension Report {
  private static let shortlistLength = 6

  /// The accounts and the computer whose hack does the most harm.
  public var whatIfShortlist: [Ranking] {
    let worth = map.ranking.filter { ranking in
      guard let node = nodes[ranking.id], node.type.isReal || node.type == .device else { return false }
      return !hits(ranking).isEmpty
    }
    return Array(worth.prefix(Report.shortlistLength))
  }

  /// Everything else that has an answer, by kind and then by name.
  public func whatIfOthers(_ l: L) -> [WhatIfChoices] {
    let shortlist = Set(whatIfShortlist.map(\.id))
    let rest = map.ranking.compactMap { shortlist.contains($0.id) ? nil : nodes[$0.id] }
    return WhatIfChoices.Kind.allCases.compactMap { kind in
      let choices = sorted(rest.filter { Report.choiceKind($0.type) == kind }, l).map { node in
        WhatIfChoice(id: node.id, name: choiceName(node, l))
      }
      return choices.isEmpty ? nil : WhatIfChoices(kind: kind, choices: choices)
    }
  }

  private static func choiceKind(_ type: NodeType) -> WhatIfChoices.Kind? {
    switch type {
    case .account, .service, .device: .services
    case .key: .keys
    case .package: .software
    case .inbox, .other: nil
    }
  }

  private func choiceName(_ node: Node, _ l: L) -> String {
    let file = node.type == .key ? keyFile(node, l) : ""
    return name(node, l) + (file.isEmpty ? "" : ", \(file)")
  }

  private func sorted(_ nodes: [Node], _ l: L) -> [Node] {
    nodes.sorted { name($0, l).compare(name($1, l), locale: l.lang.locale) == .orderedAscending }
  }

  /// The answer for this target, or for the most harmful one when the target has no answer.
  public func whatIf(_ target: NodeID?) -> WhatIf? {
    let ranking = target.flatMap { rankings[$0] } ?? whatIfShortlist.first ?? map.ranking.first
    guard let ranking, let node = nodes[ranking.id] else { return nil }
    return WhatIf(node: node, ranking: ranking, hits: hits(ranking))
  }

  private func called(_ node: Node, _ l: L) -> String {
    if let count = node.count, count > 0 { return l.whatIf.calledOneOf(count, l(node.kindName) ?? "") }
    switch node.type {
    case .device: return l.whatIf.calledDevice
    case .account: return l.whatIf.calledAccount(name(node, l))
    default: return name(node, l)
    }
  }

  public func whatIfLead(_ answer: WhatIf, _ l: L) -> String {
    let node = answer.node
    let extra = node.isCIAction ? l.whatIf.runsInBuilds : node.type == .package && !node.isBrowserAddOn ? l.whatIf.runsHere : ""
    return l.whatIf.lead(called(node, l), l.whatIf.verb(node.type), extra)
  }

  public func whatIfStepsTitle(_ answer: WhatIf, _ l: L) -> String {
    l.whatIf.stepsTitle(called(answer.node, l), l.whatIf.verb(answer.node.type))
  }

  public func whatIfAnswer(_ answer: WhatIf, _ l: L) -> [AnswerPart] {
    let words = l.whatIf
    func list(_ hits: [Reach]) -> String {
      hits.count <= 3 ? l.and(hits.map { name($0.id, l) }) : words.services(hits.count)
    }
    if answer.hits.isEmpty {
      return [AnswerPart(text: answer.ranking.unread ? words.unknownYet : words.nothingFalls, state: nil)]
    }
    var parts: [AnswerPart] = []
    if !answer.getsIn.isEmpty {
      parts.append(AnswerPart(text: words.getInto, state: nil))
      parts.append(AnswerPart(text: list(answer.getsIn), state: .getsIn))
      parts.append(AnswerPart(text: words.afterGetInto, state: nil))
    }
    if !answer.atRisk.isEmpty {
      let count = answer.atRisk.count
      parts.append(AnswerPart(text: !answer.getsIn.isEmpty && count > 3 ? words.more(count) : list(answer.atRisk), state: .atRisk))
      parts.append(AnswerPart(text: words.atRiskEnding(count), state: nil))
    }
    return parts
  }

  public func whatIfNote(_ answer: WhatIf, _ l: L) -> String? {
    let node = answer.node
    if node.locked { return l.whatIf.locked(l.whatIf.storage(node.storage)) }
    if !answer.atRisk.isEmpty { return l.whatIf.riskMeans }
    guard answer.hits.isEmpty else { return nil }
    if answer.ranking.unread { return l.whatIf.unreadNote }
    return node.data.en.isEmpty ? nil : l.whatIf.wouldHave(l(node.data))
  }

  public func whatIfWall(_ l: L) -> [WhatIfRow] {
    ServiceGroup.allCases.compactMap { group in
      let mine = sorted(services.filter { $0.group == group && !$0.minor }, l).sorted { $0.crit > $1.crit }
      return mine.isEmpty ? nil : WhatIfRow(group: group, services: mine)
    }
  }

  public var minorServices: [Node] { services.filter(\.minor) }

  public func whatIfMinor(_ answer: WhatIf) -> (getsIn: Int, atRisk: Int) {
    let reached = minorServices.compactMap { answer.reach($0.id) }
    let getsIn = reached.filter { $0.state == .getsIn }.count
    return (getsIn, reached.count - getsIn)
  }

  public func whatIfUnaffected(_ answer: WhatIf) -> Int {
    services.filter { $0.id != answer.node.id && answer.reach($0.id) == nil }.count
  }

  public func whatIfTip(_ node: Node, _ l: L) -> String {
    if node.guess { return "\(name(node, l)) (\(l.whatIf.guessed))" }
    return name(node, l) + (node.data.en.isEmpty ? "" : ": \(l(node.data))")
  }

  private func edges(on path: [Int]) -> [Edge] {
    path.compactMap { map.edges.indices.contains($0) ? map.edges[$0] : nil }
  }

  public func whatIfReason(_ reach: Reach, in answer: WhatIf, _ l: L) -> WhatIfReason {
    guard let edge = edges(on: reach.path).last else { return .direct }
    let isDirect = edge.from == answer.node.id
    switch edge.kind {
    case .login: return .signIn(name(edge.from, l))
    case .ci: return .storedKey(name(edge.from, l))
    case .key: return isDirect ? .thisKey : .key
    case .reset: return .reset
    case .saved: return .savedPassword
    case .session: return .session
    case .mcp: return .aiTool
    default: return isDirect ? .direct : .through(name(edge.from, l))
    }
  }

  public func whatIfChain(_ reach: Reach, _ l: L) -> [ChainStep] {
    edges(on: reach.path).enumerated().map { index, edge in
      let node = nodes[edge.to]
      let file = node.flatMap { $0.type == .key ? keyFile($0, l) : nil } ?? ""
      return ChainStep(id: index, how: link(edge, l), name: name(edge.to, l), file: file.isEmpty ? nil : file)
    }
  }

  private static let actionWords: Set<String> = [
    "read", "change", "control", "manage", "send", "post", "create", "delete", "use", "push", "publish", "search", "view", "see", "edit", "write", "name",
  ]

  private func link(_ edge: Edge, _ l: L) -> String {
    let means = l(edge.means).first.flatMap { first -> String? in
      if l.lang == .ja { return first }
      let word = first.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
      return Report.actionWords.contains(word.lowercased()) ? first.lowercasedFirst : nil
    }
    if edge.kind == .grant, let scope = edge.scope { return l.whatIf.linkCan(means, in: scope) }
    return l.whatIf.link(edge.kind) ?? means.map { l.whatIf.linkCan($0) } ?? l.whatIf.linkHas
  }

  public func whatIfFirstLook(_ answer: WhatIf) -> Reach? {
    let shown = answer.hits.filter { hit in nodes[hit.id].map { !$0.minor && $0.group != nil } ?? false }
    func weight(_ reach: Reach) -> Double { Double(min(3, reach.path.count) * 2) + (nodes[reach.id]?.crit ?? 0) }
    return shown.max { weight($0) < weight($1) }
  }
}
