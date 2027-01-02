#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
for file in cellar-cli-x86_64 office-deployment-tool.exe; do
    [ -s "$file" ] || { printf 'Missing extra-data: %s\n' "$file" >&2; exit 1; }
done
install -m 0755 cellar-cli-x86_64 cellar
rm cellar-cli-x86_64

# The Office Deployment Tool is a PE self-extractor with a CAB after its
# sections. Extract only the installer and licence from that CAB.
scratch=$(mktemp -d .office-extract.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
python3 - "$scratch/office.cab" <<'PY'
from pathlib import Path
from struct import unpack_from
import sys

payload = Path("office-deployment-tool.exe").read_bytes()
if len(payload) < 64 or payload[:2] != b"MZ":
    raise SystemExit("Office Deployment Tool is not a PE executable")
pe, = unpack_from("<I", payload, 0x3c)
if pe + 24 > len(payload) or payload[pe:pe + 4] != b"PE\0\0":
    raise SystemExit("Office Deployment Tool has an invalid PE header")
count, = unpack_from("<H", payload, pe + 6)
optional_size, = unpack_from("<H", payload, pe + 20)
sections = pe + 24 + optional_size
if not count or sections + 40 * count > len(payload):
    raise SystemExit("Office Deployment Tool has an invalid PE section table")

offset = 0
for section in range(sections, sections + 40 * count, 40):
    size, start = unpack_from("<II", payload, section + 16)
    offset = max(offset, start + size)
if offset + 36 > len(payload) or payload[offset:offset + 4] != b"MSCF":
    raise SystemExit("Office cabinet is missing after the PE sections")
cab_size, = unpack_from("<I", payload, offset + 8)
if cab_size < 36 or offset + cab_size > len(payload):
    raise SystemExit("Office cabinet has an invalid size")
Path(sys.argv[1]).write_bytes(payload[offset:offset + cab_size])
PY
mkdir office
bsdtar -xOf "$scratch/office.cab" setup.exe >office/setup.exe
bsdtar -xOf "$scratch/office.cab" EULA >office/EULA
test -s office/setup.exe
test -s office/EULA
rm office-deployment-tool.exe
