FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

CONFIGFILE = "power-config-host0.json"

SRC_URI:append = " file://${CONFIGFILE}"

# SRC_URI:append = " file://0001-Post-Complete-Signal-Handling.patch"
# SRC_URI:append = " file://0002-Polarity-Issue.patch"
# SRC_URI:append = " file://0003-Update-NMIOut-LineName-to-match-DTS.patch"
# SRC_URI:append = " file://0004-support-chassis-on-off-and-post-complete-target.patch"
# SRC_URI:append = " file://power-config-host0.json"
# SRC_URI:append = " file://obmc-chassis-poweroff.target"
# SRC_URI:append = " file://obmc-chassis-poweron.target"
# SRC_URI:append = " file://obmc-post-complete.target"
# SRC_URI:append = " file://backup-bios.sh"

# SYSTEMD_SERVICE:${PN}:append = " obmc-chassis-poweroff.target"
# SYSTEMD_SERVICE:${PN}:append = " obmc-chassis-poweron.target"
# SYSTEMD_SERVICE:${PN}:append = " obmc-post-complete.target"
# SYSTEMD_SERVICE:${PN}:append = " backup-bios.service"

# inherit obmc-phosphor-systemd

# RDEPENDS:${PN} = "bash"

# do_install:append() {
#     install -m 0755 -d ${D}/${datadir}/${BPN}
#     install -m 0644 ${WORKDIR}/power-config-host0.json ${D}${datadir}/${BPN}
#     install -m 0755 ${WORKDIR}/backup-bios.sh ${D}${bindir}/
# }

do_install:append:() {
    install -d ${D}${datadir}/${PN}
    install -m 0644 ${UNPACKDIR}/${CONFIGFILE} ${D}${datadir}/${PN}/${CONFIGFILE}
}
