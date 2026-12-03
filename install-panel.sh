#!/usr/bin/env bash
# OpenVPS panel installer. Safe to re-run for upgrades: .env and the database are kept.
#   sudo bash install-panel.sh               asks whether to also install a local node
#   sudo LOCAL_NODE=yes bash install-panel.sh   install the local node without asking
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo."; exit 1; }
SRC="$(cd "$(dirname "$0")" && pwd)"
APP_DIR=/opt/openvps-panel

apt-get update
apt-get install -y python3 python3-venv python3-pip nginx openssl
mkdir -p "$APP_DIR"
if [[ "$SRC" != "$APP_DIR" ]]; then
  cp -a "$SRC/." "$APP_DIR/"
fi
cd "$APP_DIR"
python3 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt

if [[ ! -f .env ]]; then
  SECRET=$(openssl rand -hex 48)
  PASS=$(openssl rand -base64 24)
  cat > .env <<ENV
BRAND_NAME=My VPS Panel
SECRET_KEY=$SECRET
DATABASE_URL=sqlite:////opt/openvps-panel/openvps.db
BOOTSTRAP_ADMIN_EMAIL=admin@localhost
BOOTSTRAP_ADMIN_PASSWORD=$PASS
COOKIE_SECURE=false
ENV
  chmod 600 .env
  echo
  echo "FIRST ADMIN: admin@localhost"
  echo "TEMP PASSWORD: $PASS"
  echo "Save this password now and change it after login."
fi

# Optional: use this same machine as a virtualization node ("local node").
WANT_LOCAL="${LOCAL_NODE:-}"
if [[ -z "$WANT_LOCAL" && -t 0 ]] && ! grep -q '^LOCAL_NODE_TOKEN=' .env; then
  read -rp "Also install a local node on this server (LXC/KVM)? [y/N] " ans
  [[ "$ans" =~ ^[Yy] ]] && WANT_LOCAL=yes
fi
if [[ "$WANT_LOCAL" == "yes" ]] && ! grep -q '^LOCAL_NODE_TOKEN=' .env; then
  LTOKEN=$(openssl rand -hex 32)
  bash "$APP_DIR/install-node.sh" --local --token "$LTOKEN"
  echo "LOCAL_NODE_TOKEN=$LTOKEN" >> .env
fi

cat >/etc/systemd/system/openvps-panel.service <<UNIT
[Unit]
Description=OpenVPS Panel
After=network.target
[Service]
WorkingDirectory=$APP_DIR
EnvironmentFile=$APP_DIR/.env
ExecStart=$APP_DIR/.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080
Restart=always
User=root
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable openvps-panel
systemctl restart openvps-panel
echo "Panel service started. For production, configure Nginx + HTTPS before public access."
echo "Local upstream: http://127.0.0.1:8080"
