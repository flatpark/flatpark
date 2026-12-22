#!/bin/sh
set -eu
mkdir -p dangerzone
bsdtar -xOf dangerzone.deb data.tar.xz | tar -xJf - --no-same-owner --no-same-permissions -C dangerzone
site=dangerzone/usr/lib/python3/dist-packages
resources=dangerzone/usr/share/dangerzone
mkdir -p "$resources/tessdata"
# Dangerzone exposes language models from ocr-languages.json. The separate
# script profiles are not selectable. Keep the top-level auxiliary models too.
tar -xzf tessdata-fast.tar.gz --no-same-owner --no-same-permissions --strip-components=1 \
    -C "$resources/tessdata" --wildcards --no-wildcards-match-slash -- '*/[a-z]*.traineddata' '*/LICENSE'
# Give Python the vendor's share/dangerzone relative to sys.prefix while
# keeping the runtime's interpreter, stdlib and system packages.
printf 'home = /usr/bin\ninclude-system-site-packages = true\n' > dangerzone/usr/pyvenv.cfg
ln -s /usr/bin/python3 dangerzone/usr/bin/python3

python3 - "$site" "$resources" <<'PYTHON'
import json
import sys
from pathlib import Path

site, resources = map(Path, sys.argv[1:])
languages = json.loads((resources / "ocr-languages.json").read_text())
missing = [code for code in sorted(set(languages.values()))
           if not (resources / "tessdata" / f"{code}.traineddata").is_file()]
if not languages or missing:
    raise SystemExit(f"Missing OCR language models: {', '.join(missing)}")

# The Linux lookup uses fixed /usr paths and passes its result explicitly
# to PyMuPDF. The runtime's /usr is read-only and TESSDATA_PREFIX won't help.
path = site / "dangerzone/util.py"
source = path.read_text()
anchor = '    tessdata_dirs = [\n'
if source.count(anchor) != 1:
    raise SystemExit(f"Unexpected upstream tessdata lookup in {path}")
path.write_text(source.replace(anchor, anchor + '        get_resource_path("tessdata"),\n'))
PYTHON
for wheel in ./*.whl; do
    bsdtar -xf "$wheel" --no-same-owner --no-same-permissions -C "$site"
done
test -x "$resources/vendor/cosign"
rm dangerzone.deb tessdata-fast.tar.gz ./*.whl
