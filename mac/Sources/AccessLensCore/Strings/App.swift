import Foundation

extension L {
  public var welcomeTitle: String { pick("See everything that can reach your accounts", "アカウントに届くものを、すべて見える化") }
  public var welcomeText: String {
    pick(
      "Access Lens asks your AI agent to take stock of this Mac: the keys stored on it, the apps connected to your accounts, and how you sign in. Then it shows what a hack of any one of them would open, and what to fix first.",
      "Access Lens は AI エージェントを使って、この Mac を棚卸しします。保存されているキー、アカウントに連携しているアプリ、サインインの方法を調べ、どれか 1 つが侵害されたときに何が開いてしまうか、まず何を直すべきかを示します。")
  }
  public var getStarted: String { pick("Get started", "はじめる") }
  public var seeSample: String { pick("See a sample report", "サンプルのレポートを見る") }
  public var openLastReport: String { pick("Open your report", "レポートを開く") }
  public var pointLocalTitle: String { pick("Runs on this Mac", "この Mac の中で動作") }
  public var pointLocalText: String {
    pick("The scanner ships inside the app. There is no Access Lens server.", "スキャナーはアプリに含まれています。Access Lens のサーバーはありません。")
  }
  public var pointConsentTitle: String { pick("You choose what is read", "読み取る対象はあなたが選択") }
  public var pointConsentText: String {
    pick("Every source is listed, with what it reads and contacts, before anything runs.", "実行の前に、すべての対象と、読み取る内容・通信先を表示します。")
  }
  public var pointReadOnlyTitle: String { pick("A scan changes nothing", "スキャンは何も変更しません") }
  public var pointReadOnlyText: String {
    pick("It only reads. A fix runs only after you approve its plan.", "読み取るだけです。修正は、計画を承認してから実行します。")
  }

  public var chooseAgentTitle: String { pick("Choose your AI agent", "AI エージェントを選ぶ") }
  public var chooseAgentText: String {
    pick(
      "The agent runs the scan commands on this Mac and writes your summary. Its provider receives what those commands print: service names, account details, permissions, paths and activity. Detected credentials are withheld, but filters can miss secrets.",
      "エージェントはこの Mac でスキャンのコマンドを実行し、要約を作成します。コマンドの出力（サービス名、アカウントの詳細、権限、パス、アクティビティ）はエージェントの提供元に送信されます。検出した認証情報は伏せますが、見落とす場合があります。")
  }
  public func agentInstalled(_ version: String?) -> String {
    pick("Installed" + (version.map { " · \($0)" } ?? ""), "インストール済み" + (version.map { " · \($0)" } ?? ""))
  }
  public var agentMissing: String { pick("Not installed", "未インストール") }
  public var howToInstall: String { pick("How to install", "インストール方法") }
  public func outputGoesTo(_ provider: String) -> String { pick("Scan output goes to \(provider)", "スキャンの出力は \(provider) に送信されます") }
  public var noAgentFound: String {
    pick(
      "No supported agent was found on this Mac. Install one, sign in to it in Terminal, then look again.",
      "対応するエージェントがこの Mac に見つかりません。インストールして Terminal でサインインしてから、もう一度確認してください。")
  }
  public var lookAgain: String { pick("Look again", "再確認") }
  public func pythonFound(_ version: String) -> String { pick("Python \(version) found", "Python \(version) を検出") }
  public var pythonMissing: String {
    pick(
      "Python \(PythonInstall.minimumVersionText) or newer is needed and was not found. Install Apple's Command Line Tools (run xcode-select --install in Terminal) or Python from python.org, then look again.",
      "Python \(PythonInstall.minimumVersionText) 以降が必要ですが、見つかりません。Apple の Command Line Tools（Terminal で xcode-select --install を実行）または python.org の Python をインストールしてから、再確認してください。")
  }
  public var continueLabel: String { pick("Continue", "続ける") }
  public var back: String { pick("Back", "戻る") }
  public var looking: String { pick("Looking for your agents…", "エージェントを探しています…") }

