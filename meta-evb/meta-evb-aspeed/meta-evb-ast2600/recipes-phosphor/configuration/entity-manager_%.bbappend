FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append = " \
    file://EVB-2600/ast2600-evb.json \
    file://EVB-2600/EVB-MCTP.json \
    file://EVB-2600/Apisensor.json \
    "
# Only ship EVB-MCTP.json when the AMI_PFR ext-pack is included in the build
#SRC_URI:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-ami-pfr', ' file://EVB-2600/EVB-MCTP.json', '', d)}"

do_install:append(){

     # Remove unnecessary config files. EntityManager spends significant time parsing these.
     rm -rf ${D}/usr/share/entity-manager/configurations/*
     install -m 0444 ${UNPACKDIR}/EVB-2600/ast2600-evb.json ${D}/usr/share/entity-manager/configurations
#    if ${@bb.utils.contains('IMAGE_FEATURES', 'onetree-ami-pfr', 'true', 'false', d)}; then
     install -m 0444 ${UNPACKDIR}/EVB-2600/EVB-MCTP.json ${D}/usr/share/entity-manager/configurations
#    fi
     install -m 0444 ${UNPACKDIR}/EVB-2600/Apisensor.json ${D}/usr/share/entity-manager/configurations

}

