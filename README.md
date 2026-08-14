# macos-vpn-menubar

A menu bar indicator and toggle for macOS VPN connections, built on
[SwiftBar](https://swiftbar.app). Shows connection state at a glance,
connects/disconnects in one click, and can flip between **split** and
**full tunnel** on the fly.

Written because the built-in `VPN.menu` extra on macOS 26 barely
distinguishes connected from disconnected.

> The menu UI is in Greek. Everything else — config, code, this document —
> is language-neutral; the strings live at the bottom of `plugin/vpn.3s.sh`
> if you want to change them.

## Install

```bash
git clone https://github.com/vasiels/macos-vpn-menubar.git
cd macos-vpn-menubar
./install.sh          # NOT with sudo — it asks on its own, once
```

Installs SwiftBar via Homebrew if missing, drops the plugin in
`~/.config/swiftbar-plugins`, installs the root helper, and registers a
LaunchAgent so it survives logout and reboot.

## What it shows

| Menu bar | Meaning |
|---|---|
| grey open lock | Disconnected |
| **green** lock + name | Connected, **split tunnel** |
| **blue** shield + `NAME FULL` | Connected, **full tunnel** |
| orange spinner | Connecting / Disconnecting |

The dropdown adds the VPN IP, the interface, which subnets actually route
through the tunnel, which interface your internet leaves from, and the
connect/disconnect and tunnel-mode actions. Refreshes every 3 seconds.

## Which VPN?

Nothing is hardcoded. The plugin picks the first enabled service reported
by `scutil --nc list`. To pin a specific one:

```bash
mkdir -p ~/.config/vpn-menubar
echo 'VPN_NAME="My VPN"' > ~/.config/vpn-menubar/config
```

That file is gitignored.

## Full vs split tunnel

Full tunnel adds the classic `0.0.0.0/1` + `128.0.0.0/1` routes over the
VPN interface, which outrank the default route. Three things to know:

1. **Runtime only.** No config file is touched. Any reconnect or reboot
   returns you to split tunnel. That is deliberate — it is the safety net.
2. **Auto-revert.** If there is no internet after enabling (the server does
   not NAT your traffic), the helper puts split tunnel back within ~6s.
3. **DNS is left alone.** Queries still go through your normal resolver.
   Routing DNS through the tunnel too needs separate configuration.

For a *permanent* full tunnel, use System Settings → Network → your VPN →
(i) → Options → *Send all traffic over VPN connection*.

## Gotcha: `networksetup`, not `scutil`

`scutil --nc start "<name>"` does **not** connect an L2TP/IPSec service.
It fails with:

```
L2TP: incorrect user shared secret found.
```

It lacks the context to read the IPSec shared secret from the keychain.
`networksetup -connectpppoeservice` connects fine, so that is what the
plugin uses. `scutil` is still used to *read* status, where it works well.

This cost an afternoon to track down; it is the main reason this repo
exists.

## Helper security

The helper runs as root without a password
(`/etc/sudoers.d/vpn-menubar-helper`), so its input is tightly constrained:

* the interface must match `ppp[0-9]` or `utun[0-9]{1,2}`,
* **and** must belong to a VPN service that is connected *right now* —
  verified live against `scutil`, never trusted from the caller.

The helper takes no service name as an argument; it discovers ownership
itself. The most it can do is add or remove two routes on an active VPN
interface. Rejections are logged to `/var/log/vpn-menubar-helper.log`.

## Layout

```
plugin/vpn.3s.sh          SwiftBar plugin  → ~/.config/swiftbar-plugins/
helper/vpn-menubar-helper root helper      → /usr/local/sbin/
install.sh / uninstall.sh
```

## Handy

```bash
scutil --nc list                                  # available services
scutil --nc status "<name>"                       # state (read-only, fine)
networksetup -connectpppoeservice "<name>"        # connect
networksetup -disconnectpppoeservice "<name>"     # disconnect
scutil <<< "show State:/Network/Global/IPv4"      # which interface is primary
netstat -rn -f inet | grep -E '^(default|0/1|128)'
tail -f /var/log/vpn-menubar-helper.log
```

## License

MIT
