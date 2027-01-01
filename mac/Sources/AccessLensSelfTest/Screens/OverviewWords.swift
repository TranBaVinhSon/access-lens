import AccessLensCore
import Foundation

let overviewWords: [WordCase] = [
  WordCase("svcWord", [1]) { $0.overview.services(1) },
  WordCase("svcWord", [51]) { $0.overview.services(51) },
  WordCase("heroUsed", [19]) { $0.overview.used(19) },
  WordCase("heroOld", [1]) { $0.overview.old(1) },
  WordCase("heroOld", [10]) { $0.overview.old(10) },
  WordCase("splitT") { $0.overview.splitTitle },
  WordCase("of", [14, 51]) { $0.overview.of(14, 51) },
  WordCase("kFix", [1]) { $0.overview.fixes(1) },
  WordCase("kFix", [21]) { $0.overview.fixes(21) },
  WordCase("kFixSub", [0]) { $0.overview.fixesToday(0) },
  WordCase("kFixSub", [5]) { $0.overview.fixesToday(5) },
  WordCase("kApps", [1]) { $0.overview.apps(1) },
  WordCase("kApps", [10]) { $0.overview.apps(10) },
  WordCase("kKeys", [1]) { $0.overview.keys(1) },
  WordCase("kKeys", [18]) { $0.overview.keys(18) },
  WordCase("kPlaces", [19]) { $0.overview.places(19) },
  WordCase("kNew", [1, true]) { $0.overview.changes(1, first: true) },
  WordCase("kNew", [7, true]) { $0.overview.changes(7, first: true) },
  WordCase("kNew", [7, false]) { $0.overview.changes(7, first: false) },
  WordCase("mapT") { $0.overview.mapTitle },
  WordCase("mapNote") { $0.overview.mapNote },
  WordCase("empty") { $0.overview.mapEmpty },
  WordCase("focus") { $0.overview.focus },
  WordCase("mapL", ["GitHub"]) { $0.overview.getsInto("GitHub") },
  WordCase("mapR", ["GitHub"]) { $0.overview.opens("GitHub") },
  WordCase("mapNoL") { $0.overview.nothingGetsIn },
  WordCase("mapNoR") { $0.overview.opensNothing },
  WordCase("legFull") { $0.level(.full) },
  WordCase("legWrite") { $0.level(.write) },
  WordCase("legRead") { $0.level(.read) },
  WordCase("legSign") { $0.overview.signInOrKey },
  WordCase("next") { $0.overview.next },
  WordCase("prev") { $0.overview.previous },
  WordCase("access") { $0.overview.access },
  WordCase("scope") { $0.overview.scope },
  WordCase("whole") { $0.overview.wholeAccount },
  WordCase("added") { $0.overview.added },
  WordCase("proof") { $0.overview.proof },
  WordCase("proofs.confirmed") { $0.overview.proof(.confirmed) },
  WordCase("proofs.likely") { $0.overview.proof(.likely) },
  WordCase("itCan") { $0.overview.itCan },
  WordCase("verdictL") { $0.overview.verdict },
  WordCase("hubHint") { $0.overview.hint },
  WordCase("details") { $0.overview.details },
  WordCase("rmSignin") { $0.overview.remove(.signIn) },
  WordCase("rmKey") { $0.overview.remove(.key) },
  WordCase("rmAccess") { $0.overview.remove(.access) },
  WordCase("firstT") { $0.overview.firstTitle },
  WordCase("firstNone") { $0.overview.nothingFound },
  WordCase("gapNot", ["Amazon and Slack"]) { $0.overview.notChecked("Amazon and Slack") },
  WordCase("seeCheck") { $0.overview.seeWhatToCheck },
]

