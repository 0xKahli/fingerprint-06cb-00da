# Shared settings and helpers. Sourced by install.sh and uninstall.sh.
# shellcheck shell=bash

UPSTREAM_URL="https://github.com/francescomcrtl/synaptics-00da-linux.git"
# Head of PR #6. The commit hash pins the exact code; review before changing it.
UPSTREAM_COMMIT="bdabd1880e5d4c3ee82fede7edd844f8eb4b49db"
UPSTREAM_REF="refs/pull/6/head"
UPSTREAM_DIR="$REPO_DIR/upstream"

log()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

require_user_on_arch() {
    [ "$(id -u)" -ne 0 ] || die "run this as your normal user; it calls sudo itself"
    command -v pacman >/dev/null || die "this only supports Arch-based systems (pacman not found)"
    [ "$(uname -m)" = x86_64 ] || die "this driver only works on x86_64"
}

# Fetch the driver port and check out the pinned commit.
fetch_upstream() {
    [ -d "$UPSTREAM_DIR/.git" ] || git init -q "$UPSTREAM_DIR"
    if ! git -C "$UPSTREAM_DIR" cat-file -e "$UPSTREAM_COMMIT^{commit}" 2>/dev/null; then
        git -C "$UPSTREAM_DIR" fetch -q --depth 1 "$UPSTREAM_URL" "$UPSTREAM_COMMIT" ||
            git -C "$UPSTREAM_DIR" fetch -q "$UPSTREAM_URL" "$UPSTREAM_REF" ||
            die "could not download the driver source"
    fi
    git -C "$UPSTREAM_DIR" -c advice.detachedHead=false checkout -q --force "$UPSTREAM_COMMIT" ||
        die "pinned commit $UPSTREAM_COMMIT is not available"
    (cd "$UPSTREAM_DIR" && sha256sum --quiet -c SHA256SUMS) || die "driver source failed its checksums"
}
