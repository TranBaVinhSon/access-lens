import Foundation

public struct FixesWords: Sendable {
  let l: L

  public var nothingToFix: String { l.pick("Nothing found to fix so far", "今のところ対応が必要な項目はありません") }
  public func doneOf(_ done: Int, _ all: Int) -> String { l.pick("\(done) of \(all) done", "\(all) 件中 \(done) 件完了") }
  public func filter(_ filter: FixFilter) -> String {
    switch filter {
    case .all: l.pick("All", "すべて")
    case .open(let severity): l.when(severity)
    case .done: l.done
    }
  }
  public var tickNote: String {
    l.pick("Ticking Done only marks it here. The next check confirms it.", "「完了」はこの画面上の印です。次回の確認で確定します。")
  }

  public func effect(_ name: String, _ before: Int, _ after: Int) -> String {
    l.pick("If \(name) is hacked, \(before) → \(after) services at risk.", "\(name) が乗っ取られた場合に危険なサービス：\(before) → \(after) 個")
  }
  public var careful: String {
    l.pick(
      "Something may still depend on the old key. Find out what uses it before you replace it.",
      "古いキーを使っているものが残っているかもしれません。交換する前に、何が使っているか確認してください。")
  }
  public func showThe(_ n: Int) -> String { l.pick("Show the \(n)", "\(n) 件を表示") }
  public var copyCommand: String { l.pick("Copy the command", "コマンドをコピー") }
  public var copyForAgent: String { l.pick("Copy a request for your AI agent", "AIエージェントへの依頼文をコピー") }
  public var showThem: String { l.pick("Show them", "一覧を表示") }
  public func askToExplain(_ id: String) -> String {
    l.pick(
      "Use Access Lens to explain finding \(id). Tell me what could break before any change.",
      "access-lens スキルで対応項目 \(id) の内容と、変更による影響を教えてください。")
  }

  public var yourself: String { l.pick("Do it yourself", "自分で行う") }
  public var letAgent: String { l.pick("Let your AI agent do it", "AIエージェントに任せる") }
  public var askAgent: String { l.pick("Ask your AI agent to explain it", "AIエージェントに説明してもらう") }
  public var copyRequest: String { l.pick("Copy the request", "依頼文をコピー") }

  public func removeTitle(_ what: String, _ at: String) -> String { l.pick("Remove \(what)'s access to \(at)", "\(what) の \(at) へのアクセスを解除") }
  public func removeSignInTitle(_ what: String, _ at: String) -> String {
    l.pick("Stop signing in to \(what) with \(at)", "\(at) での \(what) へのサインインをやめる")
  }
  public func removeKeyTitle(_ what: String, _ at: String) -> String { l.pick("Delete \(what) at \(at)", "\(at) で \(what) を削除") }
  public var canDoNow: String { l.pick("What it can do now", "現在できること") }
  public func removeEffect(_ what: String, _ at: String) -> String {
    l.pick(
      "\(what) stops working with \(at) until you connect it again. Nothing is deleted at \(what), and you can reconnect at any time.",
      "再び連携するまで、\(what) は \(at) と連動しなくなります。\(what) 側のデータは削除されず、いつでも連携し直せます。")
  }
  public func removeSignInEffect(_ what: String, _ at: String) -> String {
    l.pick(
      "You will no longer get into \(what) through \(at). Your account at \(what) stays; signing in with \(at) again reconnects it.",
      "\(at) 経由では \(what) に入れなくなります。\(what) のアカウントは残り、もう一度 \(at) でサインインすれば元に戻ります。")
  }
  public var removeKeyEffect: String {
    l.pick(
      "Anything that still uses this key stops working until it gets a new one. Check what uses it first.",
      "このキーを使っているものは、新しいキーを設定するまで動かなくなります。先に何が使っているか確認してください。")
  }
  public func openOwnPage(_ what: String, _ at: String) -> String {
    l.pick("Open \(what)'s own page at \(at).", "\(at) にある \(what) 専用のページを開きます。")
  }
  public func findInList(_ what: String, _ at: String) -> String {
    l.pick("Open \(at)'s list and find \(what).", "\(at) の一覧を開き、\(what) を探します。")
  }
  public func press(_ button: String) -> String {
    l.pick("Press \"\(button)\" and confirm. The wording can differ.", "「\(button)」を押して確定します（表記は異なる場合があります）。")
  }
  public func pressAny(_ what: String) -> String {
    l.pick(
      "Press Remove, Revoke or Disconnect next to \(what), and confirm.",
      "\(what) の横にある Remove・Revoke・Disconnect（解除・削除）を押して確定します。")
  }
  public var comeBackAndTick: String { l.pick("Come back here and tick Done.", "ここに戻って「完了」にチェックを入れます。") }
  public var agentExplains: String {
    l.pick(
      "Your agent can explain the plan. Review the account and remove access yourself on the provider’s page.",
      "AI エージェントが手順を説明します。アカウントを確認し、提供元のページでご自身で連携を解除してください。")
  }
  public func requestRemoval(_ id: String) -> String {
    l.pick(
      "Use Access Lens to explain removal \(id). Confirm the target with me before I remove access.",
      "access-lens スキルで連携解除 \(id) の手順を説明してください。対象を確認し、私が解除します。")
  }
  public func whyNotHere(_ at: String) -> String {
    l.pick(
      "Why isn't this one click? Access Lens never signs in to your accounts. \(at) only lets an app be removed on its own page, by you.",
      "なぜワンクリックでできないのか：Access Lens があなたのアカウントにサインインすることはありません。\(at) では、アプリの解除は本人が \(at) のページで行う必要があります。")
  }

