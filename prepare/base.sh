#!/bin/bash
# Finish a base image installed from Apple's restore image. `macfactory
# bootstrap` runs this over SSH as admin, after Setup Assistant was done by hand.
# It makes the guest scriptable and leaves what a new owner meets alone:
# Gatekeeper and SIP stay on, no Apple Account, no Command Line Tools.
set -euo pipefail
PW=admin

echo "$PW" | sudo -S -v 2>/dev/null || { echo "sudo with the admin password failed"; exit 1; }
echo "== passwordless sudo for admin =="
echo "admin ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/macfactory >/dev/null
sudo chmod 440 /etc/sudoers.d/macfactory
sudo visudo -cf /etc/sudoers.d/macfactory

echo "== no sleep, no screen lock =="
sudo pmset -a sleep 0 displaysleep 0 disksleep 0
sudo sysadminctl -screenLock off -password "$PW" 2>&1 || echo "screen lock: set it off by hand if this failed"

echo "== auto-login (GUI tests need a logged-in desktop) =="
sudo sysadminctl -autologin set -userName admin -password "$PW" 2>&1 || true
if [[ "$(defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null)" == admin ]]; then
  echo "auto-login: admin"
else
  echo "auto-login not set; turn it on in System Settings > Users & Groups, then rebuild"; exit 1
fi

echo "== no software-update downloads in throwaway clones =="
sudo softwareupdate --schedule off 2>&1 || true

sw_vers
spctl --status
csrutil status
echo "prepared"
