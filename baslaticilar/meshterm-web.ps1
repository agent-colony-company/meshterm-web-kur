# MESHTERM web istemcisi, Windows: penceresiz tünel + Chrome (masaüstündeki "MESHTERM Web" simgesi bunu çalıştırır).
# - Tünel arka planda, pencere olmadan çalışır; bağlantı koparsa kendiliğinden yeniden bağlanır.
# - Simgeye yeniden tıklamak yeni tünel açmaz, yalnız Chrome'u açar.
# - Kapatmak için: powershell -ExecutionPolicy Bypass -File meshterm-web.ps1 -Kapat  (ya da oturumu kapatın).
# - Hatalar küçük bir ileti kutusunda Türkçe gösterilir. Parola sorulmaz ve saklanmaz.
param([switch]$Kapat)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$Dir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$HedefPort = 8790
$YerelPort = 8790
$Adres     = "http://127.0.0.1:$YerelPort/"
$Anahtar   = Join-Path (Join-Path $env:USERPROFILE '.ssh') 'meshterm_web_ed25519'
$KH        = Join-Path $Dir 'known_hosts'
$Ayar      = Join-Path $Dir 'ayar.txt'
$Log       = Join-Path $Dir 'tunel.log'
$Bos       = Join-Path $Dir 'bos-ssh-ayari.conf'
$Ileri     = "127.0.0.1:${YerelPort}:127.0.0.1:$HedefPort"

function Mesaj($m, $tur = 'Information') { [System.Windows.Forms.MessageBox]::Show($m, 'MESHTERM Web', 'OK', $tur) | Out-Null }
function Hata($m) { Mesaj $m 'Error'; exit 1 }
function PortAcik {
  $c = New-Object System.Net.Sockets.TcpClient
  try { return $c.ConnectAsync('127.0.0.1', $YerelPort).Wait(400) -and $c.Connected } catch { return $false } finally { $c.Dispose() }
}
function KendiSshlarimiz {   # ssh processes of this user that carry our forward and our key
  try { Get-CimInstance Win32_Process -Filter "Name='ssh.exe'" -ErrorAction Stop | Where-Object { $_.CommandLine -like "*$Ileri*" -and $_.CommandLine -like "*IdentityFile=$Anahtar*" } } catch { @() }
}
function PortBizde {
  try { $sahip = (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $YerelPort -State Listen -ErrorAction Stop | Select-Object -First 1).OwningProcess } catch { return $false }
  return [bool](KendiSshlarimiz | Where-Object { $_.ProcessId -eq $sahip })
}
function ChromeBul {
  foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
    try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { return $p } } catch {}
  }
  foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) { if ($p -and (Test-Path $p)) { return $p } }
  return $null
}

if ($Kapat) {
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*meshterm-web.ps1*" -and $_.CommandLine -notlike "*-Kapat*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  KendiSshlarimiz | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Mesaj 'MESHTERM Web bağlantısı kapatıldı.'; exit 0
}

$Chrome = ChromeBul
if (-not $Chrome) { Hata "Google Chrome bulunamadı. Bu sürüm yalnız Google Chrome ile çalışır. Chrome'u https://www.google.com/chrome/ adresinden kurun." }

# second click: a tunnel loop is already running -> only open Chrome
$mtx = New-Object System.Threading.Mutex($false, 'Local\MeshtermWebTunel')
if (-not $mtx.WaitOne(0)) {
  for ($i = 0; $i -lt 30 -and -not (PortAcik); $i++) { Start-Sleep -Milliseconds 500 }
  if ((PortAcik) -and (PortBizde)) { Start-Process -FilePath $Chrome -ArgumentList $Adres; exit 0 }
  Hata 'MESHTERM Web arka planda bağlanmaya çalışıyor. Birkaç saniye sonra yeniden tıklayın.'
}

