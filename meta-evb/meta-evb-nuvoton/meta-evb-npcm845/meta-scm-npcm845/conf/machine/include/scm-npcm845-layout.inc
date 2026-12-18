# All sizes & offsets below are in KB

#flash-size
FLASH_SIZE = "65536"

#SectionName: "bmc"
FLASH_BMC_OFFSET:flash-65536 = "0"
FLASH_BMC_SIZE:flash-65536   = "65536"

#SectionName: "u-boot"
FLASH_UBOOT_OFFSET:flash-65536 = "0"
FLASH_UBOOT_SIZE:flash-65536   = "3840"

#SectionName: "u-boot-env"
FLASH_UBOOT_ENV_OFFSET:flash-65536 = "3840"
FLASH_UBOOT_ENV_SIZE:flash-65536   = "256"

#SectionName: "kernel"
FLASH_KERNEL_OFFSET:flash-65536 = "4096"
FLASH_KERNEL_SIZE:flash-65536   = "9216"

#SectionName: "rofs"
FLASH_ROFS_OFFSET:flash-65536 = "13312"
FLASH_ROFS_SIZE:flash-65536   = "50176"

#SectionName: "rwfs"
FLASH_RWFS_OFFSET:flash-65536 = "63488"
FLASH_RWFS_SIZE:flash-65536   = "2048"

# Enable PFR-specific flash map only when meta-ami-pfr is in BBLAYERS.
OVERRIDES .= "${@':ami-pfr-enabled' if 'meta-ami-pfr' in (d.getVar('BBFILE_COLLECTIONS') or '').split() else ''}"
FLASH_RWFS_SIZE:flash-65536:ami-pfr-enabled = "1984"
FLASH_PFM_OFFSET:flash-65536:ami-pfr-enabled = "65472"
FLASH_PFM_SIZE:flash-65536:ami-pfr-enabled = "64"

