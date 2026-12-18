FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

KCS_DEVICE = "ipmi-kcs1"

# Nuvoton not support kcs4
SYSTEMD_SERVICE:${PN}:remove = " ${PN}@ipmi_kcs4.service"

# The URI is required for the autobump script but keep it commented
# to not override the upstream value
# SRC_URI = "git://github.com/openbmc/kcsbridge.git;branch=master;protocol=https"
SRCREV = "43c83c56507cd35982537e5a646ee716f8335b6c"
