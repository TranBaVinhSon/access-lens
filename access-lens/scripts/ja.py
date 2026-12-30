#!/usr/bin/env python3
"""Japanese wording for the report. The map is built in English; this adds a Japanese version next to each sentence it
knows how to say, so the report can switch language without loading anything. A sentence it does not know stays in English.

Names of services, files, keys and repositories are never translated.
"""
import re

MONTHS = dict(Jan=1, Feb=2, Mar=3, Apr=4, May=5, Jun=6, Jul=7, Aug=8, Sep=9, Oct=10, Nov=11, Dec=12)


def ago(s):
    m = re.fullmatch(r"(\d+) days? ago", s)
    if m:
        return "%s日前" % m.group(1)
    m = re.fullmatch(r"(\d+) months? ago", s)
    if m:
        return "%sか月前" % m.group(1)
    m = re.fullmatch(r"over (\d+) years? ago", s)
    return "%s年以上前" % m.group(1) if m else "今日" if s == "today" else None


def dur(s):
    m = re.fullmatch(r"(?:(over) )?(\d+) (day|month|year)s?", s)
    return "%s%s%s" % (m.group(2), {"day": "日", "month": "か月", "year": "年"}[m.group(3)], "以上" if m.group(1) else "") if m else None


# ---- what an app can do, as a noun phrase: "...ができます" fits after any of them
MEANS = {
    "Gmail messages": "Gmailメッセージの読み取り", "change CI workflows": "CIワークフローの変更", "change OneDrive files": "OneDriveファイルの変更",
    "change all Sheets, Docs and Slides": "すべてのスプレッドシート・ドキュメント・スライドの変更", "change calendar events": "カレンダーの予定の変更", "change contacts": "連絡先の変更",
    "change data": "データの変更", "change your profile": "プロフィールの変更", "control everything through the API": "API経由でのあらゆる操作",
    "control everything you can reach": "あなたが操作できるものすべての操作", "control the YouTube account": "YouTubeアカウントの操作", "control the whole organization": "組織全体の操作",
    "create gists": "Gistの作成", "delete repositories": "リポジトリの削除", "email messages": "メールの読み取り", "manage Pages, ads or business assets": "ページ・広告・ビジネス資産の管理",
    "manage keys and webhooks": "キーとWebhookの管理", "manage organizations": "組織の管理", "manage the workspace": "ワークスペースの管理", "manage your Workspace": "Workspaceの管理",
    "name and email": "名前とメールアドレスの取得", "name, email and photo": "名前・メールアドレス・写真の取得", "name, photo and email": "名前・写真・メールアドレスの取得",
    "post messages or change channels": "メッセージの投稿やチャンネルの変更", "post or message as you": "あなたとしての投稿やメッセージ送信", "push code or packages": "コードやパッケージのプッシュ",
    "read OneDrive files": "OneDriveファイルの読み取り", "read all Drive files": "ドライブの全ファイルの読み取り", "read and change repositories": "リポジトリの読み取りと変更",
    "read and send email": "メールの読み取りと送信", "read code": "コードの読み取り", "read data": "データの読み取り", "read messages and files": "メッセージとファイルの読み取り",
    "read only files it created or you picked": "そのアプリが作成したファイルとあなたが選んだファイルだけの読み取り", "read profile data": "プロフィール情報の読み取り",
    "read your posts and followers": "投稿とフォロワーの読み取り", "read, change and delete all Drive files": "ドライブの全ファイルの読み取り・変更・削除",
    "read, send and delete email": "メールの読み取り・送信・削除", "send email as you": "あなたの名前でのメール送信", "use codespaces": "Codespacesの利用",
    "read and change all repositories": "全リポジトリの読み取りと変更", "change public repositories": "公開リポジトリの変更", "read and change code": "コードの読み取りと変更",
    "change repository settings": "リポジトリ設定の変更", "read your email": "メールの読み取り", "read email": "メールの読み取り", "reach your data there": "そこにあるデータへのアクセス", "reach your data": "データへのアクセス",
}
THING = {"issues": "Issue", "pull requests": "プルリクエスト", "actions": "Actions", "checks": "チェック", "deployments": "デプロイ", "statuses": "ステータス", "members": "メンバー", "secrets": "シークレット",
         "pages": "Pages", "packages": "パッケージ", "discussions": "ディスカッション", "repository hooks": "リポジトリのWebhook", "organization hooks": "組織のWebhook", "emails": "メールアドレス",
         "metadata": "メタデータ", "environments": "環境", "code": "コード", "contents": "コード", "workflows": "ワークフロー", "administration": "リポジトリ設定", "org": "組織情報", "user": "ユーザー情報",
         "public key": "公開鍵", "gpg key": "GPGキー", "repo hook": "リポジトリのWebhook", "project": "プロジェクト", "discussion": "ディスカッション", "notifications": "通知", "followers": "フォロワー",
         "commit statuses": "コミットステータス", "security events": "セキュリティイベント", "repository projects": "リポジトリのプロジェクト", "organization projects": "組織のプロジェクト",
         "single file": "単一ファイル", "vulnerability alerts": "脆弱性アラート", "dependabot secrets": "Dependabotのシークレット", "codespaces": "Codespaces", "email addresses": "メールアドレス",
         "repo:status": "コミットステータス", "repo deployment": "デプロイ", "repo:invite": "リポジトリへの招待", "status": "ステータス", "invite": "招待", "packages you publish": "公開パッケージ"}
VERB = {"read": "読み取り", "change": "変更", "manage": "管理", "create": "作成", "delete": "削除", "send": "送信", "use": "利用", "control": "操作", "post": "投稿", "push": "プッシュ", "see": "閲覧", "view": "閲覧", "edit": "編集", "write": "書き込み"}


def exact(s):
    if s in MEANS:
        return MEANS[s]
    m = re.fullmatch(r"use what these permissions allow: (.+?)( and more)?", s)
    if m:
        return "次の権限の範囲での操作：%s%s" % (m.group(1), " など" if m.group(2) else "")
    m = re.fullmatch(r"run inside the builds of (.+), next to its stored secrets", s)
    return "%sのビルド内での実行（保存済みシークレットのすぐ横）" % m.group(1) if m else None


def loose(s):
    """'change issues and pull requests': a verb, then things. A thing with no Japanese name keeps its own."""
    m = re.fullmatch(r"(%s) (.+)" % "|".join(VERB), s)
    if not m:
        return None
    what = m.group(2)
    more = what.endswith(" and more")
    parts = re.split(r", | and ", what[:-9] if more else what)
    return "%s%sの%s" % ("・".join(THING.get(p, p) for p in parts), "など" if more else "", VERB[m.group(1)])


