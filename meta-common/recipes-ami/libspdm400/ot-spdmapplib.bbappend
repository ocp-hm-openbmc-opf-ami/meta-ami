FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append = " \
    file://0001-for-libspdm-4.0.0-rc.patch \
"

EXTRA_OEMESON:append = " \
  -Dlibspdm_debug_mode=false \
"

