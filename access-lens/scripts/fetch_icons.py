#!/usr/bin/env python3
"""Get each service's own site icon (favicon), so the report shows it next to the name. Icons are kept in
~/.access-lens/icons.json and embedded in the report, which still opens offline and loads nothing.

Where an icon comes from, in this order:
  1. your browser's own stored icons (Chrome, Arc, Brave, Edge, Vivaldi): read from this computer, nothing is sent
  2. the site itself, asked for its icon at its own address
  3. for well-known services from the catalog only: a public icon service (DuckDuckGo), asked by site name

Online requests expose the network address and sites of interest. Sites may redirect or link to other icon hosts.
Without an icon the report shows a letter.

  python3 fetch_icons.py               only the icons your browser already stored (same as --offline)
  python3 fetch_icons.py --online      also contact websites and the catalog icon service
  python3 fetch_icons.py --online --no-lookup   skip step 3
  python3 fetch_icons.py --limit 100   at most this many sites, most important first (default 300)
  python3 fetch_icons.py --clear       remove all icons and go back to letters
"""
import argparse, base64, concurrent.futures, datetime, glob, html, ipaddress, json, os, re, shutil, socket, sqlite3, struct, sys, tempfile, urllib.request
from urllib.parse import quote, urljoin, urlparse
from common import *

PNG, ICO = b"\x89PNG\r\n\x1a\n", b"\x00\x00\x01\x00"
KINDS = ((PNG, "image/png"), (ICO, "image/x-icon"), (b"GIF8", "image/gif"), (b"\xff\xd8\xff", "image/jpeg"))
LIMIT, SVG_LIMIT = 30_000, 20_000          # per icon, after trimming
AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36 access-lens-favicon"
NOT_PUBLIC = re.compile(r"\.(example|test|local|localhost|internal|invalid|lan|home|corp)$")
LOOKUP = "https://icons.duckduckgo.com/ip3/%s.ico"
MAC = "Library/Application Support"
STORES = [MAC + "/Google/Chrome/*/Favicons", ".config/google-chrome/*/Favicons", MAC + "/Arc/User Data/*/Favicons", MAC + "/BraveSoftware/Brave-Browser/*/Favicons",
          ".config/BraveSoftware/Brave-Browser/*/Favicons", MAC + "/Microsoft Edge/*/Favicons", ".config/microsoft-edge/*/Favicons", MAC + "/Vivaldi/*/Favicons", ".config/chromium/*/Favicons"]
SVG_START = re.compile(r"^\ufeff?\s*(<\?xml[^>]{0,200}\?>\s*)?(<!--.{0,2000}?-->\s*)*<svg[\s>]", re.S | re.I)
SVG_BAD = re.compile(r"(?i)<\s*(script|foreignobject|iframe|object|embed|!entity|!doctype|use[^>]+https?:)|\bon[a-z]+\s*=|javascript:|(href|src)\s*=\s*[\"']?\s*(https?:|//|data:(?!image/(png|jpeg|gif)))")


def shrink_ico(raw):
    """An .ico file often holds the same picture at several sizes. Keep the one nearest 32 pixels."""
    try:
        count, entries = struct.unpack_from("<H", raw, 4)[0], []
        for i in range(min(count, 32)):
            at = 6 + 16 * i
            width, size, offset = raw[at] or 256, *struct.unpack_from("<II", raw, at + 8)
            if size > 0 and offset + size <= len(raw):
                entries.append((width, size, offset, raw[at:at + 12]))
    except (struct.error, IndexError):
        return None
    if not entries:
        return None
    big = [e for e in entries if e[0] >= 32]
    _w, size, offset, head = min(big, key=lambda e: (e[0], e[1])) if big else max(entries, key=lambda e: e[0])
    picture = raw[offset:offset + size]
    return picture if picture.startswith(PNG) else raw[:4] + struct.pack("<H", 1) + head + struct.pack("<I", 22) + picture


def as_svg(raw):
    """A drawing is kept only when it is small and plain: no scripts, no event handlers, nothing loaded from elsewhere."""
    if not raw or len(raw) > SVG_LIMIT:
        return None
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return None
    return raw if SVG_START.match(text) and not SVG_BAD.search(text) and "</svg>" in text.lower() else None


