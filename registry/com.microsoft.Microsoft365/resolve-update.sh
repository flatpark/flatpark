#!/usr/bin/env bash
# Resolve the Office Deployment Tool pin, which is separate from the Office
# release channel selected by the deployment XML.
set -euo pipefail

page=https://www.microsoft.com/en-us/download/details.aspx?id=49117
html=$(curl -fsSL --max-time 40 --retry 2 "$page")
mapfile -t assets < <(
    grep -Eio 'https://download\.microsoft\.com/download/[[:xdigit:]-]{36}/officedeploymenttool_[0-9]+-[0-9]+\.exe' <<<"$html" |
        sort -u
)
if [[ ${#assets[@]} -ne 1 ]]; then
    printf 'Expected one Office Deployment Tool download on %s, found %s\n' "$page" "${#assets[@]}" >&2
    exit 1
fi

url=${assets[0]}
filename=${url##*/}
build=${filename#officedeploymenttool_}
build=${build%.exe}
version="16.0.${build/-/.}"

published=$(sed -nE 's#.*Date Published:</h3>[[:space:]]*<p[^>]*>([0-9]{1,2}/[0-9]{1,2}/[0-9]{4})</p>.*#\1#p' <<<"$html" | sed -n '1p')
release_date=''
if [[ -n "$published" ]]; then
    release_date=$(LC_ALL=C date -u -d "$published" +%F)
fi

jq -n --arg url "$url" --arg version "$version" --arg date "$release_date" \
    '{version: $version, sources: [{filename: "office-deployment-tool.exe", url: $url}]}
     + (if $date == "" then {} else {releaseDate: $date} end)'
