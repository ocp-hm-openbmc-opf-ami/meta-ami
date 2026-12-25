#!/bin/sh
# flash-emmc.sh — SW-eMMC BMC update: write kernel/rofs to the inactive eMMC
# A/B side, refresh SPI-NOR U-Boot only if changed, then switch bootside.
# Usage: flash-emmc.sh IMAGE_DIR [IMAGE_PATH]
#
# Positional:
#   IMAGE_DIR  : extracted ext4.mmc.tar (sw-emmc-u-boot.bin, kernel|kernel-a, rofs|rofs-a, ...)
#   IMAGE_PATH : detection key file (sw-emmc-u-boot.bin); informational only
#
set -eu
. /usr/libexec/fwupd/common.sh

IMAGE_DIR="${1:-}"
[ -n "$IMAGE_DIR" ] && [ -d "$IMAGE_DIR" ] || {
  echo "Usage: $0 IMAGE_DIR [IMAGE_PATH]" >&2; exit 2; }

# Agreed names are kernel/rofs; the current base still packages kernel-a/rofs-a.
pick_image() {
  for n in "$@"; do
    [ -f "${IMAGE_DIR%/}/$n" ] && { echo "${IMAGE_DIR%/}/$n"; return 0; }
  done
  echo "${IMAGE_DIR%/}/$1"
}

KERNEL_IMG="$(pick_image kernel kernel-a)"
ROFS_IMG="$(pick_image rofs rofs-a)"
UBOOT_IMG="${IMAGE_DIR%/}/sw-emmc-u-boot.bin"
PARTLABEL_DIR="/dev/disk/by-partlabel"

