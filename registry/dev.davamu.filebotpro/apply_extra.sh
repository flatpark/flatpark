#!/usr/bin/env sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# FileBot Pro as a jpackage image: a bundled Java 25 runtime, the app jars and
# two native launchers, the GUI's "FileBot Pro" and the CLI's filebot-pro (the
# same binary, told apart by their names). The vendor's bytes run unmodified;
# nothing is patched.
#
# The desktop entry, icon and AppStream metainfo are shipped by the manifest at
# *build* time - extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f filebot-pro.zip ] || { echo "missing extra-data: filebot-pro.zip" >&2; exit 1; }

rm -rf stage filebot-pro
mkdir stage

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
bsdtar --no-same-owner -xf filebot-pro.zip -C stage

# The image's one top-level directory is named after the app ("FileBot Pro");
# take it whatever upstream calls it and move it to a fixed, space-free path
# the wrapper execs.
set -- stage/*/
[ -d "$1" ] || { echo "no top-level directory in filebot-pro.zip" >&2; exit 1; }
[ "$#" -eq 1 ] || { echo "expected one top-level directory in filebot-pro.zip, got $#" >&2; exit 1; }
mv "${1%/}" filebot-pro

# Fail here, with a clear message, if the layout moved: the update job holds
# back the pin instead of shipping an app nobody can start.
for f in "bin/FileBot Pro" bin/filebot-pro lib/libapplauncher.so \
         lib/runtime/lib/jspawnhelper lib/runtime/lib/jexec; do
    [ -f "filebot-pro/$f" ] || { echo "$f missing from the zip" >&2; exit 1; }
done

# The zip stores everything without its execute bit (the .deb keeps it); the
# launchers and the JVM's spawn helpers need it back.
chmod 755 "filebot-pro/bin/FileBot Pro" filebot-pro/bin/filebot-pro \
    filebot-pro/lib/runtime/lib/jspawnhelper filebot-pro/lib/runtime/lib/jexec

rm -rf stage filebot-pro.zip
