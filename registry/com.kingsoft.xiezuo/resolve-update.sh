#!/usr/bin/env bash
set -euo pipefail

# The vendor's public website signs the summary endpoint with md5(path + rand).
# The stable download URL redirects to a freshly signed CDN URL at request time.
for command in curl python3 md5sum node; do
  command -v "$command" >/dev/null 2>&1 || { echo "Missing command: $command" >&2; exit 1; }
done
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
rand=5
token="$(printf '/bin/version/summary%s' "$rand" | md5sum)"
token="${token%% *}"
curl -fsSL --max-redirs 0 --max-time 30 -H "x-rand: $rand" -H "x-token: $token" \
  https://xz.wps.cn/bin/version/summary -o "$work/summary.json"
url=https://woa.wps.cn/download/deb-X64
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
node "$here/../../scripts/update/download-resolver-metadata.mjs" \
  "$url" 2097152 1048576 > "$work/head.deb"
python3 - "$work/summary.json" "$work/head.deb" "$url" <<'PY'
import io
import json
import re
import sys
import tarfile

with open(sys.argv[1], encoding="utf-8") as f:
    version = json.load(f)["summary"]["deb-x64"]
if not isinstance(version, str) or not re.fullmatch(r"[0-9]+(?:\.[0-9]+){2,3}", version):
    sys.exit("Invalid deb-x64 version in the official summary")
with open(sys.argv[2], "rb") as f:
    data = f.read()
if not data.startswith(b"!<arch>\n"):
    sys.exit("Download does not start with a Debian ar archive")
offset = 8
fields = None
while offset + 60 <= len(data):
    header = data[offset:offset + 60]
    if header[58:60] != b"`\n":
        sys.exit("Invalid ar member header")
    name = header[:16].decode("ascii").strip().rstrip("/")
    size = int(header[48:58])
    offset += 60
    if name.startswith("control.tar"):
        if offset + size > len(data):
            sys.exit("Debian control archive exceeds the downloaded prefix")
        with tarfile.open(fileobj=io.BytesIO(data[offset:offset + size])) as archive:
            entry = next((m for m in archive.getmembers() if m.name.lstrip("./") == "control"), None)
            if entry is None:
                sys.exit("Debian control file not found")
            control = archive.extractfile(entry).read().decode("utf-8")
        fields = dict(line.split(":", 1) for line in control.splitlines()
                      if ":" in line and not line[0].isspace())
        fields = {k: v.strip() for k, v in fields.items()}
        break
    offset += size + (size & 1)
if fields is None:
    sys.exit("Debian control archive not found in the downloaded prefix")
if (fields.get("Package"), fields.get("Version"), fields.get("Architecture")) != ("kingsoft-xiezuo", version, "amd64"):
    sys.exit("Official version summary and Debian package metadata disagree")
print(json.dumps({"version": version, "sources": [{"filename": "xiezuo.deb", "url": sys.argv[3]}]}))
PY
