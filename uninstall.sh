#!/bin/bash
# Remove the xmm7360-linux management stack. Run as root. Leaves the xmmrpc
# binary and the mainline iosm driver in place.
set -e
[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo ./uninstall.sh"; exit 1; }
DESKTOP_USER="${SUDO_USER:-$(logname 2>/dev/null)}"

systemctl disable --now xmmrpc.service 2>/dev/null || true
systemctl disable --now lte-signal-monitor.timer 2>/dev/null || true
rm -f /etc/systemd/system/xmmrpc.service \
      /etc/systemd/system/lte-signal-monitor.service \
      /etc/systemd/system/lte-signal-monitor.timer
systemctl daemon-reload

rm -f /usr/local/bin/lte-radio /usr/local/bin/lte-band /usr/local/bin/lte-signal-json
rm -f /etc/polkit-1/rules.d/50-xmmrpc.rules
# /etc/xmmrpc.toml left in place (it's your config)

if [ -n "$DESKTOP_USER" ]; then
  u_home="$(getent passwd "$DESKTOP_USER" | cut -d: -f6)"
  rm -f "$u_home/.local/bin/lte-signal"
  rm -rf "$u_home/.local/share/plasma/plasmoids/org.eyrie.ltesignal"
fi

echo "Removed. (xmmrpc binary and iosm driver left in place; delete /etc/xmmrpc.toml manually if you want.)"
