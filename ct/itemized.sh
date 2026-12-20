#!/usr/bin/env bash
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 community-scripts ORG
# Author: johnnieblows
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://itemizedapp.com/ | Github: https://github.com/itemizedapp/itemized

APP="Itemized"
var_tags="${var_tags:-inventory;household}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-2048}"
var_disk="${var_disk:-6}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -f /etc/systemd/system/itemized.service ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  if check_for_gh_tag "itemized" "itemizedapp/itemized"; then
    # Source lives in /opt/itemized and is wiped on update.
    # Data (/var/lib/itemized) and config (/etc/itemized) are never touched.
    CLEAN_INSTALL=1 fetch_and_deploy_gh_tag "itemized" "itemizedapp/itemized" "latest" "/opt/itemized"

    GO_VERSION="$(awk '/^go /{print $2; exit}' /opt/itemized/go.mod)" setup_go
    NODE_VERSION="22" setup_nodejs

    # Build while the old version keeps running, so a failed build leaves it untouched.
    msg_info "Building ${APP} (Patience)"
    cd /opt/itemized/web
    $STD npm ci
    $STD npm run build
    cd /opt/itemized
    CGO_ENABLED=0 $STD go build -trimpath -ldflags="-s -w" -o /opt/itemized/itemized ./cmd/itemized
    rm -rf /opt/itemized/web/node_modules
    $STD go clean -cache
    msg_ok "Built ${APP}"

    msg_info "Stopping Service"
    systemctl stop itemized
    msg_ok "Stopped Service"

    msg_info "Backing up Data"
    tar -czf "/root/itemized-backup-$(date +%Y%m%d-%H%M%S).tar.gz" -C /var/lib itemized
    ls -1t /root/itemized-backup-*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
    msg_ok "Backed up Data to /root (keeping last 3)"

    msg_info "Installing new binary"
    install -m 0755 /opt/itemized/itemized /usr/local/bin/itemized
    msg_ok "Installed new binary"

    msg_info "Starting Service"
    systemctl start itemized
    msg_ok "Started Service"
    msg_ok "Updated successfully!"
  fi
  exit
}

start
build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}:8080${CL}"