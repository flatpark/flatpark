#!/bin/sh
set -eu

# The official GUI ZIP ships these files at the archive root.
bsdtar --no-same-owner -xf alfis.zip alfis alfis.toml adblock.txt LICENSE
if [ ! -x alfis ] || [ ! -s alfis.toml ] || [ ! -s adblock.txt ]; then
    printf '%s\n' 'Alfis ZIP is missing its executable or configuration files' >&2
    exit 1
fi
rm alfis.zip
