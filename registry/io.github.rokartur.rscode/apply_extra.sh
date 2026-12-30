#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Sdk. Upstream's Linux tarball
# holds one top-level directory (RSCode-linux-<arch>/) with the `rscode`
# binary, the `bun` that runs the extension host, and resources/app (product
# metadata, the built-in extensions and the extension host). The binary finds
# all of it next to itself, so the whole directory moves to /app/extra/rscode,
# the stable path the wrapper execs. The desktop entry, icon, MIME definition
# and metainfo come from the manifest at build time.
#
# product.json gets the two changes upstream's own Flatpak makes
# (port/tools/linux/store-packages), as the developer asked in
# rokartur/rscode#2005: linuxDesktopName becomes the app id, so the window
# matches io.github.rokartur.rscode.desktop, and updateUrl goes, so only
# `flatpak update` offers updates.

LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive="rscode.tar.gz"
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

rm -rf stage rscode
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and the archive records uid/gid 1001.
bsdtar --no-same-owner -xf "$archive" -C stage

# Read the top-level directory out of the archive instead of hardcoding its
# name, and fail if there isn't exactly one.
set -- stage/*/
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one top-level directory in $archive, found: $*" >&2; exit 1; }
mv "$1" rscode
rm -rf stage "$archive"

for f in rscode/rscode rscode/bun; do
  [ -x "$f" ] || { echo "RSCode payload missing executable: $f" >&2; exit 1; }
done
[ -f rscode/resources/app/product.json ] || { echo "RSCode payload missing resources/app/product.json" >&2; exit 1; }

python3 - rscode/resources/app/product.json <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    product = json.load(f)
product["linuxDesktopName"] = "io.github.rokartur.rscode"
product.pop("updateUrl", None)
with open(path, "w", encoding="utf-8") as f:
    json.dump(product, f, indent="\t", ensure_ascii=False)
    f.write("\n")
PY
