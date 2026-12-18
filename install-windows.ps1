# MESHTERM web client: one-step installation on this Windows computer (run by install-windows.cmd).
#   install-windows.cmd <server-address> [user] [port] [server-identity-file]
#   server-identity-file: the known_hosts line provided by the administrator (web-key.sh bundle); if supplied, it is not read from the network.
# Checks Chrome and ssh, asks you to confirm the server fingerprint, generates the key HERE (the private key never leaves this computer),
# displays the public key line, installs the launcher under %LOCALAPPDATA%\MeshtermWeb and creates a desktop shortcut,
# then tests the tunnel. This alone grants no access: the connection requires the server owner to add the public key.
param([string]$Server = '', [string]$SshUser = 'meshweb', [string]$Port = '22', [string]$ServerIdentity = '')
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Destination = Join-Path $env:LOCALAPPDATA 'MeshtermWeb'
$SshDir = Join-Path $env:USERPROFILE '.ssh'
$Key = Join-Path $SshDir 'meshterm_web_ed25519'
function Fail($m) { Write-Host ''; Write-Host "ERROR: $m" -ForegroundColor Red; Read-Host "Press Enter to close" | Out-Null; exit 1 }

if ($Server -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]*$') { Fail 'Usage: install-windows.cmd <server-address>   (obtain the address from your administrator)' }
if ($Port -notmatch '^\d{1,5}$') { Fail "Invalid port: $Port" }
if ($SshUser -notmatch '^[a-z_][a-z0-9_.-]*$') { Fail "Invalid username: $SshUser" }

Write-Host '== 1/6 Google Chrome and ssh'
$chrome = $null
foreach ($k in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe') {
  try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).'(default)'; if ($p -and (Test-Path $p)) { $chrome = $p; break } } catch {}
}
if (-not $chrome) { foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) { if ($p -and (Test-Path $p)) { $chrome = $p; break } } }
if (-not $chrome) { Fail 'Google Chrome is not installed. Install it from https://www.google.com/chrome/ and run this again.' }
$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh) { Fail "ssh not found. Add 'OpenSSH Client' under Settings > System > Optional features." }
$bin = Split-Path $ssh; $keygen = Join-Path $bin 'ssh-keygen.exe'; $keyscan = Join-Path $bin 'ssh-keyscan.exe'
if (-not (Test-Path $keygen) -or -not (Test-Path $keyscan)) { Fail 'The OpenSSH Client installation is incomplete (ssh-keygen / ssh-keyscan missing).' }
Write-Host '  OK'

Write-Host '== 2/6 Server identity'
$line = $null
if ($ServerIdentity) {   # the owner's line: 'host-alias ssh-ed25519 AAAA...' or 'ssh-ed25519 AAAA...'
  if (-not (Test-Path $ServerIdentity)) { Fail "Server identity file not found: $ServerIdentity" }
  foreach ($l in Get-Content $ServerIdentity) { $f = $l.Trim() -split '\s+'; $i = [Array]::IndexOf($f, 'ssh-ed25519'); if ($i -ge 0 -and $f.Count -gt $i + 1) { $line = "x ssh-ed25519 " + $f[$i + 1]; break } }
  if (-not $line) { Fail 'The server identity file contains no ssh-ed25519 line.' }
  Write-Host '  Server identity obtained from the file provided by the administrator'
} else {
  $ks = Join-Path $env:TEMP 'meshterm-keyscan.txt'
  $kp = Start-Process -FilePath $keyscan -ArgumentList "-T 8 -t ed25519 -p $Port $Server" -NoNewWindow -PassThru -RedirectStandardOutput $ks -RedirectStandardError (Join-Path $env:TEMP 'meshterm-keyscan.err')
  if (-not $kp.WaitForExit(15000)) { try { $kp.Kill() } catch {}; Fail "The server did not respond within 15 seconds (${Server}:$Port). Ask your administrator for the server identity file and run: install-windows.cmd $Server $SshUser $Port <file>" }
  $line = (Get-Content $ks -ErrorAction SilentlyContinue | Where-Object { ($_ -split ' ')[1] -eq 'ssh-ed25519' } | Select-Object -First 1)
}
if (-not $line) { Fail "Could not reach the server (${Server}:$Port). Check the address, your network and Tailscale connections, or ask your administrator for the server identity file." }
$parts = $line -split ' '
$tmp = Join-Path $env:TEMP 'meshterm-kh.txt'
Set-Content -Path $tmp -Value ("meshterm-bridge {0} {1}" -f $parts[1], $parts[2]) -Encoding ascii
$fingerprint = ((& $keygen -lf $tmp) -split ' ')[1]
Write-Host ''
Write-Host "  Server fingerprint:  $fingerprint"
Write-Host "  Ask the administrator for this value from the mini (on the mini: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub)."
$answer = Read-Host '  Are the two values identical character by character? (yes/no)'
if ($answer -ne 'yes') { Fail 'Fingerprint not confirmed; installation stopped. Nothing was written.' }

