import AccessLensCore
import Foundation

let servicesWords: [WordCase] = [
  WordCase("svcT") { $0.services.title },
  WordCase("svcNote") { $0.services.note },
  WordCase("vList") { $0.services.listSection },
  WordCase("vConn") { $0.services.connectionsSection },
  WordCase("vSign") { $0.services.signInSection },
  WordCase("all") { $0.services.all },
  WordCase("find") { $0.services.find },
  WordCase("order") { $0.services.orderLabel },
  WordCase("cSvc") { $0.services.serviceColumn },
  WordCase("cLast") { $0.lastUsed },
  WordCase("cDo") { $0.services.whatToDo },
  WordCase("whenT") { $0.services.whenTitle },
  WordCase("whenNote", [true]) { $0.services.whenNote(historyRead: true) },
  WordCase("whenNote", [false]) { $0.services.whenNote(historyRead: false) },
  WordCase("nothing") { $0.services.nothingMatches },
  WordCase("guess") { $0.services.guessed },
  WordCase("rmSigninShort") { $0.services.removeSignIn },
  WordCase("fallsT", ["GitHub"]) { $0.services.whatFalls("GitHub") },
  WordCase("connNote") { $0.services.connectionsNote },
  WordCase("th.from") { $0.services.fromColumn },
  WordCase("th.to") { $0.services.toColumn },
  WordCase("th.access") { $0.services.accessColumn },
  WordCase("th.last") { $0.lastUsed },
  WordCase("empty") { $0.services.emptyMap },
  WordCase("signNote") { $0.services.signInNote },
  WordCase("ths.acct") { $0.services.accountColumn },
  WordCase("ths.with") { $0.services.signInWith },
  WordCase("ths.second") { $0.services.secondStep },
  WordCase("ths.offers") { $0.services.offersColumn },
  WordCase("ths.last") { $0.lastUsed },
  WordCase("off") { $0.services.off },
  WordCase("notSeen") { $0.services.notSeen },
  WordCase("sameAs", ["Google"]) { $0.services.sameAs("Google") },
  WordCase("seenHist", ["Dec 19, 2026"]) { $0.services.seenInHistory("Dec 19, 2026") },
  WordCase("seenHist", [""]) { $0.services.seenInHistory("") },
  WordCase("password") { $0.services.password },
  WordCase("inVault") { $0.services.inVault },
  WordCase("inBrowser") { $0.services.inBrowser },
  WordCase("viaSign", ["Google"]) { $0.services.through("Google") },
  WordCase("offerNone") { $0.services.offersNothing },
  WordCase("how") { $0.services.how },
  WordCase("openSet") { $0.services.openSettings },
  WordCase("smallAcc", [4]) { $0.services.showSmall(4) },
  WordCase("holds") { $0.services.holds },
  WordCase("verdictL") { $0.services.whatToDo },
  WordCase("signWith") { $0.services.signInWith },
  WordCase("second") { $0.services.secondStep },
  WordCase("inT") { $0.services.inbound },
  WordCase("outT") { $0.services.outbound },
]
  + ServiceOrder.allCases.map { order in WordCase("ord.\(order.rawValue)") { $0.services.order(order) } }
  + UseBucket.allCases.map { bucket in WordCase("bucket.\(bucket.rawValue)") { $0.services.bucket(bucket) } }
  + ["passkey", "key", "app", "prompt", "sms", "yes"].map { kind in WordCase("kind.\(kind)") { $0.services.stepKind(kind) } }
  + ["totp", "u2f", "sms", "call", "email", "custom-software", "custom-hardware"].map { kind in
    WordCase("offer.\(kind)") { $0.services.offer(kind) }
  }
  + ["instead of a password", "as the second step"].map { use in WordCase("passkeyAs.\(use)") { $0.services.passkeyUse(use) } }

