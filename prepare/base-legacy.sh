#!/bin/bash
# base.sh for macOS 10.13 and 10.14 guests (the legacy-convert profiles on QEMU-KVM).
# Their sysadminctl has no -screenLock or -autologin, so this sets both the way those
# releases did: /etc/kcpassword plus loginwindow's autoLoginUser, and the screensaver
# password preference. Everything else matches base.sh. Runs over SSH as admin.
set -euo pipefail
PW=admin

echo "$PW" | sudo -S -v 2>/dev/null || { echo "sudo with the admin password failed"; exit 1; }
echo "== passwordless sudo for admin =="
echo "admin ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/macfactory >/dev/null
sudo chmod 440 /etc/sudoers.d/macfactory
sudo visudo -cf /etc/sudoers.d/macfactory

echo "== no sleep, no screen lock =="
sudo pmset -a sleep 0 displaysleep 0 disksleep 0
defaults write com.apple.screensaver askForPassword -int 0
defaults -currentHost write com.apple.screensaver idleTime -int 0

echo "== auto-login via /etc/kcpassword (pre-10.14 sysadminctl has no -autologin) =="
# kcpassword = the password XORed with Apple's fixed 11-byte key, NUL-padded to a multiple of 12.
/usr/bin/python - "$PW" <<'PY' | sudo tee /etc/kcpassword >/dev/null
import sys
key = [0x7D, 0x89, 0x52, 0x23, 0xD2, 0xBC, 0xDD, 0xEA, 0xA3, 0xB9, 0x1F]
pw = bytearray(sys.argv[1].encode("utf-8"))
pw += bytearray(12 - len(pw) % 12)
sys.stdout.write("".join(chr(b ^ key[i % len(key)]) for i, b in enumerate(pw)))
PY
sudo chmod 600 /etc/kcpassword
sudo chown root:wheel /etc/kcpassword
sudo defaults write /Library/Preferences/com.apple.loginwindow autoLoginUser admin
if [[ "$(defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null)" == admin ]]; then
  echo "auto-login: admin"
else
  echo "auto-login not set"; exit 1
fi

echo "== no software-update downloads in throwaway clones =="
sudo softwareupdate --schedule off 2>&1 || true

sw_vers
spctl --status
csrutil status
echo "prepared"
