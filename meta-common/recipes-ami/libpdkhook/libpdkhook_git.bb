SUMMARY = "Hardware Abstraction and PDK Hooks Library"
DESCRIPTION = "This library contains PDK hook implementations and APIs to get sensor readings \
               from hardware. It is used by the dbus-sensors APISensor reactor."
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://${AMIBASE}/COPYING.AMI;md5=65a69a674f34a9f30737c9f0abd4fc5c"


SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/libpdkhook.git;protocol=https;branch=main"

SRCREV = "c656dd3dada653a5d99d11848d201bf67148dda1"

S = "${WORKDIR}/git"
PV = "1.0"

inherit  meson pkgconfig

DEPENDS += " \
    boost \
    sdbusplus \
    phosphor-dbus-interfaces \
    phosphor-logging \
    systemd \
    libhelper \
    "

RDEPENDS:${PN} += " libhelper "

do_install:append() {
    install -d ${D}${libdir}
    install -d ${D}${includedir}/
    install -m 0644 ${S}/libpdkhooks/*.hpp ${D}${includedir}/
}

FILES:${PN}-dev += "${includedir}/libpdkhooks/*.hpp"
