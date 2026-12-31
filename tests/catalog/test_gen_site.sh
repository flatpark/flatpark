#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
skip_unless npm
tmp="$(mktemp -d)"
# Astro's build moves prerender assets from site/.astro/ into the out dir with a
# bare rename(2), which fails with EXDEV when the out dir is on another
# filesystem (e.g. a tmpfs /tmp). Keep the build output on the same filesystem
# as the repo. site/dist/ is gitignored.
site_out="$ROOT/site/dist/test-out.$$"
trap 'rm -rf "$tmp" "$site_out"' EXIT
registry="$tmp/registry"
one_dir="$registry/io.flatpark.TestOne"
two_dir="$registry/io.flatpark.TestTwo"
mkdir -p "$one_dir" "$two_dir"

cat > "$one_dir/io.flatpark.TestOne.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="red"/></svg>
EOF
cat > "$one_dir/io.flatpark.TestOne.yml" <<'EOF'
id: io.flatpark.TestOne
runtime: org.freedesktop.Platform
runtime-version: "26.08"
command: test-one
finish-args:
  - --share=network
  - --socket=wayland
EOF
cat > "$one_dir/io.flatpark.TestOne.metainfo.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.flatpark.TestOne</id>
  <name>Test One</name>
  <name xml:lang="zh_CN">测试一号</name>
  <summary>First test app</summary>
  <project_license>LicenseRef-proprietary=https://example.org/terms</project_license>
  <developer id="io.flatpark"><name>FlatPark Test Dev</name></developer>
  <description>
    <p>A test application for FlatPark.</p>
    <p>See the <a href="https://github.com/flatpark/flatpark/issues">issue tracker</a> or https://flatpark.org/docs/users/setup/.</p>
    <ul><li>Bullet feature one</li><li>Bullet feature two</li></ul>
    <ol><li>First ordered step</li><li>Second ordered step</li></ol>
  </description>
</component>
EOF
cat > "$one_dir/flatpark.yml" <<'EOF'
id: io.flatpark.TestOne
name: Test One
summary: First test app
source_url: https://github.com/example/test-one
build:
  manifest: io.flatpark.TestOne.yml
developer:
  type: person
  github: FlatParkDev
catalog:
  category: Utility
  source_public: true # https://example.org/source
  optional_overrides:
    - id: read-and-write-home
      title: {en: Your whole home folder}
      detail: {en: Access project files by path.}
      args: ["--filesystem=home"]
    - id: limit-downloads
      title: {en: Only some folders}
      detail: {en: Keeps the folders you choose instead of downloads.}
      args: ["--nofilesystem=xdg-download"]
      input: folders
packaging:
  - kind: seeded-config
    detail: {en: Presets window settings., zh-Hans: 预设窗口设置。}
  - kind: sandbox-off
    detail: {en: Turns off the preview sandbox., zh-Hans: 关闭预览沙箱。}
EOF
cat > "$two_dir/flatpark.yml" <<'EOF'
id: io.flatpark.TestTwo
name: Test Two
summary: 'Second test app </script><script>globalThis.pwned=1</script> & more'
source_url: https://github.com/example/two-release
build:
  manifest: io.flatpark.TestTwo.yml
developer:
  type: person
  github: flatparkdev
catalog:
  category: Finance
  stars_repo: example/two-upstream
EOF

data="$tmp/data"
REGISTRY_DIR="$registry" DATA_DIR="$data" "$ROOT/scripts/catalog/gen-apps-json.sh"

# Build needs site deps; install if absent. SKIP if that or the build fails (offline).
if [ ! -d "$ROOT/site/node_modules" ]; then
    if ! ( cd "$ROOT/site" && npm install --no-audit --no-fund >/dev/null 2>&1 ); then
        echo "test_gen_site: SKIP (npm install failed, likely offline)"; exit 0
    fi
