# MESHTERM web client starter for Windows 10/11. Started by baslat-windows.cmd.
# Built-in OpenSSH client (C:\Windows\System32\OpenSSH). Opens ONE tunnel 127.0.0.1:8790 -> bridge host 127.0.0.1:8790,
# then the browser at http://127.0.0.1:8790/ (one fixed origin). No password is asked or stored.
# Next to this file: ayar.txt (SUNUCU, SSH_PORT, KULLANICI) and known_hosts (host key, alias meshterm-kopru).
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$Dir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$HedefPort = 8790
$YerelPort = 8790
$Adres     = "http://127.0.0.1:$YerelPort/"
$SshDir    = Join-Path $env:USERPROFILE '.ssh'
$Anahtar   = Join-Path $SshDir 'meshterm_web_ed25519'
$KH        = Join-Path $Dir 'known_hosts'
$Ayar      = Join-Path $Dir 'ayar.txt'
$Log       = Join-Path $env:TEMP ("meshterm-web-{0}.log" -f $PID)
$Bos       = Join-Path $env:TEMP 'meshterm-web-bos.conf'
$script:Ssh = $null

function Kapat { Write-Host ''; Read-Host "Pencereyi kapatmak için Enter'a basın" | Out-Null }
function Dur($m) { Write-Host ''; Write-Host "HATA: $m" -ForegroundColor Red; Kapat; exit 1 }
function PortAcik($p) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { return $c.ConnectAsync('127.0.0.1', $p).Wait(400) -and $c.Connected } catch { return $false } finally { $c.Dispose() }
}
function PortSahibi($p) {
  try { (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $p -State Listen -ErrorAction Stop | Select-Object -First 1).OwningProcess } catch { $null }
}
function KendiTunelimiz($procId) {
  try { $cl = (Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction Stop).CommandLine } catch { return $false }
  return ($cl -like '*ssh*' -and $cl -like "*127.0.0.1:${YerelPort}:127.0.0.1:${HedefPort}*" -and $cl -like "*IdentityFile=$Anahtar*")
}
function ChromeBul {   # M1 is Google Chrome only; no silent fall-back to another browser
  foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
    try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { return $p } } catch {}
  }
  foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) {
    if ($p -and (Test-Path $p)) { return $p }
  }
  return $null
}
function LogIcerir($re) { (Test-Path $Log) -and (Select-String -Path $Log -Pattern $re -Quiet) }
function SshHatasi {
  if (LogIcerir 'Permission denied') { return "Anahtar reddedildi: bu PC'nin anahtarı sunucuya eklenmemiş ya da kaldırılmış. Yöneticinize şu dosyayı gönderin: $Anahtar.pub" }
  if (LogIcerir 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED|host key .* is not known|No .* host key is known') { return 'Sunucunun kimliği beklenen parmak iziyle aynı değil. Güvenlik için bağlanılmadı. Yöneticinize haber verin; kendiniz onaylamayın.' }
  if (LogIcerir 'Could not resolve hostname') { return "Sunucu adı bulunamadı ($Sunucu). İnternet ve Tailscale bağlantınızı kontrol edin." }
  if (LogIcerir 'timed out|No route to host|Network is unreachable') { return "Sunucuya ulaşılamıyor (${Sunucu}:$SshPort). Tailscale açık mı, sunucu açık mı?" }
  if (LogIcerir 'port \d+: Connection refused') { return "Sunucu SSH bağlantısını kabul etmiyor (${Sunucu}:$SshPort). Sunucuda 'Uzaktan Giriş' kapalı olabilir." }
  if (LogIcerir 'Address already in use|cannot listen to port|Could not request local forwarding|bind') { return "Bu PC'de $YerelPort portu başka bir program tarafından kullanılıyor. O programı ya da önceki MESHTERM penceresini kapatıp yeniden deneyin." }
  if (LogIcerir 'UNPROTECTED PRIVATE KEY|bad permissions') { return "Anahtar dosyasının izinleri fazla açık: $Anahtar. Dosyayı yalnız sizin hesabınız okuyabilmeli." }
  $son = if (Test-Path $Log) { (Get-Content $Log -Tail 3) -join ' | ' } else { '' }
  return "SSH bağlantısı kurulamadı. Son satırlar: $son"
}

Write-Host 'MESHTERM web istemcisi: tünel açılıyor'
$SshExe = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $SshExe) { Dur "ssh bulunamadı. Ayarlar > Sistem > İsteğe bağlı özellikler > 'OpenSSH İstemcisi'ni ekleyin, sonra yeniden deneyin." }
$KeygenExe = Join-Path (Split-Path $SshExe) 'ssh-keygen.exe'
if (-not (Test-Path $KeygenExe)) { Dur 'ssh-keygen bulunamadı; OpenSSH İstemcisi eksik kurulmuş.' }
$Chrome = ChromeBul
if (-not $Chrome) { Dur "Google Chrome bulunamadı. Bu sürüm yalnız Google Chrome ile çalışır. Chrome'u https://www.google.com/chrome/ adresinden kurun, sonra bu dosyayı yeniden çalıştırın." }
if (-not (Test-Path $Ayar)) { Dur "Ayar dosyası yok: $Ayar. Bu klasörü yöneticinizden eksiksiz alın." }
if (-not (Test-Path $KH))   { Dur "Sunucu kimlik dosyası yok: $KH. Bu klasörü yöneticinizden eksiksiz alın." }

