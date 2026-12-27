#!/bin/sh
set -eu

# Runs offline at install time. The official Linux archive is a prefix
# (bin/, lib/negs/, share/) with no top directory of its own: the app in
# lib/negs/ beside its OpenBLAS, and its film data in share/negs/data/.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f negs.tar.gz ] || { echo "missing extra-data: negs.tar.gz" >&2; exit 1; }
rm -rf negs negs.staging
mkdir negs.staging
bsdtar --no-same-owner --no-xattrs -xf negs.tar.gz -C negs.staging
rm -f negs.tar.gz

for f in negs spektrafilm-native spektrafilm spektrafilm-f64; do
    [ -f "negs.staging/lib/negs/$f" ] \
        || { echo "lib/negs/$f not found in the archive" >&2; exit 1; }
    chmod +x "negs.staging/lib/negs/$f"
done
[ -f negs.staging/lib/negs/libopenblas.so.0 ] \
    || { echo "lib/negs/libopenblas.so.0 not found in the archive" >&2; exit 1; }
[ -d negs.staging/share/negs/data ] \
    || { echo "share/negs/data not found in the archive" >&2; exit 1; }
mv negs.staging negs
