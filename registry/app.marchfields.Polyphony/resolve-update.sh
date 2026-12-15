#!/usr/bin/env bash
# Update resolver for Polyphony.
#
# Upstream lives on GitLab (GNOME infrastructure) and its tag CI publishes
# one payload tarball per architecture to the project's generic package
# registry: .../packages/generic/polyphony/<version>/polyphony-<version>-<arch>.tar.xz
# The newest version is the highest version-shaped tag (sorted numerically,
# so a later maintenance tag on an older line can't win). There
# is no GitLab Release object per tag, so tags are the source of truth; a
# tag whose payload CI has not finished yet resolves to a URL that does not
# exist yet and the pin refresh simply retries on the next run.
#
# Prints {version, releaseDate, sources:[{filename, arch, url}...]} as JSON.
set -euo pipefail

project="36388"
api="https://gitlab.gnome.org/api/v4/projects/$project"

tags="$(curl -fsSL "$api/repository/tags?per_page=100")"
version="$(jq -r '[.[] | .name | select(test("^[0-9]+(\\.[0-9]+)*$"))]
  | sort_by(split(".") | map(tonumber)) | last // empty' <<<"$tags")"
date="$(jq -r --arg v "$version" '[.[] | select(.name == $v) | .commit.committed_date][0] // empty' <<<"$tags" | cut -c1-10)"

{ [ -n "$version" ] && [ "$version" != "null" ]; } || { echo "failed to resolve Polyphony release" >&2; exit 1; }
echo "resolved Polyphony $version ($date)" >&2

base="$api/packages/generic/polyphony/$version"
jq -n --arg v "$version" --arg d "$date" --arg b "$base" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"polyphony.tar.xz", arch:"x86_64",   url:($b + "/polyphony-" + $v + "-x86_64.tar.xz")},
     {filename:"polyphony.tar.xz", arch:"aarch64",  url:($b + "/polyphony-" + $v + "-aarch64.tar.xz")}
   ]}'