func overviewChecks(_ checks: Checks, _ script: ReportScript, _ report: Report, _ lang: Lang) {
  let l = L(lang)

  func same(_ name: String, _ mine: Any, _ expression: String) {
    let theirs = script.value(expression, lang)
    checks.check("overview: \(name) (\(lang.rawValue))", (mine as? NSObject)?.isEqual(theirs) ?? false, "got \(mine)\n        want \(theirs ?? script.problem ?? "nothing")")
  }

  same(
    "the total and how recently they were used", [String(report.overviewTotal), report.overviewUse(l)],
    """
    (()=>{const s=D.stats,b={};s.buckets.forEach(x=>b[x.key]=x.n);const recent=(b.month||0)+(b.quarter||0);
    return [String(s.services||SVC.length),(recent?t("heroUsed",recent):"")+(b.old?t("heroOld",b.old):"")]})()
    """)
  same(
    "the verdict bar", report.overviewShares.map { [$0.verdict.rawValue, String($0.count), l.overview.of($0.count, $0.total), "\($0.percent)%"] },
    """
    (()=>{const v=D.stats.verdicts,ks=["stop","check","keep","unknown"].filter(k=>v[k]),tot=ks.reduce((a,k)=>a+v[k],0);
    return ks.map(k=>[k,String(v[k]),t("of",v[k],tot),Math.round(100*v[k]/tot)+"%"])})()
    """)
  same(
    "the four tiles", report.overviewTiles(l).map { [String($0.count), $0.label, $0.note ?? "", String($0.urgent)] },
    """
    (()=>{const s=D.stats,open=D.findings.filter(f=>!f.fixed),nf=open.length,hi=open.filter(f=>f.severity==="high").length,
    nw=D.checks.filter(x=>x.new).length,first=D.changes.first;
    return [[String(nf),t("kFix",nf),hi?t("kFixSub",hi):"",String(hi>0)],[String(s.apps),t("kApps",s.apps),"","false"],
    [String(s.keys),t("kKeys",s.keys),s.places>s.keys?t("kPlaces",s.places):"","false"],[String(nw),t("kNew",nw,first),"","false"]]})()
    """)
  same(
    "the accounts the map can center on, in order", report.overviewFocusChoices.map(\.id.raw),
    """
    (()=>{const cnt=n=>conn(n.id).inn.length+conn(n.id).out.length;
    return SVC.filter(n=>cnt(n)).sort((a,b)=>(b.type==="account")-(a.type==="account")||cnt(b)-cnt(a)||b.crit-a.crit).map(n=>n.id)})()
    """)

  func drawn(_ line: OverviewLine) -> [String] {
    let it = line.connection, fix = report.finding(for: it)
    return [
      it.key, it.tone?.rawValue ?? "signin", fix?.id.raw ?? "", it.removal?.edge.id.raw ?? "", it.overviewAdded ?? "",
      report.overviewTags(it, l).joined(separator: "|"),
    ] + report.overviewFacts(it, l).filter { $0.label != l.overview.added }.flatMap { [$0.label, $0.value] }
  }
  let pages = report.overviewFocusChoices.flatMap { node -> [[[String]]] in
    let first = report.overviewMap(focus: node.id, page: 0, l)
    return (0..<(first?.pages ?? 0)).flatMap { page -> [[[String]]] in
      guard let map = report.overviewMap(focus: node.id, page: page, l) else { return [] }
      return [[[node.id.raw, "\(map.page + 1)/\(map.pages)"]], map.inbound.map(drawn), map.outbound.map(drawn)]
    }
  }
  same(
    "every page of the map around every account, with its inspector", pages,
    """
    (()=>{const PER=5,cnt=n=>conn(n.id).inn.length+conn(n.id).out.length,
    cand=SVC.filter(n=>cnt(n)).sort((a,b)=>(b.type==="account")-(a.type==="account")||cnt(b)-cnt(a)||b.crit-a.crit),
    order=a=>a.slice().sort((x,y)=>(ifix(y)?1:0)-(ifix(x)?1:0)||LV[y.level]-LV[x.level]||(y.other.crit||0)-(x.other.crit||0)||nm(x.other).localeCompare(nm(y.other))),
    drawn=it=>{const sc=it.edges.map(x=>x.limited).find(Boolean),last=it.edges.map(x=>x.last_used).filter(Boolean).sort().pop(),
      since=it.edges.map(x=>x.granted_at).filter(Boolean).sort()[0],rm=irm(it),
      tags=it.kind==="access"?imeans(it).map(cap):it.kind==="stored"?[...new Set(it.edges.flatMap(x=>tx(x,"labels")||[]))].slice(0,8):[];
      return [it.key,wcls(it),(ifix(it)||{}).id||"",rm?rm.id:"",since?(since.length<8?since+"-01":since):"",tags.join("|"),
        ...(it.kind==="access"?[t("scope"),sc?sc.replace(/\\/$/,""):t("whole")]:[]),t("lastUsed"),last?rel(last):t("noRecord"),
        ...(it.kind!=="key"?[t("proof"),t("proofs."+(it.edges.some(x=>x.conf==="confirmed")?"confirmed":"likely"))]:[])]};
    return cand.flatMap(n=>{const L=order(conn(n.id).inn),R=order(conn(n.id).out),pages=Math.max(1,Math.ceil(Math.max(L.length,R.length)/PER));
      return Array.from({length:pages},(_,p)=>[[[n.id,(p+1)+"/"+pages]],L.slice(p*PER,p*PER+PER).map(drawn),R.slice(p*PER,p*PER+PER).map(drawn)]).flat()})})()
    """)
  same(
    "what is said about the account in the middle",
    report.overviewFocusChoices.map { node in
      report.overviewMap(focus: node.id, page: 0, l).map { report.overviewFacts($0, l).flatMap { [$0.label, $0.value] } } ?? []
    },
    """
    (()=>{const cnt=n=>conn(n.id).inn.length+conn(n.id).out.length;
    return SVC.filter(n=>cnt(n)).sort((a,b)=>(b.type==="account")-(a.type==="account")||cnt(b)-cnt(a)||b.crit-a.crit).map(f=>[t("lastUsed"),f.last?rel(f.last):t("noRecord"),
      t("mapL",nm(f)),String(conn(f.id).inn.length),t("mapR",nm(f)),String(conn(f.id).out.length)])})()
    """)
  same(
    "the accounts with a What if", report.services.filter { report.overviewReaches($0.id) }.map(\.id.raw),
    "SVC.filter(n=>R[n.id]&&hits(R[n.id]).length).map(n=>n.id)")
  same("the first fixes", report.overviewFixes.map(\.id.raw), "D.findings.filter(f=>!f.fixed).slice(0,3).map(f=>f.id)")
  same(
    "the sign-in accounts not checked yet", report.overviewGap(l) ?? "",
    """
    (()=>{const g=D.gaps.filter(x=>x.signin&&x.seen);
    return g.length?t("gapNot",and(g.length>4?[...g.slice(0,3).map(x=>x.name),t("nMore",g.length-3)]:g.map(x=>x.name))):""})()
    """)

  guard lang == .en else { return }
  checks.equal("overview: red while a fix is due today", report.overviewStatus, .dueToday(report.openFindings.filter { $0.severity == .high }.count))
  var ticked = report
  ticked.ticked = Set(report.map.findings.filter { $0.severity == .high }.map(\.id))
  checks.equal("overview: amber once today's fixes are done", ticked.overviewStatus, .open(report.map.findings.count - ticked.ticked.count))
  checks.check("overview: done fixes give way to open ones", ticked.overviewFixes.count == 3 && ticked.overviewFixes.allSatisfy { !ticked.isDone($0) })
  ticked.ticked = Set(report.map.findings.map(\.id))
  checks.equal("overview: green when every fix is done", ticked.overviewStatus, .clear)
  checks.equal("overview: with every fix done the first three stay listed", ticked.overviewFixes.map(\.id), report.map.findings.prefix(3).map(\.id))
  let first = report.overviewFocusChoices.first?.id
  checks.equal("overview: an account that is gone falls back to the default", report.overviewMap(focus: "gone", page: 0, l)?.focus.id, first)
  let last = report.overviewMap(focus: first, page: 99, l)
  checks.check("overview: a page past the end is the last page", last.map { $0.page == $0.pages - 1 && !$0.lines.isEmpty } ?? false)
  let small = """
    {"nodes": [{"id": "a", "type": "service", "name": "A"}, {"id": "b", "type": "service", "name": "B"}],
     "edges": [{"id": "e", "from": "a", "to": "b", "kind": "grant", "level": "read", "granted_at": "2022-02"}]}
    """
  let month = (try? MapParser.parse(Data(small.utf8))).flatMap { Report($0).overviewMap(focus: "b", page: 0, l)?.inbound.first?.connection.overviewAdded }
  checks.equal("overview: a month counts as its first day", report.clock.day(month, l), "Feb 1, 2022")
  let bare = (try? MapParser.parse(Data("{\"nodes\": [], \"edges\": []}".utf8))).map { Report($0) }
  checks.check(
    "overview: an empty map has no middle, no bar and nothing to fix",
    bare.map { $0.overviewMap(focus: nil, page: 0, l) == nil && $0.overviewShares.isEmpty && $0.overviewStatus == .clear && $0.overviewUse(l).isEmpty } ?? false)
}
