#!/bin/bash
# Set up the Synaptics 06cb:00da fingerprint reader on Arch Linux.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "$REPO_DIR/scripts/common.sh"

INSTALLER_NAME="r16sf12w.exe"
INSTALLER_SHA256="77a2ae51978038462b6891551d45bd237e27aeb8b56b656a9a17f7b92399c653"
BUILD_DEPS=(base-devel git meson ninja pkgconf python innoextract glib2 glib2-devel
    libusb openssl libgusb json-glib libcap libseccomp dbus libgudev pixman
    systemd-libs libarchive)

usage() {
    cat <<USAGE
Usage: ./install.sh [options]

  --installer PATH  Lenovo driver installer ($INSTALLER_NAME)
                    (default: look in this folder, then ~/Downloads)
  --check           only run the checks; change nothing
  --no-enroll       do not enroll a finger
  --no-sudo         do not turn on fingerprint for sudo
  -h, --help        show this help
USAGE
}

installer="" check_only=0 do_enroll=1 do_sudo=1
while [ $# -gt 0 ]; do
    case "$1" in
        --installer) [ $# -ge 2 ] || die "--installer needs a path"; installer="$2"; shift ;;
        --check) check_only=1 ;;
        --no-enroll) do_enroll=0 ;;
        --no-sudo) do_sudo=0 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

has_sensor() {
    local dev
    for dev in /sys/bus/usb/devices/*; do
        [ -r "$dev/idVendor" ] && [ -r "$dev/idProduct" ] || continue
        [ "$(<"$dev/idVendor"):$(<"$dev/idProduct")" = 06cb:00da ] && return 0
    done
    return 1
}

has_finger() {
    local out
    out="$(timeout 30 fprintd-list "$USER_NAME" 2>/dev/null || true)"
    grep -q '^ *- #' <<< "$out"
}

# ---- Checks: nothing is changed until all of these pass ----
log "Checking this computer"
require_user_on_arch
USER_NAME="$(id -un)"
has_sensor || die "no 06cb:00da fingerprint reader found (see: lsusb)"
echo "Sensor 06cb:00da: found"

if [ -z "$installer" ]; then
    for candidate in "$REPO_DIR/$INSTALLER_NAME" "$HOME/Downloads/$INSTALLER_NAME"; do
        if [ -f "$candidate" ]; then installer="$candidate"; break; fi
    done
fi
[ -n "$installer" ] && [ -f "$installer" ] || die "$INSTALLER_NAME not found.
Lenovo blocks scripted downloads, so get it in a browser: search Lenovo support
for DS541506 and save $INSTALLER_NAME to ~/Downloads, or pass --installer PATH."
installer="$(readlink -f "$installer")"
[ "$(sha256sum < "$installer" | cut -d' ' -f1)" = "$INSTALLER_SHA256" ] ||
    die "$installer is not the expected file (SHA-256 mismatch); download it again"
echo "Lenovo installer: $installer (checksum OK)"

# The old module gets removed below, so no login rule may still depend on it.
if grep -rqsE '^[^#]*pam_fprintd_grosshack' /etc/pam.d; then
    die "/etc/pam.d still uses pam_fprintd_grosshack.so; remove those lines first"
fi

conflicts=()
for pkg in pam-fprint-grosshack fprintd libfprint; do
    # -Qq also matches "provides", so compare the real package name.
    [ "$(pacman -Qq "$pkg" 2>/dev/null || true)" = "$pkg" ] || continue
    conflicts+=("$pkg")
done
# fprintd can stay when the patched library is already in place (a rebuild).
if [[ " ${conflicts[*]} " != *" libfprint "* ]]; then conflicts=(); fi
echo "Packages to remove: ${conflicts[*]:-none}"

if [ "$check_only" -eq 1 ]; then
    echo; echo "All checks passed. Nothing was changed."
    exit 0
fi

# ---- Install ----
build_root="" keepalive_pid="" removed=0 finished=0
cleanup() {
    local rc=$?
    [ -z "$keepalive_pid" ] || kill "$keepalive_pid" 2>/dev/null || true
    [ -z "$build_root" ] || sudo rm -rf -- "$build_root" || true
    if [ "$rc" -ne 0 ] && [ "$finished" -eq 0 ] && [ "$removed" -eq 1 ]; then
        warn "the install stopped early. Fix the error and rerun, or run ./uninstall.sh
to go back to the stock packages."
    fi
}
trap cleanup EXIT

log "Asking for administrator access"
sudo -v
( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) &
keepalive_pid=$!

log "Installing build tools"
sudo pacman -S --needed --noconfirm "${BUILD_DEPS[@]}" ||
    die "pacman failed. If packages were not found, run 'sudo pacman -Syu', reboot if the kernel changed, and retry."

log "Downloading the driver source"
fetch_upstream

if [ "${#conflicts[@]}" -gt 0 ]; then
    log "Removing packages the patched driver replaces: ${conflicts[*]}"
    sudo pacman -R --noconfirm "${conflicts[@]}" ||
        die "could not remove them; another package may depend on them (see above)"
    removed=1
fi

log "Building and installing the driver"
build_log="$REPO_DIR/install.log"
build_root="$(sudo mktemp -d /var/tmp/syna-00da.XXXXXX)"
sudo env SYNA_INSTALLER="$installer" SYNA_BUILD_ROOT="$build_root" SYNA_WINDRV="$build_root/windrv" \
    bash "$UPSTREAM_DIR/install.sh" 2>&1 | tee "$build_log" ||
    die "the driver build failed; see $build_log"
# The upstream script exits 0 even when its sensor test fails.
grep -q '^Smoke test: OK' "$build_log" || die "the sensor test failed; see $build_log"
finished=1

if [ "$do_enroll" -eq 1 ]; then
    if has_finger; then
        log "A finger is already enrolled; skipping enrollment"
    else
        log "Enrolling your right index finger: press it repeatedly until it completes"
        fprintd-enroll "$USER_NAME"
    fi
    log "Testing: touch the sensor with an enrolled finger"
    verify_out="$(fprintd-verify "$USER_NAME" | tee /dev/stderr || true)"
    grep -q 'verify-match' <<< "$verify_out" ||
        die "the finger did not match. The driver is installed; rerun ./install.sh to try again."
fi

if [ "$do_sudo" -eq 1 ]; then
    if has_finger; then
        log "Turning on fingerprint for sudo"
        sudo bash "$REPO_DIR/scripts/sudo-pam.sh" enable "$USER_NAME"
    else
        warn "no finger enrolled, so sudo was left alone. Run fprintd-enroll, then ./install.sh again."
    fi
fi

log "Done"
