#!/bin/sh
set -eu

# Runs offline at install time and on every update. The download is Cargo's
# official Linux archive from its GitHub release, built by Cargo's own CI
# against GNOME 51: cargo/bin/cargo-app, its translations, the compiled
# GSettings schema and the licence. GTK, libadwaita and libsecret come from
# the runtime. The binary runs unmodified.

cd "${EXTRA_ROOT:-/app/extra}"

[ -f cargo.tar.xz ] || { echo "missing extra-data: cargo.tar.xz" >&2; exit 1; }

# Runs again on every update in the same /app/extra: drop the old tree first.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring the recorded uid/gid would abort the unpack.
rm -rf cargo
bsdtar --no-same-owner -xf cargo.tar.xz
[ -f cargo/bin/cargo-app ] || { echo "cargo/bin/cargo-app not found in cargo.tar.xz" >&2; exit 1; }
chmod +x cargo/bin/cargo-app

rm -f cargo.tar.xz
