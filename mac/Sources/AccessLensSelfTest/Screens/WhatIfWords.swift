import AccessLensCore
import Foundation

let whatIfWords: [WordCase] = [
  WordCase("whatT") { $0.whatIf.title },
  WordCase("other") { $0.whatIf.other },
  WordCase("og.svc") { $0.whatIf.servicesGroup },
  WordCase("og.key") { $0.whatIf.keysGroup },
  WordCase("og.pkg") { $0.whatIf.softwareGroup },
  WordCase("empty") { $0.whatIf.empty },
  WordCase("groups.money") { $0.whatIf.group(.money) },
  WordCase("groups.code") { $0.whatIf.group(.code) },
  WordCase("groups.work") { $0.whatIf.group(.work) },
  WordCase("groups.personal") { $0.whatIf.group(.personal) },
  WordCase("otherAcc", [4]) { $0.whatIf.otherAccounts(4) },
  WordCase("otherTitle") { $0.whatIf.otherAccountsNote },
  WordCase("guess") { $0.whatIf.guessed },
  WordCase("lead", ["Claude", "is hacked", ", x"]) { $0.whatIf.lead("Claude", "is hacked", ", x") },
  WordCase("verb.key") { $0.whatIf.verb(.key) },
  WordCase("verb.package") { $0.whatIf.verb(.package) },
  WordCase("verb.other") { $0.whatIf.verb(.account) },
  WordCase("xCi") { $0.whatIf.runsInBuilds },
  WordCase("xPkg") { $0.whatIf.runsHere },
  WordCase("called.count", [27, "VS Code extensions"]) { $0.whatIf.calledOneOf(27, "VS Code extensions") },
  WordCase("called.device") { $0.whatIf.calledDevice },
  WordCase("called.account", ["Google"]) { $0.whatIf.calledAccount("Google") },
  WordCase("getInto") { $0.whatIf.getInto },
  WordCase("atRisk", [1]) { $0.whatIf.atRiskEnding(1) },
  WordCase("atRisk", [2]) { $0.whatIf.atRiskEnding(2) },
  WordCase("moreN", [12]) { $0.whatIf.more(12) },
  WordCase("nSvc", [14]) { $0.whatIf.services(14) },
  WordCase("unknownYet") { $0.whatIf.unknownYet },
  WordCase("nothingFalls") { $0.whatIf.nothingFalls },
  WordCase("locked", ["passphrase"]) { $0.whatIf.locked("passphrase") },
  WordCase("storage.passphrase") { $0.whatIf.storage(nil) },
  WordCase("storage.system keychain") { $0.whatIf.storage("system keychain") },
  WordCase("storage.credential helper") { $0.whatIf.storage("credential helper") },
  WordCase("riskMeans") { $0.whatIf.riskMeans },
  WordCase("unreadNote") { $0.whatIf.unreadNote },
  WordCase("wouldHave", ["your files"]) { $0.whatIf.wouldHave("your files") },
  WordCase("hacked") { $0.whatIf.hacked },
  WordCase("safe") { $0.whatIf.safe },
  WordCase("getIn") { $0.whatIf.state(.getsIn) },
  WordCase("risk") { $0.whatIf.state(.atRisk) },
  WordCase("sumIn", [2, 0]) { $0.whatIf.count(getsIn: 2, atRisk: 0) },
  WordCase("sumIn", [2, 3]) { $0.whatIf.count(getsIn: 2, atRisk: 3) },
  WordCase("sumRisk", [3]) { $0.whatIf.count(getsIn: 0, atRisk: 3) },
  WordCase("why.login", ["Google"]) { $0.whatIf.why(.signIn("Google")) },
  WordCase("why.ci", ["GitHub"]) { $0.whatIf.why(.storedKey("GitHub")) },
  WordCase("why.keySelf") { $0.whatIf.why(.thisKey) },
  WordCase("why.key") { $0.whatIf.why(.key) },
  WordCase("why.reset") { $0.whatIf.why(.reset) },
  WordCase("why.saved") { $0.whatIf.why(.savedPassword) },
  WordCase("why.session") { $0.whatIf.why(.session) },
  WordCase("why.mcp") { $0.whatIf.why(.aiTool) },
  WordCase("why.direct") { $0.whatIf.why(.direct) },
  WordCase("why.via", ["Vercel"]) { $0.whatIf.why(.through("Vercel")) },
  WordCase("link.login") { $0.whatIf.link(.login) ?? "" },
  WordCase("link.ci") { $0.whatIf.link(.ci) ?? "" },
  WordCase("link.holds") { $0.whatIf.link(.holds) ?? "" },
  WordCase("link.key") { $0.whatIf.link(.key) ?? "" },
  WordCase("link.mail") { $0.whatIf.link(.mail) ?? "" },
  WordCase("link.owns") { $0.whatIf.link(.owns) ?? "" },
  WordCase("link.reset") { $0.whatIf.link(.reset) ?? "" },
  WordCase("link.saved") { $0.whatIf.link(.saved) ?? "" },
  WordCase("link.session") { $0.whatIf.link(.session) ?? "" },
  WordCase("link.runs") { $0.whatIf.link(.runs) ?? "" },
  WordCase("link.mcp") { $0.whatIf.link(.mcp) ?? "" },
  WordCase("link.has") { $0.whatIf.linkHas },
  WordCase("link.can", ["read mail"]) { $0.whatIf.linkCan("read mail") },
  WordCase("link.canIn", ["read code", "side-org"]) { $0.whatIf.linkCan("read code", in: "side-org") },
  WordCase("link.canIn", [NSNull(), "side-org"]) { $0.whatIf.linkCan(nil, in: "side-org") },
  WordCase("howIn", ["GitHub"]) { $0.whatIf.howIn("GitHub") },
  WordCase("howRisk", ["GitHub"]) { $0.whatIf.howRisk("GitHub") },
  WordCase("thenT", ["Claude", "is hacked"]) { $0.whatIf.stepsTitle("Claude", "is hacked") },
  WordCase("allSteps", [8]) { $0.whatIf.allSteps(8) },
]

