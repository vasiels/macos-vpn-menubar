#!/bin/bash
# uninstall.sh — αφαιρεί τα πάντα. Το SwiftBar.app μένει.
set -uo pipefail
LABEL="io.github.vasiels.vpn-menubar"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/.config/swiftbar-plugins/vpn.3s.sh"
sudo rm -f /usr/local/sbin/vpn-menubar-helper /etc/sudoers.d/vpn-menubar-helper /var/log/vpn-menubar-helper.log
pkill -x SwiftBar 2>/dev/null
echo "✓ Αφαιρέθηκε. (brew uninstall --cask swiftbar για την εφαρμογή)"
