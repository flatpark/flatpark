#!/bin/sh
# /app/bin/fish. fish comes from org.flatpark.Fish, an optional shared
# extension users install themselves (docs/packagers/extensions.md#optional-shared-extensions).
fish=/app/lib/flatpark-fish/bin/fish
[ -x "$fish" ] && exec "$fish" "$@"
cat >&2 <<'EOF'
fish isn't installed. Install it on the host, then open a new terminal:
  flatpak install --no-auto-pin flatpark org.flatpark.Fish//1
EOF
exit 127
