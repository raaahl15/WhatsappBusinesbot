#!/bin/bash
# Cloud-init user data for an Oracle Cloud (Always Free) Ubuntu instance.
# Paste this whole file into "Show advanced options → Management →
# Paste cloud-init script" when creating the instance. It installs everything
# and starts the WhatsApp bridge service; then scan the QR (see
# docs/DEPLOY-VPS.md, section "Oracle Cloud").
# Progress log on the instance: /var/log/whatsapp-setup.log
set -euxo pipefail
exec > >(tee -a /var/log/whatsapp-setup.log) 2>&1

REPO_URL="https://github.com/raaahl15/WhatsappBusinesbot.git"
REPO_BRANCH="main"
LOGIN_USER="ubuntu"
HOME_DIR="/home/${LOGIN_USER}"

export DEBIAN_FRONTEND=noninteractive
# cloud-init may run without HOME; Go needs it for its caches
export HOME=/root
apt-get update
apt-get install -y git build-essential ffmpeg curl tmux

# Small instances (e.g. VM.Standard.E2.1.Micro, 1 GB RAM): add swap so the
# Go build doesn't run out of memory.
if [ "$(awk '/MemTotal/ {print $2}' /proc/meminfo)" -lt 2000000 ] && [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# Go (latest release, matching CPU: Ampere A1 = arm64, E2 Micro = amd64)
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

# uv for the login user (runs the MCP server)
sudo -u "$LOGIN_USER" -H bash -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'

# Code
if [ ! -d "${HOME_DIR}/WhatsappBusinesbot" ]; then
  sudo -u "$LOGIN_USER" -H git clone --branch "$REPO_BRANCH" "$REPO_URL" "${HOME_DIR}/WhatsappBusinesbot"
fi

# Bridge service (builds to /opt/whatsapp-mcp, starts whatsapp-bridge)
cd "${HOME_DIR}/WhatsappBusinesbot"
./deploy/install.sh

# Let the login user read the message DB for the MCP server
usermod -aG whatsapp "$LOGIN_USER"

echo "WHATSAPP SETUP DONE"
