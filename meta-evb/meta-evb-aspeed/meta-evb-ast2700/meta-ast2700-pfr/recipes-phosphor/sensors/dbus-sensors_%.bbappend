FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

PACKAGECONFIG:append = " digital \
            damagedsensor \
            psusensor \
"


SYSTEMD_SERVICE:${PN}:append = " ${@bb.utils.contains('PACKAGECONFIG', 'digital', \
                                               'xyz.openbmc_project.digitaldiscrete.service', \
                                               '', d)}"

SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('PACKAGECONFIG', 'damagedsensor', \
                                               'xyz.openbmc_project.damagedsensor.service', \
                                               '', d)}"
