#!/bin/sh
set -eu

# The official Linux release is a single executable per architecture.
extra_root="${EXTRA_ROOT:-/app/extra}"
case "$(uname -m)" in
  x86_64) payload=linux_krokiet_x86_64 ;;
  aarch64) payload=linux_krokiet_arm64 ;;
  *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
[ -s "$extra_root/$payload" ] || { echo "missing extra-data: $payload" >&2; exit 1; }
chmod 755 "$extra_root/$payload"
