FILESEXTRAPATHS:prepend := "${THISDIR}/u-boot-nuvoton:"
# SRCREV = "f6fa0a874b1e2e34ff9fe866c2b5110c2ad73f33"

SRC_URI:append = " file://scm.cfg"
# SRC_URI:append = " file://nuvoton-npcm845-scm-pincfg.dtsi;subdir=git/arch/arm/dts/"
# SRC_URI:append = " file://nuvoton-npcm845-scm.dts;subdir=git/arch/arm/dts/"
# SRC_URI:append = " file://0001-add-w25q512nw-support.patch"
SRC_URI:append = " file://0004-uboot-scm-dts.patch"
# SRC_URI:append = " file://0005-espi-disable-fs-auto.patch"

# AMI Changes
SRC_URI:append = " file://dts-arbel-npcm845-scm/ \
                 "

do_configure:append (){
    cp ${UNPACKDIR}/dts-arbel-npcm845-scm/nuvoton-npcm845-scm-pincfg.dtsi ${S}/arch/arm/dts/
    cp ${UNPACKDIR}/dts-arbel-npcm845-scm/nuvoton-npcm845-scm.dts ${S}/arch/arm/dts/
}
