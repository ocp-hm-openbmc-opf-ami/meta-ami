FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI =+ "file://dropbear.default  \
            file://dropbear@.service "
SRC_URI =+ "file://0006-Add-ECC-macro-guard-insecure-cipher-option-and-stric.patch \
            file://localoptions-custom.h \
            file://CVE-2025-14282.patch "

do_configure:append() {
        cat ${UNPACKDIR}/localoptions-custom.h >> ${B}/localoptions.h
}
