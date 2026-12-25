FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/obmc-ikvm;branch=main;protocol=https"


SRCREV = "5166b6d02d1004f36b2712024f8c442cda1e68c4"
SYSTEMD_SERVICE:${PN}:remove = "obmc-ikvm.service"
SYSTEMD_SERVICE:${PN} += "start-ipkvm.service start-ipkvm.socket start-dummy-ipkvm-client.service"
SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', 'start-ipkvm1.service start-ipkvm1.socket start-dummy-ipkvm1-client.service', '', d)}"

EXTRA_OEMESON:append:nuvoton = " -DNUVOTON=enabled"

# libjpeg headers for the Nuvoton RGB565->JPEG conversion (BSOD / video record)
DEPENDS:append:nuvoton = " jpeg"

PACKAGECONFIG:append = "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', ' dual_node', ' ', d)}"
PACKAGECONFIG[dual_node] = "-Ddual_node=enabled,-Ddual_node=disabled"

FILES:${PN} += "${systemd_system_unitdir}/start-ipkvm*"