$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh) { Hata "ssh bulunamadı. Ayarlar > Sistem > İsteğe bağlı özellikler > 'OpenSSH İstemcisi'ni ekleyin." }
if (-not (Test-Path $Ayar) -or -not (Test-Path $KH)) { Hata 'Kurulum eksik (ayar.txt / known_hosts yok). Kurulumu yeniden çalıştırın.' }
if (-not (Test-Path $Anahtar)) { Hata "Bu bilgisayarın anahtarı yok: $Anahtar. Kurulumu yeniden çalıştırın." }
$Sunucu = ''; $SshPort = '22'; $Kullanici = ''
foreach ($line in Get-Content $Ayar) {
  if ($line -match '^(SUNUCU|SSH_PORT|KULLANICI)=(.*)$') { switch ($Matches[1]) { 'SUNUCU' { $Sunucu = $Matches[2].Trim() } 'SSH_PORT' { $SshPort = $Matches[2].Trim() } 'KULLANICI' { $Kullanici = $Matches[2].Trim() } } }
}
if ($Sunucu -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$' -or $SshPort -notmatch '^\d{1,5}$' -or $Kullanici -notmatch '^[a-z_][a-z0-9_.-]*$') { Hata 'ayar.txt geçersiz. Kurulumu yeniden çalıştırın.' }
Set-Content -Path $Bos -Value '' -Encoding ascii
$q = { param($s) '"' + $s + '"' }
$argList = @('-F', (& $q $Bos), '-N', '-T',
  '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'IdentitiesOnly=yes', '-o', (& $q "IdentityFile=$Anahtar"),
  '-o', 'StrictHostKeyChecking=yes', '-o', (& $q "UserKnownHostsFile=$KH"), '-o', (& $q "GlobalKnownHostsFile=$KH"), '-o', 'HostKeyAlias=meshterm-kopru',
  '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
  '-p', $SshPort, '-L', $Ileri, "$Kullanici@$Sunucu") -join ' '

$ilk = $true; $bekle = 5; $uyarildi = $false
while ($true) {
  if ((PortAcik) -and -not (PortBizde)) { Hata "Bu bilgisayarda $YerelPort portu başka bir program tarafından kullanılıyor. Güvenlik için Chrome açılmadı." }
  $p = Start-Process -FilePath $ssh -ArgumentList $argList -WindowStyle Hidden -PassThru -RedirectStandardError $Log
  $acildi = $false
  for ($i = 0; $i -lt 30; $i++) { if ($p.HasExited) { break }; if (PortAcik) { $acildi = $true; break }; Start-Sleep -Milliseconds 500 }
  if ($acildi -and (PortBizde)) {
    if ($ilk) { Start-Process -FilePath $Chrome -ArgumentList $Adres; $ilk = $false }
    $bekle = 5; $uyarildi = $false
    $p.WaitForExit()
  } elseif (-not $p.HasExited) { try { $p.Kill() } catch {} }
  $log = if (Test-Path $Log) { Get-Content $Log -Raw } else { '' }
  if ($log -match 'Permission denied') { Hata 'Anahtar reddedildi: bu bilgisayarın anahtarı sunucuya eklenmemiş ya da kaldırılmış. Yöneticinize haber verin.' }
  if ($log -match 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED') { Hata 'Sunucunun kimliği onaylanan parmak iziyle aynı değil. Güvenlik için bağlanılmadı; yöneticinize haber verin.' }
  if ($log -match 'administratively prohibited') { Hata 'Sunucu bu bilgisayara 8790 yönlendirmesini izin vermiyor. Yöneticinize haber verin.' }
  if ($ilk -and -not $uyarildi) { Mesaj "Sunucuya şu anda ulaşılamıyor ($Sunucu). MESHTERM Web arka planda yeniden deneyecek; bağlanınca Chrome açılır."; $uyarildi = $true }
  Start-Sleep -Seconds $bekle
  if ($bekle -lt 60) { $bekle = [Math]::Min(60, $bekle * 2) }
}
