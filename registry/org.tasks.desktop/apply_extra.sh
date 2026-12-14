#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f tasks.tar.gz ] || { echo 'missing tasks.tar.gz' >&2; exit 1; }
rm -rf stage tasks
mkdir stage
bsdtar --no-same-owner -xf tasks.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] && [ -x "$1/bin/tasks-org" ] || { echo 'unexpected Tasks archive layout' >&2; exit 1; }
mv "$1" tasks
rm -rf stage tasks.tar.gz
