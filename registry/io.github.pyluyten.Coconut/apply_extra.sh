#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
# Keep bin/ next to share/ so Coconut finds its language definitions.
tar --no-same-owner -xzf coconut.tar.gz
test -x bin/coconut
test -f share/coconut/language-specs/orgmode.lang
test -f share/coconut/language-specs/kdl.lang
rm coconut.tar.gz
