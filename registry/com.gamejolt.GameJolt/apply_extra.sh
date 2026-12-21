#!/bin/sh
set -eu
test -s game-jolt-client.sh
bash -n game-jolt-client.sh
chmod 755 game-jolt-client.sh