func servicesChecks(_ checks: Checks, _ script: ReportScript, _ report: Report, _ lang: Lang) {
  compareServices(checks, script, report, lang, "the sample")
  guard let skill = AppEnvironment.live().bundledSkill, let map = try? MapParser.parse(Data(oddMap.utf8)),
    let odd = ReportScript(report: skill.appendingPathComponent("assets/report.html"), mapJSON: oddMap)
  else { return checks.check("the map of rare cases loads (\(lang.rawValue))", false) }
  compareServices(checks, odd, Report(map), lang, "rare cases")
}

private func compareServices(_ checks: Checks, _ script: ReportScript, _ report: Report, _ lang: Lang, _ name: String) {
  let l = L(lang)
  let label = "(\(name), \(lang.rawValue))"
  func strings(_ expression: String) -> [String] {
    script.value(expression, lang) as? [String] ?? ["no answer: \(script.problem ?? "not a list of strings")"]
  }
  let pair = "\" / \""

  let compare = "const by=(a,b)=>nm(a).localeCompare(nm(b),loc()),VO={stop:0,check:1,keep:2,unknown:3};"
  let orders = """
    {rec:(a,b)=>VO[a.verdict]-VO[b.verdict]||b.crit-a.crit||(a.last||"9").localeCompare(b.last||"9")||by(a,b),\
    old:(a,b)=>(a.last||"9").localeCompare(b.last||"9")||by(a,b),new:(a,b)=>(b.last||"").localeCompare(a.last||"")||by(a,b),az:by}
    """
  for order in ServiceOrder.allCases {
    checks.equal(
      "services in the same order, \(order.rawValue) \(label)", report.services(matching: ServiceQuery(order: order), l).map(\.id.raw),
      strings("(()=>{\(compare)return SVC.slice().sort((\(orders))[\"\(order.rawValue)\"]).map(n=>n.id)})()"))
  }
  let filters: [(String, ServiceQuery)] = [
    ("stop", ServiceQuery(verdict: .stop)), ("old and check", ServiceQuery(verdict: .check, bucket: UseBucket.none)),
    ("text", ServiceQuery(text: " GIT ")), ("address", ServiceQuery(text: ".example")), ("no match", ServiceQuery(text: "zzz")),
  ]
  for (title, query) in filters {
    checks.equal(
      "the same services match, \(title) \(label)", Set(report.services(matching: query, l).map(\.id.raw)),
      Set(strings(
        """
        (()=>{const fv="\(query.verdict?.rawValue ?? "all")",fb="\(query.bucket?.rawValue ?? "")",fq="\(query.text)".trim().toLowerCase();\
        return SVC.filter(n=>(fv==="all"||n.verdict===fv)&&(!fb||n.bucket===fb)&&(!fq||nm(n).toLowerCase().includes(fq)||(n.domain||"").includes(fq))).map(n=>n.id)})()
        """)))
  }
  checks.equal(
    "the same counts beside the filters \(label)",
    ["all:\(report.serviceCount(nil))"] + report.serviceVerdicts.map { "\($0.rawValue):\(report.serviceCount($0))" },
    strings(
      "[\"all:\"+SVC.length,...[\"stop\",\"check\",\"keep\",\"unknown\"].map(k=>[k,SVC.filter(n=>n.verdict===k).length]).filter(x=>x[1]).map(x=>x.join(\":\"))]"))
  checks.equal(
    "the same groups by last use \(label)", report.useCounts.map { "\(l.services.bucket($0.bucket)) \($0.count) \(Int(($0.share * 1000).rounded()))" },
    strings(
      "(()=>{const bk=D.stats.buckets,mx=Math.max(1,...bk.map(x=>x.n));return bk.map(x=>t(\"bucket.\"+x.key)+\" \"+x.n+\" \"+Math.round(1000*x.n/mx))})()"))
  checks.equal(
    "every row says the same \(label)",
    report.services.map { node in
      let use = report.lastUse(of: node, l)
      let dot = report.recency(of: node).map { String(Int(($0 * 1000).rounded())) } ?? "-"
      return [report.serviceSummary(node, l), use.title, use.detail, dot, l(node.reason) ?? "", String(report.opensOthers(node.id))].joined(separator: " / ")
    },
    strings(
      """
      SVC.map(n=>{const d=daysAgo(n.last);return [(tx(n,"facts")||[]).join(" · ")||(n.guess?t("guess"):""),n.last?rel(n.last):t("noRecord"),\
      (n.last?tx(n,"last_how"):tx(n,"trace"))||"",d==null?"-":String(Math.round(1000-1000*Math.min(d,1095)/1095)),tx(n,"reason")||"",\
      String(!!(R[n.id]&&hits(R[n.id]).length))].join(\(pair))})
      """))
  checks.equal(
    "every row offers the same action \(label)",
    report.services.map { node in
      switch report.serviceAction(node, l) {
      case .removeAccess(let edge): "\(l.removeAccess) \(edge.raw)"
      case .removeSignIn(let edge): "\(l.services.removeSignIn) \(edge.raw)"
      case .closeAccount: l.closeAccount
      case .seeFix(let fix): "\(l.seeFix) \(fix.raw)"
      case .openPage(let url, let label): "\(label) \(url.absoluteString)"
      case nil: ""
      }
    },
    strings(
      """
      SVC.map(n=>{const cs=conn(n.id),stop=n.verdict==="stop",rmIt=stop?cs.out.concat(cs.inn).find(it=>it.kind==="access"&&irm(it)&&ifix(it)):null,\
      sg=stop&&!n.password?cs.inn.find(it=>it.kind==="signin"&&irm(it)):null;\
      return rmIt?t("rmAccess")+" "+irm(rmIt).id:sg?t("rmSigninShort")+" "+irm(sg).id:n.type==="service"&&stop?t("closeBtn")\
      :n.fix&&D.findings.some(f=>f.id===n.fix)?t("seeFix")+" "+n.fix:n.act&&n.act.url?(typeof tx(n,"act")==="string"?tx(n,"act"):n.act.label)+" "+n.act.url:""})
      """))
  checks.equal(
    "every sheet lists the same connections \(label)",
    report.services.map { node in
      let links = report.connections(of: node.id)
      return [links.inbound, links.outbound].map { side in
        report.ordered(side, l).map { "\(report.name($0.other, l)), \(report.subtitle($0, l)), \($0.removal?.edge.id.raw ?? ($0.other.type.isReal ? l.view : ""))" }
          .joined(separator: " | ")
      }.joined(separator: " / ") + " \(report.canClose(node))"
    },
    strings(
      """
      SVC.map(n=>["inn","out"].map(s=>conn(n.id)[s].slice().sort((a,b)=>LV[b.level]-LV[a.level]||nm(a.other).localeCompare(nm(b.other),loc()))\
      .map(it=>nm(it.other)+", "+isub(it)+", "+(irm(it)?irm(it).id:real(it.other)?t("view"):"")).join(" | ")).join(\(pair))+" "+(n.type==="service"&&!!(n.close||n.verdict==="stop")))
      """))
  checks.equal(
    "the same table of connections \(label)",
    report.connectionLines(l).map {
      [$0.edge.id.raw, $0.fromName, $0.toName, $0.access, $0.tone?.rawValue ?? "ok", $0.what, $0.lastUsed, String($0.edge.removal != nil)].joined(separator: " / ")
    },
    strings(
      """
      D.edges.filter(e=>["login","grant","mail","ci","key"].includes(e.kind)&&e.level!=="identity"&&N[own(e.from)]&&N[own(e.to)])\
      .sort((a,b)=>(b.rm?1:0)-(a.rm?1:0)||nm(N[own(a.to)]).localeCompare(nm(N[own(b.to)]),loc())||nm(N[a.from]).localeCompare(nm(N[b.from]),loc()))\
      .map(e=>[e.id,nm(N[e.from]),nm(N[own(e.to)])+(e.limited?" ("+e.limited.replace(/\\/$/,"")+")":""),e.kind==="login"?t("signsIn"):e.unknown?t("notChecked"):t("level."+e.level),\
      e.kind==="login"?"ok":cls(e.level),e.kind==="mail"?cap(t("readMail")):(tx(e,"means")||[]).map(cap).join(LANG==="ja"?"、":"; ")||(tx(e,"labels")||[]).join(", ")\
      ||(N[e.from].type==="key"?kfile(N[e.from]):"")||"",e.last_used?rel(e.last_used):"",String(!!e.rm)].join(\(pair)))
      """))
  checks.equal(
    "the same table of sign-ins \(label)",
    report.map.signIn.map { row in
      let step = report.secondStep(row, l)
      let state = step.state == .on ? "on" : step.state == .off ? "off" : ""
      return [
        report.signInName(row), report.signInMethods(row, l), state, step.title, step.detail, report.secondStepsOffered(row, l),
        row.last == nil ? "" : report.clock.relative(row.last, l), String(row.minor),
      ].joined(separator: " / ")
    },
    strings(
      """
      D.signin.map(x=>[x.name+(x.note?" ("+x.note+")":""),\
      [x.password?t("password")+(x.password==="vault"?t("inVault"):t("inBrowser")):null,x.also?t("viaSign",x.also):null].filter(Boolean).join(LANG==="ja"?"、":", "),\
      ...(x.second==="off"?["off",t("off"),""]:x.second==="unknown"?["",t("notSeen"),x.hint?tx(x,"hint"):""]:x.second==="covered"?["",t("sameAs",x.also),""]\
      :["on",t("kind."+x.second)||t("kind.yes"),x.sure?"":t("seenHist",x.seen?day(x.seen):"")]),\
      x.offers==null&&!x.passkey?"":x.passkey?t("kind.passkey")+(LANG==="ja"?"（":", ")+(t("passkeyAs")[x.passkey]||x.passkey)+(LANG==="ja"?"）":"")\
      :x.offers.length?x.offers.map(o=>t("offer")[o]||o).join(LANG==="ja"?"、":", "):t("offerNone"),x.last?rel(x.last):"",String(!!x.minor)].join(\(pair)))
      """))
}

