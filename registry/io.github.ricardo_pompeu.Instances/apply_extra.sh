#!/bin/sh
set -eu
tar --no-same-owner --no-same-permissions -xzf instances.tar.gz
rm instances.tar.gz
