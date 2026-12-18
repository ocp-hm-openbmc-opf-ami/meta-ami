# Native tools used by kernel-fitimage and uboot-sign for AST2600.
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append:class-native = " file://0002-tools-add-liboqs-lms-fit-signing.patch \
    file://0003-tools-verify-required-spl-images.patch \
    file://0004-tools-build-lms-merkle-trees-with-multiple-threads.patch \
"

do_install:append:class-native () {
    install -m 0755 ${B}/tools/lms_keygen ${D}${bindir}/uboot-lms-keygen
    install -m 0755 ${B}/tools/fdt_add_pubkey ${D}${bindir}/uboot-fdt-add-pubkey
}
