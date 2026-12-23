#!/bin/bash
# spatial-stereo-intel.sh: enables Spatialize Stereo with AirPods on Intel Macs.
#
#   bash spatial-stereo-intel.sh            turns it on
#   bash spatial-stereo-intel.sh uninstall  turns it off
#
# Sets one hidden macOS setting, documented by Richy-Z:
# https://gist.github.com/Richy-Z/b4b093010c26f198d034329528e0088a
# Asks for your password. Restart your Mac afterwards.
set -euo pipefail

DIR=/Library/Preferences/FeatureFlags/Domain
FILE="$DIR/BluetoothFeatures"
KEY=ForceSpatialAudioMacOSSupport

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

case "${1:-}" in
  "")
    [[ "$(uname -m)" == "x86_64" ]] || die "This Mac is not an Intel one: Spatialize Stereo already works on it."
    grep -q "$KEY" /usr/sbin/bluetoothd || die "This version of macOS does not have the setting."
    sudo mkdir -p "$DIR"
    sudo defaults write "$FILE" "$KEY" -dict Enabled -bool true
    echo "Done. Restart your Mac, play a song with your AirPods, then open Control Center > Sound."
    ;;
  uninstall)
    if defaults read "$FILE" "$KEY" >/dev/null 2>&1; then sudo defaults delete "$FILE" "$KEY"; fi
    echo "Removed. Restart your Mac."
    ;;
  *) die "unknown option: $1 (use no option, or uninstall)" ;;
esac
