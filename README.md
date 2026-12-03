# OpenVPS Panel 0.3

A self-hosted control panel for LXC and KVM servers. It manages nodes (including a local node), custom-sized VPS creation, a public IP pool, port forwarding, free-VPS controls, health monitoring, themes and a command finder.

- **Panel**: web UI and API (FastAPI + SQLite), listens on `127.0.0.1:8080` behind Nginx.
- **Node agent**: small API on each machine that runs the servers (LXC and/or KVM), listens on port `9090`.
- A **local node** means the panel and the agent run on the same machine.

## Requirements

- Ubuntu 22.04 / 24.04 or Debian 12, with root (sudo) access
- A public IP and, for HTTPS, a domain pointing at the panel server
- For KVM: hardware virtualization (`/dev/kvm` must exist); most cloud VMs do not allow this, so use LXC there
- For public IPs: addresses your provider routes to the node

## 1. Get the code

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/snbla607-dot/openvps-panel0.3.git
cd openvps-panel0.3
```

## 2. Install the panel

```bash
sudo bash install-panel.sh
```

The installer will:

1. Install Python, Nginx and OpenSSL, and copy the panel to `/opt/openvps-panel`
2. Create a virtualenv and install the dependencies
3. Create `/opt/openvps-panel/.env` with a random `SECRET_KEY` and a first admin
4. Ask: **"Also install a local node on this server (LXC/KVM)? [y/N]"**
5. Create and start the `openvps-panel` systemd service

**Save the admin login printed at the end** (`admin@localhost` and a temporary password). Change the password after your first sign-in under **Account**.

To install the local node without being asked:

```bash
sudo LOCAL_NODE=yes bash install-panel.sh
```

The panel is now running on `http://127.0.0.1:8080`. Continue with step 5 to expose it safely.

## 3. Add a node

### Option A: local node (same machine as the panel)

If you answered **yes** in step 2, it is already registered. Open **Nodes** and press **Check**.

If you answered no, install it now:

```bash
sudo bash install-node.sh --local --token "$(openssl rand -hex 32)"
```

Then in the panel go to **Nodes → Add local node**. Leave the token empty; the panel reads it from `/etc/openvps-node.env`.

### Option B: remote node (another machine)

On the **node** machine:

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/snbla607-dot/openvps-panel0.3.git
cd openvps-panel0.3
sudo bash install-node.sh
```

Enter a token when asked (generate one with `openssl rand -hex 32`, at least 32 characters). Then allow only the panel to reach the agent:

```bash
sudo ufw allow from PANEL_IP to any port 9090 proto tcp
```

In the panel go to **Nodes → Add remote node** and enter:

| Field | Value |
|---|---|
| Panel-to-node address | The node's IP or DNS name the panel can reach |
| Agent port | `9090` |
| Agent token | The same token you used on the node |
| Public host for customers | Hostname or IP customers will SSH to |

> Never expose port 9090 to the public internet. The agent runs as root.

### After adding a node

1. Press **Check**. It should report online with CPU and RAM.
2. Press **Auto caps** to limit allocations to the machine's hardware (4x CPU, 90% RAM, 90% disk), or edit the caps yourself.
3. If you use public IPs or port forwards, press **Sync network** once.

## 4. Prepare KVM (optional)

LXC works out of the box. For KVM, put cloud images on the node named like this:

```bash
sudo mkdir -p /var/lib/libvirt/images/templates
cd /var/lib/libvirt/images/templates
sudo wget -O ubuntu-24.04.qcow2 https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
```

Supported names: `ubuntu-24.04`, `ubuntu-22.04`, `ubuntu-20.04`, `debian-13`, `debian-12`, `debian-11` (each ending in `.qcow2`). Check that KVM works with `virt-host-validate`.

## 5. Put the panel behind HTTPS

Replace `panel.example.com` with your domain.

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo tee /etc/nginx/sites-available/openvps-panel >/dev/null <<'EOF'
server {
    listen 80;
    server_name panel.example.com;
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 900s;
    }
}
EOF
sudo ln -sf /etc/nginx/sites-available/openvps-panel /etc/nginx/sites-enabled/openvps-panel
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d panel.example.com
```

Then turn on secure cookies:

```bash
sudo sed -i 's/^COOKIE_SECURE=.*/COOKIE_SECURE=true/' /opt/openvps-panel/.env
sudo systemctl restart openvps-panel
```

The long `proxy_read_timeout` matters: the first LXC image download can take several minutes.

## 6. Firewall

