#!/bin/sh
set -eu

[ -f mandelbrot.tar.gz ] || { echo "missing extra-data: mandelbrot.tar.gz" >&2; exit 1; }

rm -rf mandelbrot
mkdir -p mandelbrot
bsdtar --no-same-owner -xf mandelbrot.tar.gz -C mandelbrot

# The manifest links these into /app.
[ -x mandelbrot/bin/fractal ] || { echo "bin/fractal missing after unpack" >&2; exit 1; }
[ -x mandelbrot/bin/suite-convert ] || { echo "bin/suite-convert missing after unpack" >&2; exit 1; }
[ -f mandelbrot/share/fractal/resources.gresource ] || { echo "share/fractal missing after unpack" >&2; exit 1; }
[ -f mandelbrot/share/glib-2.0/schemas/gschemas.compiled ] || { echo "compiled schemas missing after unpack" >&2; exit 1; }

rm -f mandelbrot.tar.gz
