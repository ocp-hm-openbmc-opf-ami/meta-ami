FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " file://init-options"

do_install:append() {
    install -m 0644 ${UNPACKDIR}/init-options ${D}/init-options
}
