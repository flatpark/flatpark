#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} 'https://api.github.com/repos/arwidcool/BetterSPICE/releases?per_page=100')"
pick="$(jq -c '[.[] | select(.draft == false and .prerelease == false) | select(.tag_name | test("^betterspice-v[0-9]+\\.[0-9]+\\.[0-9]+$")) | . as $r | select(any(.assets[]; .name == ("BetterSPICE-" + ($r.tag_name | ltrimstr("betterspice-v")) + "-Linux-x86_64.AppImage")))] | sort_by(.tag_name | ltrimstr("betterspice-v") | split(".") | map(tonumber)) | last' <<<"$rel")"
[ "$pick" != null ] || { echo 'No BetterSPICE AppImage release found' >&2; exit 1; }
jq -n --argjson rel "$pick" '{version: ($rel.tag_name | ltrimstr("betterspice-v")), releaseDate: ($rel.published_at[0:10]), sources: [{filename:"betterspice.AppImage", url: ([$rel.assets[] | select(.name == ("BetterSPICE-" + ($rel.tag_name | ltrimstr("betterspice-v")) + "-Linux-x86_64.AppImage")) | .browser_download_url] | first)}]}'