```bash
sudo ufw allow 22/tcp
sudo ufw allow 80,443/tcp
sudo ufw allow 20000:40000/tcp    # port-forward range (match Panel settings)
sudo ufw allow 20000:40000/udp
sudo ufw enable
```

If you change the port range under **Panel settings → Ports**, change the firewall rules to match.

## 7. First steps in the panel

1. Sign in at `https://panel.example.com` and change your password (**Account**).
2. **Nodes**: add and check a node (step 3).
3. **IP pool** (optional): add your public IPs, for example `203.0.113.10-20` or `203.0.113.0/28`.
4. **Panel settings**: set the free-VPS limits, port range and default theme.
5. **All servers → Create server**: pick the owner, node, OS, CPU, RAM and disk.

## Configuration

Settings live in `/opt/openvps-panel/.env`. Restart after editing: `sudo systemctl restart openvps-panel`.

| Variable | Purpose |
|---|---|
| `SECRET_KEY` | Session signing key, at least 32 random characters. Required. |
| `BRAND_NAME` | Default panel name (can be overridden in Panel settings) |
| `DATABASE_URL` | SQLite path by default |
| `BOOTSTRAP_ADMIN_EMAIL` / `BOOTSTRAP_ADMIN_PASSWORD` | Used only when no admin exists yet |
| `COOKIE_SECURE` | Set to `true` once you use HTTPS |
| `LOCAL_NODE_TOKEN` | Set automatically when a local node is installed |

Node agent settings are in `/etc/openvps-node.env` (`NODE_TOKEN`, optional `NODE_PUBLIC_IFACE` if the auto-detected network interface is wrong).

## Everyday commands

```bash
sudo systemctl status openvps-panel --no-pager     # panel status
sudo journalctl -u openvps-panel -f                # panel logs
sudo systemctl status openvps-node --no-pager      # node agent status
sudo journalctl -u openvps-node -f                 # node agent logs
curl -s http://127.0.0.1:8080/api/health           # panel health
curl -s http://127.0.0.1:9090/health               # agent health (on the node)
```

The panel also has a searchable **Command finder** page with many more.

## Upgrade

```bash
sudo cp /opt/openvps-panel/openvps.db ~/openvps-backup-$(date +%F).db
cd openvps-panel0.3 && git pull
sudo bash install-panel.sh        # keeps .env and the database
sudo bash install-node.sh         # on each node, and reuse the existing token when asked
```

New database columns are added automatically.

## Troubleshooting

| Problem | Check |
|---|---|
| Panel will not start | `journalctl -u openvps-panel -n 50`. Usually `SECRET_KEY` is missing or too short, or no admin is configured in `.env`. |
| Node shows offline | `systemctl status openvps-node` on the node, the token matches on both sides, and port 9090 is reachable from the panel. |
| "Token rejected by agent" | The token in the panel differs from `NODE_TOKEN` in `/etc/openvps-node.env`. Edit the node and set a new token. |
| Server has no internal IP | `sudo systemctl restart lxc-net`, then restart the server. |
| Port forward does not connect | Run **Sync network**, check `sysctl net.ipv4.ip_forward` is `1`, check the firewall allows the public port, and make sure the service inside the server listens on `0.0.0.0`. |
| Public IP does not respond | Your provider must route that IP to the node. Check `ip -br addr` shows it on the node. |
| KVM server fails to create | The cloud image is missing from `/var/lib/libvirt/images/templates`, or `/dev/kvm` does not exist. |
| Browser terminal fails | The node needs internet access and `sshx` installed (the node installer does this). LXC servers only. |

## Notes and limits

- LXC CPU and RAM limits are enforced. Plain LXC directory storage cannot enforce a disk size; KVM does.
- KVM root password and password reset are not supported without cloud-init. They work for LXC.
- KVM CPU/RAM changes apply after a full stop and start. Disk can only grow, and only while stopped.
- Free-VPS expiry is checked every 5 minutes.
- Keep `.env`, `/etc/openvps-node.env` and the database private; back them up regularly.

## Uninstall

```bash
sudo systemctl disable --now openvps-panel openvps-node
sudo rm -f /etc/systemd/system/openvps-panel.service /etc/systemd/system/openvps-node.service
sudo rm -rf /opt/openvps-panel /opt/openvps-node /etc/openvps-node.env
sudo systemctl daemon-reload
```

This does not delete existing LXC containers or KVM machines. Remove them first with the panel, or manually with `lxc-destroy` / `virsh undefine`.

## License

See `LICENSE`.
