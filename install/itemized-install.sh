#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: johnnieblows
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://itemizedapp.com/ | Github: https://github.com/itemizedapp/itemized

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

msg_info "Installing Dependencies"
$STD apt install -y \
  ca-certificates \
  tzdata
msg_ok "Installed Dependencies"

# Itemized publishes git tags but no release binaries, so build from the tagged source.
fetch_and_deploy_gh_tag "itemized" "itemizedapp/itemized" "latest" "/opt/itemized"

GO_VERSION="$(awk '/^go /{print $2; exit}' /opt/itemized/go.mod)" setup_go
NODE_VERSION="22" setup_nodejs

msg_info "Building Itemized (Patience)"
cd /opt/itemized/web
$STD npm ci
$STD npm run build
cd /opt/itemized
CGO_ENABLED=0 $STD go build -trimpath -ldflags="-s -w" -o /opt/itemized/itemized ./cmd/itemized
install -m 0755 /opt/itemized/itemized /usr/local/bin/itemized
rm -rf /opt/itemized/web/node_modules
$STD go clean -cache
msg_ok "Built Itemized"

msg_info "Configuring Itemized"
useradd --system --home-dir /var/lib/itemized --shell /usr/sbin/nologin itemized
mkdir -p /var/lib/itemized/media /etc/itemized
chown -R itemized:itemized /var/lib/itemized
cat <<EOF >/etc/itemized/itemized.env
PORT=8080
DB_PATH=/var/lib/itemized/itemized.db
MEDIA_PATH=/var/lib/itemized/media
TRUST_PROXY=false
# Set this if you access Itemized through a domain / reverse proxy.
# Needed for QR labels and OIDC redirects. Also set TRUST_PROXY=true.
#BASE_URL=https://itemized.example.com
EOF
chmod 640 /etc/itemized/itemized.env
chown root:itemized /etc/itemized/itemized.env
msg_ok "Configured Itemized"

msg_info "Creating Service"
cat <<EOF >/etc/systemd/system/itemized.service
[Unit]
Description=Itemized household inventory
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=itemized
Group=itemized
EnvironmentFile=/etc/itemized/itemized.env
WorkingDirectory=/var/lib/itemized
ExecStart=/usr/local/bin/itemized
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=/var/lib/itemized

[Install]
WantedBy=multi-user.target
EOF
systemctl enable -q --now itemized
msg_ok "Created Service"

motd_ssh
customize
cleanup_lxc