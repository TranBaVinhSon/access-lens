# Saving a page

Use only reviewed metadata. Pass a local JSON file to `python3 scripts/add_page.py <file>` or pipe one object through stdin. The script blocks recognized secrets. It cannot recall data already entered into a chat.

```json
{
  "service": "github",
  "account": "octo-dev",
  "page": "main",
  "complete": true,
  "notes": ["Page says 14 apps"],
  "items": [
    {"kind": "connected_app", "app": "Rollbar", "app_domain": "rollbar.com", "scopes": ["repo", "user:email"], "signs_in": false, "last_used": "2024-03-02"},
    {"kind": "connected_app", "app": "Railway", "scopes": ["user:email"], "signs_in": true}
  ]
}
```

A security page is saved the same way:

```json
{
  "service": "github", "account": "octo-dev", "page": "security-log", "complete": true,
  "items": [
    {"kind": "event", "what": "New SSH key added", "when": "2026-12-20", "where": "Japan"},
    {"kind": "event", "what": "Signed in from a new device", "when": "2026-12-21", "where": "Lagos, Nigeria", "check": true}
  ]
}
```

| Field | Meaning |
|---|---|
| `service` | Whose page this is: an id from `assets/services.json` |
| `account` | Email or username. Required when there is more than one |
| `page` | The short name from `add_page.py --list` (`main` for a service's first page). Saving the same service, account and page again replaces it. A name starting with `mail` marks facts the user shared from their own mail, which count as hints |
| `complete` | `true` only if you saw the whole list |

| `kind` | Use for | Direction of access |
|---|---|---|
| `connected_app` | An app listed as having access to this account. `owner` names the organization when it is installed on one | app → this account. With `signs_in: true`, also this account → app |
| `connected_to` | Something this account can reach, such as an assistant's connectors | this account → `app` |
| `stored_secret` | A key kept inside this service. `name` is the variable name, `app` is what it opens | this account → `app` |
| `access_token` | A token issued by this service. `name`, `scopes`, `last_used` | token → this account |
| `service` | A service known to exist. `email` is the address used, `login_with` the sign-in provider, `mfa` true or false, `last_used` the last sign of use | password reset from that inbox |
| `account` | Facts about the account itself: `mfa` true or false, `mfa_kinds` (`passkey`, `key`, `app`, `prompt`, `sms`), `who` when it is about one user of the account | |
| `event` | Something that happened on the account: `what` (required), `when`, `where`, `detail` | none; listed under activity |
| `session` | A device or browser signed in now: `app` is its name, `where`, `last_used` | none; listed under activity |

`manage_url` on a `connected_app` is the address of that app's own page at this service (the link behind its name, or its Configure or Details button). It is where the app gets removed, so copy it when the page has one. Only an `https` address on the service's own domain is kept, and anything after a `?` is dropped. For GitHub OAuth apps, `client_id` (the id at the end of that address) does the same job.

`scopes` takes raw scope names or the page's own sentences. `signs_in` is `true`, `false`, or left out when unknown. `level` (`identity`, `read`, `write`, `admin`) overrides the guess from `scopes`.

`check: true` on an `event` or `session` puts it in the report's "Did you do this?" list. Use it sparingly; `references/pages.md` says when.

To add a service, append it to `assets/services.json` with an id, name, domains, criticality, and what is lost.
