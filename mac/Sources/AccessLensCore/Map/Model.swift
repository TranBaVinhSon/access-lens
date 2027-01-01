import Foundation

public struct AccessMap: Sendable {
  public var generated: String
  public var nodes: [Node]
  public var edges: [Edge]
  public var ranking: [Ranking]
  public var findings: [Finding]
  public var coverage: [CoverageEntry]
  public var gaps: [Gap]
  public var dropped: [String]
  public var breaches: Breaches?
  public var activity: [ActivityEvent]
  public var checks: [Check]
  public var changes: Changes
  public var watch: [WatchPage]
  public var signIn: [SignInRow]
  public var elsewhere: [Elsewhere]
  public var hasTwoFactorList: Bool
  public var hasClosingList: Bool
  public var removed: [RemovedItem]
  public var stats: Stats
  public var icons: [String: String]
}

public enum NodeType: String, Sendable {
  case account, service, device, inbox, key, package, other

  public var isReal: Bool { self == .account || self == .service }
}

public enum AccessLevel: Int, Comparable, Sendable, CaseIterable {
  case identity, read, write, admin, full

  public static func < (a: AccessLevel, b: AccessLevel) -> Bool { a.rawValue < b.rawValue }

  public var key: String {
    switch self {
    case .identity: "identity"
    case .read: "read"
    case .write: "write"
    case .admin: "admin"
    case .full: "full"
    }
  }

  public var tone: AccessTone {
    switch self {
    case .full, .admin: .full
    case .write: .write
    case .read, .identity: .read
    }
  }
}

public enum AccessTone: String, Sendable { case full, write, read }

public enum EdgeKind: String, Sendable {
  case grant, login, mail, key, ci, holds, runs, mcp, session, reset, saved, owns, webhook, other
}

public enum Verdict: String, Sendable, CaseIterable {
  case stop, check, keep, unknown
}

public enum Severity: String, Sendable, CaseIterable {
  case high, medium, low
}

public enum ServiceGroup: String, Sendable, CaseIterable {
  case money, code, work, personal
}

public enum Confidence: String, Sendable { case confirmed, likely }

public enum PasswordStore: String, Sendable { case browser, vault }

public struct Node: Identifiable, Sendable {
  public var id: NodeID
  public var type: NodeType
  public var name: LocText
  public var service: String?
  public var domain: String?
  public var crit: Double
  public var data: LocText
  public var note: LocText?
  public var group: ServiceGroup?
  public var guess: Bool
  public var minor: Bool
  public var password: PasswordStore?
  public var last: String?
  public var lastHow: LocText?
  public var trace: LocText?
  public var bucket: String?
  public var facts: LocList
  public var verdict: Verdict?
  public var reason: LocText?
  public var fix: FindingID?
  public var act: NodeAction?
  public var close: Closing?
  public var places: [String]
  public var locked: Bool
  public var storage: String?
  public var foundIn: String?
  public var kindName: LocText?
  public var count: Int?
  public var members: [String]
  public var isBrowserAddOn: Bool
  public var isCIAction: Bool
}

public struct NodeAction: Sendable {
  public var label: LocText
  public var url: URL?
}

public struct Closing: Sendable {
  public var url: URL
  public var level: String?
  public var note: String?
}

public struct Removal: Sendable {
  public var url: URL
  public var exact: Bool
  public var press: String?
  public var at: String
  public var what: String
}

public struct Edge: Identifiable, Sendable {
  public var id: EdgeID
  public var from: NodeID
  public var to: NodeID
  public var kind: EdgeKind
  public var level: AccessLevel
  public var confidence: Confidence
  public var limited: String?
  public var means: LocList
  public var labels: LocList
  public var unknown: Bool
  public var lastUsed: String?
  public var grantedAt: String?
  public var removal: Removal?

  public var scope: String? {
    guard let limited, !limited.isEmpty else { return nil }
    return limited.hasSuffix("/") ? String(limited.dropLast()) : limited
  }
}

