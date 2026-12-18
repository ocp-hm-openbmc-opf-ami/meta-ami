FILESEXTRAPATHS:prepend := "${THISDIR}/u-boot-nuvoton:"

SRC_URI:append = " file://scm.cfg"
SRC_URI:append = " file://0004-uboot-scm-dts.patch"

# AMI Changes
SRC_URI:append = " file://dts-arbel-npcm845-scm/ \
                 "

do_configure:append (){
    cp ${UNPACKDIR}/dts-arbel-npcm845-scm/nuvoton-npcm845-scm-pincfg.dtsi ${S}/arch/arm/dts/
    cp ${UNPACKDIR}/dts-arbel-npcm845-scm/nuvoton-npcm845-scm.dts ${S}/arch/arm/dts/
}