def can(s):
    """One or several permission phrases, joined in English by ' and ' or '; '."""
    s = s.strip()
    if exact(s):
        return exact(s)
    if "; " in s:
        parts = [can(p) for p in s.split("; ")]
        return "、".join(parts) if all(parts) else None
    for m in re.finditer(r" and ", s):
        a, b = exact(s[:m.start()]) or loose(s[:m.start()]), can(s[m.end():])
        if a and b:
            return "%s、%s" % (a, b)
    return loose(s)


def many(s):
    """'A, B and C' -> 'A、B、C'. Names stay as they are."""
    return re.sub(r",? and (\d+) more$", r" ほか\1件", re.sub(r" and (?!\d+ more$)", "、", s.replace(", ", "、")))


def name(s):
    m = re.fullmatch(r"(.+) token '(.*)'", s)
    if m:
        return "%sトークン「%s」" % m.groups()
    m = re.fullmatch(r"(Deploy|SSH) key '(.*)'", s)
    if m:
        return "%sキー「%s」" % ({"Deploy": "デプロイ", "SSH": "SSH"}[m.group(1)], m.group(2))
    m = re.fullmatch(r"SSH key (\S+)(?: \((.+)\)| for (.+))?", s)
    if m:
        return "SSHキー %s%s" % (m.group(1), "（%s）" % m.group(2) if m.group(2) else "（%s 用）" % m.group(3) if m.group(3) else "")
    m = re.fullmatch(r"(.+) CLI login", s)
    if m:
        return "%s CLIのログイン" % m.group(1)
    m = re.fullmatch(r"AWS key, profile '(.*)'( \(temporary\))?", s)
    if m:
        return "AWSキー（プロファイル「%s」%s）" % (m.group(1), "・一時的" if m.group(2) else "")
    m = re.fullmatch(r"(Docker|npm) login for (\S+)", s)
    if m:
        return "%s への%sログイン" % (m.group(2), m.group(1))
    m = re.fullmatch(r"(.+) in MCP server '(.*)'", s)
    if m:
        return "MCPサーバー「%s」内の %s" % (m.group(2), m.group(1))
    m = re.fullmatch(r"token written into a git address(?: \((.+)\))?", s)
    if m:
        return "gitアドレスに書き込まれたトークン%s" % ("（%s）" % m.group(1) if m.group(1) else "")
    m = re.fullmatch(r"(.+) typed in a command", s)
    if m:
        return "コマンドに入力した %s" % m.group(1)
    m = re.fullmatch(r"(.+ extensions|MCP servers) \((\d+)\)", s)
    if m:
        return "%s（%s）" % (kind(m.group(1)), m.group(2))
    return {"This computer": "このパソコン", "Gmail inbox": "Gmailの受信トレイ", "Outlook inbox": "Outlookの受信トレイ"}.get(s)


HOW = {"opened in your browser": "ブラウザで開いた", "signed in with a saved password": "保存済みパスワードでサインイン", "last email from it": "メールを受信", "last used": "使用", "key used": "キーを使用",
       "account activity": "アカウントで操作あり", "its key file last changed": "キーファイルを更新"}


def how(s):
    s = s[:1].lower() + s[1:]
    if s in HOW:
        return HOW[s]
    m = re.fullmatch(r"(last used with|approved with|signed in with) (.+)", s)
    return "%s%s" % (m.group(2), {"last used with": "と連携して使用", "approved with": "で承認", "signed in with": "でサインイン"}[m.group(1)]) if m else None


DATA = {
    "AI prompts and traces, which often contain user data": "AIのプロンプトとトレース（ユーザーデータを含むことが多い）", "API spend": "API利用料", "API spend across many AI models": "多数のAIモデルのAPI利用料",
    "API spend and voices": "API利用料と音声", "CI secrets and deploy keys": "CIのシークレットとデプロイキー", "DNS, domains and traffic for your sites": "サイトのDNS・ドメイン・トラフィック",
    "Jira issues and Confluence pages": "Jiraの課題とConfluenceのページ", "Outlook mail, OneDrive, and every site you sign in to with Microsoft": "Outlookメール、OneDrive、Microsoftでサインインするすべてのサイト",
    "a database": "データベース", "accounting data": "会計データ", "app builds and signing keys": "アプリのビルドと署名キー", "apps and secrets": "アプリとシークレット",
    "apps you built and the repositories connected to them": "作成したアプリと、それに接続したリポジトリ", "apps, config vars and databases": "アプリ・設定変数・データベース", "apps, databases and variables": "アプリ・データベース・変数",
    "cached data": "キャッシュデータ", "chats, API spend, and every connector you turned on": "チャット、API利用料、有効にしたすべてのコネクタ", "chats, connected apps and API spend": "チャット、連携アプリ、API利用料",
    "code sandboxes and API spend": "コードサンドボックスとAPI利用料", "code you open and connected repositories": "開いたコードと接続したリポジトリ", "contact lookups": "連絡先の検索",
    "courses and payouts": "コースと支払い", "coverage reports": "カバレッジレポート", "crates you publish": "公開しているクレート", "customer conversations": "顧客とのやり取り", "customer event data": "顧客のイベントデータ",
    "customer records": "顧客情報", "deployments and environment variables": "デプロイと環境変数", "deployments and every environment variable stored there": "デプロイと、そこに保存したすべての環境変数",
    "design files": "デザインファイル", "designs": "デザイン", "email outreach sent from your mailboxes": "あなたのメールボックスから送る営業メール", "email, files, calendar, and every site you sign in to with Google": "メール、ファイル、カレンダー、Googleでサインインするすべてのサイト",
    "error logs, which often contain user data": "エラーログ（ユーザーデータを含むことが多い）", "every app you connected to it": "接続したすべてのアプリ", "every password you own": "あなたのすべてのパスワード",
    "every secret stored in it": "保存したすべてのシークレット", "everything running in the cluster": "クラスタで動いているものすべて", "files": "ファイル", "gems you publish": "公開しているgem",
    "iCloud data and every app you sign in to with Apple": "iCloudのデータと、Appleでサインインするすべてのアプリ", "images you publish": "公開しているイメージ", "infrastructure state": "インフラの状態",
    "infrastructure state and cloud credentials": "インフラの状態とクラウドの認証情報", "issues and roadmaps": "課題とロードマップ", "linked bank and card data": "連携した銀行口座とカードのデータ", "listening history": "再生履歴",
    "logs and infrastructure details": "ログとインフラの詳細", "logs and metrics": "ログとメトリクス", "mail, shopping, and sites you sign in to with Yahoo! JAPAN ID": "メール、ショッピング、Yahoo! JAPAN IDでサインインするサイト",
    "meetings and recordings": "会議と録画", "messages and files in your workspaces": "ワークスペースのメッセージとファイル", "messages and servers": "メッセージとサーバー",
    "messages, profile, and sites you sign in to with LINE": "メッセージ、プロフィール、LINEでサインインするサイト", "metrics and data source credentials": "メトリクスとデータソースの認証情報", "models and datasets": "モデルとデータセット",
    "money": "お金", "money and cards": "お金とカード", "notes and documents": "ノートとドキュメント", "orders, addresses, saved cards": "注文、住所、保存済みのカード", "packages you publish": "公開しているパッケージ",
    "packages you publish, and everyone who installs them": "公開しているパッケージと、それをインストールする全員", "payments, refunds and customer details": "決済、返金、顧客情報", "posts": "投稿", "posts and messages": "投稿とメッセージ",
    "posts, direct messages, and sites you sign in to with X": "投稿、ダイレクトメッセージ、Xでサインインするサイト", "product analytics": "プロダクト分析", "product analytics and session recordings": "プロダクト分析とセッション録画",
    "profile": "プロフィール", "profile, messages and contacts": "プロフィール、メッセージ、連絡先", "profile, messages, and every site you sign in to with Facebook": "プロフィール、メッセージ、Facebookでサインインするすべてのサイト",
    "prospect and contact data": "見込み客と連絡先のデータ", "remote browser sessions and API spend": "リモートブラウザのセッションとAPI利用料", "sending email as your domain": "あなたのドメインからのメール送信",
    "sending texts and calls as you": "あなたとしてのSMS送信と通話", "servers and databases": "サーバーとデータベース", "servers, databases and the bill": "サーバー、データベース、請求",
    "servers, databases, backups and the bill": "サーバー、データベース、バックアップ、請求", "site content and connected repositories": "サイトのコンテンツと接続したリポジトリ", "source code": "ソースコード",
    "source code and CI secrets": "ソースコードとCIのシークレット", "source code, CI secrets, and every site you sign in to with GitHub": "ソースコード、CIのシークレット、GitHubでサインインするすべてのサイト",
    "store, orders and customers": "ストア、注文、顧客", "tables and records": "テーブルとレコード", "tunnels into your computer": "あなたのパソコンへのトンネル", "videos and messages": "動画とメッセージ",
    "your data and jobs": "データとジョブ", "your data warehouse": "データウェアハウス", "your database": "データベース", "your database and its users": "データベースとそのユーザー", "your users' accounts": "あなたのユーザーのアカウント",
    "whatever you stored there": "そこに保存したもの", "every email, including password-reset links": "すべてのメール（パスワード再設定リンクを含む）", "every file and saved login on it": "保存されているすべてのファイルとログイン情報",
}

