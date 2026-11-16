#!/bin/bash
# Install the xmm7360-linux management stack. Run as root.
set -e
[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo ./install.sh"; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP_USER="${SUDO_USER:-$(logname 2>/dev/null)}"

if [ ! -x /usr/local/bin/xmmrpc ]; then
  echo "WARNING: /usr/local/bin/xmmrpc not found."
  echo "  Build it first: git clone https://github.com/serephus/xmmrpc && cd xmmrpc && cargo build --release"
  echo "  then: sudo install -m0755 target/release/xmmrpc /usr/local/bin/xmmrpc"
fi

echo "[*] scripts -> /usr/local/bin"
install -m0755 "$HERE"/bin/lte-radio "$HERE"/bin/lte-band "$HERE"/bin/lte-signal-json /usr/local/bin/

echo "[*] CLI meter -> desktop user's ~/.local/bin"
if [ -n "$DESKTOP_USER" ]; then
  u_home="$(getent passwd "$DESKTOP_USER" | cut -d: -f6)"
  install -d -o "$DESKTOP_USER" -g "$DESKTOP_USER" "$u_home/.local/bin"
  install -m0755 -o "$DESKTOP_USER" -g "$DESKTOP_USER" "$HERE"/bin/lte-signal "$u_home/.local/bin/"
fi

echo "[*] systemd units"
install -m0644 "$HERE"/systemd/*.service "$HERE"/systemd/*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now lte-signal-monitor.timer

echo "[*] polkit rule (toggle service without a password)"
install -m0644 "$HERE"/polkit/50-xmmrpc.rules /etc/polkit-1/rules.d/

echo "[*] config template"
[ -f /etc/xmmrpc.toml ] || install -m0644 "$HERE"/etc/xmmrpc.toml.example /etc/xmmrpc.toml

echo "[*] KDE plasmoid"
if [ -n "$DESKTOP_USER" ]; then
  u_home="$(getent passwd "$DESKTOP_USER" | cut -d: -f6)"
  dest="$u_home/.local/share/plasma/plasmoids"
  install -d -o "$DESKTOP_USER" -g "$DESKTOP_USER" "$dest"
  cp -r "$HERE"/plasmoid/org.eyrie.ltesignal "$dest/"
  chown -R "$DESKTOP_USER:$DESKTOP_USER" "$dest/org.eyrie.ltesignal"
fi

echo
echo "Done. Edit /etc/xmmrpc.toml (set your APN), then:"
echo "  sudo systemctl start xmmrpc     # connect"
echo "  Add the 'LTE Signal' widget to your panel (Add Widgets)."
