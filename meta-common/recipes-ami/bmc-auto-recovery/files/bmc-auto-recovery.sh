#!/bin/sh
# Reset BMC auto-recovery U-Boot environment flags after a successful boot.

set -u

batch=$(mktemp) || {
    echo "Failed to create temporary file" >&2
    exit 1
}
trap 'rm -f "$batch"' EXIT

if ! fw_printenv >/dev/null 2>&1; then
    echo "fw_printenv failed: U-Boot environment is inaccessible" >&2
    exit 1
fi

# A successful boot ends the recovery cycle: clear the counter and re-arm the
# source selection so eMMC is tried first if recovery is needed again.
{
    echo "recovery_current_bootretry 0"
    echo "recovery_last_source none"
} > "$batch"

# Covers environments saved by firmware predating a given variable.
seed_if_missing() {
    if ! fw_printenv -n "$1" >/dev/null 2>&1; then
        echo "$1 $2" >> "$batch"
    fi
}

seed_if_missing recovery_mode_selection auto
seed_if_missing recovery_retry 3
seed_if_missing recovery_max_bootretry 3
seed_if_missing recovery_mmc_dev 0
seed_if_missing recovery_mmc_part 5
seed_if_missing recovery_tftp_ip 0.0.0.0
seed_if_missing recovery_bootfile "@RECOVERY_BOOTFILE@"

# Batch mode: one flash erase/write instead of one per variable.
if ! fw_setenv -s "$batch"; then
    echo "Failed to update BMC auto-recovery U-Boot environment" >&2
    exit 1
fi

echo "BMC auto-recovery env variables reset after successful boot."
