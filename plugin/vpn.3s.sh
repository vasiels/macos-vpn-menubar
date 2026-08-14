#!/bin/bash
#
# <swiftbar.title>VPN</swiftbar.title>
# <swiftbar.version>1.0</swiftbar.version>
# <swiftbar.desc>Menu bar status + toggle για macOS VPN services, με γρήγορο full-tunnel switch.</swiftbar.desc>
# <swiftbar.dependencies>scutil,networksetup,netstat</swiftbar.dependencies>
# <swiftbar.hideAbout>true</swiftbar.hideAbout>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>true</swiftbar.hideLastUpdated>
# <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
# <swiftbar.hideSwiftBar>true</swiftbar.hideSwiftBar>

export PATH="/usr/sbin:/sbin:/usr/bin:/bin:$PATH"

HELPER="/usr/local/sbin/vpn-menubar-helper"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/vpn-menubar/config"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

# Το όνομα του VPN service: από config αν υπάρχει, αλλιώς το πρώτο
# ενεργό service που αναφέρει το scutil. Τίποτα δεν είναι hardcoded.
VPN_NAME=""
# shellcheck source=/dev/null
[ -r "$CONFIG" ] && . "$CONFIG"
[ -n "$VPN_NAME" ] || VPN_NAME="$(scutil --nc list 2>/dev/null | awk -F'"' '/^\*/{print $2; exit}')"

C_ON="#30d158"; C_FULL="#0a84ff"; C_OFF="#8e8e93"; C_WAIT="#ff9f0a"; C_DIM="#8e8e93"

# ---- actions ---------------------------------------------------------------
case "${1:-}" in
  connect)
      # ΟΧΙ scutil --nc start: για L2TP/IPSec δεν έχει το context να διαβάσει
      # το shared secret από το keychain ("incorrect user shared secret
      # found"). Το networksetup συνδέει κανονικά. Δες README.
      networksetup -connectpppoeservice "$VPN_NAME"; exit 0 ;;
  disconnect)
      networksetup -disconnectpppoeservice "$VPN_NAME" 2>/dev/null \
        || scutil --nc stop "$VPN_NAME"; exit 0 ;;
  full-on)  sudo -n "$HELPER" on  "$2"; exit 0 ;;
  full-off) sudo -n "$HELPER" off "$2"; exit 0 ;;
  settings) open "x-apple.systempreferences:com.apple.Network-Settings.extension"; exit 0 ;;
esac

# ---- state -----------------------------------------------------------------
if [ -z "$VPN_NAME" ]; then
  echo "VPN? | sfimage=exclamationmark.triangle color=$C_WAIT"
  echo "---"
  echo "Δεν βρέθηκε VPN service | color=$C_DIM"
  echo "Φτιάξε ένα στο Network Settings, ή όρισε | color=$C_DIM"
  echo "VPN_NAME στο $CONFIG | color=$C_DIM font=Menlo size=11"
  echo "Network Settings… | bash='$SELF' param1=settings terminal=false"
  exit 0
fi

raw="$(scutil --nc status "$VPN_NAME" 2>/dev/null)"
state="$(printf '%s\n' "$raw" | head -1 | tr -d '\r')"
iface="$(printf '%s\n' "$raw" | awk '/InterfaceName[[:space:]]*:/{print $3; exit}')"
vpnip="$(printf '%s\n' "$raw" | awk '/Addresses[[:space:]]*:/{getline; print $3; exit}')"

full=0
if [ -n "$iface" ] && netstat -rn -f inet 2>/dev/null \
   | awk -v i="$iface" '$1=="0/1"{for(j=2;j<=NF;j++) if($j==i) f=1} END{exit !f}'; then
  full=1
fi

primary="$(scutil <<< "show State:/Network/Global/IPv4" 2>/dev/null | awk '/PrimaryInterface/{print $3; exit}')"

helper_ok=0
if [ -x "$HELPER" ] && sudo -n -l "$HELPER" >/dev/null 2>&1; then helper_ok=1; fi

# ---- menu bar --------------------------------------------------------------
case "$state" in
  Connected)
    if [ "$full" = 1 ]; then echo "$VPN_NAME FULL | sfimage=lock.shield.fill color=$C_FULL sfsize=13"
    else                     echo "$VPN_NAME | sfimage=lock.fill color=$C_ON sfsize=13"; fi ;;
  Connecting|Disconnecting)
    echo "${state}… | sfimage=arrow.triangle.2.circlepath color=$C_WAIT sfsize=13" ;;
  *)
    echo " | sfimage=lock.open color=$C_OFF sfsize=13" ;;
esac

echo "---"

case "$state" in
  Connected)
    echo "Συνδεδεμένος: $VPN_NAME | color=$C_ON sfimage=checkmark.circle.fill"
    [ -n "$vpnip" ] && echo "VPN IP: $vpnip | color=$C_DIM font=Menlo size=12"
    [ -n "$iface" ] && echo "Interface: $iface | color=$C_DIM font=Menlo size=12"
    echo "---"
    if [ "$full" = 1 ]; then
      echo "Tunnel: FULL — όλο το traffic | color=$C_FULL sfimage=globe"
    else
      # τα πραγματικά subnets που δρομολογούνται μέσα, όχι hardcoded
      nets="$(netstat -rn -f inet 2>/dev/null | awk -v i="$iface" \
              '$NF==i && $1!="default" && $1!="0/1" && $1!="128.0/1" && $1 !~ /^(224|255)/ {print $1}' \
              | head -4 | paste -sd' ' -)"
      echo "Tunnel: SPLIT | color=$C_DIM sfimage=arrow.triangle.branch"
      [ -n "$nets" ] && echo "Μέσα από VPN: $nets | color=$C_DIM font=Menlo size=11"
      echo "Internet από: ${primary:-?} | color=$C_DIM font=Menlo size=11"
    fi
    if [ "$helper_ok" = 1 ] && [ -n "$iface" ]; then
      if [ "$full" = 1 ]; then
        echo "Γύρνα σε Split tunnel | bash='$SELF' param1=full-off param2=$iface terminal=false refresh=true sfimage=arrow.triangle.branch"
      else
        echo "Γύρνα σε Full tunnel | bash='$SELF' param1=full-on param2=$iface terminal=false refresh=true sfimage=globe"
      fi
    else
      echo "Full-tunnel toggle: μη διαθέσιμο | color=$C_DIM sfimage=lock.slash"
      echo "-- τρέξε το install.sh | color=$C_DIM"
    fi
    echo "---"
    echo "Αποσύνδεση | bash='$SELF' param1=disconnect terminal=false refresh=true sfimage=xmark.circle" ;;
  Connecting|Disconnecting)
    echo "${state}… | color=$C_WAIT"
    echo "---"
    echo "Ακύρωση | bash='$SELF' param1=disconnect terminal=false refresh=true sfimage=xmark.circle" ;;
  *)
    echo "Αποσυνδεδεμένος: $VPN_NAME | color=$C_DIM sfimage=circle"
    echo "Internet από: ${primary:-?} | color=$C_DIM font=Menlo size=11"
    echo "---"
    echo "Σύνδεση | bash='$SELF' param1=connect terminal=false refresh=true sfimage=bolt.horizontal.circle" ;;
esac

echo "---"
echo "Network Settings… | bash='$SELF' param1=settings terminal=false sfimage=gearshape"
echo "Refresh | refresh=true sfimage=arrow.clockwise"
