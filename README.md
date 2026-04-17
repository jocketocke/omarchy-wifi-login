# WiFi Login (omarchy-captive-portal)

Handle captive portal (WiFi login) pages when using custom DNS servers.

When you run a custom DNS (e.g. AdGuard, NextDNS) on your machine, captive
portals on public WiFi networks often break — the browser can't resolve the
portal's domain, so you're stuck unable to accept the terms.

This tool works around it by launching a local SOCKS5 proxy that resolves DNS
via the DHCP-provided DNS server (bypassing your custom DNS), then opening a
browser pointed at that proxy. No `sudo` required, no system DNS changes, no
`/etc/hosts` modifications. The proxy auto-stops when the portal is accepted.

## How it works

1. Detects the captive portal redirect URL
2. Reads the DHCP DNS server from the systemd lease file
3. Starts a local SOCKS5 proxy that forwards DNS queries to the DHCP DNS
   server via raw UDP (port 53)
4. Opens Chromium configured to route all traffic through that proxy
5. You accept the portal terms in the browser
6. Proxy auto-stops when it detects the portal is gone (checked every 10s)
7. Your system DNS was never touched

## Install

```bash
git clone https://github.com/anomalyco/dns-switch.git
cd dns-switch
./install.sh
```

This installs:
- `~/.local/bin/omarchy-captive-portal` — CLI
- `~/.local/lib/omarchy-captive-portal/captive-proxy.py` — SOCKS5 proxy
- `~/.local/share/applications/wifi-login.desktop` — app launcher entry

## Usage

**App launcher (recommended):** Search for "WiFi Login" in your app launcher.

**CLI:**
```bash
omarchy-captive-portal on                    # Detect portal, start proxy, open browser
omarchy-captive-portal on --browser firefox  # Use a specific browser
omarchy-captive-portal off                   # Stop proxy manually
omarchy-captive-portal status                # Show current state
omarchy-captive-portal debug                 # Full network diagnostics (saves to /tmp/)
```

## Requirements

- Linux with systemd-networkd (reads DHCP lease from `/run/systemd/netif/leases/`)
- Python 3.7+
- Chromium (or Firefox)
- `curl`, `notify-send`

## Waybar widget (optional)

A waybar widget is included in `waybar/` but not installed by default. To add it
manually, copy `waybar/captive-portal.sh` to `~/.config/waybar/scripts/` and add
the `custom/captive-portal` module to your waybar config.

## License

MIT
