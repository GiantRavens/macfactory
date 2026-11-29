#!/bin/bash
# Prepare a golden image that has what a retro-terminals user installs first:
# Apple's Command Line Tools (Python 3, git) and iTerm2. Run by:
#   APPLE_LICENSE_ACCEPTED=1 macfactory bootstrap clean-mac-27.2-clt-iterm2
# The CLT install skips the GUI dialog the documented way: the in-progress
# marker makes softwareupdate list the Command Line Tools package. The
# Command Line Tools are Apple software under Apple's license, so this refuses
# to install them until the person building the image says they accept it.
set -euo pipefail

echo "== Command Line Tools =="
if xcode-select -p >/dev/null 2>&1; then
  echo "already installed at $(xcode-select -p)"
else
  if [[ "${APPLE_LICENSE_ACCEPTED:-}" != "1" ]]; then
    echo "The Command Line Tools are Apple software licensed under the Xcode and Apple SDKs"
    echo "Agreement (developer.apple.com/support/terms). Read it; to accept it, rerun with"
    echo "APPLE_LICENSE_ACCEPTED=1."
    exit 3
  fi
  marker=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
  sudo touch "$marker"
  label=$(softwareupdate -l 2>/dev/null | sed -n 's/^\* Label: \(Command Line Tools.*\)$/\1/p' | sort -V | tail -1)
  [[ -n "$label" ]] || { echo "softwareupdate lists no Command Line Tools package"; exit 1; }
  echo "installing: $label"
  time sudo softwareupdate -i "$label" --agree-to-license
  sudo rm -f "$marker"
fi
xcode-select -p
python3 --version
git --version

echo "== iTerm2 =="
if [[ -d /Applications/iTerm.app ]]; then
  echo "already installed"
else
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/iterm2.zip" https://iterm2.com/downloads/stable/latest
  ditto -x -k "$tmp/iterm2.zip" /Applications
  rm -rf "$tmp"
fi
defaults read /Applications/iTerm.app/Contents/Info CFBundleShortVersionString
echo "prepared"