public struct Reach: Sendable {
  public var id: NodeID
  public var level: AccessLevel
  public var possible: Bool
  /// Indexes into `AccessMap.edges`, from the hacked node to this one.
  public var path: [Int]
  public var unknown: Bool

  public var state: ReachState {
    !possible && level >= .admin ? .getsIn : .atRisk
  }
}

public enum ReachState: String, Sendable { case getsIn, atRisk }

public struct Step: Sendable {
  public var action: LocText
  public var why: LocText
  public var url: URL?
}

public struct Ranking: Sendable {
  public var id: NodeID
  public var score: Double
  public var reach: [Reach]
  public var steps: [Step]
  public var headline: String
  public var unread: Bool
}

public struct FixAction: Sendable {
  public enum Kind: String, Sendable {
    case chmod
    case awsKeyOff = "aws_key_off"
    case githubDeployKey = "gh_deploy_key"
    case githubSSHKey = "gh_ssh_key"
  }
  public var kind: Kind
  public var path: String?
}

public struct Finding: Identifiable, Sendable {
  public var id: FindingID
  public var severity: Severity
  public var title: LocText
  public var why: LocText
  public var fix: LocText
  public var command: String?
  public var node: NodeID?
  public var url: URL?
  public var more: LocList
  public var action: FixAction?
  public var icon: String
  public var careful: Bool
  public var verdict: Verdict?
  public var about: [NodeID]
  public var say: LocText?
  public var before: Int?
  public var after: Int?
  public var fixedOn: String?
  public var edges: [EdgeID]
  public var removal: Removal?
}

public struct CoverageEntry: Sendable {
  public var source: LocText
  public var account: String?
  public var service: String?
  public var method: String
  public var page: String?
  public var complete: Bool
  public var at: String?
  public var items: Int
  public var notes: LocList
}

public struct Gap: Sendable {
  public var service: String
  public var name: String
  public var seen: Bool
  public var url: URL?
  public var menu: String
  public var crit: Double
  public var signIn: Bool
}

public struct Breaches: Sendable {
  public struct Hit: Sendable {
    public var node: String
    public var title: String
    public var date: String
    public var data: [String]
  }
  public var total: Int
  public var hits: [Hit]
}

public struct ActivityEvent: Sendable {
  public var when: String?
  public var what: LocText
  public var place: String?
  public var detail: LocText?
  public var check: Bool
  public var source: LocText
  public var account: String?
  public var service: String?
}

public struct Check: Sendable {
  public enum Kind: String, Sendable { case event, new }
  public var event: ActivityEvent
  public var kind: Kind
  public var isNew: Bool
}

public struct Changes: Sendable {
  public struct Added: Sendable {
    public var text: LocText
    public var source: LocText
  }
  public var since: String?
  public var first: Bool
  public var added: [Added]
  public var removed: LocList
}

public struct WatchPage: Sendable {
  public var service: String
  public var name: String
  public var id: String
  public var what: LocText
  public var url: URL?
  public var done: Bool
}

public struct SignInRow: Sendable {
  public var id: NodeID
  public var name: String
  public var note: String?
  public var crit: Double
  public var password: PasswordStore?
  public var also: String?
  public var minor: Bool
  /// "off", "unknown", "covered", or the kind of second step: "passkey", "key", "app", "prompt", "sms", "yes".
  public var second: String
  public var sure: Bool
  public var seen: String?
  public var hint: LocText?
  public var last: String?
  /// nil when the public directory was not consulted or does not list the site.
  public var offers: [String]?
  public var passkey: String?
  public var doc: URL?
}

public struct Elsewhere: Sendable {
  public var name: String
  public var by: [String]
}

public struct RemovedItem: Sendable {
  public var id: String
  public var text: LocText
  public var at: String
}

public struct Stats: Sendable {
  public struct Bucket: Sendable {
    public var key: String
    public var count: Int
  }
  public var services: Int
  public var buckets: [Bucket]
  public var verdicts: [Verdict: Int]
  public var keys: Int
  public var places: Int
  public var apps: Int
  public var history: Bool
}