fi
# Install counts for TestOne only: TestTwo was "listed after the last rollup".
cat > "$tmp/totals.json" <<'EOF'
{"since":"2026-10-01","through":"2026-10-03","apps":{"io.flatpark.TestOne":{"installs":1234,"updates":9,"installs30":56,"updates30":9,"downloads":1243,"active":40}}}
EOF
# Upstream stars as the daily site-stats run publishes them (fetch-stars.mjs:
# keyed by the lowercased repo asked for, GitHub's own spelling inside), plus a
# bare count as a hand-written file has it. TestOne counts its own source_url
# repo, TestTwo (a build repo) upstream's via catalog.stars_repo.
cat > "$tmp/stars.json" <<'EOF'
{"example/test-one":{"repo":"example/test-one","count":4321},"example/two-upstream":99}
EOF
env -u GH_TOKEN -u GITHUB_TOKEN FLATPARK_DATA_DIR="$data" FLATPARK_STATS_URL="$tmp/totals.json" \
    FLATPARK_STARS_URL="$tmp/stars.json" node "$ROOT/site/tools/enrich.mjs" >/dev/null 2>&1 || true
# The fixture registry is no git checkout, so enrich found no listing dates;
# give TestOne one, plus a past and a future release, for the Atom feeds.
node -e '
const fs = require("fs"), f = process.argv[1];
const a = JSON.parse(fs.readFileSync(f, "utf8"));
a.added = "2026-10-02T12:00:00+00:00";
a.screenshots = [
  { url: "/screenshots/io.flatpark.TestOne-main.webp", caption: "Main <window>" },
];
a.releases = [
  { version: "9.9", date: "2999-01-01", url: "", notes: [] },
  { version: "1.2", date: "2026-10-05", url: "", notes: [] },
];
fs.writeFileSync(f, JSON.stringify(a));
' "$data/apps/io.flatpark.TestOne.json"
# One collection over both fixtures, plus an unknown id that must be skipped.
cat > "$tmp/collections.yml" <<'EOF'
collections:
  - slug: testsuite
    name: Test Apps
    carousel: true
    summary:
      en: Both test apps together.
      zh-Hans: 两个测试应用。
    howto:
      label: How to test
      url: /docs/packagers/playbook/
    groups:
      - title: Tools
        summary: The first test app on its own.
        apps: [io.flatpark.TestOne, io.flatpark.Missing]
      - title: More
        apps: [io.flatpark.TestTwo]
    upcoming:
      - name: Test Three
        url: https://example.com/three
EOF
if ! ( cd "$ROOT/site" && FLATPARK_DATA_DIR="$data" SITE_OUT_DIR="$site_out" \
        FLATPARK_COLLECTIONS_FILE="$tmp/collections.yml" FLATPARK_OG_CACHE="$tmp/og-cache" \
        npm run build >"$tmp/build.log" 2>&1 ); then
    # A broken link between docs pages is a real failure, not an offline skip.
    if grep -q "broken links in docs/" "$tmp/build.log"; then
        echo "FAIL:"; grep -A20 "broken links in docs/" "$tmp/build.log" | grep "^  docs/"; exit 1
    fi
    echo "test_gen_site: SKIP (astro build failed)"; exit 0
fi

index="$site_out/index.html"
detail="$site_out/apps/io.flatpark.TestOne/index.html"