  public func willDo(_ kind: FixAction.Kind, path: String?) -> String {
    switch kind {
    case .chmod:
      let path = path ?? ""
      return l.pick(
        "Makes \(path) readable by you only. Nothing else changes, and it can be put back.",
        "\(path) を自分だけが読めるようにします。ほかは何も変わらず、元に戻すこともできます。")
    case .awsKeyOff:
      return l.pick(
        "Turns the key off. It is not deleted, so it can be turned on again if something breaks. Delete it on the AWS page after a quiet week.",
        "キーを無効にします。削除はしないので、問題があれば再び有効にできます。1週間ほど問題がなければ、AWSのページで削除してください。")
    case .githubDeployKey:
      return l.pick(
        "Deletes the deploy key from the repository. A server or build that still uses it stops until it gets a new key.",
        "リポジトリからデプロイキーを削除します。まだ使っているサーバーやビルドは、新しいキーを設定するまで止まります。")
    case .githubSSHKey:
      return l.pick(
        "Deletes the SSH key from your GitHub account. The machine that holds it can no longer push or pull.",
        "GitHubアカウントからSSHキーを削除します。そのキーを持つマシンは push も pull もできなくなります。")
    }
  }
  public var agentRuns: String {
    l.pick(
      "Paste this into your AI agent. It shows you the plan, asks once, makes the change, then checks it.",
      "これを AI エージェントに貼り付けてください。計画を示して一度だけ確認し、変更を行い、結果を確かめます。")
  }
  public func requestFix(_ id: String) -> String {
    l.pick(
      "Use Access Lens to help with finding \(id). Show me the target and plan first and wait for my approval.",
      "access-lens スキルで対応項目 \(id) の対象と計画を示し、私の承認を待ってください。")
  }

