#!/bin/bash

mmcdev="/dev/mmcblk0"
testmount="/mnt/test_mount"
espiflashdev="/dev/mtd/by-name/npcm-espi-flash"

mkdir -p ${testmount}
mount ${mmcdev} ${testmount} -t ext4 -o rw

sleep 2
dd if=${espiflashdev} of=${testmount}/avc_bios_image.bin bs=4096 count=16384 >/dev/null 2>&1

umount ${testmount}
rm -rf ${testmount}
