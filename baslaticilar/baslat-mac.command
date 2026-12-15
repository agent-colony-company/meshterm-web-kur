#!/bin/bash
# MESHTERM web client starter for Mac and Linux.
# The same file ships as baslat-mac.command (double-click in Finder) and baslat-linux.sh.
# It opens ONE SSH tunnel (local 8790 -> bridge host 127.0.0.1:8790), then the browser at http://127.0.0.1:8790/ (one fixed origin).
# Next to this file: ayar.txt (SUNUCU, SSH_PORT, KULLANICI) and known_hosts (the host key, alias meshterm-kopru).
# No password is asked or stored. The PC key is ~/.ssh/meshterm_web_ed25519; if it is missing, it is created and
# its public half is shown so the person can send it to the administrator.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
HEDEF_PORT=8790                                   # fixed: the server binds 127.0.0.1:8790; the key allows only this
YEREL_PORT=${MESHTERM_WEB_TEST_YEREL_PORT:-8790}  # TEST ONLY: another port changes the browser origin
ADRES="http://127.0.0.1:$YEREL_PORT/"   # ONE origin; localhost would be a second browser device
ANAHTAR="$HOME/.ssh/meshterm_web_ed25519"
KH="$DIR/known_hosts"
AYAR="$DIR/ayar.txt"
LOG=$(mktemp "${TMPDIR:-/tmp}/meshterm-web.XXXXXX") || { echo "HATA: geçici dosya açılamadı."; exit 1; }
SSH_PID=""

bekle_kapat() { echo; if [ -t 0 ]; then read -r -p "Pencereyi kapatmak için Enter'a basın. " _; fi; }
dur() { echo; echo "HATA: $*"; bekle_kapat; exit 1; }
temizle() { [ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null; mv -f "$LOG" "${LOG}.son" 2>/dev/null; }
trap temizle EXIT
trap 'echo; echo "Tünel kapatılıyor."; exit 0' INT TERM HUP

port_acik() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
port_sahibi() {   # pid listening on 127.0.0.1:<port>, only if it is OUR user's process; empty if unknown
  if command -v lsof >/dev/null 2>&1; then
    lsof -nP -a -u "$(id -u)" -iTCP:"$1" -sTCP:LISTEN -t 2>/dev/null | head -n 1
  elif command -v ss >/dev/null 2>&1; then   # ss shows the pid only for our own processes
    ss -Hltnp "sport = :$1" 2>/dev/null | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -n 1
  fi
}
kendi_tunelimiz() {   # the pid is an ssh started by this starter: our forward spec and our key in its argv
  local a; a=$(ps -o args= -p "$1" 2>/dev/null) || return 1
  case "$a" in ssh\ *|*/ssh\ *) ;; *) return 1 ;; esac
  case "$a" in *"127.0.0.1:$YEREL_PORT:127.0.0.1:$HEDEF_PORT"*) ;; *) return 1 ;; esac
  case "$a" in *"IdentityFile=$ANAHTAR"*) return 0 ;; *) return 1 ;; esac
}
CHROME_LINUX=""
chrome_var() {   # M1 is Google Chrome only; no silent fall-back to another browser
  if [ "$(uname -s)" = Darwin ]; then open -Ra "Google Chrome" >/dev/null 2>&1; return; fi
  local c; for c in google-chrome google-chrome-stable chromium chromium-browser; do
    command -v "$c" >/dev/null 2>&1 && { CHROME_LINUX=$c; return 0; }; done; return 1
}
tarayici_ac() {
  if [ "$(uname -s)" = Darwin ]; then open -a "Google Chrome" "$ADRES"
  else "$CHROME_LINUX" "$ADRES" >/dev/null 2>&1 & fi
}
CHROME_YOK="Google Chrome bulunamadı. Bu sürüm yalnız Google Chrome ile çalışır. Chrome'u https://www.google.com/chrome/ adresinden kurun (Linux: google-chrome ya da chromium paketi), sonra bu dosyayı yeniden çalıştırın."
ssh_hatasi() {   # one clear Turkish sentence for each ssh failure class
  if grep -q "Permission denied" "$LOG"; then
    echo "Anahtar reddedildi: bu PC'nin anahtarı sunucuya eklenmemiş ya da kaldırılmış. Yöneticinize şu dosyayı gönderin: ${ANAHTAR}.pub"
  elif grep -qE "Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED|host key .* is not known|No .* host key is known" "$LOG"; then
    echo "Sunucunun kimliği beklenen parmak iziyle aynı değil. Güvenlik için bağlanılmadı. Yöneticinize haber verin; kendiniz onaylamayın."
  elif grep -q "Could not resolve hostname" "$LOG"; then
    echo "Sunucu adı bulunamadı ($SUNUCU). İnternet ve Tailscale bağlantınızı kontrol edin."
  elif grep -qE "timed out|No route to host|Network is unreachable|Operation timed out" "$LOG"; then
    echo "Sunucuya ulaşılamıyor ($SUNUCU:$SSH_PORT). Tailscale açık mı, sunucu açık mı?"
  elif grep -qE "port [0-9]+: Connection refused" "$LOG"; then
    echo "Sunucu SSH bağlantısını kabul etmiyor ($SUNUCU:$SSH_PORT). Sunucuda 'Uzaktan Giriş' kapalı olabilir."
  elif grep -qE "Address already in use|cannot listen to port|Could not request local forwarding" "$LOG"; then
    echo "Bu PC'de $YEREL_PORT portu başka bir program tarafından kullanılıyor. O programı ya da önceki MESHTERM penceresini kapatıp yeniden deneyin."
  elif grep -qE "UNPROTECTED PRIVATE KEY|bad permissions" "$LOG"; then
    echo "Anahtar dosyasının izinleri fazla açık: $ANAHTAR. Komut: chmod 600 \"$ANAHTAR\""
  else
    echo "SSH bağlantısı kurulamadı. Son satırlar:"; tail -n 3 "$LOG" | sed 's/^/  /'
  fi
}

