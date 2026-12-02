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
# Auto-login needs BOTH loginwindow's autoLoginUser and /etc/kcpassword. On some
# releases (seen: Sonoma 14.8.9 in QEMU, "SACSetAutoLoginPassword error:22")
# sysadminctl sets the pref but never writes kcpassword, so the old pref-only
# check passed on a guest that would never log in. Write kcpassword ourselves
# when it is missing: the password XORed with Apple's fixed 11-byte key,
# NUL-padded to a multiple of 12. perl, not python3: on a guest without the
# Command Line Tools /usr/bin/python3 is a stub that pops the CLT installer.
if ! sudo test -s /etc/kcpassword; then
  echo "sysadminctl wrote no /etc/kcpassword; writing it directly"
  perl -e '@k=(0x7D,0x89,0x52,0x23,0xD2,0xBC,0xDD,0xEA,0xA3,0xB9,0x1F); @p=unpack("C*",$ARGV[0]);
    push @p,(0) x (12 - @p % 12); print pack("C*", map { $p[$_] ^ $k[$_ % 11] } 0..$#p)' "$PW" \
    | sudo tee /etc/kcpassword >/dev/null
  sudo chmod 600 /etc/kcpassword
  sudo chown root:wheel /etc/kcpassword
  sudo defaults write /Library/Preferences/com.apple.loginwindow autoLoginUser admin
fi
if [[ "$(defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null)" == admin ]] \
   && sudo test -s /etc/kcpassword; then
  echo "auto-login: admin (pref + kcpassword)"
else
  echo "auto-login not set; turn it on in System Settings > Users & Groups, then rebuild"; exit 1
fi

echo "== no software-update checks or downloads in throwaway clones =="
# `softwareupdate --schedule off` only prints a notice on recent releases, so
# set the preferences it used to set, and verify.
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled -bool false
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool false
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
sudo defaults write /Library/Preferences/com.apple.commerce AutoUpdate -bool false
[[ "$(defaults read /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled)" == 0 ]] \
  && echo "software update: automatic check off" || { echo "software update prefs did not stick"; exit 1; }

sw_vers
spctl --status
csrutil status
echo "prepared"
