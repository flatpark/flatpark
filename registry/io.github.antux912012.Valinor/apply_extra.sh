#!/bin/sh
set -e
tar --no-same-owner -xzf valinor.tar.gz -C /app/extra
rm -f valinor.tar.gz
