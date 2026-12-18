# MESHTERM web client starter for Windows 10/11. Started by start-windows.cmd.
# Built-in OpenSSH client (C:\Windows\System32\OpenSSH). Opens ONE tunnel 127.0.0.1:8790 -> bridge host 127.0.0.1:8790,
# then the browser at http://127.0.0.1:8790/ (one fixed origin). No password is asked or stored.
# Next to this file: settings.txt (SERVER, SSH_PORT, SSH_USER) and known_hosts (host key with a fixed alias).
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$Dir        = Split-Path -Parent $MyInvocation.MyCommand.Path
$TargetPort = 8790
$LocalPort  = 8790
$Address    = "http://127.0.0.1:$LocalPort/"
$SshDir     = Join-Path $env:USERPROFILE '.ssh'
$Key        = Join-Path $SshDir 'meshterm_web_ed25519'
$KH         = Join-Path $Dir 'known_hosts'
$Settings   = Join-Path $Dir 'settings.txt'
$Log        = Join-Path $env:TEMP ("meshterm-web-{0}.log" -f $PID)
$EmptyConfig = Join-Path $env:TEMP 'meshterm-web-empty.conf'
$script:Ssh = $null

function WaitForClose { Write-Host ''; Read-Host "Press Enter to close the window" | Out-Null }
function Fail($m) { Write-Host ''; Write-Host "ERROR: $m" -ForegroundColor Red; WaitForClose; exit 1 }
function PortOpen($p) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { return $c.ConnectAsync('127.0.0.1', $p).Wait(400) -and $c.Connected } catch { return $false } finally { $c.Dispose() }
}
function PortOwner($p) {
  try { (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $p -State Listen -ErrorAction Stop | Select-Object -First 1).OwningProcess } catch { $null }
}
function IsOurTunnel($procId) {
  try { $cl = (Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction Stop).CommandLine } catch { return $false }
  return ($cl -like '*ssh*' -and $cl -like "*127.0.0.1:${LocalPort}:127.0.0.1:${TargetPort}*" -and $cl -like "*IdentityFile=$Key*")
}
function FindChrome {   # M1 is Google Chrome only; no silent fall-back to another browser
  foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
    try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { return $p } } catch {}
  }
  foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) {
    if ($p -and (Test-Path $p)) { return $p }
  }
  return $null
}
function LogContains($re) { (Test-Path $Log) -and (Select-String -Path $Log -Pattern $re -Quiet) }
function SshError {
  if (LogContains 'Permission denied') { return "Key rejected: this PC's key has not been added to the server or has been removed. Send this file to your administrator: $Key.pub" }
  if (LogContains 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED|host key .* is not known|No .* host key is known') { return 'The server identity does not match the expected fingerprint. For security reasons, no connection was established. Notify your administrator; do not approve it yourself.' }
  if (LogContains 'Could not resolve hostname') { return "Could not resolve the server name ($Server). Check your Internet and Tailscale connections." }
  if (LogContains 'timed out|No route to host|Network is unreachable') { return "Cannot reach the server (${Server}:$SshPort). Is Tailscale running? Is the server running?" }
  if (LogContains 'port \d+: Connection refused') { return "The server is not accepting SSH connections (${Server}:$SshPort). 'Remote Login' may be disabled on the server." }
  if (LogContains 'Address already in use|cannot listen to port|Could not request local forwarding|bind') { return "Another program is using port $LocalPort on this PC. Close that program or the previous MESHTERM window and try again." }
  if (LogContains 'UNPROTECTED PRIVATE KEY|bad permissions') { return "The key file permissions are too open: $Key. Only your account should be able to read the file." }
  $lastLines = if (Test-Path $Log) { (Get-Content $Log -Tail 3) -join ' | ' } else { '' }
  return "Could not establish the SSH connection. Last lines: $lastLines"
}

Write-Host 'MESHTERM web client: opening tunnel'
$SshExe = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $SshExe) { Fail "ssh not found. Add 'OpenSSH Client' under Settings > System > Optional features, then try again." }
$KeygenExe = Join-Path (Split-Path $SshExe) 'ssh-keygen.exe'
if (-not (Test-Path $KeygenExe)) { Fail 'ssh-keygen not found; the OpenSSH Client installation is incomplete.' }
$Chrome = FindChrome
if (-not $Chrome) { Fail "Google Chrome not found. This version works only with Google Chrome. Install Chrome from https://www.google.com/chrome/ and run this file again." }
if (-not (Test-Path $Settings)) { Fail "Settings file not found: $Settings. Obtain the complete folder from your administrator." }
if (-not (Test-Path $KH))       { Fail "Server identity file not found: $KH. Obtain the complete folder from your administrator." }

