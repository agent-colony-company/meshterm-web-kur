#!/bin/bash
# MESHTERM web istemcisi: bu Mac (ya da Linux) için tek adımlı kurulum.
#   bash kur-mac.sh <sunucu-adresi> [--kullanici meshweb] [--port 22] [--kimlik <yöneticinin known_hosts dosyası>]
# 1) Google Chrome ve ssh var mı bakar. 2) Sunucunun parmak izini gösterir; mini'deki değerle aynıysa onaylarsınız.
# 3) Bu bilgisayarın anahtarını BURADA üretir (gizli anahtar bu bilgisayardan çıkmaz). 4) Açık anahtar satırını yöneticiye vermek
# için gösterir. 5) Başlatıcıyı ~/MeshtermWeb altına ve masaüstüne kısayol olarak koyar. 6) Tüneli dener, Chrome'u açar.
# Bu betik tek başına erişim vermez: sunucu sahibi açık anahtarı eklemeden bağlantı kurulmaz.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
HEDEF="$HOME/MeshtermWeb"
ANAHTAR="$HOME/.ssh/meshterm_web_ed25519"
KULLANICI=meshweb; PORT=22; SUNUCU=""; KIMLIK=""
dur() { echo; echo "HATA: $*"; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --kullanici) KULLANICI=${2:-}; shift 2 ;;
    --port) PORT=${2:-}; shift 2 ;;
    --kimlik) KIMLIK=${2:-}; shift 2 ;;
    -*) dur "bilinmeyen seçenek: $1" ;;
    *) SUNUCU=$1; shift ;;
  esac