# exit is the only reliable trap in POSIX/BusyBox sh; ERR is a bash/ksh extension.
on_exit() {
  rc=$?
  if [ "$rc" -ne 0 ]; then
    log "ERROR: eMMC flash aborted (rc=$rc)"
    redfish_log_abort "eMMC flash aborted" || true
    update_percentage "$UPDATE_PERCENT_FAIL" || true
  fi
  wait_for_log_sync || true
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 129' HUP

fail() { log "ERROR: $*"; exit 1; }

pre_emmc_sanity() {
  for f in "$KERNEL_IMG" "$ROFS_IMG"; do
    [ -f "$f" ] || fail "missing image file $f"
  done
  for t in zstd dd cmp wc mktemp awk mount umount sync fsck.ext4 fw_printenv fw_setenv flashcp; do
    command -v "$t" >/dev/null 2>&1 || fail "required tool not found: $t"
  done
  # A failed zstd in the write pipeline would leave dd writing nothing yet succeeding.
  for f in "$KERNEL_IMG" "$ROFS_IMG"; do
    zstd -q -t "$f" || fail "$(basename "$f") is not a valid zstd image"
  done
  check_boot_env
}

# bootside only selects a side if U-Boot's env has the sw-emmc boot variables (owned by U-Boot).
check_boot_env() {
  for v in bootmmc boota bootb setmmcargs; do
    fw_printenv -n "$v" >/dev/null 2>&1 || \
      fail "U-Boot env has no '$v' ($(fw_printenv -n "$v" 2>&1)); nothing was changed"
  done
}

# Echo the running side (a|b) by matching the root device to rofs-a/rofs-b.
get_running_side() {
  root_dev="$(mount | awk '$3 == "/" { print $1; exit }')"
  for side in a b; do
    if [ "$(readlink -f "$PARTLABEL_DIR/rofs-$side")" = "$root_dev" ]; then
      echo "$side"; return 0
    fi
  done
  return 1
}

# Write a zstd ext4 image to a partition. The GPT name is outside the partition and stays as is;
# rewriting the GPT via the whole disk can flush stale cached sectors over p1 (kernel-a).
write_partition() {
  img="$1"; label="$2"
  link="$PARTLABEL_DIR/$label"
  dev="$(readlink -f "$link")"
  [ -b "$dev" ] || fail "partition $label not found"

  if grep -q "^$dev " /proc/mounts; then
    log "Unmounting $dev before write"
    umount "$dev"
  fi

  log "Writing $(basename "$img") -> $label ($dev)"
  # sh has no pipefail: record zstd's status, otherwise only dd's result counts.
  rcf="$(mktemp)"
  { zstd -d -c "$img"; echo $? >"$rcf"; } | dd of="$dev" bs=1M
  zrc="$(cat "$rcf")"; rm -f "$rcf"
  [ "$zrc" = "0" ] || fail "decompressing $(basename "$img") failed while writing $label"
}

# Refuse before any write if a decompressed image is larger than its partition.
check_fits() {
  img="$1"; label="$2"
  dev="$(readlink -f "$PARTLABEL_DIR/$label")"
  [ -b "$dev" ] || fail "partition $label not found"
  part_bytes=$(( $(cat "/sys/class/block/${dev##*/}/size") * 512 ))
  need_bytes="$(zstd -d -c "$img" | wc -c)"
  [ "$need_bytes" -le "$part_bytes" ] || \
    fail "$(basename "$img") needs $need_bytes bytes but $label has $part_bytes; nothing was written"
}

check_partition() {
  label="$1"
  rc=0
  fsck.ext4 -p "$PARTLABEL_DIR/$label" || rc=$?
  [ "$rc" -le 3 ] || fail "fsck failed on $label (rc=$rc)"
}

# BusyBox head/tail on the BMC have no -c, so copy exact byte ranges with dd.
# Usage: copy_bytes SRC DST OFFSET LEN   (OFFSET must be a multiple of 4096)
copy_bytes() {
  src="$1"; dst="$2"; off="$3"; len="$4"
  q=$((len / 4096)); r=$((len % 4096))
  if [ "$q" -gt 0 ]; then
    dd if="$src" of="$dst" bs=4096 skip=$((off / 4096)) count="$q" 2>/dev/null
  fi
  if [ "$r" -gt 0 ]; then
    dd if="$src" bs=1 skip=$((off + q * 4096)) count="$r" 2>/dev/null >>"$dst"
  fi
}

# sw-emmc-u-boot.bin spans u-boot + u-boot-env; only write the u-boot slice.
update_uboot_if_changed() {
  [ -f "$UBOOT_IMG" ] || { log "No sw-emmc-u-boot.bin; skipping U-Boot"; return 0; }
  mtd="$(get_mtd_by_label u-boot)"
  [ -n "$mtd" ] || fail "u-boot MTD partition not found"
  size="$(cat "/sys/class/mtd/$mtd/size")"
  [ $((size % 4096)) -eq 0 ] || fail "u-boot MTD size $size is not a multiple of 4096"

  # Past the u-boot partition the file may only be padding; real data there
  # would be cut off and leave a truncated U-Boot on SPI.
  img_size="$(wc -c <"$UBOOT_IMG")"
  if [ "$img_size" -gt "$size" ]; then
    extra_len=$((img_size - size))
    extra="$(mktemp)"; zeros="$(mktemp)"
    copy_bytes "$UBOOT_IMG" "$extra" "$size" "$extra_len"
    copy_bytes /dev/zero "$zeros" 0 "$extra_len"
    same=0; cmp -s "$extra" "$zeros" || same=1
    rm -f "$extra" "$zeros"
    [ "$same" -eq 0 ] || fail "U-Boot image has data beyond the $size-byte u-boot partition; refusing to flash"
    n="$size"
  else
    n="$img_size"
  fi

  new="$(mktemp)"; cur="$(mktemp)"
  copy_bytes "$UBOOT_IMG" "$new" 0 "$n"
  copy_bytes "/dev/$mtd" "$cur" 0 "$n"
  if cmp -s "$new" "$cur"; then
    log "U-Boot unchanged; skipping SPI-NOR write"
  else
    log "Updating U-Boot on /dev/$mtd ($n bytes)"
    flashcp -v "$new" "/dev/$mtd"
  fi
  rm -f "$new" "$cur"
}

section "SW-eMMC update"
pre_emmc_sanity
update_percentage 5

running="$(get_running_side)" || fail "cannot determine running eMMC side"
if [ "$running" = "a" ]; then target="b"; else target="a"; fi
log "Running side=$running, updating inactive side=$target"

check_fits "$KERNEL_IMG" "kernel-$target"
check_fits "$ROFS_IMG" "rofs-$target"

write_partition "$KERNEL_IMG" "kernel-$target"
update_percentage 20
write_partition "$ROFS_IMG" "rofs-$target"
update_percentage 70

sync

check_partition "kernel-$target"
check_partition "rofs-$target"
update_percentage 80

update_uboot_if_changed
update_percentage 90

fw_setenv bootside "$target"
[ "$(fw_printenv -n bootside 2>/dev/null)" = "$target" ] || \
  fail "bootside did not switch to $target"
log "bootside set to $target; new image boots on next reset"
update_percentage 100
