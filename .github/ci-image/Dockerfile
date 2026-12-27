# FlatPark CI image: the tools every workflow used to apt-get / curl | bash
# into a fresh runner on each job. Two targets, built for amd64 and arm64 by
# .github/workflows/ci-image.yml and pulled as ghcr.io/flatpark/ci:<target>:
#
#   base   node, rclone, gh, ostree and what the resolvers and scripts call on
#          the host (jq, curl, python3, file, xz, zstd, ar, 7z, bsdtar, gpg).
#          No flatpak-builder on purpose: tests/build/test_build_app.sh and
#          test_publish_e2e.sh self-skip without it, which lint-and-test relies on.
#   build  base + flatpak, flatpak-builder, bubblewrap, fuse3, appstream. Needs
#          `options: --privileged` in the job's container: (bwrap and
#          rofiles-fuse).
#
# Debian sid, for a current flatpak toolchain from the archive itself on both
# arches (flatpak 1.18, flatpak-builder 1.4). Ubuntu 26.04's flatpak 1.16
# wrote x11 next to every fallback-x11 in the published metadata: clients
# since 0.11.1 ignore it, but app stores and Flatseal show it as a granted X11
# socket (flatpark#1821). sid moves under us; the monthly rebuild in
# ci-image.yml and its smoke test are where a broken update shows up.
#
# Flathub runtimes are NOT baked in: they move independently of this image and
# build-app.sh installs/updates whatever each manifest asks for.
#
# gh is pinned from its release because sid's lags years behind. Bump it: change
# the version and its sha256 lines together (both from the release's checksums
# file), then let ci-image.yml rebuild on merge.

ARG DEBIAN=debian:sid

# Node 24 from the official image, with the npm it ships: Debian packages npm
# on its own schedule.
FROM docker.io/library/node:24-trixie-slim AS node

FROM docker.io/library/${DEBIAN} AS base
ARG TARGETARCH
ARG GH_VERSION=2.106.0
ARG GH_SHA256_amd64=a476449fa9625413c54a3734eded62e9e480e49f421ff08e7f3b3879c059a033
ARG GH_SHA256_arm64=5e8a0c51e1a8345f36bd0b8bb88604b6a5388df16f3ab3e3b9b6d794fa223a67

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl git gnupg jq python3 file \
      xz-utils zstd bzip2 gzip unzip zip binutils 7zip libarchive-tools \
      ostree rclone \
 && rm -rf /var/lib/apt/lists/*

# The job runs as root on a checkout owned by the runner's uid, and
# actions/checkout only trusts it for its own step: every later git call would
# die with "detected dubious ownership".
RUN git config --system --add safe.directory '*'

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
 && node --version && npm --version

RUN set -eu; arch="$TARGETARCH"; \
    eval "gh_sha=\$GH_SHA256_$arch"; \
    tmp="$(mktemp -d)"; cd "$tmp"; \
    curl -fsSLo gh.tgz "https://github.com/cli/cli/releases/download/v$GH_VERSION/gh_${GH_VERSION}_linux_$arch.tar.gz"; \
    echo "$gh_sha  gh.tgz" | sha256sum -c -; \
    tar -xzf gh.tgz; install -m755 "gh_${GH_VERSION}_linux_$arch/bin/gh" /usr/local/bin/gh; \
    cd /; rm -rf "$tmp"; \
    rclone version | head -1; gh --version | head -1

FROM base AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      flatpak flatpak-builder bubblewrap fuse3 appstream gpgv debian-archive-keyring \
      elfutils patch desktop-file-utils \
 && rm -rf /var/lib/apt/lists/*