AWS = {"new access key created": "新しいアクセスキーの作成", "new user created": "新しいユーザーの作成", "console password set for a user": "ユーザーのコンソールパスワード設定", "permissions added to a user": "ユーザーへの権限追加",
       "two-factor device turned off": "2要素認証デバイスの無効化", "console sign-in": "コンソールへのサインイン"}
EXTRA_MAIL = "メールへのアクセスにはパスワード再設定リンクも含まれるため、ほかのアカウントも開けます。"
SEEN = lambda d: "ブラウザ履歴によると%sに承認しています。今も連携中かどうかは設定ページで確認できます。" % d

# ---- whole sentences that never vary
PHRASES = {
    # fixes: why and what to do
    "It can enter your account without one, so another customer of that vendor could trick it into opening your account.": "外部IDなしでアカウントに入れるため、同じベンダーの別の顧客があなたのアカウントを開かせるおそれがあります。",
    "Add an sts:ExternalId condition to the role's trust policy, or delete the role if unused.": "ロールの信頼ポリシーに sts:ExternalId 条件を追加するか、使っていなければロールを削除してください。",
    "A stolen or reused password is enough to take it over.": "パスワードが盗まれるか使い回されるだけで、乗っ取られてしまいます。",
    "Use a passkey or an authenticator app, not text messages.": "SMSではなく、パスキーか認証アプリを使ってください。",
    "Two-factor is off": "2要素認証がオフ",
    "Nothing recent depends on it.": "最近これに依存しているものはありません。",
    "It looks unused, and whoever holds it can push code.": "使われていないようですが、持っている人は誰でもコードをプッシュできます。",
    "If something still needs it, replace it with a read-only key.": "まだ必要なものがあれば、読み取り専用のキーに置き換えてください。",
    "Remove browser extensions you don't use": "使っていないブラウザ拡張機能を削除する",
    "It is fetched by a tag that the publisher, or whoever takes over the publisher, can point at new code. That code then runs inside your builds, next to your stored secrets.":
        "タグ指定で取得しているため、公開者（または公開者を乗っ取った者）がタグを新しいコードに付け替えられます。そのコードは、保存済みのシークレットのすぐ横で、ビルド内で実行されます。",
    "They are fetched by a tag that the publisher, or whoever takes over the publisher, can point at new code. That code then runs inside your builds, next to your stored secrets.":
        "タグ指定で取得しているため、公開者（または公開者を乗っ取った者）がタグを新しいコードに付け替えられます。そのコードは、保存済みのシークレットのすぐ横で、ビルド内で実行されます。",
    "Replace the tag with the full commit ID, and let Dependabot keep it current.": "タグを完全なコミットIDに置き換え、更新はDependabotに任せてください。",
    "Keep the one your deploys use. Better still, switch to short-lived logins (aws login or SSO).": "デプロイで使っているものだけ残してください。できれば短期ログイン（aws login や SSO）に切り替えましょう。",
    "Better still, switch to short-lived logins (aws login or SSO).": "できれば短期ログイン（aws login や SSO）に切り替えましょう。",
    "Coding tools run these when you open the project. Attackers plant files like this in repositories, though these may well be yours.":
        "コーディングツールは、プロジェクトを開いたときにこれらを実行します。攻撃者がリポジトリに仕込む手口でもありますが、ご自身で作ったものかもしれません。",
    "Open each one and check that you recognize the command.": "それぞれ開いて、見覚えのあるコマンドか確認してください。",
    "Other users of this computer can read it.": "このパソコンのほかのユーザーも読める状態です。",
    "Anything running on this computer can copy and use it.": "このパソコンで動くものなら何でも、コピーして使えてしまいます。",
    "Check that nothing still uses it, replace it, then delete that line from the file.": "まだ使っているものがないか確認して交換し、その行をファイルから削除してください。",
    "It sits in plain text in .git/config and is shown whenever the address is printed, including in logs.": ".git/config に平文で入っており、アドレスが表示されるたび（ログを含む）に見えてしまいます。",
    "Set the address again without it (git remote set-url origin https://...), sign in with gh auth login or SSH instead, then replace the token.":
        "トークンなしのアドレスに設定し直し（git remote set-url origin https://...）、gh auth login か SSH でサインインしてから、トークンを交換してください。",
    "It sits in plain text in a file that credential stealers look for.": "認証情報を盗むマルウェアが狙うファイルに、平文で入っています。",
    "They sit in plain text in a file that credential stealers look for.": "認証情報を盗むマルウェアが狙うファイルに、平文で入っています。",
    "Keep it in your password manager or an environment variable, then replace the key.": "パスワードマネージャーか環境変数で保管し、そのうえでキーを交換してください。",
    "Keep them in your password manager or an environment variable, then replace each key.": "パスワードマネージャーか環境変数で保管し、そのうえで各キーを交換してください。",
    "Replace first, then run git rm --cached on the file and add it to .gitignore. Old commits still contain it.": "まず交換し、次にそのファイルで git rm --cached を実行して .gitignore に追加してください。過去のコミットには残ったままです。",
    "Keep one copy of each shared secret": "共有されているシークレットのコピーをそれぞれ1つにする",
    "This secret is stored in more than one file, so replacing one means updating every copy.": "このシークレットは複数のファイルに保存されているため、交換するときはすべてのコピーを更新する必要があります。",
    "Keep one and have the other files refer to it.": "1つだけ残し、ほかのファイルはそれを参照するようにしてください。",
    "Keep it only if you know which machine uses it.": "どのマシンが使っているか分かる場合だけ残してください。",
    "Keep it only if you use it.": "使っている場合だけ残してください。",
    "Keep it only if you use it often.": "よく使う場合だけ残してください。",
    "It can read your email": "メールを読める",
    "Remove it if you don't.": "使っていなければ解除してください。",
    "No second sign-in step showed up for it. That isn't proof it is off, because a trusted device can skip it for months. But this is an account where a stolen password would hurt most.":
        "サインインの2段階目は確認できませんでした。信頼済みの端末では何か月も省略されることがあるので、オフだという証拠ではありません。ただし、パスワードが盗まれたときの被害が特に大きいアカウントです。",
    "No second sign-in step showed up for them. That isn't proof it is off, because a trusted device can skip it for months. But these are the accounts where a stolen password would hurt most.":
        "サインインの2段階目は確認できませんでした。信頼済みの端末では何か月も省略されることがあるので、オフだという証拠ではありません。ただし、パスワードが盗まれたときの被害が特に大きいアカウントです。",
    "Open the security settings and look for passkeys or two-step verification. Pick a passkey or an authenticator app over text messages.": "セキュリティ設定を開き、パスキーか2段階認証を探してください。SMSよりも、パスキーか認証アプリを選びましょう。",
    "No second sign-in step seen": "2段階目のサインインが確認できない",
    "A text message can be redirected by someone who takes over your phone number.": "電話番号を乗っ取られると、SMSは他人に届いてしまいます。",
    "Add a passkey or an authenticator app, then remove the phone number as a way to sign in.": "パスキーか認証アプリを追加し、サインイン方法から電話番号を外してください。",
    "Each one still holds your email address, a password and whatever you left there. Forgotten accounts are the ones that turn up in breach lists.":
        "どれも、メールアドレスとパスワード、残したままのデータを持ち続けています。忘れられたアカウントほど、漏えいリストに載りがちです。",
    "Delete the account on the site itself, then remove its saved password. Start with any that hold a card or your address.": "サイト側でアカウントを削除し、保存済みのパスワードも消してください。カードや住所を登録しているものから始めましょう。",
    "Not used in over two years, and your password is still there": "2年以上使っておらず、パスワードが残っている",
    "You haven't signed in to it this way for over a year. Each one is another site that falls if your sign-in account is taken over.": "1年以上、この方法でサインインしていません。サインイン用のアカウントが乗っ取られると、こうしたサイトも一緒に破られます。",
    "You haven't signed in to them this way for over a year. Each one is another site that falls if your sign-in account is taken over.": "1年以上、この方法でサインインしていません。サインイン用のアカウントが乗っ取られると、こうしたサイトも一緒に破られます。",
    "Remove them on the sign-in account's connections page. You can always sign in again later.": "サインイン用アカウントの連携ページで解除してください。あとでまたサインインし直せます。",
    "Signed in this way over a year ago, never since": "この方法でのサインインは1年以上前が最後",
    # verdict reasons
    "One of the accounts you sign in with": "サインインに使っているアカウント", "Your code uses it": "あなたのコードが使用中",
    "It has access, and there is no record of you using it": "アクセス権があるのに、使った記録がない", "No record of use": "使用記録なし", "No record of use in recent browser history": "最近のブラウザ履歴に使用記録なし",
    # buttons on a service
    "Remove access": "アクセスを解除", "Open settings": "設定を開く", "Open site to close it": "サイトを開いて退会", "Close account": "アカウントを閉じる",
    # facts
    "Can read your email": "メールを読める", "Password saved in your browser": "パスワードをブラウザに保存", "Password in 1Password": "パスワードは1Passwordに保存",
    # steps after a breach
    "This closes the door to everything below.": "これで、以下すべてへの入口が閉じます。",
    "It could access it, and the exact permissions were not checked.": "アクセスできた可能性があります（正確な権限は未確認）。",
    "Delete this key": "このキーを削除する", "A leaked key keeps working until it is deleted at the source.": "漏れたキーは、発行元で削除するまで使え続けます。",
    "Create a replacement with fewer permissions and an expiry date": "権限を絞り、有効期限を付けた代わりのキーを作る",
    "Remove the ones you don't use, or pin a version you trust": "使っていないものを削除するか、信頼できるバージョンに固定する", "Remove it or pin a version you trust": "削除するか、信頼できるバージョンに固定する",
    "It runs with your permissions.": "あなたの権限で動作します。",
    "If a bad version already ran, replace every secret stored in those repositories": "不正なバージョンがすでに実行されていた場合は、それらのリポジトリに保存したシークレットをすべて交換する",
    "It ran inside the build, where the secrets are handed to it.": "シークレットが渡されるビルド内で実行されたためです。",
    "If a bad version already ran, treat every key on this computer as stolen": "不正なバージョンがすでに実行されていた場合は、このパソコン上のキーをすべて盗まれたものとして扱う",
    "Select This computer to see the list.": "一覧は「このパソコン」を選ぶと表示されます。",
    "From a different device, sign out all sessions of your sign-in accounts": "別の端末から、サインイン用アカウントの全セッションをサインアウトする",
    "Google, GitHub, Apple and any others you use.": "Google、GitHub、Apple など、使っているものすべて。",
    "Replace every key stored on this computer": "このパソコンに保存したキーをすべて交換する", "Start with cloud, code and payment keys.": "クラウド、コード、決済のキーから始めてください。",
    "Look from the breach date onward.": "侵害があった日以降を確認してください。",
    # notes on things
    "where it is stored is not known": "保存場所は不明", "not on this computer": "このパソコンにはない", "guessed from a variable name": "変数名からの推測", "which account is not known": "どのアカウントかは不明",
    "update themselves": "自動で更新される", "can act in any site you are signed in to": "サインイン中のどのサイトでも操作できる", "GitHub Action that runs inside your builds": "ビルド内で動くGitHub Action",
    "its password is saved in your browser": "パスワードがブラウザに保存されている", "signed-in browser sessions can be copied": "サインイン中のブラウザセッションはコピーされうる", "acts inside signed-in tabs": "サインイン中のタブ内で動作する",
    "can pick up a new version by itself, and runs with your permissions": "自動で新しいバージョンを取得し、あなたの権限で動作する", "Extensions run with your full user permissions and update themselves.": "拡張機能はあなたのユーザー権限すべてで動作し、自動で更新されます。",
    # where things were read
    "This computer": "このパソコン", "Browser history": "ブラウザ履歴", "Browser saved logins": "ブラウザに保存したログイン", "Email search": "メール検索", "1Password login list": "1Passwordのログイン一覧",
    "Have I Been Pwned": "Have I Been Pwned", "GitHub CLI": "GitHub CLI", "AWS CLI": "AWS CLI", "npm CLI": "npm CLI", "gcloud": "gcloud",
    "Its name or description matches a known credential-stealing worm": "名前か説明が、認証情報を盗む既知のワームと一致しています",
    "Devices signed in": "サインイン中の端末", "Recent activity": "最近のアクティビティ", "Recent security activity": "最近のセキュリティ関連の操作", "Security log": "セキュリティログ", "Sessions": "セッション",
    "Sites and email addresses only. The password column was not read.": "サイトとメールアドレスのみ。パスワードの列は読んでいません。",
    "Kept: services from the catalog, sites with a saved login, and second-step sign-in pages. Everything else was dropped.": "保持したもの：カタログにあるサービス、ログインを保存しているサイト、2段階目のサインインページ。それ以外は破棄しました。",
    "Apps installed on your personal account can't be listed from the command line: read the page 'github installed-apps'": "個人アカウントにインストールしたアプリはコマンドラインでは一覧できません。ページ「github installed-apps」を読んでください",
}
CREATED = lambda s: "; ".join(_created(x) or x for x in s.split("; "))


