#!/bin/bash
# MESHTERM web client starter for Mac and Linux.
# The same file ships as start-mac.command (double-click in Finder) and start-linux.sh.
# It opens ONE SSH tunnel (local 8790 -> bridge host 127.0.0.1:8790), then the browser at http://127.0.0.1:8790/ (one fixed origin).
# Next to this file: settings.txt (SERVER, SSH_PORT, SSH_USER) and known_hosts (the host key, alias meshterm-bridge).
# No password is asked or stored. The PC key is ~/.ssh/meshterm_web_ed25519; if it is missing, it is created and
# its public half is shown so the person can send it to the administrator.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
TARGET_PORT=8790                                  # fixed: the server binds 127.0.0.1:8790; the key allows only this
LOCAL_PORT=${MESHTERM_WEB_TEST_LOCAL_PORT:-8790}  # TEST ONLY: another port changes the browser origin
ADDRESS="http://127.0.0.1:$LOCAL_PORT/"   # ONE origin; localhost would be a second browser device
KEY="$HOME/.ssh/meshterm_web_ed25519"
KH="$DIR/known_hosts"
SETTINGS="$DIR/settings.txt"
LOG=$(mktemp "${TMPDIR:-/tmp}/meshterm-web.XXXXXX") || { echo "ERROR: could not create a temporary file."; exit 1; }
SSH_PID=""

wait_to_close() { echo; if [ -t 0 ]; then read -r -p "Press Enter to close the window. " _; fi; }
fail() { echo; echo "ERROR: $*"; wait_to_close; exit 1; }
cleanup() { [ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null; mv -f "$LOG" "${LOG}.last" 2>/dev/null; }
trap cleanup EXIT
trap 'echo; echo "Closing the tunnel."; exit 0' INT TERM HUP

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
port_owner() {   # pid listening on 127.0.0.1:<port>, only if it is OUR user's process; empty if unknown
  if command -v lsof >/dev/null 2>&1; then
    lsof -nP -a -u "$(id -u)" -iTCP:"$1" -sTCP:LISTEN -t 2>/dev/null | head -n 1
  elif command -v ss >/dev/null 2>&1; then   # ss shows the pid only for our own processes
    ss -Hltnp "sport = :$1" 2>/dev/null | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -n 1
  fi
}
our_tunnel() {   # the pid is an ssh started by this starter: our forward spec and our key in its argv
  local a; a=$(ps -o args= -p "$1" 2>/dev/null) || return 1
  case "$a" in ssh\ *|*/ssh\ *) ;; *) return 1 ;; esac
  case "$a" in *"127.0.0.1:$LOCAL_PORT:127.0.0.1:$TARGET_PORT"*) ;; *) return 1 ;; esac
  case "$a" in *"IdentityFile=$KEY"*) return 0 ;; *) return 1 ;; esac
}
CHROME_LINUX=""
chrome_available() {   # M1 is Google Chrome only; no silent fall-back to another browser
  if [ "$(uname -s)" = Darwin ]; then open -Ra "Google Chrome" >/dev/null 2>&1; return; fi
  local c; for c in google-chrome google-chrome-stable chromium chromium-browser; do
    command -v "$c" >/dev/null 2>&1 && { CHROME_LINUX=$c; return 0; }; done; return 1
}
open_browser() {
  if [ "$(uname -s)" = Darwin ]; then open -a "Google Chrome" "$ADDRESS"
  else "$CHROME_LINUX" "$ADDRESS" >/dev/null 2>&1 & fi
}
CHROME_MISSING="Google Chrome not found. This version works only with Google Chrome. Install Chrome from https://www.google.com/chrome/ (Linux: google-chrome or chromium package), then run this file again."
ssh_error() {   # one clear English message for each ssh failure class
  if grep -q "Permission denied" "$LOG"; then
    echo "Key rejected: this PC's key has not been added to the server or has been removed. Send this file to your administrator: ${KEY}.pub"
  elif grep -qE "Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED|host key .* is not known|No .* host key is known" "$LOG"; then
    echo "The server identity does not match the expected fingerprint. For security, no connection was made. Notify your administrator; do not approve it yourself."
  elif grep -q "Could not resolve hostname" "$LOG"; then
    echo "Server name not found ($server). Check your Internet and Tailscale connections."
  elif grep -qE "timed out|No route to host|Network is unreachable|Operation timed out" "$LOG"; then
    echo "Cannot reach the server ($server:$ssh_port). Is Tailscale running? Is the server online?"
  elif grep -qE "port [0-9]+: Connection refused" "$LOG"; then
    echo "The server is not accepting SSH connections ($server:$ssh_port). 'Remote Login' may be disabled on the server."
  elif grep -qE "Address already in use|cannot listen to port|Could not request local forwarding" "$LOG"; then
    echo "Another program is using port $LOCAL_PORT on this PC. Close that program or the previous MESHTERM window and try again."
  elif grep -qE "UNPROTECTED PRIVATE KEY|bad permissions" "$LOG"; then
    echo "Key file permissions are too open: $KEY. Command: chmod 600 \"$KEY\""
  else
    echo "Could not establish the SSH connection. Last lines:"; tail -n 3 "$LOG" | sed 's/^/  /'
  fi
}

