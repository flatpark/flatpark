#!/bin/bash
# Server side of the end-of-life e2e: the production repository, signed with a
# key from the real gen-signing-key.sh and published with the real
# publish-repo.sh; `eol` runs the real apply-eol.sh as publish.yml does.
set -euo pipefail
export LC_ALL=C.UTF-8
OLD=org.flatpark.OldName NEW=org.flatpark.NewName GONE=org.flatpark.Gone RT=org.test.Platform
WWW=http://127.0.0.1:18768
export OUT_DIR=/srv/out GNUPGHOME_DIR=/srv/gnupg REPO_DIR=/srv/www/repo \
       REGISTRY_DIR=/srv/registry EOL_FILE=/srv/end-of-life.yml

# shellcheck disable=SC2016  # $XDG_DATA_HOME expands in the app, not here
app() { # <id> <hello output>: an app whose `hello` prints its data marker
  local d=/srv/build/$1; rm -rf "$d"; mkdir -p "$d/files/bin"
  printf '#!/bin/sh\necho "%s: $(cat "$XDG_DATA_HOME/marker" 2>/dev/null || echo no-data)"\n' "$2" > "$d/files/bin/hello"
  chmod +x "$d/files/bin/hello"
  printf '[Application]\nname=%s\nruntime=%s/x86_64/1\nsdk=%s/x86_64/1\n' "$1" $RT $RT > "$d/metadata"
  flatpak build-finish --command=hello "$d" >/dev/null
  flatpak build-export $REPO_DIR "$d" stable >/dev/null
}

case "$1" in
init)
  mkdir -p /srv/www /srv/build "$REGISTRY_DIR"
  /src/scripts/build/gen-signing-key.sh >/dev/null 2>&1
  r=/srv/build/runtime; mkdir -p $r/usr/bin $r/files
  cp /bin/busybox $r/usr/bin/; for a in sh cat echo; do ln -s busybox $r/usr/bin/$a; done
  printf '[Runtime]\nname=%s\nruntime=%s/x86_64/1\nsdk=%s/x86_64/1\n' $RT $RT $RT > $r/metadata
  ostree --repo=$REPO_DIR init --mode=archive-z2
  flatpak build-export --runtime $REPO_DIR $r 1 >/dev/null
  app $OLD old; app $GONE gone
  # Import signs nothing here; sign every commit like import-arch-repo.sh does.
  fpr=$(GNUPGHOME=$GNUPGHOME_DIR gpg --list-secret-keys --with-colons | awk -F: '/^fpr:/{f=$10} /^ssb:/{s=1} s&&/^fpr:/{print $10; exit}')
  for ref in $(ostree --repo=$REPO_DIR refs); do
    ostree --repo=$REPO_DIR gpg-sign --gpg-homedir=$GNUPGHOME_DIR "$ref" "$fpr"
  done
  for id in $OLD $GONE; do mkdir -p "$REGISTRY_DIR/$id"; touch "$REGISTRY_DIR/$id/flatpark.yml"; done
  printf 'end-of-life: []\n' > $EOL_FILE
  /src/scripts/publish/apply-eol.sh 2>&1 | tail -1
  /src/scripts/publish/publish-repo.sh 2>&1 | tail -1
  printf '[Flatpak Repo]\nTitle=FlatPark e2e\nUrl=%s/repo/\nGPGKey=%s\n' \
    $WWW "$(GNUPGHOME=$GNUPGHOME_DIR gpg --export | base64 -w0)" > /srv/www/flatpark.flatpakrepo ;;
eol)
  # The rename and the de-listing PR: registry/<old>/ and registry/<gone>/
  # removed, registry/<new>/ added, entries written; the publish builds the
  # new app and then runs apply-eol.sh and publish-repo.sh.
  app $NEW new
  fpr=$(GNUPGHOME=$GNUPGHOME_DIR gpg --list-secret-keys --with-colons | awk -F: '/^ssb:/{s=1} s&&/^fpr:/{print $10; exit}')
  ostree --repo=$REPO_DIR gpg-sign --gpg-homedir=$GNUPGHOME_DIR app/$NEW/x86_64/stable "$fpr"
  rm -rf "${REGISTRY_DIR:?}/$OLD" "${REGISTRY_DIR:?}/$GONE"; mkdir -p "$REGISTRY_DIR/$NEW"; touch "$REGISTRY_DIR/$NEW/flatpark.yml"
  cat > $EOL_FILE <<YML
end-of-life:
  - id: $OLD
    date: 2026-12-30
    rebase: $NEW
    reason: Renamed upstream to $NEW.
  - id: $GONE
    date: 2026-12-30
    reason: "Upstream stopped; it won't get updates. Remove it: flatpak uninstall $GONE"
YML
  /src/scripts/publish/apply-eol.sh 2>&1
  /src/scripts/publish/publish-repo.sh 2>&1 | tail -1 ;;
serve) cd /srv/www && exec python3 -m http.server 18768 --bind 127.0.0.1 >/srv/www.log 2>&1 ;;
esac
