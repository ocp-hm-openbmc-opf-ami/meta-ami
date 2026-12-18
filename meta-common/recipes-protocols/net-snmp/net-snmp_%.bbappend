FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

EXTRA_OECONF += "--disable-des \
                --enable-blumenthal-aes \
                "
SRC_URI += " \
    file://net-snmp-create-v3-user \
    file://0001-SNMP-lock-mode.patch \
    file://0002-Fix-for-unclosed-sockets.patch \
    file://CVE-2025-68615.patch \
    file://CVE-2026-89147-prereq01-da5728052.patch \
    file://CVE-2026-89147-prereq02-ebbf55dc3.patch \
    file://CVE-2026-89147-prereq03-ab94dd803.patch \
    file://CVE-2026-89147-prereq04-b1efa55e0.patch \
    file://CVE-2026-89147-prereq05-ac3ff04ce.patch \
    file://CVE-2026-89147.patch \
    "

do_install:append(){

    install -m 0644 ${UNPACKDIR}/snmpd.conf ${D}/etc/snmp/snmpd.conf
    touch ${D}/usr/share/snmp/snmpd.conf
    chmod 0744 ${D}/usr/share/snmp/snmpd.conf
    install -m 0755 ${UNPACKDIR}/net-snmp-create-v3-user ${D}${bindir}/AMI-snmp-create-v3-user
    rm -f ${D}${systemd_unitdir}/system/snmptrapd.service || true
    rm -f ${D}${sbindir}/snmptrapd || true
    rm -f ${D}${bindir}/snmp*
}
FILES_${PN}-dev += ""
FILES_${PN} += "${bindir}/AMI-snmp-create-v3-user"

LDFLAGS += "-lsystemd"

# Prevent expecting the snmptrapd.service unit (we remove it above)
SYSTEMD_SERVICE:${PN}-server-snmptrapd = ""