def _created(x):
    m = re.fullmatch(r"created (\S+), (never used|last use not checked|last used (\S+)(?: by (.+))?)", x)
    if not m:
        return None
    use = "未使用" if m.group(2) == "never used" else "最終使用は未確認" if m.group(2) == "last use not checked" else "最終使用 %s%s" % (m.group(3), "（%s）" % m.group(4) if m.group(4) else "")
    return "%s 作成・%s" % (m.group(1), use)


def used(s):
    m = re.fullmatch(r"never used|last use not checked|last used (\S+)(?: by (.+))?", s)
    return None if not m else "未使用" if s == "never used" else "最終使用は未確認" if s == "last use not checked" else "最終使用 %s%s" % (m.group(1), "（%s）" % m.group(2) if m.group(2) else "")


def tail(extra, seen):
    """The optional sentences that follow a permission line."""
    out = EXTRA_MAIL if extra else ""
    if seen:
        m = re.fullmatch(r" Your browser history shows you approved this on (\S+)\. The settings page will confirm whether it is still connected\.", seen)
        if not m:
            return None
        out += SEEN(m.group(1))
    return out


X = r" Email access includes password-reset links, so it can open other accounts\."
S = r" Your browser history shows you approved this on \S+\. The settings page will confirm whether it is still connected\."
N = r"(\d+)"


