SUMMARY = "KVM dbus interface and monitor service"
DESCRIPTION = "Service providing dbus interface and monitoring for KVM"
LICENSE = "CLOSED"
DEPENDS = "systemd nlohmann-json sdbusplus phosphor-logging phosphor-dbus-interfaces"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/obmc-ikvm;protocol=https;branch=main"

# Use AUTOREV to get the latest revision from the repository
SRCREV = "5166b6d02d1004f36b2712024f8c442cda1e68c4"
#SRCREV = "${AUTOREV}"

# Set the source directory
S = "${WORKDIR}/git/kvm-dbus-monitor"
PV = "1.0+git${SRCPV}"

inherit pkgconfig meson systemd
inherit obmc-phosphor-systemd

SYSTEMD_SERVICE:${PN} += "kvm-dbus-monitor.service"
SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', 'kvm-dbus-monitor1.service', 'auto-video-trigger.timer', d)}"

PACKAGECONFIG:append ="${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', ' dual_node', ' ', d)}"
PACKAGECONFIG[dual_node] = "-Ddual_node=enabled,-Ddual_node=disabled"

FILES:${PN} += "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', '', \
                '${systemd_system_unitdir}/auto-video-trigger.timer \
                 ${systemd_system_unitdir}/auto-video-trigger.service', d)}"


