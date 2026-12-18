require u-boot-common-aspeed-sdk_2023.10.inc

require recipes-bsp/u-boot/u-boot-configure.inc

DEPENDS += "mtd-utils"

PROVIDES += "u-boot-fw-utils"
RPROVIDES:${PN} += "u-boot-fw-utils"

INSANE_SKIP:${PN} = "already-stripped"
EXTRA_OEMAKE:class-target = 'CROSS_COMPILE=${TARGET_PREFIX} CC="${CC} ${CFLAGS} ${LDFLAGS}" HOSTCC="${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS}" V=1'
EXTRA_OEMAKE:class-cross = 'HOSTCC="${CC} ${CFLAGS} ${LDFLAGS}" V=1'

inherit uboot-config

FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " file://fw_env_ast2700_nor.config"
SRC_URI:append:ast-mmc = " file://fw_env_ast2700_sw_emmc.config"
SRC_URI:append:ast-ufs = " file://fw_env_ast2700_ufs.config"
SRC_URI:append = " ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-sw-emmc', ' file://0001-ast2700-sw-emmc-bootpart.patch', '', d)}"

ENV_CONFIG_FILE = "fw_env_ast2700_nor.config"
ENV_CONFIG_FILE:ast-mmc = "fw_env_ast2700_sw_emmc.config"
ENV_CONFIG_FILE:ast-ufs = "fw_env_ast2700_ufs.config"

do_compile () {
        oe_runmake envtools
}

do_install () {
        install -d ${D}${base_sbindir}
        install -m 755 ${B}/tools/env/fw_printenv ${D}${base_sbindir}/fw_printenv
        ln -sf fw_printenv ${D}${base_sbindir}/fw_setenv

        install -d ${D}${sysconfdir}
        install -m 644 ${UNPACKDIR}/${ENV_CONFIG_FILE} ${D}${sysconfdir}/fw_env.config
}

do_install:class-cross () {
        install -d ${D}${bindir_cross}
        install -m 755 ${B}/tools/env/fw_printenv ${D}${bindir_cross}/fw_printenv
        ln -sf fw_printenv ${D}${bindir_cross}/fw_setenv
}

SYSROOT_DIRS:append:class-cross = " ${bindir_cross}"

PACKAGE_ARCH = "${MACHINE_ARCH}"
BBCLASSEXTEND = "cross"