echo "MESHTERM web istemcisi: tünel açılıyor"
command -v ssh >/dev/null 2>&1 || dur "ssh programı bulunamadı. Mac'te ssh hazır gelir; Linux'ta kurun: sudo apt install openssh-client (Fedora: sudo dnf install openssh-clients)."
command -v ssh-keygen >/dev/null 2>&1 || dur "ssh-keygen bulunamadı; OpenSSH istemcisini kurun."
chrome_var || dur "$CHROME_YOK"
[ -r "$AYAR" ] || dur "Ayar dosyası yok: $AYAR. Bu klasörü yöneticinizden eksiksiz alın."
[ -r "$KH" ] || dur "Sunucu kimlik dosyası yok: $KH. Bu klasörü yöneticinizden eksiksiz alın."

SUNUCU=""; SSH_PORT=22; KULLANICI=""
while IFS='=' read -r k v || [ -n "$k" ]; do   # parsed, never sourced
  v=${v%$'\r'}
  case "$k" in SUNUCU) SUNUCU=$v ;; SSH_PORT) SSH_PORT=$v ;; KULLANICI) KULLANICI=$v ;; esac
done < "$AYAR"
[[ "$SUNUCU" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || dur "ayar.txt: SUNUCU geçersiz ya da boş."
[[ "$SSH_PORT" =~ ^[0-9]{1,5}$ ]] || dur "ayar.txt: SSH_PORT geçersiz."
[[ "$KULLANICI" =~ ^[a-z_][a-z0-9_.-]*$ ]] || dur "ayar.txt: KULLANICI geçersiz ya da boş."

PI=$(ssh-keygen -lf "$KH" 2>/dev/null | awk 'NR==1{print $2" "$NF}')
[ -n "$PI" ] || dur "Sunucu kimlik dosyası okunamadı: $KH"
echo "Sunucu: $KULLANICI@$SUNUCU  ·  sunucu parmak izi: $PI"
echo "Bu parmak izi yöneticinizin verdiği kartla aynı olmalı."

if [ ! -f "$ANAHTAR" ]; then
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N "" -C "meshterm-web $(hostname -s 2>/dev/null || hostname) $(date +%Y-%m-%d)" -f "$ANAHTAR" \
    || dur "Bu PC için anahtar oluşturulamadı: $ANAHTAR"
  cp "${ANAHTAR}.pub" "$DIR/bu-pc-anahtari.pub" 2>/dev/null
  echo
  echo "Bu PC için yeni bir anahtar oluşturuldu. Aşağıdaki satırı (ya da bu klasördeki bu-pc-anahtari.pub dosyasını)"
  echo "yöneticinize gönderin. Yönetici ekledikten sonra bu dosyayı yeniden çalıştırın."
  echo; cat "${ANAHTAR}.pub"; echo
  echo "Anahtar parmak izi: $(ssh-keygen -lf "${ANAHTAR}.pub" | awk '{print $2}')"
  bekle_kapat; exit 0
fi
chmod 600 "$ANAHTAR" 2>/dev/null

if port_acik "$YEREL_PORT"; then   # never open the browser on a port that someone else holds
  ESKI=$(port_sahibi "$YEREL_PORT")
  if [ -n "$ESKI" ] && kendi_tunelimiz "$ESKI"; then
    echo "Tünel zaten açık (başka bir MESHTERM penceresinde). Tarayıcı açılıyor."; tarayici_ac; bekle_kapat; exit 0
  fi
  dur "Bu PC'de $YEREL_PORT portu başka bir program tarafından kullanılıyor. Güvenlik için tarayıcı açılmadı. O programı ya da önceki MESHTERM penceresini kapatıp yeniden deneyin."
fi

ssh -F /dev/null -N -T \
  -o BatchMode=yes -o ExitOnForwardFailure=yes -o IdentitiesOnly=yes -o IdentityFile="$ANAHTAR" \
  -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KH" -o GlobalKnownHostsFile="$KH" -o HostKeyAlias=meshterm-kopru \
  -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
  -p "$SSH_PORT" -L "127.0.0.1:$YEREL_PORT:127.0.0.1:$HEDEF_PORT" "$KULLANICI@$SUNUCU" 2>"$LOG" &
SSH_PID=$!

for _ in $(seq 1 30); do   # up to 15 s
  kill -0 "$SSH_PID" 2>/dev/null || { wait "$SSH_PID" 2>/dev/null; SSH_PID=""; dur "$(ssh_hatasi)"; }
  port_acik "$YEREL_PORT" && break
  sleep 0.5
done
port_acik "$YEREL_PORT" || dur "Tünel 15 saniyede açılmadı. $(ssh_hatasi)"
SAHIP=$(port_sahibi "$YEREL_PORT")   # the port must be held by the ssh we just started
if [ -n "$SAHIP" ] && [ "$SAHIP" != "$SSH_PID" ]; then
  dur "Port $YEREL_PORT bu tünelden başka bir süreçte (pid $SAHIP). Güvenlik için tarayıcı açılmadı."
fi
[ -n "$SAHIP" ] || echo "Not: portun sahibi doğrulanamadı (lsof/ss yok); ssh portu kendisi açamasaydı duracaktı (ExitOnForwardFailure)."

KOD=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$ADRES" 2>/dev/null)
if grep -q "administratively prohibited" "$LOG"; then
  dur "Sunucu bu anahtara $HEDEF_PORT yönlendirmesini izin vermiyor. Yöneticiniz anahtarı yeniden eklemeli."
elif grep -qE "connect failed|Connection refused" "$LOG" || [ "$KOD" = 000 ]; then
  dur "Tünel açıldı ama sunucuda MESHTERM web sunucusu çalışmıyor. Yöneticinize haber verin."
fi

echo "Tünel açık. Tarayıcı açılıyor: $ADRES"
echo "Bu pencere açık kaldıkça bağlantı sürer; kapatınca bağlantı kapanır."
tarayici_ac
wait "$SSH_PID"; SSH_PID=""
echo; echo "Bağlantı kapandı. $(ssh_hatasi)"
bekle_kapat