private let oddMap = """
  {"generated":"2026-12-31T00:00:00Z","nodes":[
  {"id":"github","type":"account","name":"GitHub","note":"home","crit":5,"domain":"github.com","verdict":"keep","bucket":"month","last":"2026-12-30","last_how":"account activity","facts":["One fact","Another"],"ja":{"facts":["事実"],"last_how":"操作あり"}},
  {"id":"github2","type":"account","name":"GitHub","note":"work","crit":5,"domain":"github.com","verdict":"check","bucket":"none","trace":"its key file last changed in Jan 2027","facts":[]},
  {"id":"google","type":"account","name":"Google","crit":5,"verdict":"stop","bucket":"old","last":"2020-01-01","facts":[]},
  {"id":"google#inbox","type":"inbox","name":"Gmail inbox","crit":5,"facts":[],"ja":{"name":"Gmailの受信トレイ"}},
  {"id":"eclair","type":"service","name":"éclair.example","crit":2,"domain":"eclair.example","verdict":"stop","bucket":"old","last":"2022-01-01","facts":[],"close":{"url":"https://eclair.example/close"}},
  {"id":"zebra","type":"service","name":"Zebra","crit":2,"verdict":"stop","bucket":"old","last":"2022-01-01","password":"vault","facts":[]},
  {"id":"apple","type":"service","name":"apple 10","crit":2,"verdict":"unknown","bucket":"none","guess":true,"facts":[]},
  {"id":"apple9","type":"service","name":"Apple 9","crit":2,"verdict":"unknown","bucket":"none","facts":[],"act":{"label":"Open settings","url":"https://apple.example/"},"ja":{"act":"設定を開く"}},
  {"id":"one","type":"service","name":"1Password","crit":4,"verdict":"keep","bucket":"two","last":"2025-06-01","facts":[],"fix":"gone","act":{"label":"No link"}},
  {"id":"dash","type":"service","name":"a-b.example","crit":2,"verdict":"check","bucket":"none","facts":[],"fix":"f1"},
  {"id":"dash2","type":"service","name":"ab.example","crit":2,"verdict":"check","bucket":"year","last":"2026-05-01T10:00:00Z","facts":[]},
  {"id":"kanji","type":"service","name":"銀行","crit":3,"verdict":"keep","bucket":"quarter","last":"2026-11-01","facts":[]},
  {"id":"kana","type":"service","name":"あおぞら","crit":3,"verdict":"keep","bucket":"quarter","last":"2026-11-01","facts":[]},
  {"id":"kata","type":"service","name":"アイス","crit":3,"verdict":"keep","bucket":"quarter","last":"2026-11-01","facts":[]},
  {"id":"key:1","type":"key","name":"A key","crit":1,"note":"~/.env","places":["~/.env","~/b","~/c"],"facts":[]},
  {"id":"key:2","type":"key","name":"Another key","crit":1,"facts":[]},
  {"id":"pkg:1","type":"package","name":"some/action","crit":1,"facts":[]}],
  "edges":[
  {"id":"e1","from":"zebra","to":"google#inbox","kind":"mail","level":"read","last_used":"2024-06-01","rm":{"url":"https://a.example/"}},
  {"id":"e2","from":"zebra","to":"google","kind":"grant","level":"write","means":["change files","read mail"],"ja":{"means":["ファイルの変更"]},"rm":{"url":"https://a.example/"}},
  {"id":"e3","from":"google","to":"eclair","kind":"login","level":"full","rm":{"url":"https://b.example/"}},
  {"id":"e4","from":"google","to":"zebra","kind":"login","level":"full"},
  {"id":"e5","from":"dash","to":"github","kind":"grant","level":"read","unknown":true,"limited":"home/"},
  {"id":"e6","from":"dash","to":"github","kind":"grant","level":"admin","labels":["account home","more"],"limited":"home/shop"},
  {"id":"e7","from":"dash2","to":"github","kind":"grant","level":"identity"},
  {"id":"e8","from":"key:1","to":"github2","kind":"key","level":"full"},
  {"id":"e9","from":"key:2","to":"github2","kind":"key","level":"write"},
  {"id":"e10","from":"github","to":"kanji","kind":"ci","level":"write","labels":["A_KEY"]},
  {"id":"e11","from":"github","to":"missing","kind":"ci","level":"write"},
  {"id":"e12","from":"pkg:1","to":"github","kind":"grant","level":"write","means":["run inside builds"]},
  {"id":"e13","from":"github","to":"kana","kind":"login","level":"full"},
  {"id":"e14","from":"github","to":"kata","kind":"login","level":"full"}],
  "findings":[{"id":"f1","severity":"low","title":"A fix","edges":["e1"]}],
  "ranking":[{"id":"google","reach":[{"id":"eclair","level":"full"}]},{"id":"apple","reach":[{"id":"key:1","level":"full"}]}],
  "signin":[
  {"id":"google","name":"Google","second":"off","sure":true,"offers":["totp","u2f","unheard-of"],"doc":"https://g.example/"},
  {"id":"github","name":"GitHub","note":"home","second":"passkey","sure":false,"seen":"2026-12-19","passkey":"as the second step","offers":["sms"],"last":"2026-12-30"},
  {"id":"github2","name":"GitHub","note":"work","second":"unknown","hint":"Look under Settings","ja":{"hint":"設定を確認"},"password":"vault","also":"Google"},
  {"id":"eclair","name":"éclair.example","second":"covered","also":"Google","offers":[]},
  {"id":"zebra","name":"Zebra","second":"newer-kind","sure":false,"password":"browser","minor":true,"passkey":"in a new way"},
  {"id":"apple","name":"apple 10","second":"yes","sure":true,"minor":true}],
  "stats":{"buckets":[{"key":"month","n":1},{"key":"quarter","n":0},{"key":"old","n":3}],"history":false}}
  """
