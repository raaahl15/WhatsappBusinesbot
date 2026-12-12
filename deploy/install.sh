#!/usr/bin/env bash
# Install or update the WhatsApp bridge as a systemd service.
# Run from the repository root on the VPS:  sudo ./deploy/install.sh
set -euo pipefail

APP_DIR=/opt/whatsapp-mcp
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan dengan sudo: sudo ./deploy/install.sh" >&2
  exit 1
fi
export PATH="$PATH:/usr/local/go/bin"
command -v go >/dev/null || { echo "Go belum terpasang (lihat docs/DEPLOY-VPS.md)" >&2; exit 1; }

id whatsapp >/dev/null 2>&1 || useradd --system --create-home --home-dir /var/lib/whatsapp --shell /usr/sbin/nologin whatsapp

mkdir -p "$APP_DIR"
# Copy code; never touch an existing store/ (login keys + messages)
cp -r "$REPO_DIR/whatsapp-bridge" "$REPO_DIR/whatsapp-mcp-server" "$APP_DIR/"
mkdir -p "$APP_DIR/whatsapp-bridge/store"

echo "Build bridge..."
(cd "$APP_DIR/whatsapp-bridge" && CGO_ENABLED=1 go build -o whatsapp-bridge .)

chown -R whatsapp:whatsapp "$APP_DIR"
chmod 750 "$APP_DIR/whatsapp-bridge/store"

install -m 644 "$REPO_DIR/deploy/whatsapp-bridge.service" /etc/systemd/system/whatsapp-bridge.service
systemctl daemon-reload
systemctl enable whatsapp-bridge
systemctl restart whatsapp-bridge

echo
echo "Selesai. Lihat log (dan QR saat login pertama):"
echo "  sudo journalctl -u whatsapp-bridge -f"
