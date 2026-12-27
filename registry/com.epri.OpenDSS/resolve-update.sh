#!/usr/bin/env bash
# Update resolver for OpenDSS. Prints the installer first, then the NumPy wheel
# the bundled Windows Python (pycontrol) uses, which has releases of its own:
# update-pins.mjs re-pins the wheel when it moves without adding a <release>.
set -euo pipefail
# The official feed contains installer filenames and dates. Read the version
# from the accompanying upstream README, rather than guessing from filenames.
feed="$(curl -fsSL --retry 3 'https://sourceforge.net/projects/electricdss/rss?path=/OpenDSS')"
readme="$(curl -fsSL --retry 3 'https://downloads.sourceforge.net/project/electricdss/OpenDSS/README.txt')"
app="$(python3 - "$feed" "$readme" <<'PY'
import email.utils, json, re, sys, xml.etree.ElementTree as ET
feed, readme = sys.argv[1:]
versions = re.findall(r'^Version\s+(\d+(?:\.\d+){3})\b', readme, re.M | re.I)
if len(versions) != 1:
    raise SystemExit('expected one version in upstream README')
version = versions[0]
items = []
for item in ET.fromstring(feed).findall('./channel/item'):
    path = item.findtext('title', '')
    if re.fullmatch(r'/OpenDSS/OpenDSSInstaller_?\d+_\d+\.exe', path):
        items.append((email.utils.parsedate_to_datetime(item.findtext('pubDate')), path, item))
if not items:
    raise SystemExit('no OpenDSS installer in feed')
date, path, item = max(items, key=lambda x: x[0])
# Upstream filenames encode the major, minor, patch and revision digits.
parts = version.split('.')
expected = ''.join(parts[:3]) + '_' + parts[3]
if not re.fullmatch(r'/OpenDSS/OpenDSSInstaller_?' + re.escape(expected) + r'\.exe', path):
    raise SystemExit('newest installer does not match README version')
content = item.find('{http://video.search.yahoo.com/mrss/}content')
if content is None or not content.get('filesize'):
    raise SystemExit('installer has no feed size')
print(json.dumps({'version': version, 'releaseDate': date.date().isoformat(), 'sources': [{'filename': 'OpenDSSInstaller.exe', 'url': 'https://downloads.sourceforge.net/project/electricdss' + path, 'size': int(content.get('filesize'))}]}))
PY
)"

# NumPy: the newest stable, non-yanked 2.2.x release with a CPython 3.12
# Windows x64 wheel. Not simply the project's latest: a release can drop this
# ABI, and the 2.2 series is the line DSSpyServer has been checked against.
# PyPI publishes the wheel's sha256 and size, so a re-upload is noticed too.
numpy="$(curl -fsSL --max-time 60 --retry 3 https://pypi.org/pypi/numpy/json | jq -ce '
  "2.2" as $series | "-cp312-cp312-win_amd64.whl" as $suffix
  | [.releases | to_entries[]
     | select(.key | test("^[0-9]+(\\.[0-9]+)*$"))
     | select(.key == $series or (.key | startswith($series + ".")))
     | .key as $ver
     | {v: ($ver | split(".") | map(tonumber)), ver: $ver,
        files: [.value[] | select(.filename == "numpy-\($ver)\($suffix)"
                                  and .packagetype == "bdist_wheel" and .yanked == false)]}
     | select(.files | length > 0)]
  | if length == 0 then error("numpy: no stable \($series) wheel ending in \($suffix)") else . end
  | max_by(.v)
  | if (.files | length) != 1 then error("numpy: expected one wheel for " + .ver) else .files[0] end
  | .filename as $f
  | if (.url | startswith("https://files.pythonhosted.org/packages/") and endswith("/" + $f) | not)
      then error("numpy: unexpected wheel URL " + .url)
    elif (.digests.sha256 // "" | test("^[0-9a-f]{64}$") | not) then error("numpy: no sha256 for " + $f)
    elif (.size | type) != "number" or .size <= 0 then error("numpy: no size for " + $f)
    else {filename: "pycontrol-numpy.whl", arch: "x86_64", url, sha256: .digests.sha256, size} end')"
echo "resolved numpy $(jq -r .url <<<"$numpy")" >&2

jq -e --argjson numpy "$numpy" '.sources += [$numpy]' <<<"$app"
