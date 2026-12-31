#!/bin/sh
# Unpack the official JEB Community Edition archive and Eclipse Temurin 21 JDK
# into /app/extra at install time.
set -eu

for f in jeb-ce.zip temurin-jdk.tar.gz; do
    [ -f "$f" ] || { echo "missing extra-data archive: $f" >&2; exit 1; }
done

# Unpack Eclipse Temurin 21 JDK.
rm -rf jdk jdk-stage
mkdir jdk-stage
bsdtar --no-same-owner -xf temurin-jdk.tar.gz -C jdk-stage
set -- jdk-stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one JDK top-level directory" >&2; exit 1; }
mv "$1" jdk
[ -x jdk/bin/java ] || { echo "java missing from the JDK" >&2; exit 1; }
rm -rf jdk-stage

# Unpack JEB Community Edition.
rm -rf jeb
mkdir jeb
bsdtar --no-same-owner -xf jeb-ce.zip -C jeb
[ -f jeb/jeb_linux.sh ] || { echo "jeb_linux.sh missing from JEB archive" >&2; exit 1; }
chmod +x jeb/jeb_linux.sh

# Trim scripts and SWT native jars for other operating systems and arches.
rm -f jeb/jeb_macos.sh jeb/jeb_wincon.bat
rm -rf jeb/bin/app/.swt/osx64 jeb/bin/app/.swt/osx_arm64        jeb/bin/app/.swt/win64 jeb/bin/app/.swt/win_arm64
case "$(uname -m)" in
    x86_64)
        rm -rf jeb/bin/app/.swt/lin_arm64
        ;;
    aarch64|arm64)
        rm -rf jeb/bin/app/.swt/lin64
        ;;
esac

rm -f jeb-ce.zip temurin-jdk.tar.gz
