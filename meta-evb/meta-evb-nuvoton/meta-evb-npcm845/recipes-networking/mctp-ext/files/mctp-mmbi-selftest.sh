#!/bin/sh
# Manual diagnostic for the TIP MCTP-over-MMBI DDR shared-memory channel.
# Run after mctp-mmbi-assign-endpoint.service to sanity-check the netdev,
# the reserved DDR shmem window, and a real descriptor/doorbell round trip.
#
# Usage: mctp-mmbi-selftest.sh [tip_eid] [net]

set -eu

IFACE=mctpmmbi0
TIP_EID=${1:-0x80}
NET=${2:-1}
DDR_IPC_BASE=0x0E000000
# tip_ipc_staging is a 16MB window split in half by the driver: bottom half is
# wr_win (BMC->TIP), top half is rd_win (TIP->BMC).
DDR_IPC_SHMEM_SIZE=0x01000000
DDR_IPC_RD_WIN=$((DDR_IPC_BASE + DDR_IPC_SHMEM_SIZE / 2))

echo "[mmbi-test] Checking cerberus-mmbi driver is bound..."
if [ ! -d /sys/bus/platform/drivers/cerberus-mmbi ]; then
	echo "[mmbi-test] FAIL: cerberus-mmbi driver not loaded" >&2
	exit 1
fi
echo "[mmbi-test] OK"

echo "[mmbi-test] Checking ${IFACE} exists..."
if ! mctp link show "$IFACE" >/dev/null 2>&1; then
	echo "[mmbi-test] FAIL: ${IFACE} not found - is the driver probed and dtb wired?" >&2
	exit 1
fi
mctp link set "$IFACE" up >/dev/null 2>&1 || true
echo "[mmbi-test] OK"

echo "[mmbi-test] Checking DDR IPC shmem window (${DDR_IPC_BASE}) is mapped..."
if ! devmem "$DDR_IPC_BASE" 32 >/dev/null 2>&1; then
	echo "[mmbi-test] FAIL: devmem read failed - check reserved-memory 'no-map' node" >&2
	exit 1
fi
echo "[mmbi-test] OK"

echo "[mmbi-test] Checking DDR IPC shmem window (${DDR_IPC_BASE}) is writable..."
orig=$(devmem "$DDR_IPC_BASE" 32)
devmem "$DDR_IPC_BASE" 32 0xdeadbeef
readback=$(devmem "$DDR_IPC_BASE" 32)
devmem "$DDR_IPC_BASE" 32 "$orig"
if [ "$readback" != "0xDEADBEEF" ]; then
	echo "[mmbi-test] FAIL: wrote 0xdeadbeef but read back ${readback}" >&2
	exit 1
fi
echo "[mmbi-test] OK"

# Dump the first $2 bytes at phys addr $1 via devmem, one byte read at a time.
dump_mmbi_win() {
	local addr="$1"
	local count="$2"
	local i=0
	local out=""
	while [ "$i" -lt "$count" ]; do
		out="$out $(devmem "$((addr + i))" 8)"
		i=$((i + 1))
	done
	echo "$out"
}

# Decode the 4-byte MMBI header (LE u32) at a window base: type + length, and
# whether the slot is free (0) or still holds an unconsumed frame.
decode_mmbi_hdr() {
	local label="$1"
	local addr="$2"
	local b0 b1 b2 b3 val type len state
	b0=$(( $(devmem "$((addr + 0))" 8) ))
	b1=$(( $(devmem "$((addr + 1))" 8) ))
	b2=$(( $(devmem "$((addr + 2))" 8) ))
	b3=$(( $(devmem "$((addr + 3))" 8) ))
	val=$(( (b3 << 24) | (b2 << 16) | (b1 << 8) | b0 ))
	type=$(( (val >> 24) & 0xff ))
	len=$(( val & 0xffffff ))
	if [ "$val" -eq 0 ]; then
		state="slot FREE (consumed/acked)"
	else
		state="slot IN-USE (frame not yet consumed)"
	fi
	printf '[mmbi-test]   %s hdr=0x%08x -> type=0x%02x len=%d  [%s]\n' \
		"$label" "$val" "$type" "$len" "$state"
}

