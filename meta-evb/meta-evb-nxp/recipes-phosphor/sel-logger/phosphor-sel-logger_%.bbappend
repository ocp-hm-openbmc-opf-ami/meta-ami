PACKAGECONFIG:append = " log-threshold log-alarm log-watchdog send-to-logger"

DEPENDS:remove = "intel-ipmi-oem-ext"
DEPENDS:append = "${@bb.utils.contains('PACKAGECONFIG', 'send-to-logger', ' phosphor-logging', '', d)}"
RDEPENDS:${PN}:remove = "intel-ipmi-oem-ext"

# Use upstream SEL logger on NXP to avoid the AMI fork's Intel dependencies.
SRC_URI:remove = "${AMI_SEL_LOGGER_SRC_URI}"
SRCREV:nxp = "5bafde6f7769e314feb7d091d50f20f6631fbb06"

EXTRA_OEMESON:remove = "-Dsel-extended=true"
EXTRA_OEMESON:remove = "-Dlog-crash=false"
EXTRA_OEMESON:remove = "-Dsel-delete=false"
EXTRA_OEMESON:remove = "-Dstatic-sensor-number=false"
EXTRA_OEMESON:remove = "-Dstatic-sensor-number=true"
PACKAGECONFIG:remove = "log-crash"
