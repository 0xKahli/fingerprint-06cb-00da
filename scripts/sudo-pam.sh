#!/bin/bash
# Turn fingerprint authentication for sudo on or off. Runs as root.
# Usage: sudo-pam.sh enable <user> | disable
set -euo pipefail

PAM_FILE="${PAM_FILE:-/etc/pam.d/sudo}"
BACKUP="$PAM_FILE.pre-fingerprint"
LINE=$'auth\t\tsufficient\tpam_fprintd.so max-tries=2 timeout=10'

is_enabled() { grep -qE '^[[:space:]]*-?auth[[:space:]].*pam_fprintd\.so' "$PAM_FILE"; }

# Replace PAM_FILE with stdin in one step, keeping its owner and mode.
replace_file() {
    local tmp
    tmp="$(mktemp "$PAM_FILE.XXXXXX")"
    cp -a "$PAM_FILE" "$tmp"
    if cat > "$tmp" && [ -s "$tmp" ]; then
        mv -f "$tmp" "$PAM_FILE"
    else
        rm -f "$tmp"
        return 1
    fi
}

rollback() {
    trap - INT TERM HUP
    cp -a "$BACKUP" "$PAM_FILE"
    echo "The sudo change was undone; sudo works as it did before." >&2
    exit 1
}

case "${1:-}" in
enable)
    user="${2:?user name required}"
    if is_enabled; then
        echo "sudo already accepts fingerprints; nothing to change."
        exit 0
    fi
    grep -qE '^-?auth[[:space:]]' "$PAM_FILE" || { echo "ERROR: no auth lines in $PAM_FILE" >&2; exit 1; }
    cp -a "$PAM_FILE" "$BACKUP"
    trap rollback INT TERM HUP
    awk -v line="$LINE" '!done && /^-?auth[[:space:]]/ { print line; done = 1 } { print }' \
        "$BACKUP" | replace_file || rollback
    # This process is already root, so it can undo the change if sudo fails.
    if [ "$PAM_FILE" = /etc/pam.d/sudo ]; then
        echo "Testing sudo: touch the sensor, or wait 10 seconds and type your password."
        runuser -u "$user" -- sudo -k true || rollback
    fi
    trap - INT TERM HUP
    echo "sudo now accepts fingerprints. Backup: $BACKUP"
    ;;
disable)
    if is_enabled; then
        sed -E '/^[[:space:]]*-?auth[[:space:]].*pam_fprintd\.so/d' "$PAM_FILE" | replace_file
        echo "Fingerprint authentication for sudo is off."
    else
        echo "sudo does not use fingerprints; nothing to change."
    fi
    ;;
*)
    echo "Usage: $0 enable <user> | disable" >&2
    exit 2
    ;;
esac
