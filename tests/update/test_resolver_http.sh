#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless curl jq python3
use_tmp
export REAL_CURL
REAL_CURL="$(command -v curl)"
mkdir "$tmp/bin"
export PATH="$tmp/bin:$PATH" PROBE_LOG="$tmp/probe"
cat > "$tmp/bin/curl" <<'SH'
#!/usr/bin/env bash
case "${*: -1}" in
    https://work.weixin.qq.com/*|https://download.10jqka.com.cn/*|https://tenzen.studio/api/v1/photon/download\?*)
        printf '%s' "$DOWNLOAD_URL" ;;
    https://tenzen.studio/api/v1/photon/releases/latest)
        printf '%s' '{"version":"0.1.98","targets":[{"platform":"linux","arch":"x64","formats":["appimage"]},{"platform":"linux","arch":"arm64","formats":["appimage"]}]}' ;;
    https://www.jianguoyun.com/static/exe/latestVersion\?*)
        jq -n --arg url "$DOWNLOAD_URL" '[{OS:"linux-jdk7-x64",stVer:"6.4.3",stUrl:$url}]' ;;
    https://global.wps.com/*)
        jq -n --arg url "$DOWNLOAD_URL" '{downloadUrl:{linux:{debUrl:$url}}}' ;;
    https://www.workbuddy.ai/v2/update\?*)
        jq -n --arg ts "$FEED_TIMESTAMP" '{
            url:"https://download.codebuddy.ai/workbuddy/saas/linux-x64-deb/WorkBuddy-linux-x64-deb-99.0.0-abcdef.deb",
            timestamp:$ts
        }' ;;
    *)
        printf '%s\n' "${*: -1}" >> "$PROBE_LOG"
        if [ -n "${REDIRECT_PROBE:-}" ]; then
            exec "$REAL_CURL" --noproxy '*' "${@:1:$#-1}" "$REDIRECT_PROBE"
        fi
        printf 'Last-Modified: Sat, 21 Nov 2026 09:15:44 GMT\r\nContent-Length: 123\r\n'
        ;;
esac
SH
chmod +x "$tmp/bin/curl"

resolve() { bash "$ROOT/registry/$1/resolve-update.sh" > "$tmp/out" 2> "$tmp/err"; }
reject_download() {
    : > "$PROBE_LOG"
    if DOWNLOAD_URL="$2" resolve "$1"; then
        echo "FAIL: $1 accepted a URL outside the vendor download authority"
        exit 1
    fi
    assert_contains "$tmp/err" 'unexpected'
    test ! -s "$PROBE_LOG"
}

reject_download com.tencent.WeCom 'https://other.example/WeCom_5.0.16.6016.exe'
reject_download cn.com._10jqka.Hevo 'https://other.example?x=mirror.thsi.cn/dir/THS_hevo_gc_15.2.1.21.exe'
reject_download com.wps.Office 'https://other.example/path/mirror.wpscdn.com/wps-office.deb'
reject_download com.tenzen.photon 'https://other.example/0.1.98/Photon.AppImage'
reject_download com.jianguoyun.Nutstore 'https://other.example/st/6.4.3/nutstore_client-6.4.3-linux-x86_64-public.tar.gz'

DOWNLOAD_URL='https://dldir1.qq.com/wework/work_weixin/WeCom_5.0.16.6016.exe' resolve com.tencent.WeCom
assert_contains "$tmp/out" '"version": "5.0.16.6016"'
assert_contains "$tmp/out" '"releaseDate": "2026-11-21"'
DOWNLOAD_URL='https://sp.thsi.cn/files/THS_hevo_gc_15.2.1.21.exe' resolve cn.com._10jqka.Hevo
assert_contains "$tmp/out" '"version": "15.2.1.21"'
assert_contains "$tmp/out" '"releaseDate": "2026-11-21"'
DOWNLOAD_URL='https://downloads.tenzen.studio/photon/stable/linux/0.1.98/Photon-Studio-0.1.98-linux-x64.AppImage' resolve com.tenzen.photon
assert_contains "$tmp/out" '"version": "0.1.98"'
DOWNLOAD_URL='https://dc-pkg-cdn.jianguoyun.com/static/exe/st/6.4.3/nutstore_client-6.4.3-linux-x86_64-public.tar.gz' resolve com.jianguoyun.Nutstore
assert_contains "$tmp/out" '"version": "6.4.3"'

