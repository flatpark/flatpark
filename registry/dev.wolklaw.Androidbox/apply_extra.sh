#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ "$(python3 -c 'import sys; print(sys.implementation.cache_tag)')" = cpython-314 ] ||
    { echo "Androidbox wheels require CPython 3.14" >&2; exit 1; }

mkdir -p androidbox site-packages
bsdtar --no-same-owner --strip-components=1 -xf androidbox.tar.gz -C androidbox
[ -f androidbox/Androidbox.pyw ] || { echo "Androidbox entry point is missing" >&2; exit 1; }

for wheel in pyside6-essentials shiboken6 grpcio protobuf pysdl2 av typing-extensions; do
    bsdtar --no-same-owner -xf "$wheel.whl" -C site-packages
done

# Check the runtime can load the native wheel modules while the pinned payload
# can still be rejected. Qt does not open a display during these imports.
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$PWD/androidbox:$PWD/site-packages" \
    PYSDL2_DLL_PATH=/usr/lib/x86_64-linux-gnu python3 -c '
import androidbox.ui.app
import androidbox.ui.window
import av
import grpc
import sdl2
from google.protobuf.internal import api_implementation

assert api_implementation.Type() == "upb", "protobuf native extension failed to load"
'
rm -f androidbox.tar.gz ./*.whl