  public func closeTitle(_ name: String) -> String { l.pick("Close your \(name) account", "\(name) のアカウントを閉じる") }
  public var howHard: String { l.pick("How hard it is", "難しさ") }
  /// The public directory's rating of how hard an account is to close. Nil for a rating this version does not know.
  public func howHard(_ level: String) -> String? {
    switch level {
    case "easy": l.pick("Easy: a button on the site", "かんたん：サイト上のボタンで完了")
    case "medium": l.pick("Takes a few extra steps", "いくつか追加の手順が必要")
    case "hard": l.pick("You have to ask their support", "サポートへの依頼が必要")
    case "limited": l.pick("Only part of it can be removed", "一部しか削除できない")
    case "impossible": l.pick("They don't offer full deletion", "完全な削除は提供されていない")
    default: nil
    }
  }
  public var closeSource: String { l.pick("From the JustDeleteMe directory (in English):", "JustDeleteMe ディレクトリより（英語）：") }
  public var openClosingPage: String { l.pick("Open the page for closing it", "退会ページを開く") }
  public var openSite: String { l.pick("Open the site", "サイトを開く") }
  public var noClosingLink: String {
    l.pick(
      "No direct link is known. Open the site and look under Account or Settings for Delete account.",
      "直接のリンクは分かっていません。サイトを開き、アカウントまたは設定の中で「アカウント削除」を探してください。")
  }
  public var closeAfterwards: String {
    l.pick(
      "Afterwards, remove its saved password from your browser or password manager.",
      "そのあと、ブラウザやパスワードマネージャーに保存したパスワードも削除してください。")
  }
  public var closeAlsoRemove: String {
    l.pick("It is also connected here. Remove these too:", "次の連携も残っています。あわせて解除してください：")
  }
  public var closeWithAgent: String {
    l.pick(
      "Your AI agent can open the right page and walk you through it. The last button is yours to press.",
      "AIエージェントが該当ページを開いて手順を案内します。最後のボタンはご自身で押してください。")
  }
  public var requestClosing: String {
    l.pick(
      "Use Access Lens to guide me through closing a personal account. Ask me which service and let me confirm it myself.",
      "access-lens スキルで個人アカウントの退会手順を案内してください。サービス名を私に尋ね、最後の確認は私に任せてください。")
  }
  public var lookUpClosing: String {
    l.pick(
      "Scan again with Public lists turned on to get direct links for closing accounts.",
      "「公開リスト」を含めて再スキャンすると、退会ページへの直接リンクが表示されます。")
  }

  public var letAppDoIt: String { l.pick("Let Access Lens do it", "Access Lens に任せる") }
  public var planTitle: String { l.pick("The plan, from the scanner (in English)", "スキャナーが示す計画（英語）") }
  public var loadingPlan: String { l.pick("Preparing the plan. Nothing is changed yet.", "計画を準備しています。まだ何も変更していません。") }
  public var planFailed: String { l.pick("The plan could not be prepared. Nothing was changed.", "計画を準備できませんでした。何も変更していません。") }
  public var runFix: String { l.pick("Make this change", "この変更を実行") }
  public var running: String { l.pick("Making the change and updating your map…", "変更を行い、マップを更新しています…") }
  public var runDone: String { l.pick("What was done", "実行した内容") }
  public var changedNotShown: String {
    l.pick(
      "The change was made, but the report could not be updated. Do not run it again. Scan again to see it.",
      "変更は完了しましたが、レポートを更新できませんでした。もう一度実行せず、再スキャンして確認してください。")
  }
  public var mayHaveChanged: String {
    l.pick(
      "This was stopped before it finished, so the change may or may not have been made. Do not run it again. Look at the page to see where it stands, then scan again.",
      "完了する前に停止したため、変更が行われたかどうかは分かりません。もう一度実行せず、ページで状態を確認してから再スキャンしてください。")
  }
  public var runFailed: String {
    l.pick("This did not finish. Read the message before you try again.", "完了できませんでした。メッセージを確認してから、もう一度お試しください。")
  }
  public func runAfter(canBeUndone: Bool) -> String {
    canBeUndone
      ? l.pick(
        "The next scan confirms it. To put it back, take away its Done tick in To do.",
        "次回のスキャンで確定します。元に戻すには、「やること」で「完了」のチェックを外してください。")
      : l.pick("The next scan confirms it.", "次回のスキャンで確定します。")
  }
  public var offTheMap: String { l.pick("This is no longer on your map.", "この項目は、もうマップにありません。") }
  public var cancel: String { l.pick("Cancel", "キャンセル") }
  public var takeBackTitle: String { l.pick("Take back the Done mark?", "「完了」を取り消しますか？") }
  public var takeBack: String { l.pick("Take it back", "取り消す") }
  public func takeBackNote(_ kind: FixAction.Kind) -> String {
    switch kind {
    case .chmod:
      l.pick("If Access Lens made this change, the file gets its old permissions back.", "Access Lens が変更した場合、ファイルのアクセス権は元に戻ります。")
    case .awsKeyOff:
      l.pick("If Access Lens turned the key off, the key is turned on again.", "Access Lens がキーを無効にした場合、キーは再び有効になります。")
    case .githubDeployKey, .githubSSHKey:
      l.pick("A key that was deleted stays deleted.", "削除したキーは元に戻りません。")
    }
  }
}

extension L {
  public var fixes: FixesWords { FixesWords(l: self) }
}
