# MESHTERM web istemcisi: bu Windows bilgisayar için tek adımlı kurulum (kur-windows.cmd çalıştırır).
#   kur-windows.cmd <sunucu-adresi> [kullanici] [port] [sunucu-kimligi-dosyasi]
#   sunucu-kimligi-dosyasi: yöneticinin verdiği known_hosts satırı (web-anahtar.sh paket); verilirse ağdan okunmaz.
# Chrome ve ssh'a bakar, sunucunun parmak izini onaylatır, anahtarı BURADA üretir (gizli anahtar bu bilgisayardan çıkmaz),
# açık anahtar satırını gösterir, başlatıcıyı %LOCALAPPDATA%\MeshtermWeb altına ve masaüstüne kısayol olarak koyar,
# tüneli dener. Tek başına erişim vermez: sunucu sahibi açık anahtarı eklemeden bağlantı kurulmaz.
param([string]$Sunucu = '', [string]$Kullanici = 'meshweb', [string]$Port = '22', [string]$SunucuKimligi = '')
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Hedef = Join-Path $env:LOCALAPPDATA 'MeshtermWeb'
$SshDir = Join-Path $env:USERPROFILE '.ssh'
$Anahtar = Join-Path $SshDir 'meshterm_web_ed25519'
function Dur($m) { Write-Host ''; Write-Host "HATA: $m" -ForegroundColor Red; Read-Host "Kapatmak için Enter'a basın" | Out-Null; exit 1 }

if ($Sunucu -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$') { Dur 'kullanım: kur-windows.cmd <sunucu-adresi>   (adres yöneticinizden alınır)' }
if ($Port -notmatch '^\d{1,5}$') { Dur "port geçersiz: $Port" }
if ($Kullanici -notmatch '^[a-z_][a-z0-9_.-]*$') { Dur "kullanıcı adı geçersiz: $Kullanici" }

Write-Host '== 1/6 Google Chrome ve ssh'
$chrome = $null
foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
  try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { $chrome = $p; break } } catch {}
}
if (-not $chrome) { foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) { if ($p -and (Test-Path $p)) { $chrome = $p; break } } }
if (-not $chrome) { Dur 'Google Chrome yok. https://www.google.com/chrome/ adresinden kurun, sonra yeniden çalıştırın.' }
$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh) { Dur "ssh bulunamadı. Ayarlar > Sistem > İsteğe bağlı özellikler > 'OpenSSH İstemcisi'ni ekleyin." }
$bin = Split-Path $ssh; $keygen = Join-Path $bin 'ssh-keygen.exe'; $keyscan = Join-Path $bin 'ssh-keyscan.exe'
if (-not (Test-Path $keygen) -or -not (Test-Path $keyscan)) { Dur 'OpenSSH İstemcisi eksik kurulmuş (ssh-keygen / ssh-keyscan yok).' }
Write-Host '  tamam'

Write-Host '== 2/6 sunucunun kimliği'
$satir = $null
if ($SunucuKimligi) {   # the owner's line: 'meshterm-kopru ssh-ed25519 AAAA...' or 'ssh-ed25519 AAAA...'
  if (-not (Test-Path $SunucuKimligi)) { Dur "sunucu kimliği dosyası yok: $SunucuKimligi" }
  foreach ($l in Get-Content $SunucuKimligi) { $f = $l.Trim() -split '\s+'; $i = [Array]::IndexOf($f, 'ssh-ed25519'); if ($i -ge 0 -and $f.Count -gt $i + 1) { $satir = "x ssh-ed25519 " + $f[$i + 1]; break } }
  if (-not $satir) { Dur 'sunucu kimliği dosyasında ssh-ed25519 satırı yok.' }
  Write-Host '  sunucu kimliği yöneticinin dosyasından alındı'
} else {
  $ks = Join-Path $env:TEMP 'meshterm-keyscan.txt'
  $kp = Start-Process -FilePath $keyscan -ArgumentList "-T 8 -t ed25519 -p $Port $Sunucu" -NoNewWindow -PassThru -RedirectStandardOutput $ks -RedirectStandardError (Join-Path $env:TEMP 'meshterm-keyscan.err')
  if (-not $kp.WaitForExit(15000)) { try { $kp.Kill() } catch {}; Dur "sunucu 15 saniyede yanıt vermedi (${Sunucu}:$Port). Yöneticinizden sunucu kimliği dosyasını isteyin ve şöyle çalıştırın: kur-windows.cmd $Sunucu $Kullanici $Port <dosya>" }
  $satir = (Get-Content $ks -ErrorAction SilentlyContinue | Where-Object { ($_ -split ' ')[1] -eq 'ssh-ed25519' } | Select-Object -First 1)
}
if (-not $satir) { Dur "sunucuya ulaşılamadı (${Sunucu}:$Port). Adresi, ağ ve Tailscale bağlantınızı kontrol edin; ya da yöneticinizden sunucu kimliği dosyasını isteyin." }
$parca = $satir -split ' '
$tmp = Join-Path $env:TEMP 'meshterm-kh.txt'
Set-Content -Path $tmp -Value ("meshterm-kopru {0} {1}" -f $parca[1], $parca[2]) -Encoding ascii
$pi = ((& $keygen -lf $tmp) -split ' ')[1]
Write-Host ''
Write-Host "  Sunucunun parmak izi:  $pi"
Write-Host "  Mini'deki yöneticiden bu değeri isteyin (mini'de: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub)."
$cev = Read-Host '  İki değer harfi harfine aynı mı? (evet/hayır)'
if ($cev -ne 'evet') { Dur 'parmak izi onaylanmadı; kurulum durdu. Hiçbir şey yazılmadı.' }

