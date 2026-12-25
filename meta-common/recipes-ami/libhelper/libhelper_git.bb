SUMMARY = "libhelper library"
DESCRIPTION = "A common utility library providing hardware interface APIs (GPIO, I2C, etc.) \
               designed to be used by various applications and services."
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://${AMIBASE}/COPYING.AMI;md5=65a69a674f34a9f30737c9f0abd4fc5c"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/libhelper.git;protocol=https;branch=main"
SRCREV = "9430f35e92e09823d30657e01c4cf20b8708fa1d"

PV = "1.0.0"

S = "${UNPACKDIR}/git"

DEPENDS = " \
    boost \
    i2c-tools \
    libgpiod \
    liburing \
    nlohmann-json \
    phosphor-logging \
    sdbusplus \
    "

inherit pkgconfig meson

do_install:append() {
    install -d ${D}${libdir}
    install -d ${D}${includedir}/
    install -d ${D}${includedir}/libhelper/
    install -m 0644 ${S}/src/*.hpp ${D}${includedir}/libhelper/
}

FILES:${PN}-dev += "${includedir}/libhelper/*.hpp"
FILES:${PN} += "${libdir}/libhelper.so*"
