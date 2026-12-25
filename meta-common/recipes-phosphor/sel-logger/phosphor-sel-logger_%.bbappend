FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"
PROJECT_SRC_DIR := "${THISDIR}/${PN}"

SRCREV_override = "178f50fbeb44458f32268214dd066616a323073e"
AMI_SEL_LOGGER_SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/phosphor-sel-logger.git;branch=master;protocol=https;name=override;"
SRC_URI += "${AMI_SEL_LOGGER_SRC_URI}"
SRCREV_FORMAT = "override"

EXTRA_OEMESON +=  "-Dsel-extended=true"
DEPENDS += "intel-ipmi-oem-ext"
RDEPENDS:${PN} += "intel-ipmi-oem-ext"

DEPENDS:intel-ast2600 += "intel-ipmi-oem"
RDEPENDS:${PN}:intel-ast2600 += "intel-ipmi-oem"
RDEPENDS:${PN}:intel-ast2600:remove = "intel-ipmi-oem-ext"

DEPENDS:intel-ast2700 += "intel-ipmi-oem"
RDEPENDS:${PN}:intel-ast2700 += "intel-ipmi-oem"
RDEPENDS:${PN}:intel-ast2700:remove = "intel-ipmi-oem-ext"

DEPENDS:ast2700-dcscm += "intel-ipmi-oem"
RDEPENDS:${PN}:ast2700-dcscm += "intel-ipmi-oem"
RDEPENDS:${PN}:ast2700-dcscm:remove = "intel-ipmi-oem-ext"

DEPENDS:evb-ast2600 += "intel-ipmi-oem"
RDEPENDS:${PN}:evb-ast2600 += "intel-ipmi-oem"
RDEPENDS:${PN}:evb-ast2600:remove = "intel-ipmi-oem-ext"

DEPENDS:ast2700-default += "intel-ipmi-oem"
RDEPENDS:${PN}:ast2700-default += "intel-ipmi-oem"
RDEPENDS:${PN}:ast2700-default:remove = "intel-ipmi-oem-ext"

PACKAGECONFIG[send-to-logger] = "-Dsend-to-logger=true,-Dsend-to-logger=false"
PACKAGECONFIG[log-threshold] = "-Dlog-threshold=true,-Dlog-threshold=false"
PACKAGECONFIG[log-host] = "-Dlog-host=true,-Dlog-host=false"
PACKAGECONFIG[log-crash] = "-Dlog-crash=true,-Dlog-crash=false"

PACKAGECONFIG:append = "${@' send-to-logger' if (d.getVar('SEL_LOGGER_SEND_TO_LOGGING_SERVICE') or '').upper() != 'FALSE' else ''}"
PACKAGECONFIG:append = "${@' log-threshold' if (d.getVar('SEL_LOGGER_MONITOR_THRESHOLD_EVENTS') or '').upper() != 'FALSE' else ''}"
PACKAGECONFIG:append = "${@' log-host' if (d.getVar('SEL_LOGGER_MONITOR_HOST_ERROR_EVENTS') or '').upper() == 'TRUE' else ''}"
PACKAGECONFIG:append = "${@' log-crash' if (d.getVar('SEL_LOGGER_LOG_CRASH') or '').upper() != 'FALSE' else ''}"
PACKAGECONFIG:remove = "${@'send-to-logger' if (d.getVar('SEL_LOGGER_SEND_TO_LOGGING_SERVICE') or '').upper() == 'FALSE' else ''}"
PACKAGECONFIG:remove = "${@'log-threshold' if (d.getVar('SEL_LOGGER_MONITOR_THRESHOLD_EVENTS') or '').upper() == 'FALSE' else ''}"
PACKAGECONFIG:remove = "${@'log-crash' if (d.getVar('SEL_LOGGER_LOG_CRASH') or '').upper() == 'FALSE' else ''}"

EXTRA_OEMESON:append = "${@' -Dstatic-sensor-number=true' if d.getVar('STATIC_SENSOR_NUMBER_ENABLE') == '1' else ' -Dstatic-sensor-number=false'}"
