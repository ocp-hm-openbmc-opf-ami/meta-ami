# Use live D-Bus sensors instead of static sensor mappings for i.MX93 PSM.
PACKAGECONFIG:append = " dynamic-sensors"
PACKAGECONFIG:remove = " hybrid-sensors"

FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"
SRC_URI:append = " file://0001-dbussdr-use-message-object-path.patch"