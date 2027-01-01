import AccessLensCore
import Foundation

let fixesWords: [WordCase] = [
  WordCase("firstNone") { $0.fixes.nothingToFix },
  WordCase("doneOf", [3, 21]) { $0.fixes.doneOf(3, 21) },
  WordCase("all") { $0.fixes.filter(.all) },
  WordCase("when.high") { $0.fixes.filter(.open(.high)) },
  WordCase("done") { $0.fixes.filter(.done) },
  WordCase("tickNote") { $0.fixes.tickNote },
  WordCase("effect", ["Rollbar", 6, 0]) { $0.fixes.effect("Rollbar", 6, 0) },
  WordCase("careful") { $0.fixes.careful },
  WordCase("showN", [3]) { $0.fixes.showThe(3) },
  WordCase("copyCmd") { $0.fixes.copyCommand },
  WordCase("copyAsk") { $0.fixes.copyForAgent },
  WordCase("showThem") { $0.fixes.showThem },
  WordCase("askWalk", ["ab12"]) { $0.fixes.askToExplain("ab12") },
  WordCase("self") { $0.fixes.yourself },
  WordCase("letAgent") { $0.fixes.letAgent },
  WordCase("askAgent") { $0.fixes.askAgent },
  WordCase("copyReq") { $0.fixes.copyRequest },
  WordCase("rmTitle", ["Rollbar", "GitHub"]) { $0.fixes.removeTitle("Rollbar", "GitHub") },
  WordCase("rmTitleLogin", ["Miro", "Google"]) { $0.fixes.removeSignInTitle("Miro", "Google") },
  WordCase("rmTitleKey", ["ci-box", "GitHub"]) { $0.fixes.removeKeyTitle("ci-box", "GitHub") },
  WordCase("rmNow") { $0.fixes.canDoNow },
  WordCase("rmEffect", ["Rollbar", "GitHub"]) { $0.fixes.removeEffect("Rollbar", "GitHub") },
  WordCase("rmEffectLogin", ["Miro", "Google"]) { $0.fixes.removeSignInEffect("Miro", "Google") },
  WordCase("rmEffectKey") { $0.fixes.removeKeyEffect },
  WordCase("selfExact", ["Rollbar", "GitHub"]) { $0.fixes.openOwnPage("Rollbar", "GitHub") },
  WordCase("selfList", ["Rollbar", "GitHub"]) { $0.fixes.findInList("Rollbar", "GitHub") },
  WordCase("press", ["Revoke access"]) { $0.fixes.press("Revoke access") },
  WordCase("pressAny", ["Rollbar"]) { $0.fixes.pressAny("Rollbar") },
  WordCase("selfDone") { $0.fixes.comeBackAndTick },
  WordCase("agentDo") { $0.fixes.agentExplains },
  WordCase("reqRm", ["ab12"]) { $0.fixes.requestRemoval("ab12") },
  WordCase("whyNot", ["GitHub"]) { $0.fixes.whyNotHere("GitHub") },
  WordCase("actDo.chmod", ["~/.npmrc"]) { $0.fixes.willDo(.chmod, path: "~/.npmrc") },
  WordCase("actDo.aws_key_off") { $0.fixes.willDo(.awsKeyOff, path: nil) },
  WordCase("actDo.gh_deploy_key") { $0.fixes.willDo(.githubDeployKey, path: nil) },
  WordCase("actDo.gh_ssh_key") { $0.fixes.willDo(.githubSSHKey, path: nil) },
  WordCase("agentRun") { $0.fixes.agentRuns },
  WordCase("reqFix", ["ab12"]) { $0.fixes.requestFix("ab12") },
  WordCase("closeT", ["Canva"]) { $0.fixes.closeTitle("Canva") },
  WordCase("closeLevel") { $0.fixes.howHard },
  WordCase("closeLv.easy") { $0.fixes.howHard("easy") ?? "" },
  WordCase("closeLv.medium") { $0.fixes.howHard("medium") ?? "" },
  WordCase("closeLv.hard") { $0.fixes.howHard("hard") ?? "" },
  WordCase("closeLv.limited") { $0.fixes.howHard("limited") ?? "" },
  WordCase("closeLv.impossible") { $0.fixes.howHard("impossible") ?? "" },
  WordCase("closeFrom") { $0.fixes.closeSource },
  WordCase("closePage") { $0.fixes.openClosingPage },
  WordCase("closeSite") { $0.fixes.openSite },
  WordCase("closeNoLink") { $0.fixes.noClosingLink },
  WordCase("closeThen") { $0.fixes.closeAfterwards },
  WordCase("closeAlso") { $0.fixes.closeAlsoRemove },
  WordCase("closeAgent") { $0.fixes.closeWithAgent },
  WordCase("reqClose") { $0.fixes.requestClosing },
  WordCase("closeLookup") { $0.fixes.lookUpClosing },
]

