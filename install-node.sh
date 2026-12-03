#!/usr/bin/env bash
# OpenVPS node installer.
#   sudo bash install-node.sh                      interactive (remote node, listens on all interfaces)
#   sudo bash install-node.sh --local --token T    node on the same machine as the panel (listens on 127.0.0.1 only)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo."; exit 1; }

TOKEN=""; BIND="0.0.0.0"; LOCAL=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --token) TOKEN="${2:-}"; shift 2 ;;
    --local) LOCAL=1; BIND="127.0.0.1"; shift ;;
    --bind)  BIND="${2:-}"; shift 2 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

SRC="$(cd "$(dirname "$0")" && pwd)"
apt-get update
apt-get install -y python3 python3-venv python3-pip lxc libvirt-daemon-system libvirt-clients qemu-utils virtinst curl iptables iproute2
# SSHX provides collaborative browser terminal links (uses the hosted sshx.io relay).
curl -fsSL https://sshx.io/get | sh || echo "Warning: SSHX install failed; the browser terminal will be unavailable."

NODE_DIR=/opt/openvps-node
mkdir -p "$NODE_DIR" /var/lib/openvps-node
cp -a "$SRC/node/." "$NODE_DIR/"
python3 -m venv "$NODE_DIR/.venv"
"$NODE_DIR/.venv/bin/pip" install -r "$NODE_DIR/requirements.txt"

if [[ -z "$TOKEN" && -f /etc/openvps-node.env ]]; then
  TOKEN="$(grep -E '^NODE_TOKEN=' /etc/openvps-node.env | cut -d= -f2- || true)"
fi
if [[ -z "$TOKEN" ]]; then
  read -rp "Node agent token (generate with: openssl rand -hex 32): " TOKEN
fi
[[ ${#TOKEN} -ge 32 ]] || { echo "Token must be at least 32 characters"; exit 1; }

cat >/etc/openvps-node.env <<ENV
NODE_TOKEN=$TOKEN
KVM_IMAGE_ROOT=/var/lib/libvirt/images/templates
NODE_STATE_DIR=/var/lib/openvps-node
# NODE_PUBLIC_IFACE=eth0
ENV
chmod 600 /etc/openvps-node.env

# Needed for port forwards and public IPs (NAT).
echo "net.ipv4.ip_forward=1" >/etc/sysctl.d/99-openvps.conf
sysctl -p /etc/sysctl.d/99-openvps.conf >/dev/null || true

cat >/etc/systemd/system/openvps-node.service <<UNIT
[Unit]
Description=OpenVPS Node Agent
After=network.target libvirtd.service
[Service]
WorkingDirectory=$NODE_DIR
EnvironmentFile=/etc/openvps-node.env
Environment=PATH=/root/.local/bin:/root/.cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ExecStart=$NODE_DIR/.venv/bin/uvicorn agent:app --host $BIND --port 9090
Restart=always
User=root
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable openvps-node
systemctl restart openvps-node

echo "Node agent installed on $BIND:9090."
if [[ $LOCAL -eq 1 ]]; then
  echo "Local mode: reachable only from this machine. In the panel use Nodes > Add local node."
else
  echo "Firewall port 9090 to the panel's private IP only. Never expose it to the public internet."
fi
