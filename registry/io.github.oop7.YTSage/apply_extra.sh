#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ "$(python3 -c 'import sys; print(sys.implementation.cache_tag)')" = cpython-314 ] ||
    { echo "YTSage's Pillow wheel requires CPython 3.14" >&2; exit 1; }

mkdir -p site-packages
for wheel in ./*.whl; do
    bsdtar --no-same-owner -xf "$wheel" -C site-packages
done

# Reject a pin if its dependencies no longer match the other wheels or runtime.
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$PWD/site-packages" python3 - <<'PY'
from importlib.metadata import distribution
from platform import python_version

from packaging.requirements import Requirement
from packaging.specifiers import SpecifierSet

pending = ["ytsage"]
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

from PIL import Image
from PySide6 import QtMultimedia, QtWidgets
PY

rm -f ./*.whl
