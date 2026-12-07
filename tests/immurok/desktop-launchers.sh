#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -d "$script_dir/../registry/com.immurok.Settings" ]; then
    root=$(CDPATH= cd -- "$script_dir/.." && pwd)
else
    root=$(CDPATH= cd -- "$script_dir/../.." && pwd)
fi
dir="$root/registry/com.immurok.Settings"

for name in systemsettings systemsettings5 gnome-control-center blueman-manager; do
    test -x "$dir/$name"
    sh -n "$dir/$name"
    grep -q 'open-bluetooth-settings' "$dir/$name"
done

grep -q 'org.freedesktop.Flatpak' "$dir/com.immurok.Settings.yml"
test -x "$dir/open-bluetooth-settings"
sh -n "$dir/open-bluetooth-settings"
grep -q 'command -v systemsettings' "$dir/open-bluetooth-settings"
grep -q 'command -v gnome-control-center' "$dir/open-bluetooth-settings"
echo 'desktop launcher tests passed'
