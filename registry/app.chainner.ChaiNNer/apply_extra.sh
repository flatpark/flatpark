#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# Use the installed build so chaiNNer keeps its Python environment and
# settings in its writable profile. The portable ZIP uses the executable's
# directory for both.
rm -rf stage app
mkdir stage
bsdtar -xOf app.deb 'data.tar*' > stage/data.tar
bsdtar --no-same-owner -xf stage/data.tar -C stage

appdir=stage/usr/lib/chainner
if [ ! -x "$appdir/chainner" ] || [ ! -f "$appdir/resources/src/run.py" ] || [ -e "$appdir/portable" ]; then
    echo "expected the installed chaiNNer executable and Python backend in the .deb" >&2
    exit 1
fi

# zypak provides the Chromium sandbox.
chmod a-s "$appdir/chrome-sandbox"
mv "$appdir" app
rm -rf stage app.deb