$Server = ''; $SshPort = '22'; $SshUser = ''
foreach ($line in Get-Content $Settings) {   # parsed, never executed
  if ($line -match '^(SERVER|SSH_PORT|SSH_USER)=(.*)$') {
    switch ($Matches[1]) { 'SERVER' { $Server = $Matches[2].Trim() } 'SSH_PORT' { $SshPort = $Matches[2].Trim() } 'SSH_USER' { $SshUser = $Matches[2].Trim() } }
  }
}
if ($Server -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$') { Fail 'settings.txt: SERVER is invalid or empty.' }
if ($SshPort -notmatch '^\d{1,5}$') { Fail 'settings.txt: SSH_PORT is invalid.' }
if ($SshUser -notmatch '^[a-z_][a-z0-9_.-]*$') { Fail 'settings.txt: SSH_USER is invalid or empty.' }

$fingerprint = (& $KeygenExe -lf $KH 2>$null | Select-Object -First 1)
if (-not $fingerprint) { Fail "Could not read the server identity file: $KH" }
Write-Host ("Server: {0}@{1}  -  Server fingerprint: {2}" -f $SshUser, $Server, ($fingerprint -split ' ')[1])
Write-Host 'This fingerprint must match the card provided by your administrator.'

if (-not (Test-Path $Key)) {
  New-Item -ItemType Directory -Force -Path $SshDir | Out-Null
  & $KeygenExe -q -t ed25519 -N '""' -C "meshterm-web $env:COMPUTERNAME $(Get-Date -Format yyyy-MM-dd)" -f $Key
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$Key.pub")) { Fail "Could not create a key for this PC: $Key" }
  Copy-Item "$Key.pub" (Join-Path $Dir 'this-pc-key.pub') -Force -ErrorAction SilentlyContinue
  Write-Host ''
  Write-Host 'A new key was created for this PC. Send the following line (or the this-pc-key.pub file in this folder)'
  Write-Host 'to your administrator. Run this file again after the administrator adds the key.'
  Write-Host ''; Get-Content "$Key.pub"; Write-Host ''
  Write-Host ("Key fingerprint: {0}" -f ((& $KeygenExe -lf "$Key.pub") -split ' ')[1])
  WaitForClose; exit 0
}

if (PortOpen $LocalPort) {   # never open the browser on a port that someone else holds
  $existing = PortOwner $LocalPort
  if ($existing -and (IsOurTunnel $existing)) { Write-Host 'The tunnel is already open (in another MESHTERM window). Opening the browser.'; Start-Process -FilePath $Chrome -ArgumentList $Address; WaitForClose; exit 0 }
  Fail "Another program is using port $LocalPort on this PC. For security reasons, the browser was not opened. Close that program or the previous MESHTERM window and try again."
}

Set-Content -Path $EmptyConfig -Value '' -Encoding ascii   # empty config: the user's ~/.ssh/config cannot change this tunnel
$q = { param($s) '"' + $s + '"' }
$argList = @('-F', (& $q $EmptyConfig), '-N', '-T',
  '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'IdentitiesOnly=yes', '-o', (& $q "IdentityFile=$Key"),
  '-o', 'StrictHostKeyChecking=yes', '-o', (& $q "UserKnownHostsFile=$KH"), '-o', (& $q "GlobalKnownHostsFile=$KH"), '-o', 'HostKeyAlias=meshterm-bridge',
  '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
  '-p', $SshPort, '-L', "127.0.0.1:${LocalPort}:127.0.0.1:$TargetPort", "$SshUser@$Server") -join ' '
$script:Ssh = Start-Process -FilePath $SshExe -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardError $Log

try {
  $ok = $false
  for ($i = 0; $i -lt 30; $i++) {   # up to 15 s
    if ($script:Ssh.HasExited) { Fail (SshError) }
    if (PortOpen $LocalPort) { $ok = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ok) { Fail ("The tunnel did not open within 15 seconds. " + (SshError)) }
  $owner = PortOwner $LocalPort   # the port must be held by the ssh we just started
  if ($owner -and $owner -ne $script:Ssh.Id) { Fail "Port $LocalPort is held by a process other than this tunnel (PID $owner). For security reasons, the browser was not opened." }
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 -Uri "${Address}api/info"; $code = $r.StatusCode } catch { $code = 0 }
  Start-Sleep -Milliseconds 300
  if (LogContains 'administratively prohibited') { Fail "The server does not allow this key to forward port $TargetPort. Your administrator must add the key again." }
  if ((LogContains 'connect failed|Connection refused') -or $code -eq 0) { Fail 'The tunnel opened, but the MESHTERM web server is not running on the server. Notify your administrator.' }
  Write-Host "Tunnel open. Opening the browser: $Address"
  Write-Host 'The connection remains active while this window is open; closing it ends the connection.'
  Start-Process -FilePath $Chrome -ArgumentList $Address
  $script:Ssh.WaitForExit()
  Write-Host ''; Write-Host ("Connection closed. " + (SshError)); WaitForClose
} finally {
  if ($script:Ssh -and -not $script:Ssh.HasExited) { try { $script:Ssh.Kill() } catch {} }
}
