#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# The release tarball stores the executable as a top-level file.
rm -rf stage app
mkdir stage
bsdtar --no-same-owner -xf rusty-teams.tar.gz -C stage
test -f stage/teams && test -x stage/teams || {
    echo "Rusty Teams executable is missing from the release tarball" >&2
    exit 1
}
mv stage app
rm -f rusty-teams.tar.gz
