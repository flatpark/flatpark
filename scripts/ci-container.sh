#!/usr/bin/env bash
# ci-container.sh [COMMAND [ARG...]]
#
# Runs COMMAND (default: an interactive bash) in the image CI builds with,
# ghcr.io/flatpark/ci:build, on this checkout. The checkout is mounted at the
# same path it has on the host, so out/repo, error messages and file:// URLs
# read the same inside and out. Flathub runtimes and SDKs land in a named
# volume (flatpark-ci-flatpak), not in your own Flatpak installation, and are
# kept between runs.
#
#   ./scripts/ci-container.sh ./scripts/publish.sh com.example.App
#   ./scripts/ci-container.sh            # a shell in the image
#
# Environment:
#   CONTAINER_ENGINE   podman (default) or docker
#   FLATPARK_CI_IMAGE  the image (default ghcr.io/flatpark/ci:build)
#   FLATPARK_CI_PULL   1: pull the image first (CI's image is rebuilt monthly)
#
# --privileged is what CI uses too: bwrap and rofiles-fuse need it. The
# command runs as root, as in CI; what it writes under the checkout is still
# yours: rootless podman maps its root to you anyway, and with rootful podman
# (a connection to /run/podman/podman.sock) the checkout is mounted idmapped,
# root inside being your uid on disk. Docker has neither: files it writes stay
# root's.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
engine="${CONTAINER_ENGINE:-podman}"
image="${FLATPARK_CI_IMAGE:-ghcr.io/flatpark/ci:build}"
[ "${FLATPARK_CI_PULL:-0}" = "1" ] && "$engine" pull "$image"

# idmapped bind mounts: host uid first, container uid second.
opt=""
if [ "$engine" = podman ] &&
   [ "$("$engine" info --format '{{.Host.Security.Rootless}}')" = false ]; then
    opt=":idmap=uids=$(id -u)-0-1;gids=$(id -g)-0-1"
fi
mounts=(-v "$ROOT:$ROOT$opt")
# A git worktree keeps its objects in the main checkout's .git: mount that too,
# or every git call inside (changed-apps.sh, ...) fails.
common="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
case "$common" in
    ""|"$ROOT"/*) ;;
    *) mounts+=(-v "$common:$common$opt") ;;
esac

# The variables config/flatpark.conf reads, when you set them.
envs=()
for var in OUT_DIR REPO_DIR GNUPGHOME_DIR FLATPARK_CONF ARCH; do
    [ -n "${!var+x}" ] && envs+=(-e "$var")
done

tty=()
[ -t 0 ] && [ -t 1 ] && tty=(-it)
[ "$#" -gt 0 ] || set -- bash

# Called plainly, not through `command -v` or `exec`: inside a sandbox whose
# shell forwards commands it lacks to the host (a bash command_not_found
# handler), only a plain call reaches the host's podman.
"$engine" run --rm ${tty[@]+"${tty[@]}"} \
    --privileged --security-opt label=disable \
    "${mounts[@]}" -w "$ROOT" \
    -v flatpark-ci-flatpak:/root/.local/share/flatpak \
    ${envs[@]+"${envs[@]}"} \
    "$image" "$@"
