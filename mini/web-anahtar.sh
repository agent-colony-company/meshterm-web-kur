#!/bin/bash
# MESHTERM web client: PC keys on the BRIDGE HOST.
# Keys live in a ROOT-OWNED file read by sshd only for the tunnel user (Match User meshweb, 200-meshweb.conf):
#   /etc/meshterm/web-authorized-keys  root:wheel 0644. Changing it needs sudo (adding a PC is a trust decision).
#   sudo web-anahtar.sh ekle <pc-adı> <pub-dosyası>   adds ONE key: tunnel to 127.0.0.1:8790 only, no shell
#   sudo web-anahtar.sh kaldir <pc-adı>               takes that key out
#   web-anahtar.sh liste                              lists the PC keys with fingerprints (no sudo)
#   web-anahtar.sh paket <sunucu-adresi> <klasör>     writes ayar.txt + known_hosts for the PC folder (no sudo)
# Every change first copies the file to <file>.yedek-<UTC ts> beside it, then reads the file back.
set -u
umask 022
AK=${MESHTERM_WEB_AUTHORIZED_KEYS:-/etc/meshterm/web-authorized-keys}   # override for tests only
HOSTKEY=${MESHTERM_WEB_HOSTKEY_PUB:-/etc/ssh/ssh_host_ed25519_key.pub}
KULLANICI=${MESHTERM_WEB_USER:-meshweb}
SECENEK='restrict,port-forwarding,permitopen="127.0.0.1:8790",command="/usr/bin/false"'
ETIKET=meshterm-web
dur() { echo "HATA: $*" >&2; exit 1; }
adi_gecerli() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]{1,30}$ ]] || dur "pc-adı küçük harf, rakam ve tire olmalı (2-31 karakter): $1"; }
yazilabilir() { if [ -e "$AK" ]; then [ -w "$AK" ]; else [ -w "$(dirname "$AK")" ]; fi || dur "yazma izni yok: $AK (sudo ile çalıştırın)"; }
yedek() { [ -e "$AK" ] || return 0; local y; y="$AK.yedek-$(date -u +%Y%m%dT%H%M%SZ)"; cp -p "$AK" "$y" && echo "yedek: $y"; }
sahiplik() { if [ "$(id -u)" = 0 ]; then chown root:wheel "$1" && chmod 644 "$1"; else chmod 644 "$1"; fi; }

case "${1:-}" in
paket)
  [ "$#" -eq 3 ] || dur "kullanım: $0 paket <sunucu-adresi> <klasör>"
  [[ "$2" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || dur "sunucu adresi geçersiz: $2"
  [ -r "$HOSTKEY" ] || dur "sunucu anahtarı okunamadı: $HOSTKEY"
  mkdir -p "$3" || dur "klasör açılamadı: $3"
  read -r typ blob _ < "$HOSTKEY"
  [ "$typ" = ssh-ed25519 ] || dur "beklenen ssh-ed25519, bulunan: $typ"
  printf 'meshterm-kopru %s %s\n' "$typ" "$blob" > "$3/known_hosts"
  printf 'SUNUCU=%s\nSSH_PORT=22\nKULLANICI=%s\n' "$2" "$KULLANICI" > "$3/ayar.txt"
  chmod 644 "$3/known_hosts" "$3/ayar.txt"
  echo "paket yazıldı: $3 (ayar.txt, known_hosts; kullanıcı $KULLANICI)"
  echo "kart için sunucu parmak izi: $(ssh-keygen -lf "$3/known_hosts" | awk '{print $2}')"
  ;;
ekle)
  [ "$#" -eq 3 ] || dur "kullanım: sudo $0 ekle <pc-adı> <pub-dosyası>"
  adi_gecerli "$2"; yazilabilir
  [ -r "$3" ] || dur "pub dosyası okunamadı: $3"
  [ "$(grep -c . "$3")" = 1 ] || dur "pub dosyası tek satır olmalı"
  read -r typ blob _ < "$3"
  [ "$typ" = ssh-ed25519 ] || dur "yalnız ssh-ed25519 kabul edilir, bulunan: $typ"
  [[ "$blob" =~ ^[A-Za-z0-9+/]+=*$ ]] || dur "anahtar gövdesi geçersiz"
  FP=$(printf '%s %s\n' "$typ" "$blob" | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')
  [ -n "$FP" ] || dur "ssh-keygen anahtarı okuyamadı"
  if [ -e "$AK" ]; then
    grep -qF "$blob" "$AK" && dur "bu anahtar zaten kayıtlı ($FP)"
    grep -qE " $ETIKET:$2\$" "$AK" && dur "bu pc-adı zaten kayıtlı: $2 (önce kaldir)"
  fi
  yedek || dur "yedek alınamadı; değişiklik yapılmadı"
  printf '%s %s %s %s:%s\n' "$SECENEK" "$typ" "$blob" "$ETIKET" "$2" >> "$AK" || dur "yazılamadı: $AK"
  sahiplik "$AK"
  [ "$(grep -cF "$blob" "$AK")" = 1 ] && grep -F "$blob" "$AK" | grep -qF "$SECENEK" || dur "geri okuma tutmadı; yedeği geri koyun"
  echo "eklendi: $2  $FP  (yalnız 127.0.0.1:8790 tüneli, kabuk yok)"
  ;;
kaldir)
  [ "$#" -eq 2 ] || dur "kullanım: sudo $0 kaldir <pc-adı>"
  adi_gecerli "$2"; yazilabilir
  [ -e "$AK" ] && grep -qE " $ETIKET:$2\$" "$AK" || dur "kayıtlı değil: $2"
  yedek || dur "yedek alınamadı; değişiklik yapılmadı"
  YENI=$(mktemp "$AK.yeni.XXXXXX") || dur "geçici dosya açılamadı"
  grep -vE " $ETIKET:$2\$" "$AK" > "$YENI"
  sahiplik "$YENI" && mv -f "$YENI" "$AK" || dur "değiştirilemedi; yedek duruyor"
  grep -qE " $ETIKET:$2\$" "$AK" && dur "geri okuma: hâlâ kayıtlı"
  echo "kaldırıldı: $2 (yeni bağlantı reddedilir; açık bir tünel için: sudo pkill -u $KULLANICI sshd-session)"
  ;;
liste)
  [ -e "$AK" ] || { echo "kayıt yok"; exit 0; }
  grep -E " $ETIKET:[a-z0-9-]+\$" "$AK" | while read -r _opt typ blob ad; do
    printf '%-32s %s\n' "${ad#$ETIKET:}" "$(printf '%s %s\n' "$typ" "$blob" | ssh-keygen -lf - | awk '{print $2}')"
  done
  ;;
*) dur "kullanım: $0 paket|ekle|kaldir|liste ..." ;;
esac
