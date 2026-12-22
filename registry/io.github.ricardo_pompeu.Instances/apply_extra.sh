#!/bin/sh
set -eu
tar --no-same-owner --no-same-permissions -xzf instances.tar.gz
[ -x bin/instances ] && [ -x bin/whisper-cli ] && [ -d share/instances ] && [ -d lib/python3.14/site-packages ] || { echo "Unexpected archive layout" >&2; exit 1; }
rm instances.tar.gz