private func findingSets(_ report: Report) -> [(name: String, js: String, report: Report)] {
  var changed = report.map
  for index in changed.findings.indices {
    if index % 4 == 0 { changed.findings[index].fixedOn = "2026-12-29" }
    if changed.findings[index].icon == "door" { changed.findings[index].about.append("canva") }
  }
  let edit = "D.findings.map((f,i)=>({...f,fixed:i%4===0?\"2026-12-29\":f.fixed,about:f.icon===\"door\"?[...f.about,\"canva\"]:f.about}))"
  return [("sample", "D.findings", report), ("changed", edit, Report(changed))]
}

private func mainActionLabel(_ action: FixMainAction?) -> String {
  switch action {
  case .removeAccess: "remove"
  case .fixIt: "fix"
  case .closeAccount(let id): "close \(id.raw)"
  case .showUnused: "show"
  case .openPage(let url): "open \(url.absoluteString)"
  case nil: "none"
  }
}

func fixesChecks(_ checks: Checks, _ script: ReportScript, _ report: Report, _ lang: Lang) {
  let l = L(lang)

  for set in findingSets(report) {
    let name = "\(set.name), \(lang.rawValue)"
    let cards = set.report.map.findings.map { finding -> [String] in
      [
        finding.id.raw,
        set.report.fixService(finding)?.id.raw ?? "",
        mainActionLabel(set.report.fixMainAction(finding)),
        set.report.fixEffect(finding).map { l.fixes.effect(set.report.name($0.node, l), $0.before, $0.after) } ?? "",
        l(finding.more).joined(separator: "|"),
        finding.fixedOn.map { l.fixedOn(set.report.clock.day($0, l)) } ?? "",
      ]
    }
    let card = """
      (F=>{const who=f=>{let n=N[f.node];if(n&&n.type==="key"&&n.service)n=SVC.find(x=>x.service===n.service);return n&&real(n)&&f.title.toLowerCase().includes(n.name.toLowerCase())?n:null};
      const main=f=>f.rm?"remove":f.act?"fix":f.icon==="door"&&(f.about||[]).length?(f.about.length===1&&N[f.about[0]]?"close "+f.about[0]:"show"):f.url?"open "+f.url:"none";
      return F.map(f=>[f.id,(who(f)||{id:""}).id,main(f),f.before!=null&&f.after<f.before&&N[f.node]?t("effect",nm(N[f.node]),f.before,f.after):"",(tx(f,"more")||f.more).join("|"),f.fixed?t("fixedOn",day(f.fixed)):""])})(\(set.js))
      """
    checks.equal("every fix card says and offers the same (\(name))", cards, script.value(card, lang) as? [[String]] ?? [])

    let filters = set.report.fixFilters.map { filter in
      [l.fixes.filter(filter), String(set.report.fixes(filter).count), set.report.fixes(filter).map(\.id.raw).joined(separator: ",")]
    }
    let filterScript = """
      (F=>["all","high","medium","low","done"].map(k=>[k,F.filter(f=>k==="all"||(k==="done"?!!f.fixed:f.severity===k&&!f.fixed))]).filter(([k,a])=>k==="all"||a.length)
      .map(([k,a])=>[k==="all"?t("all"):k==="done"?t("done"):t("when."+k),String(a.length),a.map(f=>f.id).join(",")]))(\(set.js))
      """
    checks.equal("the filters hold the same fixes (\(name))", filters, script.value(filterScript, lang) as? [[String]] ?? [])
  }

  func flat(_ plan: RemovalPlan?) -> [String] {
    guard let plan else { return [] }
    let text = report.removalText(plan, l)
    return [
      text.title, text.why ?? "", text.canDoNow.joined(separator: "|"), text.effect, text.steps.joined(separator: "|"), text.whyNotHere, text.request,
      plan.page.url.absoluteString, plan.ends.map { "\(report.name($0.from, l)) > \(report.name($0.to, l))" } ?? "",
    ]
  }
  let removal = """
    (o=>{const e=o.e||(o.f&&(o.f.edges||[]).map(i=>EID[i]).find(x=>x&&x.kind!=="mail")),f=o.f||(e&&FBE[e.id]),rm=(e&&e.rm)||(f&&f.rm);if(!rm)return [];
    const id=f?f.id:e.id,login=e&&e.kind==="login",key=e&&e.kind==="key",A=e?N[own(login?e.to:e.from)]:null,B=e?N[own(login?e.from:e.to)]:null,what=A?nm(A):rm.what,at=B?nm(B):rm.at;
    const es=f&&f.edges?f.edges.map(i=>EID[i]).filter(Boolean):e?[e]:[],means=[...new Set(es.flatMap(x=>x.kind==="mail"?[t("readMail")]:(tx(x,"means")||[])))];
    return [login?t("rmTitleLogin",what,at):key?t("rmTitleKey",what,at):t("rmTitle",what,at),f?tx(f,"say")||tx(f,"why"):"",login?"":means.map(cap).join("|"),
    login?t("rmEffectLogin",what,at):key?t("rmEffectKey"):t("rmEffect",what,at),
    [rm.exact?t("selfExact",what,at):t("selfList",what,at),rm.press?t("press",rm.press):t("pressAny",what),t("selfDone")].join("|"),t("whyNot",at),t("reqRm",id),rm.url,
    A&&B?nm(login?B:A)+" > "+nm(login?A:B):""]})
    """
  let edges = report.map.edges.filter { $0.removal != nil }
  checks.equal(
    "\(edges.count) connections are removed the same way (\(lang.rawValue))", edges.map { flat(report.removalPlan(edge: $0.id, finding: nil)) },
    script.value("D.edges.filter(e=>e.rm).map(e=>\(removal)({e}))", lang) as? [[String]] ?? [])
  checks.equal(
    "every fix about a connection leads to the same removal (\(lang.rawValue))", report.map.findings.map { flat(report.removalPlan(edge: nil, finding: $0.id)) },
    script.value("D.findings.map(f=>\(removal)({f}))", lang) as? [[String]] ?? [])

  let closing = report.services.map { node in
    [
      l.fixes.closeTitle(report.name(node, l)), node.close?.url.absoluteString ?? "", node.close?.level.flatMap(l.fixes.howHard) ?? "",
      node.close?.note ?? "", report.site(node)?.absoluteString ?? "", report.leftoverSignIns(node).map { "\($0.account.id.raw):\($0.edge.raw)" }.joined(separator: ","),
    ]
  }
  let closingScript = """
    SVC.map(n=>{const c=n.close||{};return [t("closeT",nm(n)),c.url||"",c.level?t("closeLv."+c.level):"",c.note||"",n.domain&&/^[a-z0-9.-]+$/.test(n.domain)?"https://"+n.domain:"",
    conn(n.id).inn.filter(it=>it.kind==="signin"&&irm(it)).map(it=>it.other.id+":"+irm(it).id).join(",")]})
    """
  checks.equal("every account is closed the same way (\(lang.rawValue))", closing, script.value(closingScript, lang) as? [[String]] ?? [])

  guard lang == .en else { return }
  var ticked = report
  ticked.ticked = Set(report.map.findings.filter { $0.severity == .high }.map(\.id))
  checks.equal("a filter with nothing left in it is not offered", ticked.fixFilters, [.all, .open(.medium), .open(.low), .done])
  checks.check("a removal without an item is no plan", report.removalPlan(edge: "gone", finding: "gone") == nil)
  checks.equal(
    "the plan leaves out the line written for an agent",
    FixPlanText.forReader("Fix:    Make ~/.npmrc private  [c3]\nDoes:   makes it private\nNext:   ask the user. After a clear yes"),
    "Fix:    Make ~/.npmrc private  [c3]\nDoes:   makes it private")
}
