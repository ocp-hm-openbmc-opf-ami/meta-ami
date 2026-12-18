FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

RDEPENDS:${PN} += " libhelper"

PACKAGECONFIG[apisensor] = "-Dapisensor=enabled, -Dapisensor=disabled"

PACKAGECONFIG:append = " apisensor "

# APISENSOR REACTOR
NUM_APISENSOR_REACTORS ?= "5"
EXTRA_OEMESON += "${@bb.utils.contains('PACKAGECONFIG', 'apisensor', '-Dnum_apisensor_reactors=${NUM_APISENSOR_REACTORS}', '', d)}"

SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('PACKAGECONFIG', 'apisensor', \
    ' '.join(['xyz.openbmc_project.apisensor@%d.service' % i \
    for i in range(1, int(d.getVar('NUM_APISENSOR_REACTORS')) + 1)]), '', d)}"



FILES:${PN} += "${systemd_system_unitdir}/xyz.openbmc_project.apisensor@*.service"
