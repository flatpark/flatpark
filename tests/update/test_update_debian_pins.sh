#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
skip_unless gpg
skip_unless gpgv
skip_unless python3
use_tmp

export GNUPGHOME="$tmp/gnupg"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-generate-key 'Debian fixture' ed25519 sign 0
export DEBIAN_KEYRING="$tmp/archive.gpg"
gpg --export > "$DEBIAN_KEYRING"

export REGISTRY_DIR="$tmp/registry"
id=io.flatpark.Debian
app="$REGISTRY_DIR/$id"
manifest="$app/$id.yml"
dist="$tmp/mirror/dists/trixie"
index="$dist/main/binary-amd64/Packages.gz"
mkdir -p "$app" "$(dirname "$index")"
touch "$app/flatpark.yml"
cat > "$tmp/before" <<'EOF'
      # BEGIN MANAGED DEBIAN trixie main
      - type: extra-data
        filename: example.deb
        url: https://example.org/old.deb
        sha256: old
        size: 2
      # END MANAGED DEBIAN
EOF
cp "$tmp/before" "$manifest"
hash="$(printf '%064d' 1)"
printf 'Package: example\nVersion: 2\nFilename: pool/main/e/example/example.deb\nSHA256: %s\nSize: 123\n' "$hash" \
    | gzip -c > "$index"
sum="$(sha256sum "$index" | cut -d' ' -f1)"
bytes="$(wc -c < "$index")"
mkdir -p "$(dirname "$index")/by-hash/SHA256"
mv "$index" "$(dirname "$index")/by-hash/SHA256/$sum"
index="$(dirname "$index")/by-hash/SHA256/$sum"
cp "$index" "$tmp/Packages.gz"
cat > "$tmp/Release" <<EOF
Suite: stable
Codename: trixie
Date: $(date -u -R)
Valid-Until: $(date -u -R -d tomorrow)
Acquire-By-Hash: yes
SHA256:
 $sum $bytes main/binary-amd64/Packages.gz
EOF
gpg --batch --yes --output "$dist/InRelease" --clearsign "$tmp/Release"
cp "$dist/InRelease" "$tmp/signed"
python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$tmp/mirror" > "$tmp/server.log" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; gpgconf --kill all 2>/dev/null || true; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do grep -q 'port' "$tmp/server.log" && break; sleep 0.1; done
port="$(sed -n 's/.* port \([0-9]*\).*/\1/p' "$tmp/server.log" | head -n1)"
[ -n "$port" ] || { cat "$tmp/server.log"; exit 1; }
export DEBIAN_MIRROR="http://127.0.0.1:$port"

run() { node --import "$ROOT/tests/lib/loopback-http.mjs" "$ROOT/scripts/update/update-debian-pins.mjs" > "$tmp/log" 2>&1; }
assert_ok run
assert_contains "$manifest" "url: $DEBIAN_MIRROR/pool/main/e/example/example.deb"
assert_contains "$manifest" "sha256: $hash"
assert_contains "$manifest" 'size: 123'
assert_ok run
assert_contains "$tmp/log" 'debian pins: up to date'

cp "$tmp/before" "$manifest"
sed 's/Suite: stable/Suite: oldstable/' "$tmp/signed" > "$dist/InRelease"
if run; then echo 'FAIL: expected signature verification to fail'; exit 1; fi
assert_contains "$tmp/log" 'could not verify Debian trixie InRelease'
cmp "$tmp/before" "$manifest"

cp "$tmp/signed" "$dist/InRelease"
printf 'x' | dd of="$index" conv=notrunc status=none
if run; then echo 'FAIL: expected index verification to fail'; exit 1; fi
assert_contains "$tmp/log" 'Debian index does not match signed InRelease'
cmp "$tmp/before" "$manifest"

printf 'trailing data' >> "$index"
if run; then echo 'FAIL: expected index size limit to stop the download'; exit 1; fi
assert_contains "$tmp/log" 'Debian metadata exceeds'
cmp "$tmp/before" "$manifest"

sed -i "s/^Valid-Until:.*/valid-until: $(date -u -R -d yesterday)/" "$tmp/Release"
gpg --batch --yes --output "$dist/InRelease" --clearsign "$tmp/Release"
if run; then echo 'FAIL: expected expired metadata to be rejected'; exit 1; fi
assert_contains "$tmp/log" 'expired Debian trixie InRelease'
cmp "$tmp/before" "$manifest"

# Stable's signed release can be weeks old and have no Valid-Until.
cp "$tmp/Packages.gz" "$index"
sed -i "/^valid-until:/d; s/^Date:.*/date: $(date -u -R -d '70 days ago')/" "$tmp/Release"
gpg --batch --yes --output "$dist/InRelease" --clearsign "$tmp/Release"
assert_ok run
assert_contains "$manifest" "sha256: $hash"

cp "$tmp/before" "$manifest"
sed -i "s/^date:.*/date: $(date -u -R -d '91 days ago')/" "$tmp/Release"
gpg --batch --yes --output "$dist/InRelease" --clearsign "$tmp/Release"
if run; then echo 'FAIL: expected old metadata without Valid-Until to be rejected'; exit 1; fi
assert_contains "$tmp/log" 'expired Debian trixie InRelease'
cmp "$tmp/before" "$manifest"

for release_date in '' 'invalid-date' "$(date -u -R -d tomorrow)"; do
    sed -i "s/^date:.*/date: $release_date/" "$tmp/Release"
    gpg --batch --yes --output "$dist/InRelease" --clearsign "$tmp/Release"
    if run; then echo 'FAIL: expected an invalid Release date to be rejected'; exit 1; fi
    assert_contains "$tmp/log" 'invalid Date in Debian trixie InRelease'
    cmp "$tmp/before" "$manifest"
done
echo 'test_update_debian_pins: PASS'