Write-Host '== 3/6 This computer''s key'
if (Test-Path $Key) { Write-Host "  Found: $Key (reusing existing key)" }
else {
  New-Item -ItemType Directory -Force -Path $SshDir | Out-Null
  & $keygen -q -t ed25519 -N '""' -C "meshterm-web $env:COMPUTERNAME $(Get-Date -Format yyyy-MM-dd)" -f $Key
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$Key.pub")) { Fail 'Could not generate the key' }
  Write-Host "  Generated: $Key (the private key stays on this computer)"
}

Write-Host '== 4/6 Launcher and shortcut'
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
Copy-Item $tmp (Join-Path $Destination 'known_hosts') -Force
Set-Content -Path (Join-Path $Destination 'settings.txt') -Value @("SERVER=$Server", "SSH_PORT=$Port", "SSH_USER=$SshUser") -Encoding ascii
Copy-Item (Join-Path $Dir 'launchers\start-windows.cmd') $Destination -Force
Copy-Item (Join-Path $Dir 'launchers\start-windows.ps1') $Destination -Force
Copy-Item (Join-Path $Dir 'launchers\meshterm-web.ps1') $Destination -Force
$desktop = [Environment]::GetFolderPath('Desktop')
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut((Join-Path $desktop 'MESHTERM Web.lnk'))
$lnk.TargetPath = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
$lnk.Arguments = ('-NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $Destination 'meshterm-web.ps1'))
$lnk.WorkingDirectory = $Destination; $lnk.WindowStyle = 7; $lnk.IconLocation = "$chrome,0"; $lnk.Description = 'MESHTERM Web'; $lnk.Save()
Write-Host "  $Destination and a single desktop icon: 'MESHTERM Web' (runs without a window; reconnects automatically if the connection drops)"

Write-Host '== 5/6 PUBLIC key line to give to the administrator (not a password; safe to share)'
Copy-Item "$Key.pub" (Join-Path $Destination 'this-pc-key.pub') -Force
Write-Host ''; Get-Content "$Key.pub"; Write-Host ''
Write-Host ("  Key fingerprint: {0}" -f ((& $keygen -lf "$Key.pub") -split ' ')[1])
Write-Host '  The administrator runs this on the mini: sudo bash web-key.sh add <pc-name> <file-containing-this-line>'

Write-Host '== 6/6 Tunnel test'
$log = Join-Path $env:TEMP 'meshterm-install-test.log'
$argList = ('-F NUL -o BatchMode=yes -o IdentitiesOnly=yes -i "{0}" -o StrictHostKeyChecking=yes -o "UserKnownHostsFile={1}" -o HostKeyAlias=meshterm-bridge -o ConnectTimeout=10 -o LogLevel=VERBOSE -p {2} -N {3}@{4}' -f $Key, (Join-Path $Destination 'known_hosts'), $Port, $SshUser, $Server)
$p = Start-Process -FilePath $ssh -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardError $log
Start-Sleep -Seconds 6
$authenticated = (-not $p.HasExited) -and (Select-String -Path $log -Pattern 'Authenticated to' -Quiet)   # ssh itself logged a successful key login
if (-not $p.HasExited) { try { $p.Kill() } catch {} }
if ($authenticated) {
  Write-Host '  Key accepted. MESHTERM Web is starting in the background; Chrome will open automatically. You can close this window.'
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden -ArgumentList ('-NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $Destination 'meshterm-web.ps1'))
  Start-Sleep -Seconds 2; exit 0
}
if (Select-String -Path $log -Pattern 'Permission denied' -Quiet) {
  Write-Host "  The key has not been approved yet. Once the administrator adds it, double-click the 'MESHTERM Web' desktop icon."
  Read-Host "Press Enter to close" | Out-Null; exit 0
}
if (Select-String -Path $log -Pattern 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED' -Quiet) { Fail 'The server identity does not match the fingerprint you confirmed. No connection was established; notify your administrator.' }
$lastLine = (Get-Content $log -Tail 1)
Fail "Could not test the tunnel: $lastLine. The installation files were written; try the desktop shortcut once the connection is restored."