assert_file "$index"
assert_contains "$index" "FlatPark"
assert_contains "$index" "Test One"
assert_contains "$index" "Test Two"
assert_contains "$index" "Search apps"
assert_contains "$index" "data-app-card"
assert_contains "$detail" ">Classification<"
assert_contains "$detail" ">Source Available<"
assert_contains "$detail" 'href="https://example.org/terms"'
assert_contains "$detail" ">Proprietary<"
assert_contains "$site_out/zh-Hans/apps/io.flatpark.TestOne/index.html" ">源码公开<"
assert_contains "$site_out/search-index.json" '"license":"source-available"'
assert_contains "$index" '"searchFilterSourceAvailable":"Source Available"'
assert_contains "$detail" "title=\"The source code is public, but not under a standard open-source license\""
assert_contains "$index" '"searchFilterSourceAvailableTitle":"The source code is public, but not under a standard open-source license"'
# Install counts and upstream stars on detail pages, install/star sorting on the
# browse page, and the metric toggle beside Popular on the home page.
assert_contains "$detail" "Home folder (read and write)"
# Optional overrides: grouped as switches, each with the command that turns it
# on and the one that restores the default (built by lib/override-cmd.mjs,
# tested in site/test_override_cmd.sh); a narrowing entry with an input starts
# from the example folder.
assert_contains "$detail" ">Your whole home folder<"
assert_contains "$detail" ">Narrow access<"
assert_contains "$detail" ">Turn on<"
assert_contains "$detail" 'data-override-cmd="on">flatpak override --user \'
assert_contains "$detail" '  --filesystem=~/Projects \'
assert_contains "$detail" "flatpak override --user --reset io.flatpark.TestOne"
assert_contains "$site_out/zh-Hans/apps/io.flatpark.TestOne/index.html" "主目录（可读写）"
assert_contains "$detail" ">56</span>"
assert_contains "$detail" "new installs in 30 days"
assert_contains "$detail" ">4,321</span>"
assert_contains "$detail" 'href="https://github.com/example/test-one"'
detail_two="$site_out/apps/io.flatpark.TestTwo/index.html"
assert_contains "$detail_two" ">99</span>"
# The Packaging row's summary and its body each show both packaging attributes.
detail_zh="$site_out/zh-Hans/apps/io.flatpark.TestOne/index.html"
assert_contains "$detail" 'Adapted · Reduced isolation'
assert_contains "$detail" '>Adapted</b>'
assert_contains "$detail" '>Reduced isolation</b>'
assert_contains "$detail" "Turns off the preview sandbox."
assert_contains "$detail_zh" '有适配 · 隔离降低'
assert_contains "$detail_zh" '>有适配</b>'
assert_contains "$detail_zh" '>隔离降低</b>'
assert_contains "$detail_zh" "关闭预览沙箱。"
! grep -qF '>Reduced isolation</' "$detail_two" || { echo "FAIL: app without reduced isolation is flagged"; exit 1; }
# A build repo's app counts upstream's stars but never links users there.
if grep -q 'href="https://github.com/example/two-upstream"' "$detail_two"; then
    echo "FAIL: build-repo app links its stars to upstream"; exit 1
fi
assert_contains "$site_out/apps/index.html" 'value="installs"'
assert_contains "$site_out/apps/index.html" 'value="stars"'
assert_contains "$site_out/apps/index.html" 'data-installs="56"'
assert_contains "$site_out/apps/index.html" 'data-stars="4321"'
assert_contains "$index" 'class="seg is-active" aria-selected="true" data-sort-tab="popular"'
assert_contains "$index" 'data-sort-tab="approved"'
assert_contains "$index" 'data-sort-tab="added" data-window-field="added" data-window-days="30"'
assert_contains "$index" 'data-sort-tab="updated" data-window-field="updated" data-window-days="14"'
assert_contains "$index" 'data-metric="installs"'
assert_contains "$index" 'data-metric="stars"'
# Approved now sits right after Popular, ahead of the dated scopes.
[ "$(grep -o 'data-sort-tab="[a-z]*"' "$index" | sed -n 2p)" = 'data-sort-tab="approved"' ] \
    || { echo "FAIL: Approved is not the second tab"; exit 1; }
assert_contains "$site_out/zh-Hans/apps/io.flatpark.TestOne/index.html" "近 30 天新装"
# A translated <name> shows on its locale's pages, the untagged one elsewhere.
assert_contains "$site_out/zh-Hans/apps/io.flatpark.TestOne/index.html" "<title>测试一号 (Test One) Linux 版"
assert_contains "$site_out/apps/io.flatpark.TestOne/index.html" "<title>Install Test One (测试一号) on Linux"
assert_contains "$site_out/zh-Hans/apps/index.html" '<span class="truncate">测试一号</span>'
! grep -qF '<span class="truncate">测试一号</span>' "$site_out/apps/index.html" || { echo "FAIL: translated name on the English list"; exit 1; }
assert_contains "$index" "bento-card"
assert_contains "$index" "data-home-grid"
assert_contains "$index" "Finance"
assert_contains "$index" "/apps/io.flatpark.TestOne/"