def as_data(raw):
    """A data address for a small picture, or None. HTML answers and anything oversized are refused."""
    if raw and raw.startswith(ICO):
        raw = shrink_ico(raw)
    if not raw or len(raw) > LIMIT:
        return None
    kind = next((k for magic, k in KINDS if raw.startswith(magic)), None)
    if not kind and as_svg(raw):
        kind = "image/svg+xml"
    data = "data:%s;base64,%s" % (kind, base64.b64encode(raw).decode()) if kind else None
    return data if data and not find_leaks(data) else None        # picture data that happens to look like a key would stop the report from being written


def icon_links(page, base):
    """Addresses a page names as its icon, best first. Only https."""
    out = []
    for tag in re.findall(r"<link\b[^>]*>", page, re.I)[:200]:
        rel, href, sizes = (re.search(r"\b%s\s*=\s*[\"']?([^\"'>]+)" % a, tag, re.I) for a in ("rel", "href", "sizes"))
        if not (rel and href) or not re.search(r"(?i)\bicon\b", rel.group(1)) or "mask" in rel.group(1).lower():
            continue
        url = urljoin(base, html.unescape(href.group(1).strip()))
        if url.startswith("https://"):
            size = sizes.group(1).lower() if sizes else ""
            vector = bool(re.search(r"(?i)\.svg(\?|#|$)", url))
            out.append((0 if "32x32" in size else 3 if "apple" in rel.group(1).lower() else 2 if vector else 1, len(out), url))
    return [u for _p, _i, u in sorted(out)][:4]


def public(host):
    """True only for names that lead to an address on the open internet, never to this computer or a private network."""
    if not host or NOT_PUBLIC.search(host.lower()):
        return False
    try:
        found = socket.getaddrinfo(host, 443, proto=socket.IPPROTO_TCP)
    except (OSError, UnicodeError):
        return False
    return bool(found) and all(ipaddress.ip_address(f[4][0]).is_global for f in found)


class Careful(urllib.request.HTTPRedirectHandler):
    max_redirections = 4

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        u = urlparse(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl) if u.scheme == "https" and public(u.hostname) else None


OPENER = urllib.request.build_opener(Careful)


