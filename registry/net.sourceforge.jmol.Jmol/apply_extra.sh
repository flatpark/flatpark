#!/bin/sh
set -eu

bsdtar --no-same-owner -xf jmol-archive --strip-components=1 \
    'jmol-*/Jmol.jar' 'jmol-*/COPYRIGHT.txt' 'jmol-*/LICENSE.txt'
test -s Jmol.jar

mkdir java
tar --no-same-owner -xzf jre.tar.gz -C java --strip-components=1
test -x java/bin/java

rm jmol-archive jre.tar.gz