# Detail page: Flathub-style Install button (flatpakref) + setup link, real
# permissions/description. The manual commands live in docs/users/setup.md.
assert_file "$detail"
assert_contains "$detail" "Test One"
# A </script> in descriptor text must not end the JSON-LD block (PR #473 review).
detail_two="$site_out/apps/io.flatpark.TestTwo/index.html"
assert_file "$detail_two"
# (Quoted attribute values such as <meta content> may carry it raw: `<` is
# inert there.) The JSON-LD text runs to the first `<`, so the whole payload
# must still be inside it.
ld="$(grep -oE 'application/ld\+json">[^<]*' "$detail_two" || true)"
case "$ld" in
    *'\u003c/script\u003e\u003cscript\u003eglobalThis.pwned=1'*) ;;
    *) echo "FAIL: summary broke out of the JSON-LD script: [$ld]"; exit 1 ;;
esac
assert_contains "$detail" "Sandbox permissions"
assert_contains "$detail" "Network access"
assert_contains "$detail" "FlatPark Test Dev"
assert_contains "$detail" "A test application for FlatPark."
# description <ul>/<ol> lists and explicit/plain links render cleanly in the About section
assert_contains "$detail" "<li>Bullet feature one</li>"
assert_contains "$detail" "<ol class=\"list-decimal"
assert_contains "$detail" "<li>First ordered step</li>"
assert_contains "$detail" 'href="https://github.com/flatpark/flatpark/issues"'
assert_contains "$detail" 'href="https://flatpark.org/docs/users/setup/"'
# Install menu exposes a manual View install command modal alongside .flatpakref
assert_contains "$detail" "data-install-cmd-open"
assert_contains "$detail" "data-install-cmd-modal"
assert_contains "$detail" "View install command"
assert_contains "$detail" "io.flatpark.TestOne.flatpakref"
assert_contains "$detail" "/docs/users/setup/"
# The home Browse banner counts the catalog's sections (Utility + Finance here),
# and the detail page renders the sandbox & notes rows, the Apps / <category>
# breadcrumb and a Report an issue link to FlatPark's bug form.
assert_contains "$index" "2 categories"
assert_contains "$detail" 'data-app-notes'
assert_contains "$detail" 'data-notes-row="permissions"'
assert_contains "$detail" 'data-notes-row="packaging"'
# Apps without a recorded hand test keep a greyed-out "What works" row that
# links to a prefilled issue for telling us how the app works.
assert_contains "$detail" 'Not added yet'
assert_contains "$detail" 'issues/new?template=7-other.yml&amp;title=io.flatpark.TestOne%3A+how+it+works+for+me'
assert_contains "$detail" '<nav aria-label="Breadcrumb">'
assert_contains "$detail" 'href="/apps/?section='
assert_contains "$detail" 'issues/new?template=1-bug.yml&amp;title=%5BBug%5D+io.flatpark.TestOne%3A+'

# Setup is a docs page and carries the remote-add command.
assert_file "$site_out/docs/users/setup/index.html"
assert_contains "$site_out/docs/users/setup/index.html" "https://dl.flatpark.org/flatpark.flatpakrepo"
assert_contains "$index" "/docs/users/setup/"

# Docs library: the repo's docs/ rendered under /docs/, plus the global footer.
docs="$site_out/docs"
about="$docs/project/about/index.html"
assert_file "$about"
assert_contains "$about" "About FlatPark"
assert_contains "$about" '<meta name="description"'
# The global footer renders on every page — check it on the catalog index.
assert_contains "$index" "/docs/project/about/"
assert_contains "$index" "community Flatpak hub"

