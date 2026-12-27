#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f pdfjs.zip ] || { echo "missing extra-data: pdfjs.zip" >&2; exit 1; }

rm -rf stage
mkdir stage
bsdtar --no-same-owner -xf pdfjs.zip -C stage
for file in web/viewer.html web/viewer.mjs build/pdf.mjs build/pdf.worker.mjs; do
    [ -f "stage/$file" ] || { echo "$file not found in PDF.js ZIP" >&2; exit 1; }
done

rm -rf pdfjs
mv stage pdfjs
rm pdfjs.zip