Write-Host '== 3/6 bu bilgisayarın anahtarı'
if (Test-Path $Anahtar) { Write-Host "  var: $Anahtar (yeniden kullanılıyor)" }
else {
  New-Item -ItemType Directory -Force -Path $SshDir | Out-Null
  & $keygen -q -t ed25519 -N '""' -C "meshterm-web $env:COMPUTERNAME $(Get-Date -Format yyyy-MM-dd)" -f $Anahtar
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$Anahtar.pub")) { Dur 'anahtar üretilemedi' }
  Write-Host "  üretildi: $Anahtar (gizli anahtar bu bilgisayarda kalır)"
}

Write-Host '== 4/6 başlatıcı ve kısayol'
New-Item -ItemType Directory -Force -Path $Hedef | Out-Null
Copy-Item $tmp (Join-Path $Hedef 'known_hosts') -Force
Set-Content -Path (Join-Path $Hedef 'ayar.txt') -Value @("SUNUCU=$Sunucu", "SSH_PORT=$Port", "KULLANICI=$Kullanici") -Encoding ascii
Copy-Item (Join-Path $Dir 'baslaticilar\baslat-windows.cmd') $Hedef -Force
Copy-Item (Join-Path $Dir 'baslaticilar\baslat-windows.ps1') $Hedef -Force
Copy-Item (Join-Path $Dir 'baslaticilar\meshterm-web.ps1') $Hedef -Force
$masaustu = [Environment]::GetFolderPath('Desktop')
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut((Join-Path $masaustu 'MESHTERM Web.lnk'))
$lnk.TargetPath = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
$lnk.Arguments = ('-NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $Hedef 'meshterm-web.ps1'))
$lnk.WorkingDirectory = $Hedef; $lnk.WindowStyle = 7; $lnk.IconLocation = "$chrome,0"; $lnk.Description = 'MESHTERM Web'; $lnk.Save()
Write-Host "  $Hedef ve masaüstünde tek simge: 'MESHTERM Web' (penceresiz; bağlantı koparsa kendiliğinden yeniden bağlanır)"

Write-Host '== 5/6 yöneticiye verilecek AÇIK anahtar satırı (parola değildir, paylaşması güvenlidir)'
Copy-Item "$Anahtar.pub" (Join-Path $Hedef 'bu-pc-anahtari.pub') -Force
Write-Host ''; Get-Content "$Anahtar.pub"; Write-Host ''
Write-Host ("  Anahtar parmak izi: {0}" -f ((& $keygen -lf "$Anahtar.pub") -split ' ')[1])
Write-Host '  Yönetici mini''de şunu çalıştırır: sudo bash web-anahtar.sh ekle <pc-adı> <bu satırın dosyası>'

Write-Host '== 6/6 tünel denemesi'
$log = Join-Path $env:TEMP 'meshterm-kur-deneme.log'
$argList = ('-F NUL -o BatchMode=yes -o IdentitiesOnly=yes -i "{0}" -o StrictHostKeyChecking=yes -o "UserKnownHostsFile={1}" -o HostKeyAlias=meshterm-kopru -o ConnectTimeout=10 -o LogLevel=VERBOSE -p {2} -N {3}@{4}' -f $Anahtar, (Join-Path $Hedef 'known_hosts'), $Port, $Kullanici, $Sunucu)
$p = Start-Process -FilePath $ssh -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardError $log
Start-Sleep -Seconds 6
$girdi = (-not $p.HasExited) -and (Select-String -Path $log -Pattern 'Authenticated to' -Quiet)   # ssh itself logged a successful key login
if (-not $p.HasExited) { try { $p.Kill() } catch {} }
if ($girdi) {
  Write-Host '  Anahtar kabul edildi. MESHTERM Web arka planda başlıyor; Chrome kendiliğinden açılır. Bu pencereyi kapatabilirsiniz.'
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden -ArgumentList ('-NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $Hedef 'meshterm-web.ps1'))
  Start-Sleep -Seconds 2; exit 0
}
if (Select-String -Path $log -Pattern 'Permission denied' -Quiet) {
  Write-Host "  Anahtar henüz onaylanmadı. Yönetici ekleyince masaüstündeki 'MESHTERM Web' simgesine çift tıklayın."
  Read-Host "Kapatmak için Enter'a basın" | Out-Null; exit 0
}
if (Select-String -Path $log -Pattern 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED' -Quiet) { Dur 'sunucunun kimliği onayladığınız parmak iziyle aynı değil. Bağlanılmadı; yöneticinize haber verin.' }
$son = (Get-Content $log -Tail 1)
Dur "tünel denenemedi: $son. Kurulum yazıldı; bağlantı düzelince masaüstündeki kısayolu deneyin."
