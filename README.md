# xmm7360-linux

Get the **Intel XMM7360 / Fibocom L850-GL** LTE modem working on modern Linux —
with a reliable on/off switch, a KDE Plasma panel widget, and automatic band
optimization. Built and tested on a ThinkPad X1 Carbon 6th gen (Parrot/Debian,
KDE Plasma 6, kernel 7.x).

This modem is notoriously painful on Linux because it only speaks a proprietary
RPC protocol (no MBIM/QMI) and **ModemManager refuses it** ("Intel XMM7360 in
RPC mode not supported"). This project drives it directly over the in-tree
`iosm` driver's RPC port using the userspace [`xmmrpc`](https://github.com/serephus/xmmrpc)
tool, and wraps it in reliable management scripts.

## What's here

| Path | What |
|---|---|
| `bin/lte-radio` | on/off backing: `on` = FLR reset + connect, `off` = radio off. |
| `bin/lte-band` | band control: `fast` / `auto` / `optimize` (auto-find fastest) / `show`. |
| `bin/lte-signal` | CLI signal meter (RSRP/RSRQ/SNR/band) from the AT port. |
| `bin/lte-signal-json` | root poller → `/run/lte-signal.json` for the widget. |
| `systemd/xmmrpc.service` | `start` = radio on + connect, `stop` = radio off. |
| `systemd/lte-signal-monitor.{service,timer}` | refresh the widget's status file. |
| `etc/xmmrpc.toml.example` | APN + routing/DNS config. |
| `polkit/50-xmmrpc.rules` | let the desktop user toggle the service without a password. |
| `plasmoid/org.eyrie.ltesignal/` | KDE Plasma 6 panel widget (signal + on/off switch). |
| `docs/notes.md` | the full technical story and every gotcha. |

## The two hard-won findings

1. **Only a PCIe function-level reset (FLR) safely resets this modem.** `modprobe`
   reloads, PCI remove/rescan, and `AT+CFUN` cycling all either leave a *stale
   dead bearer* (same IP, 100% packet loss) or crash the firmware into
   `PORT open refused, phase A-CD_READY`. `echo 1 > /sys/bus/pci/devices/<BDF>/reset`
   (with `iosm` unloaded) is a real hardware reset and recovers it every time.
   `lte-radio on` uses it, so the on/off switch is reliable.

2. **The modem auto-picks the *slowest* band.** It selects low-band B12 (700 MHz)
   for signal strength, but that's a narrow, congested 5 MHz carrier (~2.5 Mbps
   here). Locking to mid-band **B66** gave **~15–22 Mbps (≈8×)**. `lte-band optimize`
   measures every band and locks the fastest automatically.

## Install

Requires: the in-tree `iosm` driver (mainline kernel ≥ 5.18), `lspci`, `python3`,
and a built `xmmrpc` binary at `/usr/local/bin/xmmrpc`
(build from https://github.com/serephus/xmmrpc — needs a recent Rust toolchain).

```sh
sudo ./install.sh      # installs scripts, systemd units, polkit rule, config
# then, as your desktop user:
cp etc/xmmrpc.toml.example /tmp/ && sudoedit /etc/xmmrpc.toml   # set your APN
# add the Plasma widget: right-click panel → Add Widgets → "LTE Signal"
```

## Use

```sh
sudo systemctl start xmmrpc     # radio on + connect   (or flip the panel switch)
sudo systemctl stop  xmmrpc     # radio off
lte-signal                      # one-shot signal readout
sudo lte-band optimize          # find & lock the fastest band (re-run after moving)
sudo lte-band fast|auto|show    # B66+B4 / all bands / show current lock
```

The modem is **not** enabled at boot by default (the radio stays off until you
turn it on). With it on, wifi stays primary and cellular is an automatic failover.

## Uninstall

```sh
sudo ./uninstall.sh
```

## Credits / license

Driver RPC tool: [`serephus/xmmrpc`](https://github.com/serephus/xmmrpc) (its own
license). The in-tree `iosm` driver is mainline Linux. The scripts, systemd
units, polkit rule, and Plasma widget in this repo are MIT-licensed (see LICENSE).
