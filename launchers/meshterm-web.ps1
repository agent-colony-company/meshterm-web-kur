# MESHTERM web client, Windows: windowless tunnel + Chrome (launched by the "MESHTERM Web" desktop icon).
# - The tunnel runs in the background without a window; it reconnects automatically if the connection drops.
# - Clicking the icon again does not open another tunnel; it only opens Chrome.
# - To stop: powershell -ExecutionPolicy Bypass -File meshterm-web.ps1 -Stop  (or sign out).
# - Errors are displayed in English in a small message box. No password is requested or stored.
param([switch]$Stop)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$Dir         = Split-Path -Parent $MyInvocation.MyCommand.Path
$TargetPort  = 8790
$LocalPort   = 8790
$Address     = "http://127.0.0.1:$LocalPort/"
$Key         = Join-Path (Join-Path $env:USERPROFILE '.ssh') 'meshterm_web_ed25519'
$KH          = Join-Path $Dir 'known_hosts'
$Settings    = Join-Path $Dir 'settings.txt'
$Log         = Join-Path $Dir 'tunnel.log'
$EmptyConfig = Join-Path $Dir 'empty-ssh-config.conf'
$Forward     = "127.0.0.1:${LocalPort}:127.0.0.1:$TargetPort"

function ShowMessage($m, $type = 'Information') { [System.Windows.Forms.MessageBox]::Show($m, 'MESHTERM Web', 'OK', $type) | Out-Null }
function Fail($m) { ShowMessage $m 'Error'; exit 1 }
function PortOpen {
  $c = New-Object System.Net.Sockets.TcpClient
  try { return $c.ConnectAsync('127.0.0.1', $LocalPort).Wait(400) -and $c.Connected } catch { return $false } finally { $c.Dispose() }
}
function OurSshProcesses {   # ssh processes of this user that carry our forward and our key
  try { Get-CimInstance Win32_Process -Filter "Name='ssh.exe'" -ErrorAction Stop | Where-Object { $_.CommandLine -like "*$Forward*" -and $_.CommandLine -like "*IdentityFile=$Key*" } } catch { @() }
}
function WeOwnPort {
  try { $owner = (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $LocalPort -State Listen -ErrorAction Stop | Select-Object -First 1).OwningProcess } catch { return $false }
  return [bool](OurSshProcesses | Where-Object { $_.ProcessId -eq $owner })
}
function FindChrome {
  foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
    try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { return $p } } catch {}
  }
  foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) { if ($p -and (Test-Path $p)) { return $p } }
  return $null
}

if ($Stop) {
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*meshterm-web.ps1*" -and $_.CommandLine -notlike "*-Stop*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  OurSshProcesses | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  ShowMessage 'The MESHTERM Web connection has been closed.'; exit 0
}

$Chrome = FindChrome
if (-not $Chrome) { Fail "Google Chrome not found. This version works only with Google Chrome. Install Chrome from https://www.google.com/chrome/." }

# second click: a tunnel loop is already running -> only open Chrome
$mtx = New-Object System.Threading.Mutex($false, 'Local\MeshtermWebTunnel')
if (-not $mtx.WaitOne(0)) {
  for ($i = 0; $i -lt 30 -and -not (PortOpen); $i++) { Start-Sleep -Milliseconds 500 }
  if ((PortOpen) -and (WeOwnPort)) { Start-Process -FilePath $Chrome -ArgumentList $Address; exit 0 }
  Fail 'MESHTERM Web is trying to connect in the background. Click again in a few seconds.'
}

$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh) { Fail "ssh not found. Add 'OpenSSH Client' under Settings > System > Optional features." }
if (-not (Test-Path $Settings) -or -not (Test-Path $KH)) { Fail 'Installation incomplete (settings.txt / known_hosts missing). Run the installer again.' }
if (-not (Test-Path $Key)) { Fail "This computer's key is missing: $Key. Run the installer again." }
$Server = ''; $SshPort = '22'; $SshUser = ''
foreach ($line in Get-Content $Settings) {
  if ($line -match '^(SERVER|SSH_PORT|SSH_USER)=(.*)$') { switch ($Matches[1]) { 'SERVER' { $Server = $Matches[2].Trim() } 'SSH_PORT' { $SshPort = $Matches[2].Trim() } 'SSH_USER' { $SshUser = $Matches[2].Trim() } } }
}
if ($Server -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$' -or $SshPort -notmatch '^\d{1,5}$' -or $SshUser -notmatch '^[a-z_][a-z0-9_.-]*$') { Fail 'Invalid settings.txt. Run the installer again.' }
Set-Content -Path $EmptyConfig -Value '' -Encoding ascii
$q = { param($s) '"' + $s + '"' }
$argList = @('-F', (& $q $EmptyConfig), '-N', '-T',
  '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'IdentitiesOnly=yes', '-o', (& $q "IdentityFile=$Key"),
  '-o', 'StrictHostKeyChecking=yes', '-o', (& $q "UserKnownHostsFile=$KH"), '-o', (& $q "GlobalKnownHostsFile=$KH"), '-o', 'HostKeyAlias=meshterm-bridge',
  '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
  '-p', $SshPort, '-L', $Forward, "$SshUser@$Server") -join ' '

$first = $true; $delay = 5; $warned = $false
while ($true) {
  if ((PortOpen) -and -not (WeOwnPort)) { Fail "Another program is using port $LocalPort on this computer. For security reasons, Chrome was not opened." }
  $p = Start-Process -FilePath $ssh -ArgumentList $argList -WindowStyle Hidden -PassThru -RedirectStandardError $Log
  $opened = $false
  for ($i = 0; $i -lt 30; $i++) { if ($p.HasExited) { break }; if (PortOpen) { $opened = $true; break }; Start-Sleep -Milliseconds 500 }
  if ($opened -and (WeOwnPort)) {
    if ($first) { Start-Process -FilePath $Chrome -ArgumentList $Address; $first = $false }
    $delay = 5; $warned = $false
    $p.WaitForExit()
  } elseif (-not $p.HasExited) { try { $p.Kill() } catch {} }
  $log = if (Test-Path $Log) { Get-Content $Log -Raw } else { '' }
  if ($log -match 'Permission denied') { Fail 'Key rejected: this computer''s key has not been added to the server or has been removed. Notify your administrator.' }
  if ($log -match 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED') { Fail 'The server identity does not match the confirmed fingerprint. For security reasons, no connection was established; notify your administrator.' }
  if ($log -match 'administratively prohibited') { Fail 'The server does not allow this computer to forward port 8790. Notify your administrator.' }
  if ($first -and -not $warned) { ShowMessage "The server is currently unreachable ($Server). MESHTERM Web will retry in the background; Chrome will open once connected."; $warned = $true }
  Start-Sleep -Seconds $delay
  if ($delay -lt 60) { $delay = [Math]::Min(60, $delay * 2) }
}
