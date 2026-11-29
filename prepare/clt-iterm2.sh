#!/bin/bash
# Prepare a golden image that has what a retro-terminals user installs first:
# Apple's Command Line Tools (Python 3, git) and iTerm2. Run by:
#   macvm run --golden clean-mac-27.2 --save-as clean-mac-27.2-clt-iterm2 \
#     --repo tools/macvm/prepare -- ./clt-iterm2.sh
# The CLT install skips the GUI dialog the documented way: the in-progress
# marker makes softwareupdate list the Command Line Tools package.
set -euo pipefail

echo "== Command Line Tools =="
if xcode-select -p >/dev/null 2>&1; then
  echo "already installed at $(xcode-select -p)"
else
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