assert_file "$docs/index.html"
assert_contains "$docs/index.html" "FlatPark documentation"
assert_file "$docs/project/policies/index.html"
assert_contains "$docs/project/policies/index.html" "De-listing"
assert_file "$docs/project/trust/index.html"
assert_contains "$docs/project/trust/index.html" "extra-data"
assert_contains "$index" "/docs/project/policies/"
assert_contains "$index" "/docs/project/trust/"
assert_file "$docs/packagers/submitting/index.html"
assert_contains "$docs/packagers/submitting/index.html" "flatpark.yml"
assert_file "$docs/users/cleanup/index.html"
assert_contains "$docs/users/cleanup/index.html" "--delete-data"
assert_contains "$index" "/docs/packagers/submitting/"
assert_contains "$index" "/docs/users/troubleshooting/"
assert_file "$docs/project/conduct/index.html"
assert_contains "$docs/project/conduct/index.html" "Code of conduct"
assert_contains "$index" "/docs/project/conduct/"
assert_file "$docs/project/legal/index.html"
assert_contains "$docs/project/legal/index.html" "no accounts"
assert_contains "$docs/project/legal/index.html" "without warranty"
assert_contains "$index" "/docs/project/legal/"
# Relative .md links become site URLs; links out of docs/ go to GitHub.
assert_contains "$docs/packagers/playbook/index.html" 'href="/docs/packagers/submitting/"'
assert_contains "$docs/packagers/solutions/by-stack/index.html" "github.com/flatpark/flatpark/blob/main/registry/"
# A section index lists its pages; internal/ and specs/ are never published.
assert_contains "$docs/packagers/index.html" "docs-cards"
for d in internal specs; do [ ! -e "$docs/$d" ] || { echo "FAIL: docs/$d was published"; exit 1; }; done
# A translation replaces its page under the locale, with localised links.
assert_contains "$site_out/zh-Hans/docs/users/setup/index.html" "配置 FlatPark"
assert_contains "$site_out/zh-Hans/docs/users/setup/index.html" 'href="/zh-Hans/docs/project/trust/"'
# Markdown sources for agents, and the old content-page URLs redirect.
assert_file "$docs/users/setup.md"
assert_contains "$docs/users/setup/index.html" 'href="/docs/users/setup.md"'
assert_contains "$docs/users/setup/index.html" 'href="/llms.txt"'
assert_contains "$index" 'href="/llms.txt"'
assert_contains "$site_out/llms-full.txt" "# Setting up FlatPark"
assert_contains "$site_out/llms.txt" "/docs/users/setup.md"
assert_contains "$site_out/_redirects" "/setup/ /docs/users/setup/ 301"
assert_contains "$site_out/_redirects" "/trust/ /docs/project/trust/ 301"

# Header type-ahead: the dropdown ships on every page (including app pages,
# which have no grid), and its index is a build artefact of its own.
assert_contains "$index" "data-search-panel"
assert_contains "$detail" "data-search-panel"
assert_contains "$detail" "data-search-meta"
assert_file "$site_out/search-index.json"
assert_contains "$site_out/search-index.json" '"id":"io.flatpark.TestOne"'
assert_contains "$site_out/search-index.json" '"section":"utilities"'
assert_file "$site_out/docs-index.json"
assert_contains "$site_out/docs-index.json" '"slug":"users/setup"'
assert_file "$site_out/zh-Hans/docs-index.json"
# Icon thumbnails: cards and search index serve the 128px webp, while the 96px
# detail hero and OG card keep the original icon.
assert_contains "$index" "/icons/io.flatpark.TestOne-128-"
assert_contains "$site_out/search-index.json" "/icons/io.flatpark.TestOne-128-"
assert_contains "$detail" 'src="/icons/io.flatpark.TestOne.svg"'
assert_file "$site_out/og/io.flatpark.TestOne.png"
# The card is cached by icon hash, so the next build reads it back.
ls "$tmp/og-cache"/io.flatpark.TestOne.*.png >/dev/null 2>&1 \
    || { echo "FAIL: link-preview card not cached"; exit 1; }
cmp -s "$tmp/og-cache"/io.flatpark.TestOne.*.png "$site_out/og/io.flatpark.TestOne.png" \
    || { echo "FAIL: cached card differs from the published one"; exit 1; }