private let whatIfScript = """
  const TOP=D.ranking.filter(r=>(real(N[r.id])||N[r.id].type==="device")&&hits(r).length).slice(0,6);
  const others=f=>D.ranking.filter(r=>f(N[r.id])&&!TOP.includes(r)).map(r=>N[r.id]).sort((a,b)=>nm(a).localeCompare(nm(b))).map(n=>nm(n)+(n.type==="key"&&n.note?", "+kfile(n):""));
  const row=g=>SVC.filter(n=>n.group===g&&!n.minor).sort((x,y)=>y.crit-x.crit||nm(x).localeCompare(nm(y))).map(n=>n.id);
  const called=n=>n.count?t("called.count",n.count,tx(n,"kindname")||n.kindname):n.type==="device"?t("called.device"):n.type==="account"?t("called.account",nm(n)):nm(n);
  const verb=n=>t("verb."+(n.type==="key"||n.type==="package"?n.type:"other"));
  const lead=n=>t("lead",called(n),verb(n),n.ci?t("xCi"):n.type==="package"&&!n.browser?t("xPkg"):"");
  const list=q=>q.length<=3?and(q.map(x=>nm(N[x.id]))):t("nSvc",q.length);
  const answer=r=>{const a=hits(r),i=a.filter(x=>state(x)==="in"),k=a.filter(x=>state(x)==="risk"),ja=LANG==="ja";
    if(!a.length)return r.unread?t("unknownYet"):t("nothingFalls");
    return (i.length?t("getInto")+list(i)+(ja?"にも侵入されます。":". "):"")+(k.length?(i.length&&k.length>3?t("moreN",k.length):list(k))+t("atRisk",k.length):"")};
  const note=r=>{const n=N[r.id],a=hits(r),k=a.filter(x=>state(x)==="risk");
    return n.locked?t("locked",t("storage")[n.storage||"passphrase"]||n.storage||t("storage.passphrase")):k.length?t("riskMeans"):!a.length&&r.unread?t("unreadNote"):!a.length&&n.data?t("wouldHave",tx(n,"data")):""};
  const why=(x,src)=>{const e=D.edges[x.path[x.path.length-1]],f=N[e.from],fn=nm(f);
    return e.kind==="login"?t("why.login",fn):e.kind==="ci"?t("why.ci",fn):e.kind==="key"?(f.id===src?t("why.keySelf"):t("why.key")):["reset","saved","session","mcp"].includes(e.kind)?t("why."+e.kind):f.id===src?t("why.direct"):t("why.via",fn)};
  const VERBS=/^(read|change|control|manage|send|post|create|delete|use|push|publish|search|view|see|edit|write|name)\\b/i;
  const link=e=>{const m=LANG==="ja"?(tx(e,"means")||[])[0]:(e.means[0]&&VERBS.test(e.means[0])?low(e.means[0]):null);
    if(e.kind==="grant"&&e.limited)return t("link.canIn",m,e.limited.replace(/\\/$/,""));
    return ["login","ci","holds","key","mail","owns","reset","saved","session","runs","mcp"].includes(e.kind)?t("link."+e.kind):m?t("link.can",m):t("link.has")};
  const chain=x=>x.path.map(i=>link(D.edges[i])+" → "+nm(N[D.edges[i].to])).join(" | ");
  const minor=r=>MINOR.map(z=>hits(r).find(x=>x.id===z.id)).filter(Boolean).map(state);
  const weigh=x=>Math.min(3,x.path.length)*2+N[x.id].crit;
  const best=r=>(hits(r).filter(x=>!N[x.id].minor).sort((p,q)=>weigh(q)-weigh(p))[0]||{}).id||"";
  """

