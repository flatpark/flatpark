#!/bin/sh
set -eu

# Runs offline at install time. Stages cellar's static CLI, the launcher every
# Wine package shares, under the name /app/bin/cellar links to, and unpacks the
# patched Wine DLLs into a library by Wine version, where cellar looks for them
# (/app/share/cellar/patches links to it). The vendor's installer stays as
# downloaded: cellar runs it in the user's own Wine prefix on first launch
# (cellar.toml, [install] method = "run").

cd "${EXTRA_ROOT:-/app/extra}"

for f in cellar-cli-x86_64 hevo-setup.exe wine-patch-11.0.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
mv cellar-cli-x86_64 cellar
chmod +x cellar
mkdir -p patches/11.0
tar --no-same-owner --strip-components=1 -xJf wine-patch-11.0.tar.xz -C patches/11.0
rm wine-patch-11.0.tar.xz
