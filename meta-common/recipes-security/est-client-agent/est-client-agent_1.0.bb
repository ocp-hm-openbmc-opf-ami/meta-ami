SUMMARY = "EST client enrollment agent for the BMC"
DESCRIPTION = "Boot-time and periodic agent that enrolls or renews the BMC \
identity certificate using libEST (estclient) and installs it for bmcweb. \
If no EST server is configured yet, it does nothing and waits for the user \
to provide server details and start the service."
SECTION = "security"
LICENSE = "CLOSED"

DEPENDS = "sdbusplus boost systemd openssl"
RDEPENDS:${PN} = "libest openssl"

SRC_URI = " \
    file://est-client.conf \
    file://est-enroll.sh \
    file://est-enroll.service \
    file://est-renew.service \
    file://est-renew.timer \
    file://est-config.service \
    file://est-config \
"

# The est-config-daemon sources (C++/meson) live under files/est-config/.
S = "${UNPACKDIR}/est-config"

inherit meson pkgconfig systemd

SYSTEMD_SERVICE:${PN} = "est-enroll.service est-renew.service est-renew.timer est-config.service"
# Renewal timer and the config D-Bus service are enabled; the boot enroll
# service is enabled too but no-ops until the user configures a server.
SYSTEMD_AUTO_ENABLE = "enable"

# meson builds/installs est-config-daemon; install the script, config and
# unit files on top of it.
do_install:append() {
    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/est-enroll.sh ${D}${bindir}/est-enroll.sh

    install -d ${D}${sysconfdir}/est
    install -m 0600 ${UNPACKDIR}/est-client.conf ${D}${sysconfdir}/est/est-client.conf

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/est-enroll.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/est-renew.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/est-renew.timer ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/est-config.service ${D}${systemd_system_unitdir}/
}

FILES:${PN} += " \
    ${bindir}/est-enroll.sh \
    ${bindir}/est-config-daemon \
    ${sysconfdir}/est \
"

# Keep user-edited server config across upgrades.
CONFFILES:${PN} = "${sysconfdir}/est/est-client.conf"
