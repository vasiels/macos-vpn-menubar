#!/bin/bash
#
# install.sh — στήνει το VPN menu bar indicator.
# Idempotent: ξανατρέξ' το για update. ΜΗΝ το τρέξεις με sudo· ζητάει μόνο του.

set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$HOME/.config/swiftbar-plugins"
HELPER_DST="/usr/local/sbin/vpn-menubar-helper"
SUDOERS="/etc/sudoers.d/vpn-menubar-helper"
LABEL="io.github.vasiels.vpn-menubar"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
USER_NAME="$(id -un)"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()  { printf '  \033[32m✓\033[0m %s\n' "$*"; }

[ "$(id -u)" -ne 0 ] || { echo "Μην το τρέχεις με sudo. Τρέξε: ./install.sh"; exit 1; }

say "SwiftBar"
if [ -d /Applications/SwiftBar.app ]; then ok "ήδη εγκατεστημένο"
else
  command -v brew >/dev/null || { echo "Χρειάζεται Homebrew — https://brew.sh"; exit 1; }
  brew install --cask swiftbar; ok "εγκαταστάθηκε"
fi

say "Plugin → $PLUGIN_DIR"
mkdir -p "$PLUGIN_DIR"
install -m 755 "$SRC/plugin/vpn.3s.sh" "$PLUGIN_DIR/vpn.3s.sh"
defaults write com.ameba.SwiftBar PluginDirectory -string "$PLUGIN_DIR"
ok "εγκαταστάθηκε"

detected="$(scutil --nc list 2>/dev/null | awk -F'"' '/^\*/{print $2; exit}')"
if [ -n "$detected" ]; then ok "εντοπίστηκε VPN service: «${detected}»"
else printf '  \033[33m!\033[0m Δεν βρέθηκε VPN service — φτιάξε ένα στο Network Settings.\n'; fi

say "Full-tunnel helper (θέλει sudo μία φορά)"
sudo mkdir -p /usr/local/sbin
sudo install -o root -g wheel -m 755 "$SRC/helper/vpn-menubar-helper" "$HELPER_DST"
ok "$HELPER_DST"

tmp="$(mktemp)"
printf '%s ALL=(root) NOPASSWD: %s\n' "$USER_NAME" "$HELPER_DST" > "$tmp"
if sudo visudo -cqf "$tmp"; then
  sudo install -o root -g wheel -m 440 "$tmp" "$SUDOERS"; ok "sudoers rule"
else
  printf '  \033[31m✗\033[0m sudoers entry δεν πέρασε validation — παραλείπεται.\n'
fi
rm -f "$tmp"
sudo touch /var/log/vpn-menubar-helper.log
sudo chmod 644 /var/log/vpn-menubar-helper.log

say "LaunchAgent"
mkdir -p "$(dirname "$AGENT")"
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>            <string>$LABEL</string>
    <key>ProgramArguments</key> <array>
        <string>/Applications/SwiftBar.app/Contents/MacOS/SwiftBar</string>
    </array>
    <key>RunAtLoad</key>        <true/>
    <key>KeepAlive</key>        <dict><key>SuccessfulExit</key><false/></dict>
    <key>ThrottleInterval</key> <integer>10</integer>
    <key>ProcessType</key>      <string>Interactive</string>
</dict>
</plist>
PLIST
plutil -lint "$AGENT" >/dev/null

# Το bootout είναι ασύγχρονο: αν κάνουμε bootstrap πριν ολοκληρωθεί το
# teardown, το launchd απαντά "Bootstrap failed: 5: Input/output error".
# Περιμένουμε να φύγει όντως, και δεν αφήνουμε ένα αποτυχημένο bootstrap
# να ρίξει το script (set -e) — το service μπορεί να είναι ήδη φορτωμένο.
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
for _ in 1 2 3 4 5; do
  launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || break
  sleep 1
done
launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null || true
launchctl kickstart -k "gui/$(id -u)/$LABEL" 2>/dev/null || true

if launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1; then
  ok "ξεκινά σε κάθε login, επανέρχεται σε crash"
else
  printf '  \033[31m✗\033[0m Το LaunchAgent δεν φορτώθηκε. Δοκίμασε:\n'
  printf '     launchctl bootstrap gui/$(id -u) %s\n' "$AGENT"
fi

echo; say "Έτοιμο. Δες τη menu bar."
