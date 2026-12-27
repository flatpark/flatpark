#!/bin/sh
set -eu

archive=game-jolt-installer.tar.gz
bsdtar --no-same-owner -xf "$archive" game-jolt-client.sh LICENSES/Apache-2.0.txt
test -s LICENSES/Apache-2.0.txt
test -s game-jolt-client.sh
bash -n game-jolt-client.sh
chmod 755 game-jolt-client.sh
rm "$archive"