def listed(m):
    parts = [say(x) for x in m.group(1).split("; ")]
    return all(parts) and "、".join(parts) + ("、ほか%s件" % m.group(2) if m.group(2) else "")


# (pattern, function of the match). Tried in order; a function that returns None passes to the next rule.
RULES = [(re.compile(p, re.S), f) for p, f in [
    # ---- fix titles
    (r"Add an external ID for (.+) in AWS", lambda m: "AWSで%sに外部IDを設定する" % m.group(1)),
    (r"Turn on two-factor authentication for (.+)", lambda m: "%sの2要素認証を有効にする" % m.group(1)),
    (r"Delete the unused (.+) token '(.*)'", lambda m: "使っていない%sトークン「%s」を削除する" % m.groups()),
    (r"Delete the deploy key '(.*)' on (\S+)", lambda m: "%sのデプロイキー「%s」を削除する" % (m.group(2), m.group(1))),
    (r"Pin the GitHub Action (\S+) to a fixed commit", lambda m: "GitHub Action %s を特定のコミットに固定する" % m.group(1)),
    (r"Pin " + N + r" GitHub Actions to a fixed commit", lambda m: "%s個のGitHub Actionを特定のコミットに固定する" % m.group(1)),
    (r"Delete the spare AWS key for (.+)", lambda m: "%sの余分なAWSキーを削除する" % m.group(1)),
    (r"Delete the unused AWS key for (.+)", lambda m: "%sの未使用のAWSキーを削除する" % m.group(1)),
    (r"Replace the AWS key for (.+)", lambda m: "%sのAWSキーを交換する" % m.group(1)),
    (r"Pin the version of the '(.*)' MCP server", lambda m: "MCPサーバー「%s」のバージョンを固定する" % m.group(1)),
    (r"Pin the version of " + N + r" MCP servers", lambda m: "%s個のMCPサーバーのバージョンを固定する" % m.group(1)),
    (r"Check the file that runs commands by itself", lambda m: "自動でコマンドを実行するファイルを確認する"),
    (r"Check the " + N + r" files that run commands by themselves", lambda m: "自動でコマンドを実行する%s個のファイルを確認する" % m.group(1)),
    (r"Make (.+) private", lambda m: "%s を自分だけが読めるようにする" % m.group(1)),
    (r"Add a passphrase to (.+)", lambda m: "%sにパスフレーズを設定する" % (name(m.group(1)) or m.group(1))),
    (r"Replace the (.+) key you typed in a command", lambda m: "コマンドに入力した%sキーを交換する" % ("" if m.group(1) == "secret" else m.group(1))),
    (r"Take the token out of the git address in (.+)", lambda m: "%s のgitアドレスからトークンを取り除く" % m.group(1)),
    (r"Move " + N + r" keys out of your AI tool settings", lambda m: "%s個のキーをAIツールの設定から移す" % m.group(1)),
    (r"Move (.+) out of your AI tool settings", lambda m: "%sをAIツールの設定から移す" % m.group(1)),
    (r"Replace " + N + r" keys? saved in Git", lambda m: "Gitに保存された%s個のキーを交換する" % m.group(1)),
    (r"Keep one copy of (.+)", lambda m: "%sのコピーを1つにする" % m.group(1)),
    (r"Remove the old SSH key '(.*)' from GitHub", lambda m: "古いSSHキー「%s」をGitHubから削除する" % m.group(1)),
    (r"Disconnect (.+?) from (.+)", lambda m: "%sと%sの連携を解除する" % m.groups()),
    (r"Check (.+?): it can (.+)", lambda m: can(m.group(2)) and "%sを確認：%sができます" % (m.group(1), can(m.group(2)))),
    (r"Decide if (.+) still needs your email", lambda m: "%sに今もメールへのアクセスが必要か判断する" % m.group(1)),
    (r"Check if you still use (.+?) on (.+)", lambda m: "%sで%sをまだ使っているか確認する" % (m.group(2), m.group(1))),
    (r"Check two-step sign-in on " + N + r" important accounts", lambda m: "重要な%s個のアカウントで2段階認証を確認する" % m.group(1)),
    (r"Check that (.+) asks for a second step at sign-in", lambda m: "%sのサインインに2段階目の確認があるか確かめる" % m.group(1)),
    (r"Move " + N + r" accounts off text-message codes", lambda m: "%s個のアカウントでSMSコードをやめる" % m.group(1)),
    (r"Move (.+) off text-message codes", lambda m: "%sでSMSコードをやめる" % m.group(1)),
    (r"Close " + N + r" accounts you haven't used in two years", lambda m: "2年以上使っていない%s個のアカウントを閉じる" % m.group(1)),
    (r"Close your old (.+) account", lambda m: "古い%sアカウントを閉じる" % m.group(1)),
    (r"Remove " + N + r" sign-ins you no longer use", lambda m: "使っていない%s件のサインインを解除する" % m.group(1)),
    (r"Remove the (.+?) sign-in for (.+)", lambda m: "%sへの%sサインインを解除する" % (m.group(2), m.group(1))),
    # ---- fix reasons
    (r"Last used (.+), but it still works\.", lambda m: ago(m.group(1)) and "最後に使われたのは%sですが、まだ有効です。" % ago(m.group(1))),
    (N + r" (.+)\. A hijacked one can act inside every site you are signed in to\.", lambda m: "%sが%s個。乗っ取られると、サインイン中のすべてのサイトで操作されます。" % (kind(m.group(2)), m.group(1))),
    (r"It has " + N + r" active keys \((.+)\)\. Each one works by itself, so each one is a way in\.", lambda m: "有効なキーが%s個あります（%s）。それぞれ単独で使えるため、どれも侵入口になります。" % (m.group(1), CREATED(m.group(2)))),
    (r"It was created (.+) and has never been used\.", lambda m: ago(m.group(1)) and "%sに作成され、一度も使われていません。" % ago(m.group(1))),
    (r"It was created (.+?) \((.+)\)\. Long-lived keys are what attackers look for first\.", lambda m: ago(m.group(1)) and used(m.group(2)) and "%sに作成されました（%s）。長く有効なキーは、攻撃者が最初に探すものです。" % (ago(m.group(1)), used(m.group(2)))),
    (r"It fetches the newest version of a package every time\. If someone takes over (.+), their code runs on your computer when (.+) starts\.",
     lambda m: "毎回パッケージの最新版を取得します。%sが乗っ取られると、%sの起動時にそのコードがこのパソコンで実行されます。" % m.groups()),
    (r"They fetch the newest version of a package every time\. If someone takes over one of them, their code runs on your computer when the AI tool starts\.",
     lambda m: "毎回パッケージの最新版を取得します。どれか1つでも乗っ取られると、AIツールの起動時にそのコードがこのパソコンで実行されます。"),
    (r"Write the version after the name, like (\S+)@1\.2\.3, in (.+)\.", lambda m: "%s で、名前の後ろに %s@1.2.3 のようにバージョンを書いてください。" % (m.group(2), m.group(1))),
    (r"Commands you type are kept in a plain file, (.+), which credential stealers read first\.", lambda m: "入力したコマンドは平文のファイル（%s）に残り、認証情報を盗むマルウェアが真っ先に読みます。" % m.group(1)),
    (r"(.+) is tracked by Git, so everyone who can read the repository has (.+)\.", lambda m: "%s はGitで管理されているため、リポジトリを読める人は全員 %s を持っています。" % m.groups()),
    (N + r" secrets are stored in more than one file, so replacing one means updating every copy: (.+?)( and more)?\.",
     lambda m: "%s個のシークレットが複数のファイルに保存されているため、交換するときはすべてのコピーを更新する必要があります：%s%s。" % (m.group(1), m.group(2), " など" if m.group(3) else "")),
    (r"It isn't on this computer and was last used (.+), but it still works\.", lambda m: ago(m.group(1)) and "このパソコンにはなく、最後に使われたのは%sですが、まだ有効です。" % ago(m.group(1))),
    (r"It can still (.+), and you last used it (.+?)\.(%s)?" % X, lambda m: can(m.group(1)) and ago(m.group(2)) and "今も%sができますが、最後に使ったのは%sです。%s" % (can(m.group(1)), ago(m.group(2)), tail(m.group(3), None))),
    (r"Unused for (.+?), yet it can still (.+)", lambda m: dur(m.group(1)) and can(m.group(2)) and "%s使っていないのに、今も%sができる" % (dur(m.group(1)), can(m.group(2)))),
    (r"In (.+?) it can (.+?)\.(%s)?(%s)?" % (X, S), lambda m: can(m.group(2)) and tail(m.group(3), m.group(4)) is not None and "%sで%sができます。%s" % (m.group(1), can(m.group(2)), tail(m.group(3), m.group(4)))),
    (r"It can (.+?)\.(%s)?(%s)?" % (X, S), lambda m: can(m.group(1)) and tail(m.group(2), m.group(3)) is not None and "%sができます。%s" % (can(m.group(1)), tail(m.group(2), m.group(3)))),
    (r"It can (.+)", lambda m: can(m.group(1)) and "%sができる" % can(m.group(1))),
    (r"You added it (.+?)\. It can (.+)\.", lambda m: ago(m.group(1)) and can(m.group(2)) and "%sに追加しました。%sができます。" % (ago(m.group(1)), can(m.group(2)))),
    (r"Added (.+?); it can (.+)", lambda m: ago(m.group(1)) and can(m.group(2)) and "%sに追加、%sができる" % (ago(m.group(1)), can(m.group(2)))),
    # ---- verdict reasons and last use
    (r"Not used since (\d{4}), and it still holds access or a key", lambda m: "%s年以降使っておらず、今もアクセス権かキーを持っている" % m.group(1)),
    (r"Not used for (.+)", lambda m: dur(m.group(1)) and "%s使っていない" % dur(m.group(1))),
    (r"(.+) in ([A-Z][a-z]{2}) (\d{4})", lambda m: how(m.group(1)) and m.group(2) in MONTHS and "%s年%d月に%s" % (m.group(3), MONTHS[m.group(2)], how(m.group(1)))),
    (r"(.+?) ((?:\d+ (?:days|months)|over \d+ years?) ago|today)", lambda m: how(m.group(1)) and "%sに%s" % (ago(m.group(2)), how(m.group(1)))),
    # ---- facts about a service
    (r"Can (.+) in (.+)", lambda m: can(m.group(1)) and "%sで%sができる" % (m.group(2), can(m.group(1)))),
    (r"You sign in with (.+)", lambda m: "%sでサインイン" % m.group(1)),
    (r"Signs you in to " + N + r" sites?", lambda m: "%s個のサイトへのサインインに使用" % m.group(1)),
    (N + r" keys? on this computer", lambda m: "このパソコンにキーが%s個" % m.group(1)),
    (r"Used by your code: (.+)", lambda m: "あなたのコードが使用：%s" % many(m.group(1))),
    (r"A key for it is stored in (.+)", lambda m: "%sにこのサービスのキーを保存" % m.group(1)),
    # ---- lists under a fix
    (r"and " + N + r" more", lambda m: "ほか%s件" % m.group(1)),
    (r"(.+) \(and in " + N + r" working cop(?:y|ies)\)", lambda m: "%s（ほか%s個の作業コピーにもあります）" % m.groups()),
    (r"(.+) \(last used (\d{4})\)", lambda m: "%s（最終使用 %s年）" % m.groups()),
    (r"(.+) \((.+), last used (\d{4})\)", lambda m: "%s（%s、最終使用 %s年）" % m.groups()),
    # ---- steps after a breach
    (r"Secure the (.+) account: new password, passkey or 2FA, sign out all other sessions", lambda m: "%sアカウントを保護する：新しいパスワード、パスキーか2要素認証、ほかの全セッションからサインアウト" % m.group(1)),
    (r"Remove (.+?) from (.+)", lambda m: "%sから%sを解除する" % (m.group(2), m.group(1))),
    (r"It could (.+)\.", lambda m: can(m.group(1)) and "%sができた可能性があります。" % can(m.group(1))),
    (r"Replace " + N + r" keys? issued by (.+)", lambda m: "%sが発行した%s個のキーを交換する" % (m.group(2), m.group(1))),
    (r"Update the copy stored in (.+)", lambda m: "%sに保存したコピーを更新する" % m.group(1)),
    (r"Delete this key in (.+)", lambda m: "%sでこのキーを削除する" % m.group(1)),
    (r"Then update (.+) and " + N + r" other files?\.", lambda m: "その後、%s とほか%s個のファイルを更新してください。" % m.groups()),
    (r"Then update (.+)\.", lambda m: "その後、%s を更新してください。" % (PHRASES.get(m.group(1)) or m.group(1))),
    (r"Check the (.+) security log for anything you don't recognize", lambda m: "%sのセキュリティログに、見覚えのない操作がないか確認する" % m.group(1)),
    (r"Replace the secrets stored in (.+)", lambda m: "%sに保存したシークレットを交換する" % m.group(1)),
    (r"Someone who can change code there can read them: (.+)", lambda m: "そこでコードを変更できる人は読み取れます：%s" % m.group(1)),
    # ---- what changed since the last check
    (r"(.+?) can no longer reach (.+)", lambda m: "%sは%sにアクセスできなくなりました" % m.groups()),
    (r"(.+?) no longer signs you in to (.+)", lambda m: "%sでの%sへのサインインを解除しました" % m.groups()),
    (r"(.+?) can run code on this computer", lambda m: "%sはこのパソコンでコードを実行できる" % m.group(1)),
    (r"(.+?) can (.+) in (.+)", lambda m: can(m.group(2)) and "%sは%sで%sができる" % (m.group(1), m.group(3), can(m.group(2)))),
    (r"(.+?) signs you in to (.+)", lambda m: "%sで%sにサインイン" % m.groups()),
    (r"A key for (.+?) is stored in (.+)", lambda m: "%sのキーが%sに保存されている" % m.groups()),
    (r"Key on this computer: (.+) in (.+)", lambda m: "このパソコン上のキー：%s（%s）" % m.groups()),
    (r"Saved login for (.+)", lambda m: "パスワードを保存しているアカウント：%s" % m.group(1)),
    (r"GitHub Action that is not pinned: (.+)", lambda m: "固定されていないGitHub Action：%s" % m.group(1)),
    (r"Breach listed for a service you use: (.+) \((.*)\)", lambda m: "利用中のサービスの漏えい情報：%s（%s）" % m.groups()),
    (r"File that runs commands by itself: (.+)", lambda m: "自動でコマンドを実行するファイル：%s" % m.group(1)),
    (r"(.+ extensions?|MCP servers?): (.+)", lambda m: "%s：%s" % (kind(m.group(1)), m.group(2))),
    # ---- account events
    (r"New SSH key '(.*)' added to your GitHub account", lambda m: "GitHubアカウントに新しいSSHキー「%s」が追加されました" % m.group(1)),
    (r"(.+) was installed on (\S+)", lambda m: "%sが%sにインストールされました" % m.groups()),
    (r"New (private|public) repository (\S+)", lambda m: "新しい%sリポジトリ %s" % ({"private": "非公開", "public": "公開"}[m.group(1)], m.group(2))),
    (r"Repository (\S+) was made public", lambda m: "リポジトリ %s が公開に変更されました" % m.group(1)),
    (r"(\S+) was given access to (\S+)", lambda m: "%sに%sへのアクセス権が付与されました" % m.groups()),
    (r"New deploy key '(.*)' on (\S+)", lambda m: "%sに新しいデプロイキー「%s」" % (m.group(2), m.group(1))),
    (r"New webhook on (\S+) sends events to (\S+)", lambda m: "%sの新しいWebhookが%sにイベントを送信" % m.groups()),
    (r"Signed in on (.+)", lambda m: "%sでサインイン" % m.group(1)),
    (r"Signed in from a new device", lambda m: "新しい端末からサインイン"),
    (r"Signed in", lambda m: "サインイン"),
    (r"AWS: (.+?)( \(failed\))?, by (.+)", lambda m: "AWS：%s%s（実行者 %s）" % (AWS.get(m.group(1), m.group(1)), "（失敗）" if m.group(2) else "", m.group(3))),
    (r"(.+) sent a security alert", lambda m: "%sからセキュリティ通知が届きました" % m.group(1)),
    (r"(.+) sent an email about a password, recovery or two-factor topic", lambda m: "%sから、パスワード・復旧・2要素認証に関するメールが届きました" % m.group(1)),
    (r"An OAuth app was authorized(?:, probably (.+))?", lambda m: "OAuthアプリが承認されました%s" % ("（おそらく %s）" % m.group(1) if m.group(1) else "")),
    # ---- notes, labels, sources
    (r"opens (\S+)", lambda m: "%s を開ける" % m.group(1)),
    (r"MCP server '(.*)' in (.+)", lambda m: "%sのMCPサーバー「%s」" % (m.group(2), m.group(1))),
    (r"(organization|account) (\S+)", lambda m: "%s %s" % ({"organization": "組織", "account": "アカウント"}[m.group(1)], m.group(2))),
    (r"only (\S+)", lambda m: "%s のみ" % m.group(1)),
    (r"([A-Za-z0-9_.-]+) in ([\w.-]+/[\w.-]+)", lambda m: "%s（%s）" % m.groups()),
    (r"receives events from (\S+)", lambda m: "%s のイベントを受信" % m.group(1)),
    (r"(.+) connection in (.+)", lambda m: "%sでの%s接続" % (m.group(2), m.group(1))),
    (r"seen for one of your " + N + r" accounts", lambda m: "%s個のアカウントのうち1つで確認" % m.group(1)),
    (r"Browser history \((.+)\)", lambda m: "ブラウザ履歴（%s）" % m.group(1)),
    (r"(.+) settings page", lambda m: "%sの設定ページ" % m.group(1)),
    (r"Could not list apps in organization (\S+) \(needs owner access\)", lambda m: "組織 %s のアプリを一覧できませんでした（オーナー権限が必要）" % m.group(1)),
    (N + r" folder\(s\) are extra working copies of " + N + r" repositor(?:y|ies), so each repository counts as one project", lambda m: "%s個のフォルダーは、%s個のリポジトリの追加の作業コピーです。リポジトリごとに1つのプロジェクトとして数えます" % m.groups()),
    (r"(.+ in (?:~/|/).*?; .+?)(?: and " + N + r" more)?", listed),
    (r"(.+) in (~/\S*|/\S+) and " + N + r" other files?", lambda m: "%s（%s ほか%s個のファイル）" % (name(m.group(1)) or m.group(1), m.group(2), m.group(3))),
    (r"(.+) in (~/\S*|/\S+)", lambda m: "%s（%s）" % (name(m.group(1)) or m.group(1), m.group(2))),
]]


