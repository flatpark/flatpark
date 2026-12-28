#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform//51. Upstream ships
# XSSer as an Architecture: all .deb: the Python sources, GTK UI definition and
# data under usr/share/xsser. Extract that tree and unpack the CPython 3.14
# wheels for the dependencies the runtime lacks; GTK 3, PyGObject and pycairo
# come from the GNOME runtime. The vendor's bytes run unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f xsser.deb ] || { echo "missing extra-data: xsser.deb" >&2; exit 1; }
[ "$(python3 -c 'import sys; print(sys.implementation.cache_tag)')" = cpython-314 ] \
    || { echo "XSSer wheels require CPython 3.14" >&2; exit 1; }

rm -rf stage xsser site-packages
mkdir -p stage site-packages
# The Platform runtime has no ar/dpkg; bsdtar reads the .deb ar container and
# pipes its data member into a second bsdtar. --no-same-owner: a system-wide
# install runs this as root with every capability dropped.
bsdtar -xOf xsser.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage ./usr/share/xsser
[ -f stage/usr/share/xsser/xsser ] || { echo "xsser launcher missing from .deb" >&2; exit 1; }
mv stage/usr/share/xsser xsser
rm -rf stage

for wheel in ./*.whl; do
    bsdtar --no-same-owner -xf "$wheel" -C site-packages
done

# Reject a pin if a dependency no longer matches the others or the runtime,
# and prove GTK 3, PyGObject, pycairo and every native module load. Run from
# the XSSer tree: importing core.curlcontrol reads core/fuzzing/user-agents.txt
# relative to the working directory.
(cd xsser && PYTHONDONTWRITEBYTECODE=1 \
    PYTHONPATH="$extra_root/site-packages:$extra_root/xsser" python3 - <<'PY'
from importlib.metadata import distribution
from platform import python_version
from packaging.requirements import Requirement
from packaging.specifiers import SpecifierSet

pending = ["beautifulsoup4", "pycurl", "pygeoip", "cffi", "selenium", "ddgs", "fpdf2", "Pillow"]
checked = set()
while pending:
    name = pending.pop()
    if name in checked:
        continue
    checked.add(name)
    package = distribution(name)
    supported = SpecifierSet(package.metadata.get("Requires-Python", ""))
    if python_version() not in supported:
        raise SystemExit(f"{name} requires Python {supported}")
    for value in package.requires or ():
        requirement = Requirement(value)
        if requirement.marker and not requirement.marker.evaluate({"extra": ""}):
            continue
        installed = distribution(requirement.name)
        if installed.version not in requirement.specifier:
            raise SystemExit(f"{name} requires {requirement}, found {installed.version}")
        pending.append(requirement.name)

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gtk, Gdk, GLib, PangoCairo, GdkPixbuf
import cairo
from PIL import Image
import pycurl, bs4, pygeoip, fpdf, ddgs, selenium, cffi
import core.main, core.gtkcontroller
PY
)

rm -f xsser.deb ./*.whl
