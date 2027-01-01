import Foundation

public enum MapParseError: Error, CustomStringConvertible {
  case notJSON(String)
  case notAMap

  public var description: String {
    switch self {
    case .notJSON(let why): "map.json is not valid JSON (\(why))"
    case .notAMap: "map.json does not look like an Access Lens map"
    }
  }
}

struct JSONObject {
  let dict: [String: Any]

  init?(_ any: Any?) {
    guard let dict = any as? [String: Any] else { return nil }
    self.dict = dict
  }

  func string(_ key: String) -> String? {
    guard let s = dict[key] as? String, !s.isEmpty else { return nil }
    return s
  }

  func bool(_ key: String) -> Bool { (dict[key] as? Bool) ?? false }

  func number(_ key: String) -> Double? { (dict[key] as? NSNumber)?.doubleValue }

  /// Anything on this Mac can write the map. A count is cut to this, which no inventory reaches and which adds up without overflow.
  static let countLimit = 1_000_000_000

  func int(_ key: String) -> Int? {
    guard let number = dict[key] as? NSNumber else { return nil }
    return min(max(number.intValue, -JSONObject.countLimit), JSONObject.countLimit)
  }

  func strings(_ key: String) -> [String] { (dict[key] as? [Any])?.compactMap { $0 as? String } ?? [] }

  func optionalStrings(_ key: String) -> [String]? { (dict[key] as? [Any])?.compactMap { $0 as? String } }

  func object(_ key: String) -> JSONObject? { JSONObject(dict[key]) }

  func objects(_ key: String) -> [JSONObject] { (dict[key] as? [Any])?.compactMap { JSONObject($0) } ?? [] }

  func httpsLink(_ key: String) -> URL? {
    guard let s = string(key), s.hasPrefix("https://") else { return nil }
    return URL(string: s)
  }

  func text(_ key: String) -> LocText? {
    guard let en = string(key) else { return nil }
    return LocText(en, ja: object("ja")?.string(key))
  }

  func list(_ key: String, jaKey: String? = nil) -> LocList {
    let ja = jaKey.map { optionalStrings($0) } ?? object("ja")?.optionalStrings(key)
    return LocList(strings(key), ja: ja)
  }
}

private struct EdgeSlots {
  let kept: [Edge]
  private let position: [Int?]

  init(_ slots: [Edge?]) {
    kept = slots.compactMap { $0 }
    var next = 0
    position = slots.map { slot in
      guard slot != nil else { return nil }
      defer { next += 1 }
      return next
    }
  }

  func path(_ raw: [Any]) -> [Int] {
    let steps = raw.map { step -> Int? in
      guard let place = (step as? NSNumber)?.intValue, position.indices.contains(place) else { return nil }
      return position[place]
    }
    return steps.contains(nil) ? [] : steps.compactMap { $0 }
  }
}

public enum MapParser {
  public static func parse(_ data: Data) throws -> AccessMap {
    let any: Any
    do {
      any = try JSONSerialization.jsonObject(with: data)
    } catch {
      throw MapParseError.notJSON(error.localizedDescription)
    }
    guard let root = JSONObject(any), root.dict["nodes"] is [Any], root.dict["edges"] is [Any] else {
      throw MapParseError.notAMap
    }
    let changes = root.object("changes")
    let stats = root.object("stats")
    let edges = EdgeSlots((root.dict["edges"] as? [Any] ?? []).map { JSONObject($0).flatMap(edge) })
    return AccessMap(
      generated: root.string("generated") ?? "",
      nodes: root.objects("nodes").compactMap(node),
      edges: edges.kept,
      ranking: root.objects("ranking").compactMap { ranking($0, edges) },
      findings: root.objects("findings").compactMap(finding),
      coverage: root.objects("coverage").map(coverage),
      gaps: root.objects("gaps").compactMap(gap),
      dropped: root.strings("dropped"),
      breaches: root.object("breaches").map(breaches),
      activity: root.objects("activity").compactMap(activity),
      checks: root.objects("checks").compactMap(check),
      changes: Changes(
        since: changes?.string("since"),
        first: changes?.bool("first") ?? true,
        added: (changes?.objects("added") ?? []).compactMap { o in
          guard let text = o.text("text") else { return nil }
          return Changes.Added(text: text, source: o.text("source") ?? LocText(""))
        },
        removed: changes?.list("removed", jaKey: "removed_ja") ?? LocList([])
      ),
      watch: root.objects("watch").compactMap(watch),
      signIn: root.objects("signin").compactMap(signIn),
      elsewhere: root.objects("elsewhere").compactMap { o in
        o.string("name").map { Elsewhere(name: $0, by: o.strings("by")) }
      },
      hasTwoFactorList: root.bool("twofactor"),
      hasClosingList: root.bool("closing"),
      removed: root.objects("removed").compactMap { o in
        guard let id = o.string("id"), let text = o.text("text") else { return nil }
        return RemovedItem(id: id, text: text, at: o.string("at") ?? "")
      },
      stats: Stats(
        services: stats?.int("services") ?? 0,
        buckets: (stats?.objects("buckets") ?? []).compactMap { o in
          o.string("key").map { Stats.Bucket(key: $0, count: o.int("n") ?? 0) }
        },
        verdicts: verdictCounts(stats?.object("verdicts")),
        keys: stats?.int("keys") ?? 0,
        places: stats?.int("places") ?? 0,
        apps: stats?.int("apps") ?? 0,
        history: stats?.bool("history") ?? false
      ),
      icons: (root.dict["icons"] as? [String: String]) ?? [:]
    )
  }

