FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

COMPATIBLE_MACHINE = "evb-ast2600"
UBOOT_ENV_SIZE:ast-mmc = "0x80000"

SRC_URI:append:onetree-sw-emmc = " \
    file://fw_env_evb_sw_emmc.config \
    "

FW_ENV_CONFIG = "fw_env_evb.config"
FW_ENV_CONFIG:onetree-sw-emmc = "fw_env_evb_sw_emmc.config"

NCSI_SRC_URI = "file://ncsi.cfg \
               "

BMC_RECOVERY_SRC_URI = "${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-sw-emmc', '', 'file://bmc-auto-recovery.cfg', d)}"

SRC_URI:append:evb-ast2600 = " \
    file://dts-2600evb \
    file://fw_env_evb.config \
    file://0001-Resolved-boot-spi-error.patch \
    file://evb_ast2600.cfg \
    "

LMS_SECUREBOOT_SRC_URI = " \
    file://0001-BMC-side-verification-of-U-Boot-and-Kernel-FIT-Image.patch \
    file://0001-Host-side-signing-key-and-verification-tools.patch \
    file://0001-LMS-source-code.patch \
    "

# Only pull in LMS secure boot when FIT signing is enabled. CONFIG_SPL_LMS_VERIFY
# makes SPL reject any U-Boot FIT without a key in the SPL DTB, so an unsigned
# build would not boot.
SRC_URI:append = " ${@d.getVar('LMS_SECUREBOOT_SRC_URI') if '1' in (d.getVar('UBOOT_SIGN_ENABLE'), d.getVar('SPL_SIGN_ENABLE')) else ''}"
SRC_URI:append = " ${@'file://Enable-2600-UBoot-and-Kernel-lms-SecureBoot.cfg' if d.getVar('UBOOT_SIGN_ENABLE') == '1' else ''}"
SRC_URI:append = " ${@'file://Enable-2600-SPL-lms-SecureBoot.cfg' if d.getVar('SPL_SIGN_ENABLE') == '1' else ''}"

do_install:append:evb-ast2600 () {
    install -m 0644 ${UNPACKDIR}/${FW_ENV_CONFIG} ${D}${sysconfdir}/fw_env.config
    install -m 0644 ${UNPACKDIR}/${FW_ENV_CONFIG} ${S}/tools/env/fw_env.config
}

do_deploy:prepend:evb-ast2600 () {
    install -m 0644 ${UNPACKDIR}/${FW_ENV_CONFIG} ${UNPACKDIR}/fw_env.config
}

SRC_URI:append = " ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-support', NCSI_SRC_URI, '', d)}"
SRC_URI:append = " ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-bmc-auto-recovery', BMC_RECOVERY_SRC_URI, '', d)}"

do_configure:append:evb-ast2600 (){

    # Copy dts/dtsi files
    cp ${UNPACKDIR}/dts-2600evb/*.dtsi ${S}/arch/arm/dts/
    cp ${UNPACKDIR}/dts-2600evb/*.dts ${S}/arch/arm/dts/

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-support', 'true', 'false', d)}; then
	cp ${UNPACKDIR}/dts-2600evb/ast2600-evb-ncsi.dtsi ${S}/arch/arm/dts/
	echo '#include "ast2600-evb-ncsi.dtsi"' >> ${S}/arch/arm/dts/ast2600-evb.dts
    fi

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-mac-eeprom-support', 'true', 'false', d)}; then
	cp ${UNPACKDIR}/dts-2600evb/ast2600-evb-mac-eeprom.dtsi ${S}/arch/arm/dts/
	echo '#include "ast2600-evb-mac-eeprom.dtsi"' >> ${S}/arch/arm/dts/ast2600-evb.dts
    fi

}
