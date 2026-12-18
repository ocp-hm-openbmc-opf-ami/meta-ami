FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/libmctp.git;protocol=https;branch=main \
           file://default"
SRCREV = "823b18fbf9d9802a40e1a2800a9f14986209d5cc"


PACKAGECONFIG ??= ""
PACKAGECONFIG[libmctp-kernel-mode] = " -Dmctp-in-kernel-enable=enabled "

inherit obmc-phosphor-dbus-service obmc-phosphor-systemd
inherit meson

DEPENDS += "json-c \
            i2c-tools \
           "
           
SYSTEMD_SERVICE:${PN} = "mctp-pcie-demux.service \
                         mctp-pcie-demux.socket \
                         mctp-pcie-ctrl.service \
                         mctp-spi-demux.socket \
                         mctp-spi-demux.service \
                         mctp-spi-ctrl.service \
                        "
SYSTEMD_SERVICE:${PN}:remove = "${@bb.utils.contains('ENABLE_MCTP_KERNEL_MODE', '1', 'mctp-pcie-demux.service mctp-pcie-demux.socket mctp-pcie-ctrl.service', '', d)}"

CONFFILES:${PN} = "${datadir}/mctp/mctp"

FILES:${PN}:append = "${datadir} ${datadir}/mctp"

do_install:append() {
    install -d ${D}${datadir}/mctp

    if [ -z "$(ls -A ${D}${nonarch_base_libdir}/systemd)" ]; then
        rm -rf ${D}${nonarch_base_libdir}/systemd
    fi

#    if [ -e "${UNPACKDIR}/mctp-restart-notify.service" ]; then
#        install -m 0644 ${UNPACKDIR}/mctp-restart-notify.service ${D}${nonarch_base_libdir}/systemd/system/mctp-restart-notify.service
#    fi
}