  private static func verdictCounts(_ o: JSONObject?) -> [Verdict: Int] {
    var out: [Verdict: Int] = [:]
    for v in Verdict.allCases {
      if let n = o?.int(v.rawValue), n > 0 { out[v] = n }
    }
    return out
  }

  private static func level(_ raw: String?) -> AccessLevel {
    AccessLevel.allCases.first { $0.key == raw } ?? .read
  }

  private static func removal(_ o: JSONObject?) -> Removal? {
    guard let o, let url = o.httpsLink("url") else { return nil }
    return Removal(url: url, exact: o.bool("exact"), press: o.string("press"), at: o.string("at") ?? "", what: o.string("what") ?? "")
  }

  private static func node(_ o: JSONObject) -> Node? {
    guard let id = o.string("id"), let name = o.text("name") else { return nil }
    let act = o.object("act")
    let close = o.object("close")
    return Node(
      id: NodeID(id),
      type: NodeType(rawValue: o.string("type") ?? "") ?? .other,
      name: name,
      service: o.string("service"),
      domain: o.string("domain"),
      crit: o.number("crit") ?? 0,
      data: o.text("data") ?? LocText(""),
      note: o.text("note"),
      group: o.string("group").flatMap(ServiceGroup.init(rawValue:)),
      guess: o.bool("guess"),
      minor: o.bool("minor"),
      password: o.string("password").flatMap(PasswordStore.init(rawValue:)),
      last: o.string("last"),
      lastHow: o.text("last_how"),
      trace: o.text("trace"),
      bucket: o.string("bucket"),
      facts: o.list("facts"),
      verdict: o.string("verdict").flatMap(Verdict.init(rawValue:)),
      reason: o.text("reason"),
      fix: o.string("fix").map { FindingID($0) },
      act: act.flatMap { a in
        a.string("label").map { NodeAction(label: LocText($0, ja: o.object("ja")?.string("act")), url: a.httpsLink("url")) }
      },
      close: close.flatMap { c in
        c.httpsLink("url").map { Closing(url: $0, level: c.string("level"), note: c.string("note")) }
      },
      places: o.strings("places"),
      locked: o.bool("locked"),
      storage: o.string("storage"),
      foundIn: o.string("where"),
      kindName: o.text("kindname"),
      count: o.int("count"),
      members: o.strings("members"),
      isBrowserAddOn: o.bool("browser"),
      isCIAction: o.bool("ci")
    )
  }

  private static func edge(_ o: JSONObject) -> Edge? {
    guard let from = o.string("from"), let to = o.string("to") else { return nil }
    return Edge(
      id: EdgeID(o.string("id") ?? ""),
      from: NodeID(from),
      to: NodeID(to),
      kind: EdgeKind(rawValue: o.string("kind") ?? "") ?? .other,
      level: level(o.string("level")),
      confidence: Confidence(rawValue: o.string("conf") ?? "") ?? .confirmed,
      limited: o.string("limited"),
      means: o.list("means"),
      labels: o.list("labels"),
      unknown: o.bool("unknown"),
      lastUsed: o.string("last_used"),
      grantedAt: o.string("granted_at"),
      removal: removal(o.object("rm"))
    )
  }

