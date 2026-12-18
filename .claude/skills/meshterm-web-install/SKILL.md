---
name: meshterm-web-install
description: Install the MESHTERM web client on THIS computer (Windows, macOS, Linux) so the person can use the colony from Google Chrome through a restricted SSH tunnel. Use when the person says "Install Meshterm web", "MESHTERM web installation", "Install Meshterm on this computer", or gives the bridge host's address for the web client. Also the host-side step for the administrator ("web-key add <name>").
---

# MESHTERM web client: install on this computer

Talk to the person in English. Follow the steps in order. Never invent an address or fingerprint.

## On the person's computer
1. Ask for the **server address** (IP or name, from their administrator) and the **person's name** (the device is called "<name> PC (web)" when they pair it in Chrome). Do not ask for, store or print any password.
2. Run the installer from this repository folder. It is interactive and will ask the person to confirm the fingerprint:
   - Windows: `install-windows.cmd <address>`
   - macOS / Linux: `bash install-mac-linux.sh <address>`
   (Options: if the administrator gave another SSH user than `meshweb` or a port other than 22: on macOS/Linux `--user <user>` and `--port <port>`; on Windows they are the 2nd and 3rd arguments: `install-windows.cmd <address> <user> <port> [identity-file]`.)
   If the server cannot be reached for its identity (the installer stops after 15 s), ask the administrator for the server identity file (`known_hosts` from `web-key.sh bundle`) and pass it: Windows 4th argument, macOS/Linux `--identity <file>`.
3. The installer checks Google Chrome and ssh. If one is missing, tell the person the exact install step it printed and stop.
4. **Fingerprint:** the installer shows the server's fingerprint. Tell the person to ask the administrator for the value on the mini (`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`) and to type `yes` only if the two are identical character by character. If they differ: stop, do not retry with another answer.
5. The installer makes the key **on this computer** (`~/.ssh/meshterm_web_ed25519`; the private key never leaves it) and prints the **public** key line. The person sends that line (or the file `this-pc-key.pub`) to the administrator. It is not a secret.
6. Until the administrator adds the key, the tunnel test says the key is not approved yet. That is expected. After approval, the person double-clicks **MESHTERM Web** on the desktop and Chrome opens `http://127.0.0.1:8790/`. On Windows the tunnel runs without a window and reconnects by itself; clicking again only opens Chrome; `meshterm-web.ps1 -Stop` stops it.
7. In Chrome the person registers the device with their name. Say it exactly like this: there are TWO approvals, (1) the SSH key added on the host by its owner, (2) the chosen agents opened for this device on an admin phone. Registration alone opens no agent. Never say "the device needs approval to register".

## On the bridge host (the administrator, with sudo)
- One-time setup is the host owner's job (tunnel user `meshweb`, `mini/200-meshweb.conf` in `/etc/ssh/sshd_config.d/`, `sshd -t`). Do not do it from a PC.
- Add a PC: `sudo bash mini/web-key.sh add <pc-name> <public-key-file>` · remove: `remove <pc-name>` · list: `list`.

## Never
- Never copy a private key between computers, put a key, address or fingerprint into this repository, or bypass the fingerprint question.
- Never use a browser other than Google Chrome for this version, and never open the page on any address but `http://127.0.0.1:8790/`.
