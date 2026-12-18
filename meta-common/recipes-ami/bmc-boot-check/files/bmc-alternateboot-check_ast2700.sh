#!/bin/sh

ADDRESS=0x14c3740c
BOOT_INDICATOR_ADDR=0x14c3744c
SLOT_FILE="/run/media/slot"

# Cleare FMC_WDT2 register value
VAL=$(devmem $ADDRESS)
valEnableWDT=$(($VAL & 1))

if [[ $valEnableWDT == 1 ]]
then
        devmem $ADDRESS 32 0x0
fi

BOOT_INDICATOR_VAL=$(devmem $BOOT_INDICATOR_ADDR)
valBootInd=$(($BOOT_INDICATOR_VAL &1))

if [[ $valBootInd == 1 ]]
then
        BOOT_SLOT=$(cat $SLOT_FILE 2>/dev/null)
        MSG="BMC Hardware Failsafe Triggered - booted from alternate/backup flash (slot $BOOT_SLOT)"

        # Generate an IPMI SEL entry for the hardware failsafe event
        busctl call xyz.openbmc_project.Logging.IPMI /xyz/openbmc_project/Logging/IPMI \
                xyz.openbmc_project.Logging.IPMI IpmiSelAdd ssaybqa{ss} \
                "$MSG" "/xyz/openbmc_project/software/bmc" \
                3 0x07 0x01 0xff true 0x0020 \
                2 "BootSlot" "$BOOT_SLOT" "Event" "HardwareFailsafeTriggered"

        devmem $BOOT_INDICATOR_ADDR 32 0x0
fi

