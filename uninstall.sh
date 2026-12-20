#!/bin/bash
# Remove the driver and go back to the stock fingerprint packages.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "$REPO_DIR/scripts/common.sh"

require_user_on_arch
fetch_upstream

log "Turning off fingerprint for sudo"
sudo bash "$REPO_DIR/scripts/sudo-pam.sh" disable
if grep -rlsE '^[^#]*pam_fprintd' /etc/pam.d; then
    warn "the files above still use the fingerprint module; check them"
fi

log "Removing the driver"
sudo bash "$UPSTREAM_DIR/uninstall.sh"

log "Restoring the stock packages"
sudo pacman -S --needed --noconfirm libfprint fprintd

log "Done. Enrolled prints are still in /var/lib/fprint."