: > "$PROBE_LOG"
FEED_TIMESTAMP=$'1 https://other.example/\n' resolve com.tencent.WorkBuddyAI
expected='https://codebuddy-1328495429.cos.accelerate.myqcloud.com/workbuddy/saas/linux-x64/WorkBuddy-linux-x64-99.0.0-abcdef.deb'
test "$(cat "$PROBE_LOG")" = "$expected"
assert_contains "$tmp/out" '"version": "99.0.0-abcdef"'

# Keep the vendor responses stubbed, then use real curl for the download probe.
python3 -u - > "$tmp/server.log" 2>&1 <<'PY' &
from http.server import BaseHTTPRequestHandler, HTTPServer

class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        print(self.path)
        if self.path == "/probe":
            self.send_response(302)
            self.send_header("Location", "/followed")
        else:
            self.send_response(200)
            self.send_header("Content-Length", "0")
        self.end_headers()

    do_HEAD = do_GET

with HTTPServer(("127.0.0.1", 0), Fixture) as server:
    print(server.server_port)
    server.serve_forever()
PY
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do [ -s "$tmp/server.log" ] && break; sleep 0.1; done
read -r port < "$tmp/server.log"
[[ "$port" =~ ^[0-9]+$ ]]
export REDIRECT_PROBE="http://127.0.0.1:$port/probe"
for id in com.jianguoyun.Nutstore com.tencent.WorkBuddyAI com.wps.Office; do
    case "$id" in
        com.jianguoyun.Nutstore) DOWNLOAD_URL='https://dc-pkg-cdn.jianguoyun.com/st/6.4.3/nutstore_client-6.4.3-linux-x86_64-public.tar.gz' ;;
        com.wps.Office) DOWNLOAD_URL='https://wdl1.pcfg.cache.wpscdn.com/wps-office.deb' ;;
    esac
    if DOWNLOAD_URL="${DOWNLOAD_URL:-}" FEED_TIMESTAMP=1 resolve "$id"; then
        echo "FAIL: $id accepted a redirected download probe"
        exit 1
    fi
    assert_contains "$tmp/err" 'Maximum (0) redirects followed'
done
unset REDIRECT_PROBE
test "$(grep -cx '/probe' "$tmp/server.log")" = 3
if grep -qx '/followed' "$tmp/server.log"; then
    echo 'FAIL: curl reached the secondary destination'
    exit 1
fi

# Run the real Python resolver entry points up to their first API response.
# Use urllib's redirect handler to inspect the outgoing headers, without a network.
cat > "$tmp/sitecustomize.py" <<'PY'
import urllib.request

def check(request, timeout):
    assert request.host == "api.github.com"
    assert request.get_header("Authorization") == "Bearer fixture-token"
    for location in ("https://other.example/api", "https://api.github.com/renamed", "http://api.github.com/api"):
        redirected = urllib.request.HTTPRedirectHandler().redirect_request(
            request, None, 302, "Found", {}, location
        )
        assert not redirected.has_header("Authorization")
    raise SystemExit("fixture: initial request authenticated, redirect unauthenticated")

urllib.request.urlopen = check
PY
export PYTHONPATH="$tmp" GITHUB_TOKEN=fixture-token
for id in dev.wolklaw.Androidbox io.github.oop7.YTSage; do
    if resolve "$id"; then echo "FAIL: expected the API fixture to stop $id"; exit 1; fi
    assert_contains "$tmp/err" 'fixture: initial request authenticated, redirect unauthenticated'
done
echo 'test_resolver_http: PASS'
