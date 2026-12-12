#!/bin/bash
# First-boot setup for a fresh Ubuntu server (Oracle Cloud, Google Cloud, or
# any Ubuntu/Debian VPS). Paste the whole file as:
#   - Oracle Cloud: "Advanced options → Management → Paste cloud-init script"
#   - Google Cloud: "Advanced → Management → Automation → Startup script"
# or run it yourself:  sudo bash deploy/server-setup.sh
#
# Installs packages, Go and uv, clones the repo, and installs and starts the
# WhatsApp bridge service. Then scan the QR (docs/DEPLOY-VPS.md).
# Progress log: /var/log/whatsapp-setup.log
set -euxo pipefail
exec > >(tee -a /var/log/whatsapp-setup.log) 2>&1

REPO_URL="https://github.com/raaahl15/WhatsappBusinesbot.git"
REPO_BRANCH="main"
SRC_DIR="/opt/WhatsappBusinesbot"
DONE_MARKER="/var/lib/whatsapp-setup.done"

# Google Cloud runs startup scripts on every boot: only set up once.
if [ -f "$DONE_MARKER" ]; then
  echo "Setup already done ($DONE_MARKER). Nothing to do."
  exit 0
fi

export DEBIAN_FRONTEND=noninteractive
# cloud-init / startup scripts may run without HOME; Go needs it for caches
export HOME=/root
apt-get update
apt-get install -y git build-essential ffmpeg curl tmux

# Small machines (e.g. 1 GB RAM: GCP e2-micro, Oracle E2.1.Micro): add swap
# so the Go build doesn't run out of memory.
# Not fatal: container-based VPS (OpenVZ/LXC) often don't allow swap.
if [ "$(awk '/MemTotal/ {print $2}' /proc/meminfo)" -lt 2000000 ] && [ ! -f /swapfile ]; then
  if fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile; then
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  else
    echo "WARNING: could not enable swap (container VPS?). Continuing without it."
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
  fi
fi

# Go (latest release, matching the CPU)
case "$(uname -m)" in
  aarch64) GOARCH=arm64 ;;
  x86_64)  GOARCH=amd64 ;;
  *) echo "Unsupported CPU $(uname -m)"; exit 1 ;;
esac
GOVERSION="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -n1)"
curl -fsSL "https://go.dev/dl/${GOVERSION}.linux-${GOARCH}.tar.gz" -o /tmp/go.tgz
rm -rf /usr/local/go && tar -C /usr/local -xzf /tmp/go.tgz && rm /tmp/go.tgz
echo 'export PATH=$PATH:/usr/local/go/bin' > /etc/profile.d/go.sh
export PATH="$PATH:/usr/local/go/bin"
go version

# uv, system-wide (runs the MCP server for any login user)
curl -LsSf https://github.com/astral-sh/uv/releases/latest/download/uv-installer.sh | env UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh
uv --version

# Code
if [ ! -d "$SRC_DIR/.git" ]; then
  git clone --branch "$REPO_BRANCH" "$REPO_URL" "$SRC_DIR"
fi

# Bridge service (builds to /opt/whatsapp-mcp, starts whatsapp-bridge)
"$SRC_DIR/deploy/install.sh"

# Let existing normal login users (e.g. "ubuntu" on Oracle) read the message DB.
# On Google Cloud your user is created at first SSH: run
#   sudo usermod -aG whatsapp $USER   then log in again.
for u in $(awk -F: '$3 >= 1000 && $3 < 60000 {print $1}' /etc/passwd); do
  usermod -aG whatsapp "$u"
done

touch "$DONE_MARKER"
echo "WHATSAPP SETUP DONE"
