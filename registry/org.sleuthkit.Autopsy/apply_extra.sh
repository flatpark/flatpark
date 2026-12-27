#!/bin/sh
set -eu

# Runs offline at install time, as root with every capability dropped on a
# system-wide install. Unpack the official Autopsy ZIP, the support downloads
# its Linux installer expects, and the bundled Noto CJK fallback, then run
# upstream's unix_setup.sh unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for file in autopsy.zip temurin-jdk.tar.gz noto-fonts.tar.xz sleuthkit-java.deb \
            testdisk.tar.bz2 libafflib0t64.deb libbfio1.deb libewf2.deb \
            libvhdi1.deb libvmdk1.deb; do
    [ -f "$file" ] || { echo "missing extra-data: $file" >&2; exit 1; }
done

# The ZIP has one versioned top directory; read it from the archive rather than
# hardcoding the version, and expose it at the stable path the wrapper uses.
rm -rf stage autopsy
mkdir stage
bsdtar --no-same-owner -xf autopsy.zip -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one Autopsy top-level directory" >&2; exit 1; }
mv "$1" autopsy
[ -f autopsy/unix_setup.sh ] || { echo "unix_setup.sh missing from Autopsy" >&2; exit 1; }
[ -f autopsy/bin/autopsy ] || { echo "bin/autopsy missing from Autopsy" >&2; exit 1; }

# The Java 17 JDK the launcher records and the Solr scripts run. The JDK image
# has the jdk.unsupported.desktop module Autopsy's JavaFX Swing viewers need.
rm -rf jdk jdk-stage
mkdir jdk-stage
bsdtar --no-same-owner -xf temurin-jdk.tar.gz -C jdk-stage
set -- jdk-stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one JDK top-level directory" >&2; exit 1; }
mv "$1" jdk
[ -x jdk/bin/java ] || { echo "java missing from the JDK" >&2; exit 1; }
rm -rf jdk-stage

# Autopsy 4.22.1 hardcodes the physical font "DejaVu Sans Condensed" on Unix.
# That face has no CJK glyphs, so the package ships Noto Sans and Noto Sans CJK
# from flatpark/prebuilt's noto-fonts stack and points its font list at them.
rm -rf noto-fonts
bsdtar --no-same-owner -xf noto-fonts.tar.xz
for face in NotoSans-Regular.ttf NotoSansCJK-Regular.ttc; do
    [ -s "noto-fonts/share/fonts/$face" ] || { echo "$face not found in noto-fonts.tar.xz" >&2; exit 1; }
done
rm -f noto-fonts.tar.xz

# The official Sleuth Kit 4.14.0 Linux Java package: the jar upstream's installer
# copies into Autopsy, and the native libraries it loads at runtime.
rm -rf tsk tsk-stage
mkdir tsk-stage
bsdtar --no-same-owner -xf sleuthkit-java.deb -C tsk-stage
set -- tsk-stage/data.tar.*
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "Sleuth Kit package data archive missing" >&2; exit 1; }
mkdir tsk
bsdtar --no-same-owner -xf "$1" -C tsk
[ -f tsk/usr/share/java/sleuthkit-4.14.0.jar ] || { echo "sleuthkit-4.14.0.jar missing" >&2; exit 1; }
[ -f tsk/usr/lib/x86_64-linux-gnu/libtsk.so.23 ] || { echo "libtsk.so.23 missing" >&2; exit 1; }
[ -f tsk/usr/lib/x86_64-linux-gnu/libtsk_jni.so ] || { echo "libtsk_jni.so missing" >&2; exit 1; }
rm -rf tsk-stage

# Libraries the official TSK package depends on and the runtime does not
# provide. Debian supplies them unmodified.
rm -rf tsklib
mkdir tsklib
for package in libafflib0t64.deb libbfio1.deb libewf2.deb libvhdi1.deb libvmdk1.deb; do
    rm -rf deb-stage
    mkdir deb-stage
    bsdtar --no-same-owner -xf "$package" -C deb-stage
    set -- deb-stage/data.tar.*
    [ "$#" -eq 1 ] && [ -f "$1" ] || { echo "data archive missing in $package" >&2; exit 1; }
    bsdtar --no-same-owner -xf "$1" -C tsklib
done
for lib in libafflib.so.0 libbfio.so.1 libewf.so.2 libvhdi.so.1 libvmdk.so.1; do
    [ -f "tsklib/usr/lib/x86_64-linux-gnu/$lib" ] || { echo "TSK support library missing: $lib" >&2; exit 1; }
done
rm -rf deb-stage

# TestDisk's official static build supplies the photorec the upstream installer
# checks for and Autopsy's PhotoRec carver calls.
rm -rf testdisk testdisk-stage
mkdir testdisk-stage
bsdtar --no-same-owner -xf testdisk.tar.bz2 -C testdisk-stage
set -- testdisk-stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one TestDisk top-level directory" >&2; exit 1; }
mv "$1" testdisk
[ -x testdisk/photorec_static ] || { echo "photorec_static missing from TestDisk" >&2; exit 1; }
ln -s photorec_static testdisk/photorec
rm -rf testdisk-stage

# Upstream's own installer: it copies the official TSK jar into the app and
# records the JDK path in etc/autopsy.conf. No Autopsy file is patched here.
(
    cd autopsy
    PATH="$extra_root/testdisk:$extra_root/jdk/bin:$PATH" \
    JAVA_HOME="$extra_root/jdk" \
    TSK_JAVA_LIB_PATH="$extra_root/tsk/usr/share/java" \
        bash ./unix_setup.sh -j "$extra_root/jdk" -n autopsy
)
[ -x autopsy/bin/autopsy ] || { echo "Autopsy launcher is not executable after setup" >&2; exit 1; }
bsdtar -tf autopsy/autopsy/modules/ext/sleuthkit-4.14.0.jar \
    | grep -q '^NATIVELIBS/x86_64/linux/libtsk_jni.so$' \
    || { echo "installed TSK jar has no Linux JNI library" >&2; exit 1; }

# Keep only the unpacked trees; the downloads and staging directories would
# otherwise stay in the app's extra-data area.
rm -rf stage autopsy.zip temurin-jdk.tar.gz noto-fonts.tar.xz sleuthkit-java.deb \
    testdisk.tar.bz2 libafflib0t64.deb libbfio1.deb libewf2.deb libvhdi1.deb \
    libvmdk1.deb
