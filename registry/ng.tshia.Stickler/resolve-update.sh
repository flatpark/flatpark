#!/usr/bin/env bash
# Update resolver for Stickler.
#
# Prints the newest release and its two downloads as JSON on stdout:
#   - stickler.deb: the release's Stickler-<n>_amd64.deb (releases are numbered 1, 2, 3 …; the
#     tag is v<n>);
#   - pyyaml.whl: PyYAML's wheel for the runtime's Python 3.14, in the version Stickler's uv.lock
#     pins at that tag, with PyPI's sha256 and size.
# Logs go to stderr.
set -euo pipefail

repo="niklastshiang/stickler"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq; need awk

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "Stickler-${version}_amd64.deb" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
[[ "$tag" =~ ^v[0-9]+$ ]] && [ -n "$url" ] || { echo "failed to resolve Stickler's release" >&2; exit 1; }

lock="$(curl -fsSL "https://raw.githubusercontent.com/$repo/$tag/uv.lock")"
pyyaml="$(awk '/^name = "pyyaml"$/ { getline; gsub(/^version = "|"$/, ""); print; exit }' <<<"$lock")"
[ -n "$pyyaml" ] || { echo "PyYAML not found in uv.lock at $tag" >&2; exit 1; }
# cp314: org.gnome.Platform//51's Python; a runtime with another Python needs its wheel
wheel="$(curl -fsSL "https://pypi.org/pypi/PyYAML/$pyyaml/json" | jq -c \
        '[.urls[] | select(.filename | test("-cp314-cp314-manylinux[^ ]*x86_64[^ ]*\\.whl$"))][0]')"
[ "$wheel" != "null" ] || { echo "no cp314 x86_64 wheel for PyYAML $pyyaml" >&2; exit 1; }

echo "resolved Stickler $version ($date): $url; PyYAML $pyyaml" >&2
jq -n --arg v "$version" --arg d "$date" --arg u "$url" --argjson w "$wheel" '{
  version: $v,
  releaseDate: $d,
  releaseUrl: ("https://github.com/niklastshiang/stickler/releases/tag/v" + $v),
  sources: [
    {filename: "stickler.deb", url: $u},
    {filename: "pyyaml.whl", url: $w.url, sha256: $w.digests.sha256, size: $w.size}
  ]
}'
