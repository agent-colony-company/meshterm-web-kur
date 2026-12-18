#!/bin/bash
# MESHTERM web client: one-step installation for this Mac (or Linux computer).
#   bash install-mac-linux.sh <server-address> [--user meshweb] [--port 22] [--identity <administrator's known_hosts file>]
# 1) Checks for Google Chrome and ssh. 2) Displays the server fingerprint; confirm it if it matches the value on the mini.
# 3) Generates this computer's key HERE (the private key never leaves this computer). 4) Displays the public key line
# for you to send to the administrator. 5) Installs the launcher under ~/MeshtermWeb and a desktop shortcut. 6) Tests the tunnel and opens Chrome.
# This script alone grants no access: the connection cannot be established until the server owner adds the public key.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
DEST="$HOME/MeshtermWeb"
KEY="$HOME/.ssh/meshterm_web_ed25519"
ssh_user=meshweb; ssh_port=22; server=""; identity=""
fail() { echo; echo "ERROR: $*"; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --user) ssh_user=${2:-}; shift 2 ;;
    --port) ssh_port=${2:-}; shift 2 ;;
    --identity) identity=${2:-}; shift 2 ;;
    -*) fail "unknown option: $1" ;;
    *) server=$1; shift ;;
  esac
done
[[ "$server" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || fail "usage: bash install-mac-linux.sh <server-address>   (get the address from your administrator)"
[[ "$ssh_port" =~ ^[0-9]{1,5}$ ]] || fail "invalid port: $ssh_port"
[[ "$ssh_user" =~ ^[a-z_][a-z0-9_.-]*$ ]] || fail "invalid username: $ssh_user"

echo "== 1/6 Google Chrome and ssh"
if [ "$(uname -s)" = Darwin ]; then
  open -Ra "Google Chrome" >/dev/null 2>&1 || fail "Google Chrome not found. Install it from https://www.google.com/chrome/ and run this script again."
else
  command -v google-chrome >/dev/null || command -v google-chrome-stable >/dev/null || command -v chromium >/dev/null \
    || command -v chromium-browser >/dev/null || fail "Google Chrome not found. Install it from https://www.google.com/chrome/ (or install the chromium package)."
fi
command -v ssh >/dev/null && command -v ssh-keygen >/dev/null && command -v ssh-keyscan >/dev/null \
  || fail "ssh not found. It comes preinstalled on Mac; on Linux: sudo apt install openssh-client"
echo "  OK"

echo "== 2/6 server identity"
if [ -n "$identity" ]; then   # the owner's line, no network read
  [ -r "$identity" ] || fail "could not read the server identity file: $identity"
  LINE=$(awk '{for(i=1;i<NF;i++) if($i=="ssh-ed25519"){print $i" "$(i+1); exit}}' "$identity")
  [ -n "$LINE" ] || fail "no ssh-ed25519 line in the server identity file"
  echo "  server identity obtained from the administrator's file"
else
  LINE=$(ssh-keyscan -T 10 -t ed25519 -p "$ssh_port" "$server" 2>/dev/null | awk '$2=="ssh-ed25519"{print $2" "$3; exit}')
fi
[ -n "$LINE" ] || fail "could not reach the server ($server:$ssh_port). Check the address, your network and your Tailscale connection; or ask your administrator for the server identity file and provide it with --identity."
TMPKH=$(mktemp "${TMPDIR:-/tmp}/meshterm-kh.XXXXXX"); echo "meshterm-bridge $LINE" > "$TMPKH"
FINGERPRINT=$(ssh-keygen -lf "$TMPKH" | awk '{print $2}')
echo
echo "  Server fingerprint:  $FINGERPRINT"
echo "  Ask the administrator for this value from the mini (on the mini: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub)."
read -r -p "  Do the two values match character for character? (yes/no): " ANSWER
[ "$ANSWER" = yes ] || fail "fingerprint not confirmed; installation stopped. Nothing was written."

echo "== 3/6 this computer's key"
if [ -f "$KEY" ]; then echo "  already exists: $KEY (reusing it)"
else
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N "" -C "meshterm-web $(hostname -s 2>/dev/null || hostname) $(date +%Y-%m-%d)" -f "$KEY" || fail "could not generate the key"
  echo "  generated: $KEY (the private key stays on this computer)"
fi
chmod 600 "$KEY"

echo "== 4/6 launcher and shortcut"
mkdir -p "$DEST"
cp "$TMPKH" "$DEST/known_hosts"; chmod 644 "$DEST/known_hosts"
printf 'SERVER=%s\nSSH_PORT=%s\nSSH_USER=%s\n' "$server" "$ssh_port" "$ssh_user" > "$DEST/settings.txt"
if [ "$(uname -s)" = Darwin ]; then
  cp "$DIR/launchers/start-mac.command" "$DEST/"; chmod 755 "$DEST/start-mac.command"
  SHORTCUT="$HOME/Desktop/MESHTERM Web.command"
  printf '#!/bin/bash\nexec bash "%s/start-mac.command"\n' "$DEST" > "$SHORTCUT" && chmod 755 "$SHORTCUT"
  LAUNCHER="$DEST/start-mac.command"
else
  cp "$DIR/launchers/start-linux.sh" "$DEST/"; chmod 755 "$DEST/start-linux.sh"
  SHORTCUT="$HOME/Desktop/meshterm-web.desktop"; mkdir -p "$HOME/Desktop"
  printf '[Desktop Entry]\nType=Application\nName=MESHTERM Web\nExec=bash "%s/start-linux.sh"\nTerminal=true\n' "$DEST" > "$SHORTCUT" && chmod 755 "$SHORTCUT"
  LAUNCHER="$DEST/start-linux.sh"
fi
echo "  $DEST and desktop shortcut: $SHORTCUT"

echo "== 5/6 PUBLIC key line to send to the administrator (not a password, safe to share)"
cp "${KEY}.pub" "$DEST/this-pc-key.pub"
echo; cat "${KEY}.pub"; echo
echo "  Key fingerprint: $(ssh-keygen -lf "${KEY}.pub" | awk '{print $2}')"
echo "  The administrator runs this on the mini: sudo bash web-key.sh add <pc-name> <file-containing-this-line>"

echo "== 6/6 tunnel test"
TEST_LOG=$(mktemp "${TMPDIR:-/tmp}/meshterm-install.XXXXXX")
ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -i "$KEY" -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$DEST/known_hosts" -o HostKeyAlias=meshterm-bridge -o ConnectTimeout=10 -o LogLevel=VERBOSE -p "$ssh_port" \
  -N "$ssh_user@$server" 2>"$TEST_LOG" & P=$!
sleep 6
if kill -0 "$P" 2>/dev/null && grep -q "Authenticated to" "$TEST_LOG"; then   # ssh itself logged a successful key login
  kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
  echo "  Key accepted. Starting the launcher (Chrome opens automatically; the connection stays open while the window is open)."
  exec bash "$LAUNCHER"
fi
kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
if grep -q "Permission denied" "$TEST_LOG"; then
  echo "  The key has not been approved yet. Once the administrator adds it, double-click the 'MESHTERM Web' desktop shortcut."
  exit 0
elif grep -qE "Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED" "$TEST_LOG"; then
  fail "the server identity does not match the fingerprint you confirmed. No connection was made; notify your administrator."
else
  fail "could not test the tunnel: $(tail -n 1 "$TEST_LOG"). The installation files were written; try the desktop shortcut once connectivity is restored."
fi