echo "MESHTERM web client: opening the tunnel"
command -v ssh >/dev/null 2>&1 || fail "ssh not found. Mac comes with ssh preinstalled; on Linux, install it with: sudo apt install openssh-client (Fedora: sudo dnf install openssh-clients)."
command -v ssh-keygen >/dev/null 2>&1 || fail "ssh-keygen not found; install the OpenSSH client."
chrome_available || fail "$CHROME_MISSING"
[ -r "$SETTINGS" ] || fail "Settings file missing: $SETTINGS. Get the complete folder from your administrator."
[ -r "$KH" ] || fail "Server identity file missing: $KH. Get the complete folder from your administrator."

server=""; ssh_port=22; ssh_user=""
while IFS='=' read -r k v || [ -n "$k" ]; do   # parsed, never sourced
  v=${v%$'\r'}
  case "$k" in SERVER) server=$v ;; SSH_PORT) ssh_port=$v ;; SSH_USER) ssh_user=$v ;; esac
done < "$SETTINGS"
[[ "$server" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || fail "settings.txt: SERVER is invalid or empty."
[[ "$ssh_port" =~ ^[0-9]{1,5}$ ]] || fail "settings.txt: SSH_PORT is invalid."
[[ "$ssh_user" =~ ^[a-z_][a-z0-9_.-]*$ ]] || fail "settings.txt: SSH_USER is invalid or empty."

FINGERPRINT=$(ssh-keygen -lf "$KH" 2>/dev/null | awk 'NR==1{print $2" "$NF}')
[ -n "$FINGERPRINT" ] || fail "Could not read the server identity file: $KH"
echo "Server: $ssh_user@$server  ·  server fingerprint: $FINGERPRINT"
echo "This fingerprint must match the one on the card your administrator gave you."

if [ ! -f "$KEY" ]; then
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N "" -C "meshterm-web $(hostname -s 2>/dev/null || hostname) $(date +%Y-%m-%d)" -f "$KEY" \
    || fail "Could not generate a key for this PC: $KEY"
  cp "${KEY}.pub" "$DIR/this-pc-key.pub" 2>/dev/null
  echo
  echo "A new key was generated for this PC. Send the following line (or the this-pc-key.pub file in this folder)"
  echo "to your administrator. Run this file again after the administrator adds the key."
  echo; cat "${KEY}.pub"; echo
  echo "Key fingerprint: $(ssh-keygen -lf "${KEY}.pub" | awk '{print $2}')"
  wait_to_close; exit 0
fi
chmod 600 "$KEY" 2>/dev/null

if port_open "$LOCAL_PORT"; then   # never open the browser on a port that someone else holds
  EXISTING=$(port_owner "$LOCAL_PORT")
  if [ -n "$EXISTING" ] && our_tunnel "$EXISTING"; then
    echo "The tunnel is already open (in another MESHTERM window). Opening the browser."; open_browser; wait_to_close; exit 0
  fi
  fail "Another program is using port $LOCAL_PORT on this PC. For security, the browser was not opened. Close that program or the previous MESHTERM window and try again."
fi

ssh -F /dev/null -N -T \
  -o BatchMode=yes -o ExitOnForwardFailure=yes -o IdentitiesOnly=yes -o IdentityFile="$KEY" \
  -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KH" -o GlobalKnownHostsFile="$KH" -o HostKeyAlias=meshterm-bridge \
  -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
  -p "$ssh_port" -L "127.0.0.1:$LOCAL_PORT:127.0.0.1:$TARGET_PORT" "$ssh_user@$server" 2>"$LOG" &
SSH_PID=$!

for _ in $(seq 1 30); do   # up to 15 s
  kill -0 "$SSH_PID" 2>/dev/null || { wait "$SSH_PID" 2>/dev/null; SSH_PID=""; fail "$(ssh_error)"; }
  port_open "$LOCAL_PORT" && break
  sleep 0.5
done
port_open "$LOCAL_PORT" || fail "The tunnel did not open within 15 seconds. $(ssh_error)"
OWNER=$(port_owner "$LOCAL_PORT")   # the port must be held by the ssh we just started
if [ -n "$OWNER" ] && [ "$OWNER" != "$SSH_PID" ]; then
  fail "Port $LOCAL_PORT is owned by a process other than this tunnel (pid $OWNER). For security, the browser was not opened."
fi
[ -n "$OWNER" ] || echo "Note: could not verify the port owner (lsof/ss unavailable); ssh would have stopped if it could not open the port itself (ExitOnForwardFailure)."

CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$ADDRESS" 2>/dev/null)
if grep -q "administratively prohibited" "$LOG"; then
  fail "The server does not allow this key to forward to port $TARGET_PORT. Your administrator must add the key again."
elif grep -qE "connect failed|Connection refused" "$LOG" || [ "$CODE" = 000 ]; then
  fail "The tunnel opened, but the MESHTERM web server is not running on the server. Notify your administrator."
fi

echo "Tunnel open. Opening the browser: $ADDRESS"
echo "The connection stays open while this window is open; closing the window closes the connection."
open_browser
wait "$SSH_PID"; SSH_PID=""
echo; echo "Connection closed. $(ssh_error)"
wait_to_close