def kind(s):
    m = re.fullmatch(r"(.+?) extensions?( that can read every site)?", s)
    if m:
        return "%s%s拡張機能" % ("すべてのサイトを読み取れる" if m.group(2) else "", m.group(1) if m.group(1) != "browser" else "ブラウザ")
    return {"MCP servers": "MCPサーバー", "MCP server": "MCPサーバー", "browser extensions": "ブラウザ拡張機能"}.get(s, s)


def say(s):
    """The Japanese for one English sentence from the map, or None when it isn't known."""
    if not isinstance(s, str) or not s:
        return None
    if s in PHRASES:
        return PHRASES[s]
    for rx, f in RULES:
        m = rx.fullmatch(s)
        if m:
            try:
                out = f(m)
            except (KeyError, TypeError, IndexError):
                out = None
            if out:
                return out
    return None


def apply(data):
    """Add a 'ja' entry beside every sentence that has a Japanese version. Returns (sentences translated, sentences seen, the ones missed)."""
    seen, done, missed = [0], [0], []

    def tr(s, f=say):
        if not s:
            return None
        seen[0] += 1
        out = f(s)
        if out:
            done[0] += 1
        elif len(missed) < 400:
            missed.append(s)
        return out

    def put(o, **kv):
        got = {k: v for k, v in kv.items() if v}
        if got:
            o["ja"] = dict(o.get("ja") or {}, **got)

    each = lambda xs, f=say: [tr(x, f) or x for x in xs] if xs else None
    for f in data.get("findings", []):
        put(f, title=tr(f["title"]), why=tr(f.get("why")), fix=tr(f.get("fix")), say=tr(f.get("say")), more=each(f.get("more")) if any(say(x) for x in f.get("more") or []) else None)
    for n in data.get("nodes", []):
        act = n.get("act") or {}
        put(n, name=name(n["name"]), note=say(n.get("note") or ""), data=tr(n.get("data"), DATA.get), reason=tr(n.get("reason")), facts=each(n.get("facts")), last_how=tr(n.get("last_how"), how), trace=tr(n.get("trace")),
            act=tr(act.get("label")), kindname=kind(n["kindname"]) if n.get("kindname") else None, mfa_note=tr(n.get("mfa_note")))
    for e in data.get("edges", []):
        put(e, means=each(e.get("means"), can), labels=[say(x) or x for x in e.get("labels") or []] if any(say(x) for x in e.get("labels") or []) else None)
    for r in data.get("ranking", []):
        for s in r.get("steps", []):
            put(s, do=tr(s["do"]), why=say(s.get("why") or ""))
    for x in data.get("checks", []) + data.get("activity", []):
        put(x, what=tr(x.get("what")), detail=say(x.get("detail") or ""), source=say(x.get("source") or ""))
    ch = data.get("changes") or {}
    for x in ch.get("added", []):
        put(x, text=tr(x.get("text")), source=say(x.get("source") or ""))
    if ch.get("removed"):
        ch["removed_ja"] = [tr(x) or x for x in ch["removed"]]
    for x in data.get("removed", []):
        put(x, text=tr(x["text"]))
    for c in data.get("coverage", []):
        put(c, source=tr(c.get("source")), notes=[say(x) or x for x in c.get("notes") or []] if any(say(x) for x in c.get("notes") or []) else None)
    for w in data.get("watch", []):
        put(w, what=tr(w.get("what")))
    for r in data.get("signin", []):
        put(r, hint=tr(r.get("hint")))
    return done[0], seen[0], missed


def main():
    import json, sys
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    got, total, missed = apply(d)
    print("%d of %d sentences have a Japanese version" % (got, total))
    for s in missed[:60]:
        print("  -", s[:160])


if __name__ == "__main__":
    from common import run_cli
    run_cli(main)
