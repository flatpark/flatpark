#!/bin/sh
# /app/bin/podman and /app/bin/podman-remote. Both come from
# org.flatpark.Podman, an optional shared extension users install themselves
# (docs/packagers/extensions.md#optional-shared-extensions).
cmd=/app/lib/flatpark-podman/bin/${0##*/}
[ -x "$cmd" ] && exec "$cmd" "$@"
cat >&2 <<'EOF'
Podman isn't installed. Install it on the host, then open a new terminal:
  flatpak install --no-auto-pin flatpark org.flatpark.Podman//1
It also needs the host's Podman socket: see OpenIDEA's page.
EOF
exit 127
