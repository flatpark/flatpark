#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
use_tmp
registry="$tmp/registry"
one_dir="$registry/io.flatpark.TestOne"
two_dir="$registry/io.flatpark.TestTwo"
mkdir -p "$one_dir" "$two_dir"
# Icon is auto-detected from <APP_SRC>/<id>.svg (APP_SRC defaults to the app dir).
cat > "$one_dir/io.flatpark.TestOne.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="red"/></svg>
EOF
cat > "$one_dir/flatpark.yml" <<'EOF'
id: io.flatpark.TestOne
name: Test One
summary: First test app
build:
  manifest: test-one.yml
catalog:
  category: Utility
  subcategories:
    - files
  tags:
    - Local
    - Test
EOF
# TestTwo ships only a PNG icon (no SVG); the resolver falls back to <id>.png.
printf '\x89PNG\r\n\x1a\n' > "$two_dir/io.flatpark.TestTwo.png"
cat > "$two_dir/flatpark.yml" <<'EOF'
id: io.flatpark.TestTwo
name: Test Two
summary: Second test app
build:
  manifest: test-two.yml
catalog:
  category: Finance
  subcategories: [trading, wallets] # a trailing comment is not a slug
  tags:
    - Markets
EOF

data="$tmp/data"
REGISTRY_DIR="$registry" DATA_DIR="$data" "$ROOT/scripts/catalog/gen-apps-json.sh"

catalog="$data/catalog.json"
one="$data/apps/io.flatpark.TestOne.json"
two="$data/apps/io.flatpark.TestTwo.json"

# Light catalog: card fields for every app, plus repo block.
assert_file "$catalog"
assert_contains "$catalog" "\"id\": \"io.flatpark.TestOne\""
assert_contains "$catalog" "\"id\": \"io.flatpark.TestTwo\""
assert_contains "$catalog" "\"name\": \"Test One\""
assert_contains "$catalog" "\"category\": \"Finance\""
# catalog.subcategories, in block-list and inline form, reaches both files.
assert_ok node -e "
  const c = JSON.parse(require('fs').readFileSync('$catalog', 'utf8')).apps;
  const subs = Object.fromEntries(c.map((a) => [a.id, a.subcategories.join(',')]));
  if (subs['io.flatpark.TestOne'] !== 'files') throw new Error('TestOne: ' + subs['io.flatpark.TestOne']);
  if (subs['io.flatpark.TestTwo'] !== 'trading,wallets') throw new Error('TestTwo: ' + subs['io.flatpark.TestTwo']);
"
assert_contains "$catalog" "\"remoteCmd\": \"flatpak --user remote-add --if-not-exists flatpark"
# Catalog stays light: no per-app heavy fields leak in.
if grep -q "_manifest" "$catalog"; then echo "FAIL: catalog carries _manifest"; exit 1; fi

# Base per-app files carry install data + source paths for enrichment.
assert_file "$one"
assert_file "$two"
assert_file "$data/icons/io.flatpark.TestOne.svg"
assert_file "$data/icons/io.flatpark.TestTwo.png"
assert_contains "$one" "\"installCmd\": \"flatpak install flatpark io.flatpark.TestOne\""
assert_contains "$one" "\"_manifest\": \"$one_dir/test-one.yml\""
assert_contains "$one" "\"_srcDir\": \"$one_dir\""
# Packaging recipe link is auto-derived from PACKAGING_REPO_URL/BRANCH + app id.
assert_contains "$one" "\"packagingUrl\": \"https://github.com/flatpark/flatpark/tree/main/registry/io.flatpark.TestOne\""
# It is a per-app detail field, not a card field — it must not leak into catalog.json.
if grep -q "packagingUrl" "$catalog"; then echo "FAIL: catalog carries packagingUrl"; exit 1; fi

# Valid JSON.
if command -v node >/dev/null 2>&1; then
    assert_ok node -e "['$catalog','$one','$two'].forEach(f=>JSON.parse(require('fs').readFileSync(f,'utf8')))"
fi
echo "test_gen_apps_json: PASS"
