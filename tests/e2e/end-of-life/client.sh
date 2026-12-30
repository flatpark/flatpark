#!/bin/bash
# client.sh <cmd>: a user's machine; user installs to /c/user, data in
# $HOME/.var/app like any user's.
set -uo pipefail
export LC_ALL=C.UTF-8 FLATPAK_USER_DIR=/c/user
OLD=org.flatpark.OldName NEW=org.flatpark.NewName GONE=org.flatpark.Gone
case "$1" in
install)
  flatpak --user remote-add --if-not-exists flatpark http://127.0.0.1:18768/flatpark.flatpakrepo &&
  flatpak --user install -y --noninteractive flatpark $OLD $GONE >/dev/null &&
  flatpak --user run $OLD ;;
# What the old app wrote while it was installed.
write-data) mkdir -p ~/.var/app/$OLD/data && echo kept-data > ~/.var/app/$OLD/data/marker && flatpak --user run $OLD ;;
update)     flatpak --user update -y 2>&1 ;;
list)       flatpak --user list --app --columns=application | sort | tr '\n' ' ' ;;
run-new)    flatpak --user run $NEW 2>&1 ;;
data-dir)   ls -ld ~/.var/app/$OLD ~/.var/app/$NEW 2>&1 ;;
run-gone)   flatpak --user run $GONE 2>&1 ;;
remote-info) script -qec "stty cols 1000; flatpak --user remote-info flatpark $GONE" /dev/null 2>&1 | tr -d '\r' ;;
esac
