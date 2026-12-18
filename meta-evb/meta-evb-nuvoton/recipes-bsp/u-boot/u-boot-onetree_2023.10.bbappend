FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

#require u-boot-common-nuvoton_${PV}.inc add only fetch url which is now present in bb file
require u-boot-nuvoton.inc

DEPENDS += "dtc-native"

SRC_URI:append:df-phosphor-mmc = " file://u-boot-emmc.cfg"

SRC_URI:append = " \
	file://0001-Adding_new_file_i2c-npcm_u-boot.patch \
	file://0002-Add-Uboot-Default-PWM-Setting.patch \
	file://0003-Enable-auto-negotiation-of-SGMII-mode-at-U-boot.patch \
	file://0004-read-mac-and-chksum-from-eeprom-wo-dts.patch.patch \
	file://0005-Re-enable-sgmii-auto-neg-feature-after-set-PCS-mode.patch \
	file://0006-u-boot-arbel-Add-the-WOL-init-sequence-as-part-of-la.patch \
	file://0007-Modified-i2c-eeprom-file.patch \
	file://0008-enable-fieldmode-in-uboot-and-save-the-env-before-au.patch \
	file://enable-i2c-eeprom.cfg \
	file://disable_wdt_autostart.cfg \
	file://u-boot-env-update.cfg \
	file://0001-revert-uimage_flash_addr-to-80400000.patch \
	file://enable_secure_boot.cfg \
	file://dts-arbel-npcm845/ \
	"

do_configure:append (){
    cp ${UNPACKDIR}/dts-arbel-npcm845/nuvoton-npcm845-evb.dts ${S}/arch/arm/dts/
}