  public var consentTitle: String { pick("Choose what to scan", "スキャンする対象を選ぶ") }
  public func consentText(_ provider: String) -> String {
    pick(
      "Access Lens runs Python on this Mac and has no server of its own. \(provider) can receive service names, account details, permissions, paths and activity from the scan's output. The scripts withhold detected credentials, but filters can miss secrets. The report stays in a private folder on this Mac. Checks can include work data, so choose the sources you are authorized to check and to share with \(provider).",
      "Access Lens はこの Mac 上で Python を実行し、独自のサーバーを持ちません。スキャンの出力に含まれるサービス名、アカウントの詳細、権限、パス、アクティビティは \(provider) に送信されることがあります。スクリプトは検出した認証情報を伏せますが、見落とす場合があります。レポートはこの Mac の非公開フォルダに保存されます。仕事のデータが含まれることがあるため、確認する権限があり、\(provider) と共有してよい対象を選んでください。")
  }
  public var fullAudit: String { pick("Full audit, recommended", "フル監査（推奨）") }
  public var selectAll: String { pick("Select everything", "すべて選択") }
  public var contactsNothing: String { pick("Contacts nothing", "通信なし") }
  public func contactsLabel(_ who: String) -> String { pick("Contacts \(who)", "通信先：\(who)") }
  public var mailNotInApp: String {
    pick(
      "Not in the app yet. Mail search needs a mail tool inside your agent. Run it through the Access Lens skill there, and its results join this report at the next scan.",
      "アプリではまだ利用できません。メール検索にはエージェント側のメールツールが必要です。エージェントで Access Lens スキルを使って実行すると、次回のスキャンでこのレポートに反映されます。")
  }
  public func inventoryAdds(_ path: String) -> String {
    pick("Results are added to the inventory you already have in \(path).", "結果は、\(path) にある既存のインベントリに追加されます。")
  }
  public func inventoryNew(_ path: String) -> String { pick("The inventory is kept in \(path).", "インベントリは \(path) に保存されます。") }
  public var startFresh: String { pick("Start a fresh inventory instead", "新しいインベントリで始める") }
  public var startScan: String { pick("Start scan", "スキャンを開始") }
  public func sourcesChosen(_ n: Int, _ of: Int) -> String { pick("\(n) of \(of) sources", "\(of) 件中 \(n) 件の対象") }
  public var groupMac: String { pick("On this Mac", "この Mac") }
  public var groupBrowsers: String { pick("Browsers", "ブラウザ") }
  public var groupAccounts: String { pick("Your accounts", "アカウント") }
  public var groupOnline: String { pick("Public lists and extras", "公開リストとその他") }

  public var checkingScanner: String { pick("Checking the scanner", "スキャナーを確認しています") }
  public var checkingScannerNote: String {
    pick("It tests itself on a made-up home folder before it reads yours. This takes about half a minute the first time.", "あなたのデータを読む前に、作り物のホームフォルダで自己テストを行います。初回は 30 秒ほどかかります。")
  }
  public func scanningWith(_ agent: String) -> String { pick("Scanning with \(agent)", "\(agent) でスキャン中") }
  public var startingAgent: String { pick("Starting your agent", "エージェントを起動しています") }
  public var cancelScan: String { pick("Cancel scan", "スキャンを中止") }
  public var scanComplete: String { pick("Scan complete", "スキャンが完了しました") }
  public var scanPartial: String { pick("Scan finished with gaps", "スキャンは一部未完了で終了しました") }
  public var scanFailed: String { pick("The scan did not finish", "スキャンを完了できませんでした") }
  public var scanCancelled: String { pick("Scan cancelled", "スキャンを中止しました") }
  public var scanCancelledNote: String { pick("Nothing was changed. What was already read stays in your inventory.", "何も変更していません。読み取り済みの内容はインベントリに残ります。") }
  public var viewReport: String { pick("View report", "レポートを見る") }
  public var tryAgain: String { pick("Try again", "もう一度試す") }
  public func signInHint(_ agent: String, _ command: String) -> String {
    pick(
      "If \(agent) is not signed in, open Terminal, run \(command) and sign in. Then try again.",
      "\(agent) にサインインしていない場合は、Terminal で \(command) を実行してサインインしてから、もう一度お試しください。")
  }
  public func strayCommands(_ agent: String, tried: Int, refused: Int) -> String {
    let first = pick(
      tried == 1 ? "\(agent) tried 1 command that was not in the plan." : "\(agent) tried \(tried) commands that were not in the plan.",
      "\(agent) は、計画にないコマンドを \(tried) 件実行しようとしました。")
    guard refused > 0 else { return first }
    let second = pick(
      refused >= tried ? (tried == 1 ? "It was refused." : "All of them were refused.") : "\(refused) of them were refused.",
      refused >= tried ? "すべて拒否されました。" : "そのうち \(refused) 件は拒否されました。")
    return pick("\(first) \(second)", first + second)
  }
  public var didNotRun: String { pick("Did not run", "未実行") }
  public var stepFailed: String { pick("Failed", "失敗") }
  public func elapsed(_ seconds: Int) -> String {
    let m = seconds / 60, s = seconds % 60
    return pick(m > 0 ? "\(m) min \(s) s" : "\(s) s", m > 0 ? "\(m) 分 \(s) 秒" : "\(s) 秒")
  }
  public func statServices(_ n: Int) -> String { pick(n == 1 ? "service or account" : "services and accounts", "サービスとアカウント") }
  public func statFixes(_ n: Int) -> String { pick(n == 1 ? "thing to fix" : "things to fix", "修正すべき項目") }
  public func statConnections(_ n: Int) -> String { pick(n == 1 ? "connection" : "connections", "連携") }

  public var scanAgain: String { pick("Scan again", "再スキャン") }
  public var newScan: String { pick("Scan this Mac", "この Mac をスキャン") }
  public func lastScanned(_ when: String) -> String { pick("Scanned \(when)", "\(when) にスキャン") }
  public var sampleBadge: String { pick("Sample data", "サンプルデータ") }
  public var sampleNote: String {
    pick("This is a made-up report. Scan this Mac to see your own.", "これは作り物のレポートです。この Mac をスキャンすると、あなたのレポートが表示されます。")
  }
  public var privacyButton: String { pick("Stays on this Mac", "この Mac の中だけ") }
  public var language: String { pick("Language", "言語") }
  public var fromYourAgent: String { pick("From your agent", "エージェントからの要約") }
  public func summaryBy(_ agent: String, _ when: String) -> String { pick("\(agent), \(when)", "\(agent)・\(when)") }
  public var showMore: String { pick("Show more", "続きを表示") }
  public var showLess: String { pick("Show less", "折りたたむ") }