# Atom feeds: new listings and upstream releases, linked from every page's
# head; markup in upstream text is escaped, and a future release is left out.
assert_contains "$index" 'type="application/atom+xml"'
assert_contains "$index" 'href="/feed.xml"'
assert_file "$site_out/feed.xml"
assert_contains "$site_out/feed.xml" '<feed xmlns="http://www.w3.org/2005/Atom">'
assert_contains "$site_out/feed.xml" '<title>Test One</title>'
assert_contains "$site_out/feed.xml" '<published>2026-10-02T12:00:00Z</published>'
assert_contains "$site_out/feed.xml" '/apps/io.flatpark.TestOne/</id>'
# Image URLs are absolute, since readers have no base URL.
assert_contains "$site_out/feed.xml" 'https://flatpark.org/screenshots/io.flatpark.TestOne-main.webp'
assert_contains "$site_out/feed.xml" 'Main &amp;lt;window&amp;gt;'
assert_file "$site_out/updates.xml"
assert_contains "$site_out/updates.xml" '<title>Test One 1.2</title>'
if grep -q 'Test One 9.9' "$site_out/updates.xml"; then
    echo "FAIL: a future-dated release reached updates.xml"; exit 1
fi
for f in feed.xml updates.xml; do
    ( cd "$ROOT/site" && node -e '
const v = require("fast-xml-parser").XMLValidator.validate(require("fs").readFileSync(process.argv[1], "utf8"));
if (v !== true) { console.error("FAIL: invalid XML", process.argv[1], JSON.stringify(v)); process.exit(1); }
' "$site_out/$f" )
done

# Collections: a page per collection (both locales), members in config order
# with unknown ids dropped, one install-all line, the homepage carousel slide, and the
# backlink on each member's detail page.
collection="$site_out/collections/testsuite/index.html"
assert_file "$collection"
assert_file "$site_out/zh-Hans/collections/testsuite/index.html"
assert_contains "$collection" "Both test apps together."
assert_contains "$site_out/zh-Hans/collections/testsuite/index.html" "两个测试应用。"
assert_contains "$collection" "flatpak install flatpark io.flatpark.TestOne io.flatpark.TestTwo"
assert_contains "$collection" "Test Three"
assert_contains "$collection" "The first test app on its own."
assert_contains "$collection" 'href="/docs/packagers/playbook/"'
assert_contains "$site_out/zh-Hans/collections/testsuite/index.html" 'href="/zh-Hans/docs/packagers/playbook/"'
assert_contains "$collection" "unaffiliated with their developers"
! grep -qF "io.flatpark.Missing" "$collection" || { echo "FAIL: unknown collection member rendered"; exit 1; }
assert_contains "$index" "data-collection-slide"
assert_contains "$index" "/collections/testsuite/"
assert_contains "$index" 'data-sort-tab="collections"'
assert_contains "$index" "data-collections-panel"
assert_contains "$index" "data-collection-row"
assert_file "$site_out/collections/index.html"
assert_contains "$site_out/collections/index.html" "/collections/testsuite/"
assert_contains "$detail" "Part of the Test Apps collection (2 apps)"
assert_contains "$index" "All 2 Test apps, one remote"
assert_contains "$collection" "All 2 Test apps on"
assert_contains "$detail_two" "/collections/testsuite/"

# Developer identity: two apps sharing a GitHub username get a developer page,
# and their detail pages link the developer name to it. The case-insensitive
# group slug is the lowercased username.
dev_page="$site_out/developers/flatparkdev/index.html"
assert_file "$dev_page"
assert_file "$site_out/zh-Hans/developers/flatparkdev/index.html"
assert_contains "$dev_page" "FlatPark Test Dev"
assert_contains "$dev_page" "Test One"
assert_contains "$dev_page" "Test Two"
assert_contains "$dev_page" "flatpak install flatpark io.flatpark.TestOne io.flatpark.TestTwo"
assert_contains "$detail" 'href="/developers/flatparkdev/"'
assert_contains "$detail" "More apps by FlatPark Test Dev"
assert_contains "$detail_two" 'href="/developers/flatparkdev/"'
assert_contains "$detail" '"@type":"Person"'
assert_contains "$detail" '"url":"https://github.com/FlatParkDev"'
assert_contains "$detail" "Developer site"
assert_contains "$detail" ">github.com/FlatParkDev<"
echo "test_gen_site: PASS"
