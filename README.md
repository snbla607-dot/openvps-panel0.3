# OpenVPS Panel 0.3.0

A self-hosted control panel for LXC and KVM servers: nodes (including a local node), custom-sized VPS creation, a public IP pool, port forwarding, free-VPS controls, health monitoring, 8 themes and a command finder.

## Install

Panel (add the local node when asked, to use the same machine as a node):

    sudo bash install-panel.sh

A separate node machine:

    sudo bash install-node.sh        # then add it under Nodes > Add remote node with the same token

The installer prints a first admin login. Put the panel behind Nginx + HTTPS, then set `COOKIE_SECURE=true` in `/opt/openvps-panel/.env`.
Upgrading from 0.2: back up `openvps.db`, run `sudo bash install-panel.sh` again. New columns are added automatically.

## What is in the panel

| Section | What it does |
|---|---|
| Overview | Counts, node capacity, recent servers |
| My servers / All servers | Start, stop, restart, force stop, reinstall, browser terminal (SSHX, LXC), notes, root password reset |
| Create server (admin) | Owner, node, LXC/KVM, OS, plan or custom vCPU / RAM / disk sliders with live node-capacity meters, public IP (none, next free, or chosen), auto SSH port, expiry, port limit |
| Manage server | Resize CPU/RAM/disk later, attach/detach public IP, owner change, suspend, delete |
| Nodes | Local or remote, per-node caps, auto caps from hardware, check, sync network, enable/disable |
| IP pool | Add single IPs, ranges (`203.0.113.10-20`) or CIDRs; restrict to a node |
| Ports | Public port to server port forwards (TCP/UDP), random or chosen public port, per-server limit |
| Plans & free VPS | Plans, orders, one-click free server for customers |
| Panel settings | Free VPS on/off and size/limit/lifetime/node, port range, registration, maintenance, announcement, default theme |
| Health | Live CPU/RAM/disk/load/uptime per node, capability checks, panel status, auto refresh |
| Appearance | 8 themes, accent color, corners, spacing, font, text size, icon sidebar, glow and animation toggles |
| Command finder | 100 searchable copy-ready commands; pick a server to fill in its id and IP |
| Users, Audit log, Account | Roles, limits, password reset, action history |

## How networking works

- **Port forwards** become iptables DNAT rules on the node (`OVPS_PRE` chain). The node's range must be open in its firewall.
- **Public IPs** are added to the node's interface and mapped 1:1 to the server (DNAT + SNAT). The IPs must be routed to the node by your provider.
- The panel sends the complete desired state on every change, so rules are rebuilt idempotently. It also re-syncs on panel start and after start/restart. Use **Nodes > Sync network** after a node reboot.

## Limits to know

- LXC CPU and RAM limits are enforced (cgroups v2). **Plain LXC directory storage cannot enforce disk size**; KVM does.
- KVM needs cloud images in `/var/lib/libvirt/images/templates` named like `ubuntu-24.04.qcow2`. Root password and password reset work for LXC only.
- KVM CPU/RAM changes apply after a full stop and start; disk can only grow, while stopped.
- The agent runs as root. Never expose port 9090 publicly; a local node listens on 127.0.0.1 only.
- Free VPS expiry is checked every 5 minutes and stops expired servers.
