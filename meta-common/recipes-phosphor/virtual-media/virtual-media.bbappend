FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/firmware.bmc.openbmc.applications.virtual-media;branch=main;protocol=https"


SRCREV = "743a7a487be8c58160751ec6aac54cb879bec1ee"

RDEPENDS:${PN} = "nbd-client nbdkit nfs-export-root"

SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', 'xyz.openbmc_project.VirtualMedia1.service', '', d)}"

PACKAGECONFIG:append = "${@bb.utils.contains('MULTI_HOST_DEFAULT_MODE', '1', ' dual_node', '', d)}"
PACKAGECONFIG[dual_node] = "-Ddual_node=enabled,-Ddual_node=disabled"

# eMMC (LMEDIA) based media redirection, controlled by the onetree-emmc-media-redirect feature
PACKAGECONFIG:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-emmc-media-redirect', ' emmc-media', '', d)}"
PACKAGECONFIG[emmc-media] = "-Demmc-media=enabled,-Demmc-media=disabled"

# SD card (SDMEDIA) based media redirection, controlled by the onetree-sd-media-redirect feature
PACKAGECONFIG:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-sd-media-redirect', ' sd-media', '', d)}"
PACKAGECONFIG[sd-media] = "-Dsd-media=enabled,-Dsd-media=disabled"

FILES_${PN} += "${systemd_system_unitdir}/xyz.openbmc_project.VirtualMedia*.service"

