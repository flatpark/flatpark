#!/bin/sh
# /app/bin/podman and /app/bin/podman-remote. Both come from
# org.flatpark.Podman, an optional shared extension users install themselves
# (docs/packagers/extensions.md#optional-shared-extensions).
cmd=/app/lib/flatpark-podman/bin/${0##*/}
[ -x "$cmd" ] && exec "$cmd" "$@"
# Keep the existing Flathub VS Code Podman tool working when installed.
cmd=/app/tools/podman/bin/${0##*/}
[ -x "$cmd" ] && exec "$cmd" "$@"
cat >&2 <<'EOF'
Podman isn't installed. Install it on the host, then restart the app:
  flatpak install --no-auto-pin flatpark org.flatpark.Podman//1
It also needs the host's Podman socket: see the app's page.
EOF
exit 127
