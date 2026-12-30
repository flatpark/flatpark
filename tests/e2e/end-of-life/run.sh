#!/bin/bash
# End-of-life e2e: a real flatpak client installs two apps from a repository
# published with the real scripts, then one is renamed (config/end-of-life.yml
# with `rebase`) and one de-listed, and scripts/publish/apply-eol.sh marks
# them. The client's `flatpak update -y` must replace the renamed app with the
# new id and carry its ~/.var/app data over, and show the de-listed app's
# notice. Needs podman (privileged: flatpak run uses bubblewrap) and network
# access for the images. Nothing runs flatpak on the host.
#
#   tests/e2e/end-of-life/run.sh
#
# SERVER_BASE is the GitHub runner's distro (ubuntu-26.04); CLIENT_BASE a user's.
set -uo pipefail
K=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$K/../../.." && pwd)
SERVER_BASE=${SERVER_BASE:-docker.io/library/ubuntu:26.04}
CLIENT_BASE=${CLIENT_BASE:-docker.io/library/debian:trixie}
fails=0; mkdir -p "$ROOT/out"; log=$ROOT/out/end-of-life-e2e.log; : > "$log"
img() { local t; t=localhost/eol-e2e:$(echo "${1##*/}" | tr -c 'a-z0-9\n' '-'); podman build -q --build-arg BASE="$1" -t "$t" "$K" >/dev/null && echo "$t"; }
cleanup() { podman rm -f -t0 eol-srv eol-client >/dev/null 2>&1; podman volume rm -f eol-srv >/dev/null 2>&1; }
trap cleanup EXIT; cleanup
S=$(img "$SERVER_BASE") || { echo "image build failed: $SERVER_BASE"; exit 1; }
C=$(img "$CLIENT_BASE") || { echo "image build failed: $CLIENT_BASE"; exit 1; }
podman volume create eol-srv >/dev/null
# shellcheck disable=SC2329  # called through check
srv() { podman run --rm --network host -v eol-srv:/srv -v "$ROOT:/src:ro" "$S" /src/tests/e2e/end-of-life/server.sh "$@"; }
# shellcheck disable=SC2329  # called through check
cli() { podman exec eol-client /src/tests/e2e/end-of-life/client.sh "$@"; }

# check <desc> <want: a grep -E pattern, or !pattern for "must not match"> <cmd...>
check() { local desc=$1 want=$2 out rc ok; shift 2
  out=$("$@" 2>&1); rc=$?
  { echo "### $desc (rc=$rc): $*"; echo "$out"; } >> "$log"
  if [ "${want:0:1}" = '!' ]; then
    [ $rc -eq 0 ] && ! grep -qE -- "${want:1}" <<<"$out" && ok=1 || ok=0
  else
    [ $rc -eq 0 ] && grep -qE -- "$want" <<<"$out" && ok=1 || ok=0
  fi
  if [ $ok = 1 ]; then echo "PASS $desc"; else echo "FAIL $desc"; fails=$((fails+1)); tail -5 <<<"$out" | sed 's/^/     | /'; fi; }

echo "== server: $(podman run --rm "$S" flatpak --version), client: $(podman run --rm "$C" flatpak --version)"
check "server: repository published" 'summary refreshed and signed' srv init
podman run -d --name eol-srv --network host -v eol-srv:/srv -v "$ROOT:/src:ro" "$S" /src/tests/e2e/end-of-life/server.sh serve >/dev/null
podman run -d --name eol-client --privileged --network host -v "$ROOT:/src:ro" "$C" sleep infinity >/dev/null
sleep 1

echo; echo "######## before"
check "client installs both apps and runs the old one" '^old: no-data$' cli install
check "the old app has data"                           '^old: kept-data$' cli write-data

echo; echo "######## rename + de-list, published"
check "apply-eol marks the old app with a rebase" 'app/org.flatpark.OldName/x86_64/stable -> app/org.flatpark.NewName/x86_64/stable' srv eol
check "client: update replaces the renamed app"   'org\.flatpark\.OldName.*(replaced|rebased|end-of-life)' cli update
check "client: new id installed, old id gone"     '^org\.flatpark\.Gone org\.flatpark\.NewName $' cli list
check "client: the new app has the old data"      '^new: kept-data$' cli run-new
check "client: old data dir is a link to the new" 'org\.flatpark\.OldName -> org\.flatpark\.NewName' cli data-dir
check "client: de-listed app shows its notice"    "Upstream stopped; it won't get updates\. Remove it: flatpak uninstall org\.flatpark\.Gone \(https://flatpark\.org/docs/reference/delisted/\)" cli remote-info
check "client: the de-listed app still runs"      '^gone: no-data$' cli run-gone
check "server: a second apply-eol changes nothing" '0 ref\(s\) marked, 2 already up to date' srv eol

echo; [ $fails -eq 0 ] && echo "ALL PASS" || echo "$fails FAILED (details: $log)"
exit $fails
