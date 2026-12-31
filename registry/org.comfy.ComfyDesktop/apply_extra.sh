#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's
# ToDesktop build ships the same Electron tree as a .deb and an AppImage; the
# .deb is smaller and needs no extractor. Its whole app lives under
# "opt/Comfy Desktop" (Electron launcher, resources/app.asar, the bundled
# bootstrap Python). Keep that directory at a stable path: /app/extra/app.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f app.deb ] || { echo "missing extra-data: app.deb" >&2; exit 1; }

rm -rf stage app launcher
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The .deb has no /usr/bin link (postinst makes it), so take the app directory
# and launcher from its desktop entry, which electron-builder writes as
#   Exec=/bin/sh -c '"/opt/Comfy Desktop/comfyui-desktop-2" ...'
# Upstream can rename either (productName, executableName); reading them here
# keeps an automated pin refresh from failing on a rename.
exe="$(sed -n 's|^Exec=.*"/opt/\([^"]*\)".*|\1|p' stage/usr/share/applications/*.desktop 2>/dev/null | head -n1)"
appdir="${exe%/*}"
name="${exe##*/}"
case "$appdir" in ''|*/*) echo "cannot read the app directory from the .deb's desktop entry: '$exe'" >&2; exit 1 ;; esac
[ -n "$name" ] && [ -x "stage/opt/$appdir/$name" ] \
    || { echo "launcher '$exe' from the desktop entry not executable in .deb" >&2; exit 1; }
[ -f "stage/opt/$appdir/resources/app.asar" ] || { echo "resources/app.asar missing in .deb" >&2; exit 1; }

# Upstream omits bootstrap-python (python3 + pygit2 + uv) on Linux ARM64.
# Assemble it offline from the aarch64 extra-data archives pinned in the
# manifest whenever they are present.
bootstrap="stage/opt/$appdir/resources/bootstrap-python"
if [ ! -x "$bootstrap/bin/python3" ] && [ -f bootstrap-python.tar.gz ]; then
    for f in uv.tar.gz pygit2.whl cffi.whl pycparser.whl; do
        [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
    done
    rm -rf stage-py stage-uv "$bootstrap"
    mkdir stage-py stage-uv
    bsdtar --no-same-owner -xzf bootstrap-python.tar.gz -C stage-py
    [ -x stage-py/python/bin/python3 ] || { echo "python3 missing in bootstrap-python.tar.gz" >&2; exit 1; }
    mv stage-py/python "$bootstrap"
    chmod 755 "$bootstrap/bin/python3"

    site_packages="$bootstrap/lib/python3.13/site-packages"
    [ -d "$site_packages" ] || { echo "site-packages missing in bootstrap-python.tar.gz" >&2; exit 1; }
    for whl in pycparser.whl cffi.whl pygit2.whl; do
        bsdtar --no-same-owner -xf "$whl" -C "$site_packages"
    done

    bsdtar --no-same-owner -xzf uv.tar.gz -C stage-uv
    uv_bin="$(find stage-uv -mindepth 2 -maxdepth 2 -type f -name uv | head -n1)"
    [ -n "$uv_bin" ] && [ -f "$uv_bin" ] || { echo "uv missing in uv.tar.gz" >&2; exit 1; }
    mv "$uv_bin" "$bootstrap/bin/uv"
    chmod 755 "$bootstrap/bin/uv"

    # check-apply-extra.sh mounts the runtime at /usr without /etc, and pygit2
    # initializes OpenSSL certificate locations on import.
    cert_file=""
    for c in /etc/pki/tls/certs/ca-bundle.crt /usr/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem; do
        if [ -r "$c" ]; then cert_file="$c"; break; fi
    done
    if [ -n "$cert_file" ]; then
        SSL_CERT_FILE="$cert_file" "$bootstrap/bin/python3" -c 'import pygit2'
    else
        "$bootstrap/bin/python3" -c 'import pygit2'
    fi || { echo "pygit2 failed to import in bootstrap-python" >&2; exit 1; }
    "$bootstrap/bin/uv" --version >/dev/null || { echo "uv failed to run in bootstrap-python" >&2; exit 1; }
    rm -rf stage-py stage-uv bootstrap-python.tar.gz uv.tar.gz pygit2.whl cffi.whl pycparser.whl
fi

# The app provisions ComfyUI environments with these; a layout without them
# would install but not work.
for tool in python3 uv; do
    [ -x "$bootstrap/bin/$tool" ] \
        || { echo "bootstrap $tool missing in .deb" >&2; exit 1; }
done

mv "stage/opt/$appdir" app
# Debian packages may record chrome-sandbox setuid; never leave one behind.
chmod -R a-s app
# Read by the wrapper; beside the app tree so the vendor's tree stays as shipped.
printf '%s\n' "$name" > launcher
rm -rf stage app.deb
