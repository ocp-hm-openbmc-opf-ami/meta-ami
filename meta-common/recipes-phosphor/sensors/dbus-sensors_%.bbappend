FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += "git://git.ami.com/core/ami-bmc/one-tree/core/dbus-sensors.git;branch=master;protocol=https;name=override;"
SRCREV_FORMAT = "override"
SRCREV_override = "292fceb51a1afd3c62826f103ad1e48f822f3df7"

SRC_URI:append = "\
     file://intrusionsensor-depend-on-networkd.conf \
     "
SRC_URI_EGS:append =  " \
             file://0001-converted-index-to-0-based-and-made-pwm-starts-from-.patch \
             "
SRC_URI:append = "${@bb.utils.contains('BBFILE_COLLECTIONS', 'egs', SRC_URI_EGS, '', d)}"

PACKAGECONFIG[digital] = "-Ddigital=enabled, -Ddigital=disabled"
PACKAGECONFIG[damagedsensor] = "-Ddamaged-sensor=enabled, -Ddamaged-sensor=disabled"
PACKAGECONFIG[dbusadcsensor] = "-Ddbus-adc=enabled, -Ddbus-adc=disabled"
PACKAGECONFIG[external] = "-Dexternal=enabled, -Dexternal=disabled"

PACKAGECONFIG:append = " digital \
            damagedsensor \
            external \
"

PACKAGECONFIG:remove = " mctpreactor "


SYSTEMD_SERVICE:${PN}:append = " ${@bb.utils.contains('PACKAGECONFIG', 'digital', \
                                               'xyz.openbmc_project.digitaldiscrete.service', \
                                               '', d)}"


SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('PACKAGECONFIG', 'damagedsensor', \
                                               'xyz.openbmc_project.damagedsensor.service', \
                                               '', d)}"
