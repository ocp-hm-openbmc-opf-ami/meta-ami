FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " file://enable-ncsi.cfg"
KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/enable-ncsi.cfg"

SRC_URI:append = " file://disable-stmmac.cfg"
KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/disable-stmmac.cfg"

SRC_URI:append = " file://enable-pmbus.cfg"
KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/enable-pmbus.cfg"

SRC_URI:append = " file://disable-multimedia.cfg"
KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/disable-multimedia.cfg"

SRC_URI += " file://imx_defconfig "
SRC_URI += " file://dts-imx93/imx93-11x11-evk-bmc-host.dts "
SRC_URI += " file://0004-imx93-secure-enclave-support.patch "
SRC_URI += " file://0005-imx93-ele-trng.patch "
SRC_URI += " file://0006-imx93-ele-ami-seco-compat.patch "
S = "${WORKDIR}/git"

# Copy defconfig into kernel source before metadata check
do_kernel_metadata:prepend() {
    cp ${UNPACKDIR}/imx_defconfig ${S}/arch/arm64/configs/
}

do_configure:append() {
    install -m 0644 ${UNPACKDIR}/dts-imx93/imx93-11x11-evk-bmc-host.dts \
        ${S}/arch/arm64/boot/dts/freescale/
    if ! grep -q "imx93-11x11-evk-bmc-host.dtb" \
        ${S}/arch/arm64/boot/dts/freescale/Makefile; then
        printf '\ndtb-$(CONFIG_ARCH_MXC) += imx93-11x11-evk-bmc-host.dtb\n' \
            >> ${S}/arch/arm64/boot/dts/freescale/Makefile
    fi
}

