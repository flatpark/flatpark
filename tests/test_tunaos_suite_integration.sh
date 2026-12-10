#!/usr/bin/env bash
# The tuna-os office suite apps (Letters/Tables/Decks) implement
# SearchProvider2 upstream, but the repackages dropped the
# search-provider ini and D-Bus service files, so the shell never saw
# the providers (#1981). Pin the files, their contents, and the
# manifest install lines so a future repack can't silently drop them
# again. Letters also exposes suite-convert (from its tarball) via a
# wrapper so a host-side thumbnailer can reach it with
# `flatpak run --command=suite-convert`.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"

for app in letters tables decks; do
    dir="$ROOT/registry/org.tunaos.$app"
    manifest="$dir/org.tunaos.$app.yml"
    ini="$dir/org.tunaos.$app.search-provider.ini"
    service="$dir/org.tunaos.$app.service"

    assert_file "$ini"
    assert_contains "$ini" "DesktopId=org.tunaos.$app.desktop"
    assert_contains "$ini" "BusName=org.tunaos.$app"
    assert_contains "$ini" "ObjectPath=/org/tunaos/$app/SearchProvider"
    assert_contains "$ini" "Version=2"

    assert_file "$service"
    assert_contains "$service" "Name=org.tunaos.$app"
    assert_contains "$service" "Exec=$app --gapplication-service"

    assert_contains "$manifest" \
        "install -Dm644 org.tunaos.$app.search-provider.ini /app/share/gnome-shell/search-providers/org.tunaos.$app.search-provider.ini"
    assert_contains "$manifest" \
        "install -Dm644 org.tunaos.$app.service /app/share/dbus-1/services/org.tunaos.$app.service"
    assert_contains "$manifest" "path: org.tunaos.$app.search-provider.ini"
    assert_contains "$manifest" "path: org.tunaos.$app.service"
done

letters="$ROOT/registry/org.tunaos.letters"
assert_file "$letters/suite-convert-wrapper"
assert_contains "$letters/suite-convert-wrapper" \
    'exec /app/extra/letters/bin/suite-convert "$@"'
assert_contains "$letters/org.tunaos.letters.yml" \
    "install -Dm755 suite-convert-wrapper /app/bin/suite-convert"
assert_contains "$letters/org.tunaos.letters.yml" \
    "path: suite-convert-wrapper"

echo "test_tunaos_suite_integration: ok"
