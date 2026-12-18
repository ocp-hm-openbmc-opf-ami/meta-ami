# SW eMMC image generation for OneTree platforms.
# Produces a standalone SPI image containing only SPL+u-boot; kernel/rootfs/rwfs
# ship separately via the eMMC wic image (see WKS_FILE in layer.conf).

inherit ${AMIBASE}/classes/image_types_phosphor.bbclass

IMAGE_NAME_SUFFIX = "-sw-emmc"

# image_types_phosphor passes this value directly to zstd as a compression
# level option, so it must include the leading dash.
ZSTD_COMPRESSION_LEVEL:onetree-sw-emmc = "-3"

# SW-eMMC/WIC boot image settings. The standalone U-Boot image is deployed
# separately for SPI flash; the WIC partition layout is defined in the WKS file.
SW_EMMC_SPI_IMAGE_SIZE ?= "4096"
SW_EMMC_SPI_UBOOT_BIN ?= "${IMAGE_NAME}-sw-emmc-u-boot.bin"
MMC_UBOOT_SIZE = "${SW_EMMC_SPI_IMAGE_SIZE}"
MMC_UBOOT_IMAGE = "sw-emmc-u-boot.bin"

# Tarball component names and sizes. Sizes are in KB and are used to create
# the standalone kernel and RWFS images included in the ext4.mmc tarball.
TAR_UBOOT_IMAGE = "${MMC_UBOOT_IMAGE}"
TAR_KERNEL_IMAGE = "${SW_EMMC_KERNEL_A_PARTITION_LABEL}"
TAR_ROFS_IMAGE = "${SW_EMMC_ROFS_A_PARTITION_LABEL}"
TAR_RWFS_IMAGE = "${SW_EMMC_RWFS_PARTITION_LABEL}"
MMC_BOOT_PARTITION_SIZE = "${SW_EMMC_KERNEL_A_PARTITION_SIZE_KB}"
MMC_RWFS_SIZE = "${SW_EMMC_RWFS_PARTITION_SIZE_KB}"

do_generate_sw_emmc_image() {
    # Avoid duplicate deploy artifacts from the initramfs image recipe.
    if [ "${PN}" = "${INITRAMFS_IMAGE}" ]; then
        return 0
    fi

    mk_empty_image_zeros ${MMC_UBOOT_IMAGE} ${SW_EMMC_SPI_IMAGE_SIZE}
    do_generate_image_uboot_file ${MMC_UBOOT_IMAGE}
    install -m 644 ${MMC_UBOOT_IMAGE} ${IMGDEPLOYDIR}/${SW_EMMC_SPI_UBOOT_BIN}
    ln -sf ${SW_EMMC_SPI_UBOOT_BIN} ${IMGDEPLOYDIR}/${MMC_UBOOT_IMAGE}
}
do_generate_sw_emmc_image[dirs] = " ${S}/"
do_generate_sw_emmc_image[depends] += " \
        virtual/bootloader:do_deploy \
        "

addtask do_generate_sw_emmc_image before do_image_complete after do_image
