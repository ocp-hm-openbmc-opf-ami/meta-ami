#!/bin/sh
set -eu

mctp link set mctpmmbi0 up
mctp address add 10 dev mctpmmbi0
mctp route add 0x80 via mctpmmbi0

# mctpmmbi0 is a fixed point-to-point mailbox link with no physical
# addressing; TIP already has a fixed static EID, so learn it via a
# Get Endpoint ID request instead of assigning one.
busctl call au.com.codeconstruct.MCTP1 \
	/au/com/codeconstruct/mctp1/interfaces/mctpmmbi0 \
	au.com.codeconstruct.MCTP.BusOwner1 \
	LearnEndpoint ay 0