done
[[ "$SUNUCU" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || dur "kullanım: bash kur-mac.sh <sunucu-adresi>   (adres yöneticinizden alınır)"
[[ "$PORT" =~ ^[0-9]{1,5}$ ]] || dur "port geçersiz: $PORT"
[[ "$KULLANICI" =~ ^[a-z_][a-z0-9_.-]*$ ]] || dur "kullanıcı adı geçersiz: $KULLANICI"

echo "== 1/6 Google Chrome ve ssh"
if [ "$(uname -s)" = Darwin ]; then
  open -Ra "Google Chrome" >/dev/null 2>&1 || dur "Google Chrome yok. https://www.google.com/chrome/ adresinden kurun, sonra yeniden çalıştırın."
else
  command -v google-chrome >/dev/null || command -v google-chrome-stable >/dev/null || command -v chromium >/dev/null \
    || command -v chromium-browser >/dev/null || dur "Google Chrome yok. https://www.google.com/chrome/ adresinden kurun (ya da chromium paketi)."
fi
command -v ssh >/dev/null && command -v ssh-keygen >/dev/null && command -v ssh-keyscan >/dev/null \
  || dur "ssh bulunamadı. Mac'te hazır gelir; Linux'ta: sudo apt install openssh-client"
echo "  tamam"

echo "== 2/6 sunucunun kimliği"
if [ -n "$KIMLIK" ]; then   # the owner's line, no network read
  [ -r "$KIMLIK" ] || dur "sunucu kimliği dosyası okunamadı: $KIMLIK"
  SATIR=$(awk '{for(i=1;i<NF;i++) if($i=="ssh-ed25519"){print $i" "$(i+1); exit}}' "$KIMLIK")
  [ -n "$SATIR" ] || dur "sunucu kimliği dosyasında ssh-ed25519 satırı yok"
  echo "  sunucu kimliği yöneticinin dosyasından alındı"
else
  SATIR=$(ssh-keyscan -T 10 -t ed25519 -p "$PORT" "$SUNUCU" 2>/dev/null | awk '$2=="ssh-ed25519"{print $2" "$3; exit}')
fi
[ -n "$SATIR" ] || dur "sunucuya ulaşılamadı ($SUNUCU:$PORT). Adresi, ağ ve Tailscale bağlantınızı kontrol edin; ya da yöneticinizden sunucu kimliği dosyasını isteyip --kimlik ile verin."
TMPKH=$(mktemp "${TMPDIR:-/tmp}/meshterm-kh.XXXXXX"); echo "meshterm-kopru $SATIR" > "$TMPKH"
PI=$(ssh-keygen -lf "$TMPKH" | awk '{print $2}')
echo
echo "  Sunucunun parmak izi:  $PI"
echo "  Mini'deki yöneticiden bu değeri isteyin (mini'de: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub)."
read -r -p "  İki değer harfi harfine aynı mı? (evet/hayır): " CEV
[ "$CEV" = evet ] || dur "parmak izi onaylanmadı; kurulum durdu. Hiçbir şey yazılmadı."

echo "== 3/6 bu bilgisayarın anahtarı"
if [ -f "$ANAHTAR" ]; then echo "  var: $ANAHTAR (yeniden kullanılıyor)"
else
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N "" -C "meshterm-web $(hostname -s 2>/dev/null || hostname) $(date +%Y-%m-%d)" -f "$ANAHTAR" || dur "anahtar üretilemedi"
  echo "  üretildi: $ANAHTAR (gizli anahtar bu bilgisayarda kalır)"
fi
chmod 600 "$ANAHTAR"

echo "== 4/6 başlatıcı ve kısayol"
mkdir -p "$HEDEF"
cp "$TMPKH" "$HEDEF/known_hosts"; chmod 644 "$HEDEF/known_hosts"
printf 'SUNUCU=%s\nSSH_PORT=%s\nKULLANICI=%s\n' "$SUNUCU" "$PORT" "$KULLANICI" > "$HEDEF/ayar.txt"
if [ "$(uname -s)" = Darwin ]; then
  cp "$DIR/baslaticilar/baslat-mac.command" "$HEDEF/"; chmod 755 "$HEDEF/baslat-mac.command"
  KISA="$HOME/Desktop/MESHTERM Web.command"
  printf '#!/bin/bash\nexec bash "%s/baslat-mac.command"\n' "$HEDEF" > "$KISA" && chmod 755 "$KISA"
  BAS="$HEDEF/baslat-mac.command"
else
  cp "$DIR/baslaticilar/baslat-linux.sh" "$HEDEF/"; chmod 755 "$HEDEF/baslat-linux.sh"
  KISA="$HOME/Desktop/meshterm-web.desktop"; mkdir -p "$HOME/Desktop"
  printf '[Desktop Entry]\nType=Application\nName=MESHTERM Web\nExec=bash "%s/baslat-linux.sh"\nTerminal=true\n' "$HEDEF" > "$KISA" && chmod 755 "$KISA"
  BAS="$HEDEF/baslat-linux.sh"
fi
echo "  $HEDEF ve masaüstünde kısayol: $KISA"

echo "== 5/6 yöneticiye verilecek AÇIK anahtar satırı (parola değildir, paylaşması güvenlidir)"
cp "${ANAHTAR}.pub" "$HEDEF/bu-pc-anahtari.pub"
echo; cat "${ANAHTAR}.pub"; echo
echo "  Anahtar parmak izi: $(ssh-keygen -lf "${ANAHTAR}.pub" | awk '{print $2}')"
echo "  Yönetici mini'de şunu çalıştırır: sudo bash web-anahtar.sh ekle <pc-adı> <bu satırın dosyası>"

echo "== 6/6 tünel denemesi"
LOGD=$(mktemp "${TMPDIR:-/tmp}/meshterm-kur.XXXXXX")
ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -i "$ANAHTAR" -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$HEDEF/known_hosts" -o HostKeyAlias=meshterm-kopru -o ConnectTimeout=10 -o LogLevel=VERBOSE -p "$PORT" \
  -N "$KULLANICI@$SUNUCU" 2>"$LOGD" & P=$!
sleep 6
if kill -0 "$P" 2>/dev/null && grep -q "Authenticated to" "$LOGD"; then   # ssh itself logged a successful key login
  kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
  echo "  Anahtar kabul edildi. Başlatıcı açılıyor (Chrome kendiliğinden açılır; pencere açık kaldıkça bağlantı sürer)."
  exec bash "$BAS"
fi
kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
if grep -q "Permission denied" "$LOGD"; then
  echo "  Anahtar henüz onaylanmadı. Yönetici ekleyince masaüstündeki 'MESHTERM Web' kısayoluna çift tıklayın."
  exit 0
elif grep -qE "Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED" "$LOGD"; then
  dur "sunucunun kimliği onayladığınız parmak iziyle aynı değil. Bağlanılmadı; yöneticinize haber verin."
else
  dur "tünel denenemedi: $(tail -n 1 "$LOGD"). Kurulum yazıldı; bağlantı düzelince masaüstündeki kısayolu deneyin."
fi
