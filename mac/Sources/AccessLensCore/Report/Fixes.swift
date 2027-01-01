import Foundation

public enum FixFilter: Hashable, Sendable {
  case all
  case open(Severity)
  case done

  static let order: [FixFilter] = [.all, .open(.high), .open(.medium), .open(.low), .done]
}

public enum FixMainAction: Sendable, Equatable {
  case removeAccess
  case fixIt
  case closeAccount(NodeID)
  case showUnused
  case openPage(URL)
}

public struct FixEffect: Sendable {
  public let node: Node
  public let before: Int
  public let after: Int
}

extension FixAction.Kind {
  public var canBeUndone: Bool {
    switch self {
    case .chmod, .awsKeyOff: true
    case .githubDeployKey, .githubSSHKey: false
    }
  }
}

extension Report {
  /// The service a fix is about, when its title names it. A key stands for the service it opens.
  public func fixService(_ finding: Finding) -> Node? {
    guard let named = finding.node.flatMap(node) else { return nil }
    let about = named.type == .key && named.service != nil ? services.first { $0.service == named.service } : named
    guard let about, about.type.isReal, finding.title.en.lowercased().contains(about.name.en.lowercased()) else { return nil }
    return about
  }

  public func fixMainAction(_ finding: Finding) -> FixMainAction? {
    if finding.removal != nil { return .removeAccess }
    if finding.action != nil { return .fixIt }
    if finding.icon == "door", let first = finding.about.first {
      return finding.about.count == 1 && node(first) != nil ? .closeAccount(first) : .showUnused
    }
    return finding.url.map { .openPage($0) }
  }

  public func fixEffect(_ finding: Finding) -> FixEffect? {
    guard let before = finding.before, let after = finding.after, after < before, let node = finding.node.flatMap(node) else { return nil }
    return FixEffect(node: node, before: before, after: after)
  }

  public func fixes(_ filter: FixFilter) -> [Finding] {
    switch filter {
    case .all: map.findings
    case .open(let severity): map.findings.filter { $0.severity == severity && !isDone($0) }
    case .done: map.findings.filter(isDone)
    }
  }

  public var fixFilters: [FixFilter] { FixFilter.order.filter { $0 == .all || !fixes($0).isEmpty } }
}

public struct RemovalPlan: Sendable {
  public enum Kind: Sendable { case access, signIn, key }

  public let kind: Kind
  /// Nil when the fix names a page but its connection is no longer on the map.
  public let edge: Edge?
  public let finding: Finding?
  public let page: Removal
  /// What loses access. For a sign-in, the site that is signed in to.
  public let subject: Node?
  /// The account it loses access to. For a sign-in, the account that signs the person in.
  public let account: Node?
  /// Every connection that goes away together with this one.
  public let edges: [Edge]

  /// The two ends in the direction the access runs.
  public var ends: (from: Node, to: Node)? {
    guard let subject, let account else { return nil }
    return kind == .signIn ? (account, subject) : (subject, account)
  }
}

public struct RemovalText: Sendable, Equatable {
  public var title: String
  public var why: String?
  public var canDoNow: [String]
  public var effect: String
  public var steps: [String]
  public var whyNotHere: String
  public var request: String
}

extension Report {
  public func removalPlan(edge edgeID: EdgeID?, finding findingID: FindingID?) -> RemovalPlan? {
    let named = self.finding(findingID)
    let edge = edgeID.flatMap(self.edge) ?? named?.edges.lazy.compactMap(self.edge).first { $0.kind != .mail }
    let finding = named ?? edge.flatMap { self.finding(covering: $0.id) }
    guard let page = edge?.removal ?? finding?.removal else { return nil }
    let kind: RemovalPlan.Kind = edge?.kind == .login ? .signIn : edge?.kind == .key ? .key : .access
    let ends = edge.map { kind == .signIn ? ($0.to, $0.from) : ($0.from, $0.to) }
    let covered = finding?.edges.compactMap(self.edge) ?? []
    return RemovalPlan(
      kind: kind, edge: edge, finding: finding, page: page,
      subject: ends.flatMap { node($0.0.owner) }, account: ends.flatMap { node($0.1.owner) },
      edges: covered.isEmpty ? [edge].compactMap { $0 } : covered)
  }

  public func removalText(_ plan: RemovalPlan, _ l: L) -> RemovalText {
    let w = l.fixes
    let what = plan.subject.map { name($0, l) } ?? plan.page.what
    let at = plan.account.map { name($0, l) } ?? plan.page.at
    var seen: Set<String> = []
    let means = plan.edges.flatMap { $0.kind == .mail ? [l.readMail] : l($0.means) }.filter { seen.insert($0).inserted }
    let title: String, effect: String
    switch plan.kind {
    case .access: (title, effect) = (w.removeTitle(what, at), w.removeEffect(what, at))
    case .signIn: (title, effect) = (w.removeSignInTitle(what, at), w.removeSignInEffect(what, at))
    case .key: (title, effect) = (w.removeKeyTitle(what, at), w.removeKeyEffect)
    }
    return RemovalText(
      title: title,
      why: plan.finding.map { l($0.say) ?? l($0.why) },
      canDoNow: plan.kind == .signIn ? [] : means.map(\.capitalizedFirst),
      effect: effect,
      steps: [
        plan.page.exact ? w.openOwnPage(what, at) : w.findInList(what, at),
        plan.page.press.map(w.press) ?? w.pressAny(what),
        w.comeBackAndTick,
      ],
      whyNotHere: w.whyNotHere(at),
      request: w.requestRemoval(plan.finding?.id.raw ?? plan.edge?.id.raw ?? ""))
  }
}

public struct LeftoverSignIn: Sendable, Identifiable {
  public let account: Node
  public let edge: EdgeID
  public var id: EdgeID { edge }
}

extension Report {
  /// The accounts that still sign the person in to this service and offer a page to stop that.
  public func leftoverSignIns(_ node: Node) -> [LeftoverSignIn] {
    connections(of: node.id).inbound.filter { $0.kind == .signIn }.compactMap { connection in
      connection.removal.map { LeftoverSignIn(account: connection.other, edge: $0.edge.id) }
    }
  }

  public func site(_ node: Node) -> URL? {
    guard let domain = node.domain, domain.range(of: "^[a-z0-9.-]+$", options: .regularExpression) != nil else { return nil }
    return URL(string: "https://\(domain)")
  }
}

public enum FixPlanText {
  private static let agentLinePrefix = "Next:"

  public static func forReader(_ plan: String) -> String {
    plan.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.hasPrefix(agentLinePrefix) }.joined(separator: "\n")
  }
}
