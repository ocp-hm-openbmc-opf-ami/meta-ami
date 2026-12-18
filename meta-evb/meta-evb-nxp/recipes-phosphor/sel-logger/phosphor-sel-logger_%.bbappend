PACKAGECONFIG:append = " log-threshold log-alarm log-watchdog send-to-logger"

DEPENDS:remove = "intel-ipmi-oem-ext"
DEPENDS:append = "${@bb.utils.contains('PACKAGECONFIG', 'send-to-logger', ' phosphor-logging', '', d)}"
RDEPENDS:${PN}:remove = "intel-ipmi-oem-ext"

# Use upstream SEL logger on NXP to avoid the AMI fork's Intel dependencies.
SRC_URI:remove = "git://git.ami.com/core/ami-bmc/one-tree/core/phosphor-sel-logger.git;branch=master;protocol=https;name=override;"
SRCREV_FORMAT = "override"
SRCREV_override = "b52235ba74879bd5f5aeac41e2518bb1ad880cd9"

EXTRA_OEMESON:remove = "-Dsel-extended=true"
EXTRA_OEMESON:remove = "-Dlog-crash=false"
EXTRA_OEMESON:remove = "-Dsel-delete=false"
EXTRA_OEMESON:remove = "-Dstatic-sensor-number=false"
EXTRA_OEMESON:remove = "-Dstatic-sensor-number=true"
PACKAGECONFIG:remove = "log-crash"