def get(url, most):
    u = urlparse(url)
    if u.scheme != "https" or not public(u.hostname):
        return None, url
    try:
        with OPENER.open(urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept": "image/*,text/html;q=0.5"}), timeout=6) as r:
            return r.read(most + 1), r.geturl()
    except (OSError, ValueError):
        return None, url


def from_site(host):
    raw, _u = get("https://%s/favicon.ico" % host, 400_000)
    data = as_data(raw)
    if data:
        return data
    page, base = get("https://%s/" % host, 300_000)
    for link in icon_links((page or b"").decode("utf-8", "replace"), base):
        data = as_data(get(link, 400_000)[0])
        if data:
            return data
    return None


def from_lookup(host):
    return as_data(get(LOOKUP % quote(host, safe=".-"), 400_000)[0])


def open_store(db):
    """Read the browser's icon file where it is, without locking it; a private copy only if that fails."""
    try:
        con = sqlite3.connect("file:%s?mode=ro&immutable=1" % quote(db), uri=True)
        con.execute("SELECT 1 FROM icon_mapping LIMIT 1").fetchall()
        return con, None
    except sqlite3.Error:
        tmp = tempfile.mkdtemp(prefix="access-lens-")
        os.chmod(tmp, 0o700)
        shutil.copyfile(db, os.path.join(tmp, "f.sqlite"))
        return sqlite3.connect(os.path.join(tmp, "f.sqlite")), tmp


def from_browsers(want, files=None):
    """Icons the browser already keeps for sites you visited. Only the rows for the wanted sites are read; nothing is sent anywhere."""
    found, hosts = {}, {}
    for dom, host in want.items():
        for h in {dom, host, "www." + dom}:
            hosts.setdefault(h, dom)
    for db in files if files is not None else [f for p in STORES for f in glob.glob(str(HOME / p))]:
        tmp = None
        try:
            con, tmp = open_store(db)
            pick = {}
            for url, icon in con.execute("SELECT page_url, icon_id FROM icon_mapping"):
                if not isinstance(url, str) or not url.startswith("https://"):
                    continue
                host = (host_of(url) or "").lower()
                dom, rank = (hosts[host], 0) if host in hosts else (site(host), 1)
                if dom in want and dom not in found and (dom not in pick or rank < pick[dom][0]):
                    pick[dom] = (rank, icon)
            for dom, (_r, icon) in pick.items():
                sizes = [(w or 0, d) for w, d in con.execute("SELECT width, image_data FROM favicon_bitmaps WHERE icon_id = ? AND image_data IS NOT NULL", (icon,)) if d]
                big = [s for s in sizes if s[0] >= 32]
                for _w, blob in ([min(big, key=lambda s: s[0])] if big else []) + sorted(sizes, key=lambda s: -s[0]):
                    data = as_data(bytes(blob))
                    if data:
                        found[dom] = data
                        break
            con.close()
        except (OSError, sqlite3.Error, ValueError):
            pass
        finally:
            if tmp:
                shutil.rmtree(tmp, ignore_errors=True)
    return found


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--clear", action="store_true")
    ap.add_argument("--limit", type=int, default=300)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--offline", action="store_true", help="only icons the browser already stored (default)")
    mode.add_argument("--online", action="store_true", help="also contact sites and the icon service")
    ap.add_argument("--no-lookup", action="store_true", help="never ask the public icon service")
    ap.add_argument("--from-dir", help="read <site>.ico, .png or .svg files from this folder instead of the network")
    ap.add_argument("--store", action="append", help="a browser icon file (Chrome-style 'Favicons') to read instead of the ones found")
    a = ap.parse_args()
    out = OUT / "icons.json"
    if a.clear:
        if out.exists():
            out.unlink()
        return print("Icons removed. Run build_map.py again.")
    graph = OUT / "map.json"
    if not graph.exists():
        sys.exit("Run build_map.py first")
    try:
        old = json.loads(out.read_text(encoding="utf-8")) if out.exists() else {}
    except ValueError:
        old = {}
    icons, missed = (old.get(k) if isinstance(old.get(k), dict) else {} for k in ("icons", "missed"))
    cat, today, want, known = Catalog(), datetime.date.today(), {}, set()
    nodes = [n for n in json.loads(graph.read_text(encoding="utf-8"))["nodes"] if n["type"] in ("service", "account") and re.match(r"^[a-z0-9.-]+\.[a-z]{2,}$", n.get("domain") or "")]
    nodes.sort(key=lambda n: (bool(n.get("minor")), {"stop": 0, "check": 1, "keep": 2}.get(n.get("verdict"), 3), -n.get("crit", 0)))
    for n in nodes:
        dom = n["domain"]
        if dom not in icons and dom not in want and len(want) < max(0, a.limit):
            want[dom] = cat.services.get(n.get("service") or "", {}).get("icon") or dom
            if n.get("service") in cat.services:
                known.add(dom)
    got = from_browsers(want, a.store) if not a.from_dir else {}
    local = len(got)
    recent = lambda dom: dom in missed and (today - datetime.date.fromisoformat(missed[dom])).days < 30
    rest = {d: h for d, h in want.items() if d not in got and not recent(d)}
    if a.from_dir:
        def read(dom):
            for ext in (".ico", ".png", ".svg"):
                p = os.path.join(a.from_dir, dom + ext)
                if os.path.isfile(p):
                    return as_data(open(p, "rb").read(400_001))
        got.update({dom: read(dom) for dom in rest})
    elif a.online:
        def fetch(item):
            dom, host = item
            return from_site(host) or (from_lookup(host) if dom in known and not a.no_lookup else None)
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            got.update(zip(rest, pool.map(fetch, rest.items())))
    for dom, data in got.items():
        if data:
            icons[dom] = data
            missed.pop(dom, None)
        else:
            missed[dom] = today.isoformat()
    stores = None if a.from_dir else [os.path.abspath(path) for path in a.store or []]
    safe_write(out, json.dumps(dict(icons=icons, missed=missed, stores=stores)))
    have = len([n for n in nodes if n["domain"] in icons])
    print("Icons: %d of %d sites have one (%d new, %d of them from your browser's own store). The rest show a letter. Run build_map.py again to see them."
          % (have, len(nodes), len([d for d in got.values() if d]), local))


if __name__ == "__main__":
    run_cli(main)