func whatIfChecks(_ checks: Checks, _ script: ReportScript, _ report: Report, _ lang: Lang) {
  let l = L(lang)
  func js<T>(_ expression: String) -> T? { script.value("(()=>{\(whatIfScript) return \(expression)})()", lang) as? T }
  func same<T: Equatable>(_ name: String, _ mine: T, _ expression: String) {
    guard let theirs: T = js(expression) else {
      checks.check("What if: \(name) (\(lang.rawValue))", false, script.problem ?? "the script gave no answer")
      return
    }
    checks.equal("What if: \(name) (\(lang.rawValue))", mine, theirs)
  }

  let answers = report.map.ranking.compactMap { report.whatIf($0.id) }
  func each(_ line: (WhatIf) -> String) -> [String] { answers.map(line) }

  same("the shortlist", report.whatIfShortlist.map(\.id.raw), "TOP.map(r=>r.id)")
  same("the first question", report.whatIf(nil)?.node.id.raw ?? "", "(TOP[0]||D.ranking[0]).id")
  checks.equal("What if: an unknown target falls back (\(lang.rawValue))", report.whatIf("nobody")?.node.id, report.whatIf(nil)?.node.id)
  same(
    "everything else to pick", report.whatIfOthers(l).map { [$0.title(l)] + $0.choices.map(\.name) },
    "[[t(\"og.svc\"),...others(n=>real(n)||n.type===\"device\")],[t(\"og.key\"),...others(n=>n.type===\"key\")],[t(\"og.pkg\"),...others(n=>n.type===\"package\")]].filter(x=>x.length>1)")
  same(
    "the wall's rows and their order", report.whatIfWall(l).map { [l.whatIf.group($0.group)] + $0.services.map(\.id.raw) },
    "Object.keys(T.en.groups).map(g=>[t(\"groups.\"+g),...row(g)]).filter(x=>x.length>1)")
  same("the question for every target", each { report.whatIfLead($0, l) }, "D.ranking.map(r=>lead(N[r.id]))")
  same("the answer for every target", each { report.whatIfAnswer($0, l).map(\.text).joined() }, "D.ranking.map(answer)")
  same("the small print for every target", each { report.whatIfNote($0, l) ?? "" }, "D.ranking.map(note)")
  same(
    "the reason on every tile", answers.map { answer in answer.hits.map { l.whatIf.why(report.whatIfReason($0, in: answer, l)) } },
    "D.ranking.map(r=>hits(r).map(x=>why(x,r.id)))")
  same(
    "every way in", answers.map { answer in answer.hits.map { report.whatIfChain($0, l).map { "\($0.how) → \($0.name)" }.joined(separator: " | ") } },
    "D.ranking.map(r=>hits(r).map(chain))")
  same("the way in shown first", each { report.whatIfFirstLook($0)?.id.raw ?? "" }, "D.ranking.map(best)")
  same(
    "the small accounts it reaches", answers.map { [report.whatIfMinor($0).getsIn, report.whatIfMinor($0).atRisk] },
    "D.ranking.map(r=>{const m=minor(r),i=m.filter(s=>s===\"in\").length;return [i,m.length-i]})")
  same("the title of the steps", each { report.whatIfStepsTitle($0, l) }, "D.ranking.map(r=>t(\"thenT\",called(N[r.id]),verb(N[r.id])))")
  checks.check(
    "What if: every service is counted once (\(lang.rawValue))",
    answers.allSatisfy { $0.getsIn.count + $0.atRisk.count + report.whatIfUnaffected($0) + ($0.node.type.isReal ? 1 : 0) == report.services.count })
}
