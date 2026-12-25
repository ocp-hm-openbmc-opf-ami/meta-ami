#!/bin/bash

# BMC_BOOT_DONE state shall be preserved across BMC resets.
# Enabling reset tolerance for GPIO is default action when requesting
# GPIO with libgiod hence no other action than setting state is required.

GPIO_NAME="FM_BMC_INIT_DONE"
mmcdev="/dev/mmcblk0"
testmount="/mnt/test_mount"
espiflashdev="/dev/mtd/by-name/npcm-espi-flash"

mkdir -p ${testmount}
mount ${mmcdev} ${testmount} -t ext4 -o rw
if ! flashcp -v ${testmount}/avc_bios_image.bin ${espiflashdev} > /dev/null ; then
  echo "flash bios image unsuccessfully"
else
  echo "flash bios image successfully"
fi
umount ${testmount}
rm -rf ${testmount}

if gpio=$(gpiofind $GPIO_NAME); then
  echo "$GPIO_NAME asserted"
  #gpioset --mode=signal $gpio=1
  gpioset $gpio=1
else
  echo "$GPIO_NAME not found"
  exit 1
fi
