#!/usr/bin/env bash
set -euo pipefail
api=https://api.github.com/repos/ggml-org/llama.cpp/releases
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api/latest")"
# Stable releases can select a binary build through upstream's nightly-tag.txt.
# Follow that pointer rather than choosing an arbitrary newer prerelease.
pointer="$(jq -r '[.assets[] | select(.name == "nightly-tag.txt")] | if length == 1 then .[0].browser_download_url elif length == 0 then "" else error("ambiguous binary release pointer") end' <<<"$release")"
if [ -n "$pointer" ]; then
    case "$pointer" in
        https://github.com/ggml-org/llama.cpp/releases/download/*/nightly-tag.txt) ;;
        *) echo 'unexpected upstream pointer URL' >&2; exit 1 ;;
    esac
    tag="$(curl -fsSL "$pointer")"
    [[ "$tag" =~ ^b[0-9]+$ ]] || { echo 'invalid binary release tag' >&2; exit 1; }
    release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api/tags/$tag")"
fi
# Upstream switched its Ubuntu ROCm release job off on 2026-12-18
# (ggml-org/llama.cpp#35140, "if: ${{ false && ... }}" until a HIP ccache bug
# is fixed), so newer builds carry no Linux ROCm asset. While that switch is
# in place, stay on the build already pinned instead of failing every sweep;
# the last builds before the switch may carry the bug, so they are not picked
# either. Once upstream turns the job back on, the pointer is followed again;
# if the job is removed outright, the check below fails as before.
has_asset() { jq -e '.tag_name as $t | any(.assets[]; .name == ("llama-" + $t + "-bin-ubuntu-rocm-10.0-x64.tar.gz"))' >/dev/null <<<"$1"; }
if ! has_asset "$release"; then
    workflow="$(curl -fsSL https://raw.githubusercontent.com/ggml-org/llama.cpp/master/.github/workflows/release.yml)"
    if awk '/^  ubuntu-24-rocm:/ { job = 1; next } job && /^  [A-Za-z0-9_-]+:/ { exit } job && /^    if: \$\{\{ false &&/ { found = 1 } END { exit !found }' <<<"$workflow"; then
        pinned="$(sed -n 's|^ *url: https://github.com/ggml-org/llama.cpp/releases/download/\(b[0-9]*\)/llama-b[0-9]*-bin-ubuntu-rocm-10.0-x64.tar.gz$|\1|p' io.github.ggml_org.LlamaCpp.ROCM10.yml)"
        [[ "$pinned" =~ ^b[0-9]+$ ]] || { echo 'cannot read the pinned build from the manifest' >&2; exit 1; }
        echo "upstream's Ubuntu ROCm release job is switched off; staying on $pinned" >&2
        release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api/tags/$pinned")"
    fi
fi
jq -e '
    . as $r | [.assets[] | select(.name == ("llama-" + $r.tag_name + "-bin-ubuntu-rocm-10.0-x64.tar.gz"))] as $assets
    | if ($assets | length) != 1 then error("expected exactly one Linux ROCm 10.0 asset") else
      {version: .tag_name, releaseDate: .published_at[0:10],
       sources: [{filename: "llama.tar.gz", arch: "x86_64", url: $assets[0].browser_download_url}]}
      end' <<<"$release"
