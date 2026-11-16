# Technical notes — XMM7360 / L850-GL on Linux

Hardware: Intel XMM7360 (Fibocom L850-GL), PCI `8086:7360` subsys `8086:0020`,
driven by the mainline in-tree `iosm` driver, which exposes:

- `wwan0` net device
- `/dev/wwan0at0`, `/dev/wwan0at1` — AT command ports
- `/dev/wwan0xmmrpc0` — the proprietary RPC control port

## Why not ModemManager

The L850-GL never exposes an MBIM/QMI control port (hardware fact). ModemManager
1.24 recognizes the device but refuses it:

```
creating modem with plugin 'Intel' and '4' ports (8086:8086:7360)
couldn't create modem …: Intel XMM7360 in RPC mode not supported
```

RPC support only landed in ModemManager's unreleased 1.25 dev branch and is flaky
to build. So we drive the RPC port directly with userspace `xmmrpc`
(serephus/xmmrpc, a Rust rewrite that uses the in-tree iosm driver — no
out-of-tree kernel module).

## The reset problem (the big one)

This modem's firmware **cannot survive soft resets**:

- `modprobe -r iosm; modprobe iosm` → reconnect gets a **stale PDP context**:
  `wwan0` gets an IP (often the *same* one), but **0% of data passes**.
- PCI remove/rescan (`/sys/bus/pci/.../remove` + `/rescan`) → device often doesn't
  re-enumerate.
- `AT+CFUN=0→1` / `AT+CGATT=0` cycling → eventually **crashes the firmware** into
  `iosm 0000:03:00.0: PORT open refused, phase A-CD_READY`, after which the ports
  throw `Input/output error` and nothing works until recovery.

**The one reset that works: a PCIe function-level reset (FLR).**

```sh
modprobe -r iosm
sleep 1
echo 1 > /sys/bus/pci/devices/0000:03:00.0/reset   # BDF from: lspci -D -d 8086:7360
sleep 2
modprobe iosm
# wait for /dev/wwan0xmmrpc0, then run xmmrpc
```

FLR is a real power-cycle of just the PCIe function. It recovers the crashed
`A-CD_READY` state AND gives a fresh working bearer every time. `lte-radio on`
does exactly this. (`devcoredump` is `disabled` on this box, so there's no
coredump-clear recovery path — FLR or a full reboot are the options.)

Consequence: **do not build any toggle on `CFUN`/`modprobe` cycling.** `off` can
use `AT+CFUN=0` (radio power-down) safely because the next `on` does an FLR that
cleans up whatever state that left.

## Band optimization

The modem auto-selects the band with the strongest signal — which is **low-band
B12 (700 MHz)** indoors. But T-Mobile's B12 here is a narrow 5 MHz carrier and
congested. Per-band download sweep (lock via `AT+XACT`, FLR-reconnect, measure):

| Band | Download |
|---|---|
| B12 (auto-pick) | 2.56 Mbps |
| B2  | 2.90 Mbps |
| B4  | 10.08 Mbps |
| B66 | 14.96–21.9 Mbps |

Mid-band B66 (AWS-3) is **~6–8× faster** (wider carrier; carrier aggregation
`5+10 MHz` engages). Lock it with:

```
AT+XACT=4,2,1,166   # LTE band code = 100 + band number; 166 = B66, 104 = B4, 112 = B12
```

`AT+XACT` settings live in the modem's NV and **survive FLR and reboots**.
`lte-band optimize` automates the whole sweep and locks the fastest band.

Trade-off: a single-band lock has no fallback — if you move somewhere with only
B12 coverage, run `lte-band auto` to re-enable all bands.

## Signal readout quirk

`AT+CSQ` / `AT+CESQ` / `AT+XCESQ` return `99/255` ("not detectable") on this
firmware. Real serving-cell measurements come from `AT+XMCI=1` (serving line type
4): RSRP dBm = index − 141, RSRQ dB = index/2 − 19.5, SNR already dB. Band comes
from `AT+XCCINFO?` field 5 (= 100 + band) or the EARFCN. `lte-signal` decodes all
of this.

## Routing / DNS (automatic failover)

With `default_route = true`, `metric = 1000`, `write_resolv = true` in the config,
connecting installs a default route via `wwan0` at metric 1000 (so your wifi's
lower-metric default stays primary) and appends the modem's DNS to
`/etc/resolv.conf`. Kill wifi and traffic falls over to LTE automatically with
working name resolution.

## MTU

Path MTU is a clean 1500 (DF-bit pings up to 1472-byte payload pass with no
fragmentation). No MTU tuning needed.