$Sunucu = ''; $SshPort = '22'; $Kullanici = ''
foreach ($line in Get-Content $Ayar) {   # parsed, never executed
  if ($line -match '^(SUNUCU|SSH_PORT|KULLANICI)=(.*)$') {
    switch ($Matches[1]) { 'SUNUCU' { $Sunucu = $Matches[2].Trim() } 'SSH_PORT' { $SshPort = $Matches[2].Trim() } 'KULLANICI' { $Kullanici = $Matches[2].Trim() } }
  }
}
if ($Sunucu -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$') { Dur 'ayar.txt: SUNUCU geçersiz ya da boş.' }
if ($SshPort -notmatch '^\d{1,5}$') { Dur 'ayar.txt: SSH_PORT geçersiz.' }
if ($Kullanici -notmatch '^[a-z_][a-z0-9_.-]*$') { Dur 'ayar.txt: KULLANICI geçersiz ya da boş.' }

$pi = (& $KeygenExe -lf $KH 2>$null | Select-Object -First 1)
if (-not $pi) { Dur "Sunucu kimlik dosyası okunamadı: $KH" }
Write-Host ("Sunucu: {0}@{1}  ·  sunucu parmak izi: {2}" -f $Kullanici, $Sunucu, ($pi -split ' ')[1])
Write-Host 'Bu parmak izi yöneticinizin verdiği kartla aynı olmalı.'

if (-not (Test-Path $Anahtar)) {
  New-Item -ItemType Directory -Force -Path $SshDir | Out-Null
  & $KeygenExe -q -t ed25519 -N '""' -C "meshterm-web $env:COMPUTERNAME $(Get-Date -Format yyyy-MM-dd)" -f $Anahtar
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$Anahtar.pub")) { Dur "Bu PC için anahtar oluşturulamadı: $Anahtar" }
  Copy-Item "$Anahtar.pub" (Join-Path $Dir 'bu-pc-anahtari.pub') -Force -ErrorAction SilentlyContinue
  Write-Host ''
  Write-Host 'Bu PC için yeni bir anahtar oluşturuldu. Aşağıdaki satırı (ya da bu klasördeki bu-pc-anahtari.pub dosyasını)'
  Write-Host 'yöneticinize gönderin. Yönetici ekledikten sonra bu dosyayı yeniden çalıştırın.'
  Write-Host ''; Get-Content "$Anahtar.pub"; Write-Host ''
  Write-Host ("Anahtar parmak izi: {0}" -f ((& $KeygenExe -lf "$Anahtar.pub") -split ' ')[1])
  Kapat; exit 0
}

if (PortAcik $YerelPort) {   # never open the browser on a port that someone else holds
  $eski = PortSahibi $YerelPort
  if ($eski -and (KendiTunelimiz $eski)) { Write-Host 'Tünel zaten açık (başka bir MESHTERM penceresinde). Tarayıcı açılıyor.'; Start-Process -FilePath $Chrome -ArgumentList $Adres; Kapat; exit 0 }
  Dur "Bu PC'de $YerelPort portu başka bir program tarafından kullanılıyor. Güvenlik için tarayıcı açılmadı. O programı ya da önceki MESHTERM penceresini kapatıp yeniden deneyin."
}

Set-Content -Path $Bos -Value '' -Encoding ascii   # empty config: the user's ~/.ssh/config cannot change this tunnel
$q = { param($s) '"' + $s + '"' }
$argList = @('-F', (& $q $Bos), '-N', '-T',
  '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'IdentitiesOnly=yes', '-o', (& $q "IdentityFile=$Anahtar"),
  '-o', 'StrictHostKeyChecking=yes', '-o', (& $q "UserKnownHostsFile=$KH"), '-o', (& $q "GlobalKnownHostsFile=$KH"), '-o', 'HostKeyAlias=meshterm-kopru',
  '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
  '-p', $SshPort, '-L', "127.0.0.1:${YerelPort}:127.0.0.1:$HedefPort", "$Kullanici@$Sunucu") -join ' '
$script:Ssh = Start-Process -FilePath $SshExe -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardError $Log

try {
  $ok = $false
  for ($i = 0; $i -lt 30; $i++) {   # up to 15 s
    if ($script:Ssh.HasExited) { Dur (SshHatasi) }
    if (PortAcik $YerelPort) { $ok = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ok) { Dur ("Tünel 15 saniyede açılmadı. " + (SshHatasi)) }
  $sahip = PortSahibi $YerelPort   # the port must be held by the ssh we just started
  if ($sahip -and $sahip -ne $script:Ssh.Id) { Dur "Port $YerelPort bu tünelden başka bir süreçte (pid $sahip). Güvenlik için tarayıcı açılmadı." }
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 -Uri "${Adres}api/info"; $kod = $r.StatusCode } catch { $kod = 0 }
  Start-Sleep -Milliseconds 300
  if (LogIcerir 'administratively prohibited') { Dur "Sunucu bu anahtara $HedefPort yönlendirmesini izin vermiyor. Yöneticiniz anahtarı yeniden eklemeli." }
  if ((LogIcerir 'connect failed|Connection refused') -or $kod -eq 0) { Dur 'Tünel açıldı ama sunucuda MESHTERM web sunucusu çalışmıyor. Yöneticinize haber verin.' }
  Write-Host "Tünel açık. Tarayıcı açılıyor: $Adres"
  Write-Host 'Bu pencere açık kaldıkça bağlantı sürer; kapatınca bağlantı kapanır.'
  Start-Process -FilePath $Chrome -ArgumentList $Adres
  $script:Ssh.WaitForExit()
  Write-Host ''; Write-Host ("Bağlantı kapandı. " + (SshHatasi)); Kapat
} finally {
  if ($script:Ssh -and -not $script:Ssh.HasExited) { try { $script:Ssh.Kill() } catch {} }
}
