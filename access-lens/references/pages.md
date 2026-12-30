# Reviewing personal account settings

The user reviews pages privately. Use this guide to explain what they should check and to interpret the limited metadata they approve. Never request a screenshot or read a signed-in page with an agent tool.

`python3 scripts/add_page.py --list` prints each page's short name, address and menu path. `python3 scripts/pages.py open <service> <page>` opens one. Addresses change. If one fails, follow the menu path or the provider's help page; don't guess other addresses. Confirm the domain is the provider's own before the user signs in.

What was checked against help pages in December 2026: Google, Apple, Microsoft and GitHub addresses, GitHub's security log (last 90 days, shows country and action), Google's recent security activity (last 28 days) and device list, and the menu paths for Facebook, X, LinkedIn and Discord. The rest come from general knowledge and may be out of date.

For every page:
- Scroll to the end and open "Show more" until the list stops growing. Note the count shown on the page and compare it with yours.
- Record what the page says. If it doesn't show permissions, leave `scopes` empty. The map then says "not checked", which is better than a guess.
- Dates: `YYYY-MM-DD`, `YYYY-MM` or `YYYY`. "Last used within the last 2 years" is not a date, so put it in `detail`.
- If the user has two accounts at one provider, set `account` on both, or they get mixed up.
- When each app in a list links to its own page (GitHub and Google both do), save that address as `manage_url`. The report then sends the user straight to that app's page to remove it, instead of to the whole list.

## Security pages: did anything happen that wasn't the user?

These hold what no command can fetch. Save sign-ins and changes as `event` items, signed-in devices as `session` items.

Set `check: true` only on what deserves a question:
- a sign-in or device from a place, device or browser that doesn't fit what the user told you
- password, recovery email or phone, two-factor or passkey changes
- a new key, token, SSH key, app authorization or app install
- a repository made public, a collaborator added, an email forward or filter created

Leave it off for routine sign-ins from their usual city and devices. If you can't tell what is usual, ask once ("Which cities and devices are normal for you?") instead of flagging everything. A long list of false alarms teaches people to ignore the list.

- **Google** `security-activity`: sign-ins on new devices, password and recovery changes. `devices`: every device signed in now. A device the user doesn't own is the strongest signal on the page.
- **GitHub** `security-log`: record entries about apps, keys, tokens, passkeys, two-factor, recovery codes, email changes, repository visibility and collaborators; skip routine sign-ins from the usual country. `sessions`: browsers signed in now.
- **Microsoft** `recent-activity`, **X** `sessions`: the same idea.
- Facebook, Apple, Slack and Cloudflare have no direct address; `--list` gives the menu path.
- AWS needs no page: `collect_cli.py` reads the last 90 days of account events.

## How the account itself is protected
Google `sign-in` and GitHub `sign-in` show whether a second step is on, and which kinds. Save one `account` item:
`{"kind": "account", "mfa": true, "mfa_kinds": ["passkey", "app"]}`.
Kinds are `passkey`, `key` (security key), `app` (authenticator), `prompt` (tap on phone) and `sms`. While there, ask the user to check their own recovery email and phone: an old address or number the user no longer controls is a way in, so tell them. Never record backup codes.

## Google
One page, several kinds of connection. Use the filters, because they mean different things:
- **Sign in with Google** → `signs_in: true`. Usually only name and email.
- **Access to your Google Account** → `scopes` from "See details". `signs_in: false` unless it is also in the first list. Open the details of these; they are the risky ones. Gmail access is the worst, since it includes password-reset links.
- **Linked account** → Google can reach the other service: `connected_to`.
Details for sign-in-only apps can be skipped when there are many.

## GitHub
One save per page, each with its own `page` value:
- `main`, OAuth apps: permissions are on each app's own page. `repo` means all private repositories, read and write.
- `github-apps`, apps the user authorized, and `installed-apps`, apps installed on their own account: copy sentences such as "Read and write access to code". Set `all_repos: true` when it says "All repositories". The command line can list apps installed on organizations but not on the personal account, so `installed-apps` is the only source for those.
- For an app on an organization, set `owner` to the organization's name. Its reach then stops at that organization.
- `tokens` and `fine-grained-tokens`: `access_token` items with name, scopes, last used, expiry. Never the token.
- If the user signs in to the app with GitHub, set `signs_in: true`. If only name and email were asked for, that is almost always the case. Otherwise leave it out and ask about the important ones.

## Facebook
Apps and websites, both the Active and the Expired tab. Expired apps may keep data they already copied; put "expired" in `detail` and leave `signs_in: true`. Instagram has its own separate list.

## Apple
Sign in with Apple. Every entry is `signs_in: true`. Note in `detail` if a hidden email address is used.

## Microsoft
Use the consent page for the selected Microsoft account. A managed account may have different controls.

## X, LinkedIn, Discord, Slack, GitLab, Atlassian, Amazon
Use the connected apps page for the selected account. Slack lists apps for the whole workspace. Include that page only when the user has selected the workspace and can review it.

## LINE and Yahoo! JAPAN
Common in Japan and easy to forget. LINE's list is only in the phone app, so ask for reviewed app names and permissions only.

## Services that hold other keys
These turn a small breach into a large one, so read them early if the user has them. Save `stored_secret` items with names only, plus `connected_to` for each linked account:
- Vercel, Netlify, Railway, Heroku: environment variable **names**. Ask the user to verify names privately. Never use pull or reveal commands.
- Zapier, Make, n8n: connected accounts.
- Claude, ChatGPT and other assistants: connectors. They often reach mail, files, chat and code at once.
- GitHub Actions secrets are covered by `collect_cli.py --only github --deep` after approval.
