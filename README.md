# MESHTERM web istemcisi: bilgisayara kurulum

Bu depo, MESHTERM kolonisini bir bilgisayardan **Google Chrome** ile kullanmak için gereken bilgisayar tarafını içerir:
kurulum betikleri, başlatıcılar ve bir Claude Code becerisi. Köprü, sunucu ya da arayüz kodu burada yoktur.

**Bu depo tek başına hiçbir erişim vermez.** İki onay gerekir:
1. Sunucu sahibi, bu bilgisayarın SSH anahtarını sunucuya ekler. Bu olmadan bağlantı kurulmaz.
2. Bir yönetici, yönetici telefonundan bu bilgisayara seçilen ajanları açar.

Chrome'da kayıt olmak tek başına hiçbir ajanı açmaz.

## Nasıl çalışır
- Bilgisayar, sunucuya yalnızca tek bir yere giden kısıtlı bir SSH tüneli açar: `127.0.0.1:8790`.
- Chrome `http://127.0.0.1:8790/` adresinde açılır.
- Anahtar bu bilgisayarda üretilir; gizli anahtar bilgisayardan hiç çıkmaz. Parola sorulmaz ve saklanmaz.
- Sunucunun kimliği (parmak izi) ilk kurulumda sizin onayınızla sabitlenir; sonradan değişirse bağlantı kurulmaz.

## Kurulum
Gerekenler: Google Chrome, OpenSSH istemcisi (Mac'te hazır; Windows 10/11'de "İsteğe bağlı özellikler > OpenSSH
İstemcisi"), yöneticinizden alacağınız **sunucu adresi**.

1. Bu depoyu indirin (Code > Download ZIP) ve bir klasöre açın.
2. Kurulumu başlatın:
   - Windows: klasörde komut satırı açıp `kur-windows.cmd <sunucu-adresi>`
   - Mac / Linux: Terminal'de `bash kur-mac.sh <sunucu-adresi>`
   - Claude Code ile: bu klasörde Claude Code'u açıp "Meshterm web'i kur" deyin; adresi sorar ve adımları yürütür.
3. Ekranda sunucunun parmak izi çıkar. Yöneticinizden mini'deki değeri isteyin; harfi harfine aynıysa `evet` yazın.
   Sunucuya ağdan ulaşılamıyorsa yöneticiniz size bir **sunucu kimliği dosyası** verebilir (`web-anahtar.sh paket` ile
   üretilen `known_hosts`): Windows'ta `kur-windows.cmd <adres> meshweb 22 <dosya>`, Mac'te `bash kur-mac.sh <adres> --kimlik <dosya>`.
4. Ekranda bir **açık anahtar** satırı çıkar (`bu-pc-anahtari.pub` dosyasına da yazılır). Bunu yöneticinize gönderin.
   Bu bir parola değildir; paylaşması güvenlidir.
5. Yönetici anahtarı ekledikten sonra masaüstündeki **MESHTERM Web** simgesine çift tıklayın. Chrome açılır.
   Windows'ta bağlantı arka planda, pencere olmadan çalışır ve koparsa kendiliğinden yeniden bağlanır; simgeye yeniden
   tıklamak yalnız Chrome'u açar. Kapatmak için oturumu kapatın ya da
   `powershell -ExecutionPolicy Bypass -File %LOCALAPPDATA%\MeshtermWeb\meshterm-web.ps1 -Kapat` çalıştırın.
6. Chrome'da cihazı adınızla kaydedin. Kayıt tek başına hiçbir ajanı açmaz; yönetici, yönetici telefonundan size
   seçilen ajanları açınca yazışabilirsiniz.

Mac ve Linux'ta başlatıcının penceresi açık kaldıkça bağlantı sürer; pencereyi kapatınca bağlantı kapanır.

## Yönetici için (sunucuda, sudo ile)
- `mini/200-meshweb.conf`: `meshweb` tünel kullanıcısının SSH kısıtları (yalnız 127.0.0.1:8790'a yerel yönlendirme;
  kabuk, terminal, ters yönlendirme yok). `/etc/ssh/sshd_config.d/` altına konur, ardından `sudo sshd -t`.
- `mini/web-anahtar.sh`: `ekle <pc-adı> <pub-dosyası>`, `kaldir <pc-adı>`, `liste`, `paket <adres> <klasör>`.
- Sunucunun parmak izi: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`.

## Hata iletileri
- **Anahtar reddedildi:** anahtarınız henüz eklenmemiş ya da kaldırılmış.
- **Sunucunun kimliği aynı değil:** bağlanmayın, yöneticinize haber verin.
- **Port kullanılıyor:** başka bir MESHTERM penceresi ya da başka bir program açık.
- **Google Chrome bulunamadı:** Chrome'u kurun; bu sürüm yalnız Chrome ile çalışır.

## Birden çok kişinin kullandığı bilgisayarlar
Aynı işletim sistemi hesabını ve aynı Chrome profilini kullanan herkes aynı cihaz sayılır. Her kişi kendi hesabını ve
kendi Chrome profilini kullanmalıdır.
