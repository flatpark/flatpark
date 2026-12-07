#!/bin/sh
set -eu

# The upstream archive contains one architecture-specific static client.
tar -xzf podman-remote.tar.gz --no-same-owner --no-same-permissions \
    --wildcards --no-wildcards-match-slash -- 'bin/podman-remote-static-linux_*'
set -- bin/podman-remote-static-linux_*
if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ -L "$1" ] || [ ! -x "$1" ]; then
    echo "Expected one static Podman remote executable in the upstream archive" >&2
    exit 1
fi
mv "$1" bin/podman-remote
rm podman-remote.tar.gz