# Full snapshot of both shmem windows (raw bytes + decoded header) at a given
# point in the flow, so the request/response hand-off is visible step by step.
show_windows() {
	local tag="$1"
	echo "[mmbi-test] ---- window snapshot: ${tag} ----"
	echo "[mmbi-test]   wr_win (BMC->TIP) @ ${DDR_IPC_BASE} raw:$(dump_mmbi_win "$DDR_IPC_BASE" 12)"
	decode_mmbi_hdr "wr_win" "$DDR_IPC_BASE"
	echo "[mmbi-test]   rd_win (TIP->BMC) @ $(printf '0x%08X' "$DDR_IPC_RD_WIN") raw:$(dump_mmbi_win "$DDR_IPC_RD_WIN" 12)"
	decode_mmbi_hdr "rd_win" "$DDR_IPC_RD_WIN"
}

echo "[mmbi-test] tx/rx counters before request:"
ip -s link show "$IFACE" | grep -E 'RX:|TX:|errors'

echo "[mmbi-test] ============================================================"
echo "[mmbi-test] STEP 1: MCTP Control 'Get Endpoint ID' -> eid ${TIP_EID}"
echo "[mmbi-test] ============================================================"
echo "[mmbi-test] TX flow: mctp-client sendto() -> cerberus-mmbi writes wr_win +"
echo "[mmbi-test]          rings TIP doorbell -> TIP processes -> TIP writes"
echo "[mmbi-test]          rd_win + rings BMC doorbell -> rx_callback -> recvfrom()"
show_windows "BEFORE GET_EID (both slots should read 0x00000000)"
echo "[mmbi-test] Sending MCTP Control 'Get Endpoint ID' request to eid ${TIP_EID}..."
# mctp-client's sendto() hands the MCTP frame to the cerberus-mmbi netdev, which
# writes it into the DDR shmem window (tip_ipc_staging) and rings the TIP
# doorbell; TIP writes its response back into shmem and rings the BMC's
# doorbell, waking the driver's rx_callback so recvfrom() can pick it up.
#
# Raw bytes written at wr_win (DDR_IPC_BASE) for this request, readable via
# `devmem $DDR_IPC_BASE 32` / `devmem $((DDR_IPC_BASE+4)) 8` while this runs:
#   +0x00 (u32 LE): 0x01000007  -> type=0x01 (MCTP_MMBI_PROTO_MCTP), len=7
#   +0x04: 00 11 10 xx          -> mctp_hdr: ver=1, dest=0x11, src=0x10, flags/tag
#   +0x07: 00 80 02             -> msg body: IC/type=0x00 (control), rq/inst=0x80,
#                                   command=0x02 (Get Endpoint ID)
#
# Expected response written by TIP at rd_win (DDR_IPC_BASE + shmem_size/2,
# e.g. 0x0E800000), readable the same way once the round trip completes:
#   +0x00 (u32 LE): 0x0100000A  -> type=0x01 (MCTP_MMBI_PROTO_MCTP), len=10
#   +0x04: 00 10 11 xx          -> mctp_hdr: ver=1, dest=0x10, src=0x11, flags/tag
#   +0x07: 00 00 00 11 00 00    -> msg body: IC/type=0x00, rq/inst=0x00 (response),
#                                   completion=0x00 (success), eid=0x11,
#                                   eid_type=0x00, medium_info=0x00
if timeout 1 mctp-client eid "$TIP_EID" net "$NET" type control data 80 02; then
	echo "[mmbi-test] RESULT: Got a response - descriptor/doorbell round trip works"
else
	echo "[mmbi-test] RESULT: No response / mctp-client timed out - check TIP firmware and doorbell wiring" >&2
fi
show_windows "AFTER GET_EID (rd_win hdr must return to 0x00000000 once BMC acks)"

echo "[mmbi-test] ============================================================"
echo "[mmbi-test] STEP 2: SPDM 'GET_VERSION' -> eid ${TIP_EID}"
echo "[mmbi-test] ============================================================"
show_windows "BEFORE GET_VERSION (rd_win should already be 0x00000000)"
echo "[mmbi-test] Sending SPDM 'GET_VERSION' request to eid ${TIP_EID}..."
# SPDM message body: byte0 SPDMVersion (ignored for GET_VERSION), byte1
# RequestResponseCode=0x84 (GET_VERSION), byte2/3 Param1/Param2=0x00.
if timeout 1 mctp-client eid "$TIP_EID" net "$NET" type spdm data 10 84 00 00; then
	echo "[mmbi-test] RESULT: Got a response - SPDM round trip works"
else
	echo "[mmbi-test] RESULT: No response / mctp-client timed out - check TIP SPDM responder" >&2
fi
show_windows "AFTER GET_VERSION (rd_win hdr must return to 0x00000000 once BMC acks)"

echo "[mmbi-test] tx/rx counters after request:"
ip -s link show "$IFACE" | grep -E 'RX:|TX:|errors'