  private static func ranking(_ o: JSONObject, _ edges: EdgeSlots) -> Ranking? {
    guard let id = o.string("id") else { return nil }
    return Ranking(
      id: NodeID(id),
      score: o.number("score") ?? 0,
      reach: o.objects("reach").compactMap { r in
        guard let rid = r.string("id") else { return nil }
        let path = edges.path((r.dict["path"] as? [Any]) ?? [])
        return Reach(id: NodeID(rid), level: level(r.string("level")), possible: r.bool("possible"), path: path, unknown: r.bool("unknown"))
      },
      steps: o.objects("steps").compactMap { s in
        guard let action = s.text("do") else { return nil }
        return Step(action: action, why: s.text("why") ?? LocText(""), url: s.httpsLink("url"))
      },
      headline: o.string("headline") ?? "",
      unread: o.bool("unread")
    )
  }

  private static func finding(_ o: JSONObject) -> Finding? {
    guard let id = o.string("id"), let title = o.text("title") else { return nil }
    let act = o.object("act")
    return Finding(
      id: FindingID(id),
      severity: Severity(rawValue: o.string("severity") ?? "") ?? .low,
      title: title,
      why: o.text("why") ?? LocText(""),
      fix: o.text("fix") ?? LocText(""),
      command: o.string("cmd"),
      node: o.string("node").map { NodeID($0) },
      url: o.httpsLink("url"),
      more: o.list("more"),
      action: act.flatMap { a in
        a.string("do").flatMap(FixAction.Kind.init(rawValue:)).map { FixAction(kind: $0, path: a.string("path")) }
      },
      icon: o.string("icon") ?? "shield",
      careful: o.bool("careful"),
      verdict: o.string("verdict").flatMap(Verdict.init(rawValue:)),
      about: o.strings("about").map { NodeID($0) },
      say: o.text("say"),
      before: o.int("before"),
      after: o.int("after"),
      fixedOn: o.string("fixed"),
      edges: o.strings("edges").map { EdgeID($0) },
      removal: removal(o.object("rm"))
    )
  }

  private static func coverage(_ o: JSONObject) -> CoverageEntry {
    CoverageEntry(
      source: o.text("source") ?? LocText(""),
      account: o.string("account"),
      service: o.string("service"),
      method: o.string("method") ?? "",
      page: o.string("page"),
      complete: o.bool("complete"),
      at: o.string("at"),
      items: o.int("items") ?? 0,
      notes: o.list("notes")
    )
  }

  private static func gap(_ o: JSONObject) -> Gap? {
    guard let service = o.string("service"), let name = o.string("name") else { return nil }
    return Gap(
      service: service, name: name, seen: o.bool("seen"), url: o.httpsLink("url"), menu: o.string("menu") ?? "",
      crit: o.number("crit") ?? 0, signIn: o.bool("signin"))
  }

  private static func breaches(_ o: JSONObject) -> Breaches {
    Breaches(
      total: o.int("total") ?? 0,
      hits: o.objects("hits").compactMap { h in
        guard let title = h.string("title") else { return nil }
        return Breaches.Hit(node: h.string("node") ?? "", title: title, date: h.string("date") ?? "", data: h.strings("data"))
      }
    )
  }

  private static func activity(_ o: JSONObject) -> ActivityEvent? {
    guard let what = o.text("what") else { return nil }
    return ActivityEvent(
      when: o.string("when"),
      what: what,
      place: o.string("where"),
      detail: o.text("detail"),
      check: o.bool("check"),
      source: o.text("source") ?? LocText(""),
      account: o.string("account"),
      service: o.string("service")
    )
  }

  private static func check(_ o: JSONObject) -> Check? {
    guard let event = activity(o) else { return nil }
    return Check(event: event, kind: Check.Kind(rawValue: o.string("kind") ?? "") ?? .event, isNew: o.bool("new"))
  }

  private static func watch(_ o: JSONObject) -> WatchPage? {
    guard let name = o.string("name"), let what = o.text("what") else { return nil }
    return WatchPage(service: o.string("service") ?? "", name: name, id: o.string("id") ?? "", what: what, url: o.httpsLink("url"), done: o.bool("done"))
  }

  private static func signIn(_ o: JSONObject) -> SignInRow? {
    guard let id = o.string("id"), let name = o.string("name") else { return nil }
    return SignInRow(
      id: NodeID(id),
      name: name,
      note: o.string("note"),
      crit: o.number("crit") ?? 0,
      password: o.string("password").flatMap(PasswordStore.init(rawValue:)),
      also: o.string("also"),
      minor: o.bool("minor"),
      second: o.string("second") ?? "unknown",
      sure: o.bool("sure"),
      seen: o.string("seen"),
      hint: o.text("hint"),
      last: o.string("last"),
      offers: o.optionalStrings("offers"),
      passkey: o.string("passkey"),
      doc: o.httpsLink("doc")
    )
  }
}
