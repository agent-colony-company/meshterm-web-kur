#!/bin/bash
# MESHTERM web client: PC keys on the BRIDGE HOST.
# Keys live in a ROOT-OWNED file read by sshd only for the tunnel user (Match User meshweb, 200-meshweb.conf):
#   /etc/meshterm/web-authorized-keys  root:wheel 0644. Changing it needs sudo (adding a PC is a trust decision).
#   sudo web-key.sh add <pc-name> <pub-file>       adds ONE key: tunnel to 127.0.0.1:8790 only, no shell
#   sudo web-key.sh remove <pc-name>               takes that key out
#   web-key.sh list                                lists the PC keys with fingerprints (no sudo)
#   web-key.sh bundle <server-address> <folder>    writes settings.txt + known_hosts for the PC folder (no sudo)
# Every change first copies the file to <file>.backup-<UTC ts> beside it, then reads the file back.
set -u
umask 022
AK=${MESHTERM_WEB_AUTHORIZED_KEYS:-/etc/meshterm/web-authorized-keys}   # override for tests only
HOSTKEY=${MESHTERM_WEB_HOSTKEY_PUB:-/etc/ssh/ssh_host_ed25519_key.pub}
ssh_user=${MESHTERM_WEB_USER:-meshweb}
OPTIONS='restrict,port-forwarding,permitopen="127.0.0.1:8790",command="/usr/bin/false"'
TAG=meshterm-web
fail() { echo "ERROR: $*" >&2; exit 1; }
valid_name() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]{1,30}$ ]] || fail "pc-name must contain only lowercase letters, digits and hyphens (2-31 characters): $1"; }
writable() { if [ -e "$AK" ]; then [ -w "$AK" ]; else [ -w "$(dirname "$AK")" ]; fi || fail "no write permission: $AK (run with sudo)"; }
backup() { [ -e "$AK" ] || return 0; local b; b="$AK.backup-$(date -u +%Y%m%dT%H%M%SZ)"; cp -p "$AK" "$b" && echo "backup: $b"; }
ownership() { if [ "$(id -u)" = 0 ]; then chown root:wheel "$1" && chmod 644 "$1"; else chmod 644 "$1"; fi; }

case "${1:-}" in
bundle)
  [ "$#" -eq 3 ] || fail "usage: $0 bundle <server-address> <folder>"
  [[ "$2" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || fail "invalid server address: $2"
  [ -r "$HOSTKEY" ] || fail "could not read the server key: $HOSTKEY"
  mkdir -p "$3" || fail "could not create the folder: $3"
  read -r typ blob _ < "$HOSTKEY"
  [ "$typ" = ssh-ed25519 ] || fail "expected ssh-ed25519, found: $typ"
  printf 'meshterm-bridge %s %s\n' "$typ" "$blob" > "$3/known_hosts"
  printf 'SERVER=%s\nSSH_PORT=22\nSSH_USER=%s\n' "$2" "$ssh_user" > "$3/settings.txt"
  chmod 644 "$3/known_hosts" "$3/settings.txt"
  echo "bundle written: $3 (settings.txt, known_hosts; user $ssh_user)"
  echo "server fingerprint for the card: $(ssh-keygen -lf "$3/known_hosts" | awk '{print $2}')"
  ;;
add)
  [ "$#" -eq 3 ] || fail "usage: sudo $0 add <pc-name> <pub-file>"
  valid_name "$2"; writable
  [ -r "$3" ] || fail "could not read the public key file: $3"
  [ "$(grep -c . "$3")" = 1 ] || fail "the public key file must contain a single line"
  read -r typ blob _ < "$3"
  [ "$typ" = ssh-ed25519 ] || fail "only ssh-ed25519 is accepted, found: $typ"
  [[ "$blob" =~ ^[A-Za-z0-9+/]+=*$ ]] || fail "invalid key body"
  FP=$(printf '%s %s\n' "$typ" "$blob" | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')
  [ -n "$FP" ] || fail "ssh-keygen could not read the key"
  if [ -e "$AK" ]; then
    grep -qF "$blob" "$AK" && fail "this key is already registered ($FP)"
    grep -qE " $TAG:$2\$" "$AK" && fail "this pc-name is already registered: $2 (remove it first)"
  fi
  backup || fail "could not create a backup; no changes were made"
  printf '%s %s %s %s:%s\n' "$OPTIONS" "$typ" "$blob" "$TAG" "$2" >> "$AK" || fail "could not write to: $AK"
  ownership "$AK"
  [ "$(grep -cF "$blob" "$AK")" = 1 ] && grep -F "$blob" "$AK" | grep -qF "$OPTIONS" || fail "read-back verification failed; restore the backup"
  echo "added: $2  $FP  (tunnel to 127.0.0.1:8790 only, no shell)"
  ;;
remove)
  [ "$#" -eq 2 ] || fail "usage: sudo $0 remove <pc-name>"
  valid_name "$2"; writable
  [ -e "$AK" ] && grep -qE " $TAG:$2\$" "$AK" || fail "not registered: $2"
  backup || fail "could not create a backup; no changes were made"
  NEW=$(mktemp "$AK.new.XXXXXX") || fail "could not create a temporary file"
  grep -vE " $TAG:$2\$" "$AK" > "$NEW"
  ownership "$NEW" && mv -f "$NEW" "$AK" || fail "could not replace the file; the backup is still available"
  grep -qE " $TAG:$2\$" "$AK" && fail "read-back verification: still registered"
  echo "removed: $2 (new connections will be rejected; for an open tunnel: sudo pkill -u $ssh_user sshd-session)"
  ;;
list)
  [ -e "$AK" ] || { echo "no entries"; exit 0; }
  grep -E " $TAG:[a-z0-9-]+\$" "$AK" | while read -r _opt typ blob name; do
    printf '%-32s %s\n' "${name#$TAG:}" "$(printf '%s %s\n' "$typ" "$blob" | ssh-keygen -lf - | awk '{print $2}')"
  done
  ;;
*) fail "usage: $0 bundle|add|remove|list ..." ;;
esac
