# Omarchy WiFi Login

Handle captive portal (WiFi login) pages on public WiFi when using custom DNS
servers (AdGuard, NextDNS, DNSForge, etc).

When you run custom DNS, captive portals on public WiFi networks often break —
the browser can't resolve the portal's domain, so you're stuck unable to accept
the terms. This tool works around it by launching a local SOCKS5 proxy that
resolves DNS via the DHCP-provided DNS server, then opens a browser through that
proxy. No `sudo` required, no system DNS changes, no `/etc/hosts` modifications.
The proxy auto-stops when the portal is accepted.

Designed for [Omarchy](https://omarchy.org) (Arch + Hyprland).

## Install

```bash
git clone https://github.com/jocketocke/omarchy-wifi-login.git
cd omarchy-wifi-login
./install.sh
```

This installs 3 files:

- `~/.local/bin/omarchy-captive-portal` — CLI
- `~/.local/lib/omarchy-captive-portal/captive-proxy.py` — SOCKS5 proxy
- `~/.local/share/applications/wifi-login.desktop` — Walker app launcher entry

After installing, "WiFi Login" will appear in your Walker app launcher.

## Uninstall

```bash
./uninstall.sh
```

## Usage

**Walker app launcher (recommended):** Search for "WiFi Login". That's it.

**CLI:**

```bash
omarchy-captive-portal on                    # Detect portal, start proxy, open browser
omarchy-captive-portal off                   # Stop proxy manually
omarchy-captive-portal status                # Show current state
omarchy-captive-portal debug                 # Full network diagnostics (saves to /tmp/captive-portal-debug.log)
```

## How it works

1. Detects the captive portal redirect URL
2. Reads the DHCP DNS server from the systemd lease file
3. Starts a local SOCKS5 proxy that forwards DNS queries to the DHCP DNS
   server via raw UDP (port 53)
4. Opens Chromium configured to route all traffic through that proxy
5. You accept the portal terms in the browser
6. Proxy auto-stops when it detects the portal is gone (checked every 10s)
7. Your system DNS was never touched

## Requirements

All included with Omarchy by default:

- Linux with systemd-networkd (reads DHCP lease from `/run/systemd/netif/leases/`)
- Python 3.7+ (included with Omarchy)
- Chromium (included with Omarchy)
- `curl`, `notify-send`

## Troubleshooting

**VPN / WireGuard must be off during detection.** If you have a VPN tunnel
running with a default route, the portal detection probes will route through
the tunnel instead of the WiFi network, and detection will fail. Disconnect
your VPN before using this tool, then reconnect after accepting the portal.

**Portal not detected?** Run `omarchy-captive-portal debug` and check
`/tmp/captive-portal-debug.log` for details.

## Repo tools (not installed)

These scripts are included in the repo for development and testing:

### MAC spoofing

Some captive portals track your device by MAC address. Useful for re-testing at
the same location:

```bash
./scripts/mac-spoof random                # Random locally-administered MAC
./scripts/mac-spoof set AA:BB:CC:DD:EE:FF # Specific MAC
./scripts/mac-spoof restore               # Restore original MAC
./scripts/mac-spoof show                  # Show current and original MAC
```

The script saves your original MAC to `/tmp/omarchy-original-mac`. If connected
to WiFi, it disconnects, changes MAC, and reconnects automatically.

## TODO

- **Firefox support** — Firefox doesn't support `--proxy-server` per-instance. Could be solved by creating a temporary Firefox profile with proxy config or using the `MOZ_PROXY` environment variable.
- **Auto-detect VPN interference** — Check if WireGuard/VPN has a default route and warn the user before attempting portal detection.

## License

MIT
