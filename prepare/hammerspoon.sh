#!/bin/bash
# Prepare a golden image for testing Hammerspoon Spoons (klonk): the
# clt-iterm2 image plus Hammerspoon and a standalone `lua` for unit tests.
# Run by:
#   macvm run --golden clean-mac-27.2-clt-iterm2 --save-as clean-mac-27.2-hammerspoon \
#     --timeout 1800 --repo prepare -- ./hammerspoon.sh
# Downloads are pinned by version and SHA-256, so a rebuild gets the same bytes.
# No privacy grants: Accessibility and Input Monitoring live in the system TCC
# database, which SIP keeps read-only even with Full Disk Access (tried
# 2026-11-28: "attempt to write a readonly database"). Tests that need event
# taps must report UNVERIFIABLE when hs.accessibilityState() is false.
set -euo pipefail

HS_VER=1.1.1
HS_SHA=11bb1c90faf5427f37c7bd4fe7eab9774ae43e1d5cb020c5b3088dac32849efa
LUA_VER=5.4.7
LUA_SHA=9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30

fetch() {  # url dest sha256
  curl -fsSL --retry 3 --connect-timeout 20 -o "$2" "$1"
  echo "$3  $2" | shasum -a 256 -c -
}

xcode-select -p >/dev/null || { echo "needs Command Line Tools: build from clean-mac-27.2-clt-iterm2"; exit 1; }
tmp=$(mktemp -d)

echo "== Hammerspoon $HS_VER =="
if [[ -d /Applications/Hammerspoon.app ]]; then
  echo "already installed"
else
  fetch "https://github.com/Hammerspoon/hammerspoon/releases/download/$HS_VER/Hammerspoon-$HS_VER.zip" \
        "$tmp/hs.zip" "$HS_SHA"
  ditto -x -k "$tmp/hs.zip" /Applications
fi
defaults read /Applications/Hammerspoon.app/Contents/Info CFBundleShortVersionString
# no update checks or crash uploads from throwaway clones
defaults write org.hammerspoon.Hammerspoon SUEnableAutomaticChecks -bool false
defaults write org.hammerspoon.Hammerspoon HSUploadCrashData -bool false
mkdir -p ~/.hammerspoon/Spoons

echo "== Lua $LUA_VER (standalone, for unit tests) =="
if command -v lua >/dev/null 2>&1; then
  echo "already installed: $(lua -v)"
else
  fetch "https://www.lua.org/ftp/lua-$LUA_VER.tar.gz" "$tmp/lua.tgz" "$LUA_SHA"
  tar -xzf "$tmp/lua.tgz" -C "$tmp"
  make -C "$tmp/lua-$LUA_VER" -s macosx
  sudo make -C "$tmp/lua-$LUA_VER" -s install INSTALL_TOP=/usr/local
fi
/usr/local/bin/lua -v

rm -rf "$tmp"
echo "prepared"