  public func skillIsAt(_ folder: String) -> String {
    pick("The Access Lens skill is in \(folder). Read its SKILL.md first.", "access-lens スキルは \(folder) にあります。最初に SKILL.md を読んでください。")
  }
  public func inventoryIsAt(_ folder: String) -> String {
    pick(
      "Set ACCESS_LENS_OUT=\(folder) so the scripts use my inventory.",
      "スクリプトが私のインベントリを使うよう、ACCESS_LENS_OUT=\(folder) を設定してください。")
  }
  public func recordedNotShown(_ why: String) -> String {
    pick(
      "This was recorded, but the report could not be updated. Scan again to see it.\n\n\(why)",
      "記録しましたが、レポートを更新できませんでした。再スキャンすると反映されます。\n\n\(why)")
  }

  public var lastScanTitle: String { pick("The last scan", "前回のスキャン") }
  public func scanGaps(_ parts: String) -> String {
    pick("These parts did not finish, so the map has gaps: \(parts)", "次の部分が完了しなかったため、マップに抜けがあります：\(parts)")
  }
  public var stillStarting: String {
    pick("Access Lens is still getting ready. Try again in a moment.", "Access Lens はまだ準備中です。少し待ってから、もう一度お試しください。")
  }
  public var fixStillRunning: String {
    pick("Access Lens is still working on a fix. Start the scan when that has finished.", "修正の処理がまだ終わっていません。終わってからスキャンを開始してください。")
  }
  public var quitWhileScanningTitle: String { pick("A scan is running", "スキャンを実行中です") }
  public var quitWhileScanningText: String {
    pick(
      "Quitting stops the scan and your agent. What was already read stays in your inventory.",
      "終了すると、スキャンとエージェントを停止します。読み取り済みの内容はインベントリに残ります。")
  }
  public var stopAndQuit: String { pick("Stop the scan and quit", "スキャンを中止して終了") }
  public var keepScanning: String { pick("Keep scanning", "スキャンを続ける") }
  public var scanSourcesRan: String { pick("Approved sources", "承認した対象") }
  public var scanSourcesLeftOut: String { pick("Left out, so not checked", "対象外（未確認）") }
  public var privacyTitle: String { pick("Your report stays on this Mac", "レポートはこの Mac の中だけにあります") }
  public func agentLimits(_ agent: AgentKind) -> String {
    switch agent {
    case .claudeCode:
      pick(
        "During a scan Claude Code may run the commands you approved. Apart from those it can only read inside the scanner's own folder, which holds the scripts and none of your data. Access Lens starts it without your own Claude Code settings.",
        "スキャン中、Claude Code が実行できるのは承認したコマンドです。それ以外にできるのは、スキャナー自身のフォルダの中を読むことだけです。このフォルダにあるのはスクリプトだけで、あなたのデータはありません。Access Lens は、あなたの Claude Code の設定を読み込まずに起動します。")
    case .codex:
      pick(
        "During a scan Codex works in its own sandbox. It can read files on this Mac and run other commands, but it can change files only in the Access Lens folders and in temporary folders. Access Lens tells it to run only the commands you approved and starts it without your own Codex configuration.",
        "スキャン中、Codex は専用のサンドボックス内で動作します。この Mac のファイルを読んだり、ほかのコマンドを実行したりできますが、変更できるのは Access Lens のフォルダと一時フォルダの中だけです。Access Lens は承認したコマンドだけを実行するよう指示し、あなたの Codex の設定を読み込まずに起動します。")
    }
  }
  public var privacyPoints: [String] {
    [
      pick(
        "The app draws the report from a file in a private folder on this Mac. Opening it loads nothing from the internet and sends nothing anywhere.",
        "アプリは、この Mac の非公開フォルダにあるファイルからレポートを描画します。開くときにインターネットから何も読み込まず、どこにも送信しません。"),
      pick(
        "Keep the inventory private. Filters can miss secrets. Your AI provider receives what the scan commands print and anything you share in chat.",
        "インベントリは非公開で保管してください。機密情報を検出できない場合があります。スキャンのコマンド出力や会話で共有した情報は AI 提供元に送信されます。"),
    ] + AgentKind.allCases.map(agentLimits) + [
      pick(
        "Site icons were saved when the map was built. Nothing is fetched when you open the report.",
        "サイトのアイコンは、マップの作成時に保存したものです。レポートを開くときには何も取得しません。"),
      pick(
        "Links open the provider's own page in your browser. The app never signs in for you, and a fix runs only after you approve its plan.",
        "リンクは提供元のページをブラウザで開きます。アプリが代わりにサインインすることはなく、修正は計画を承認してから実行します。"),
    ]
  }
}
