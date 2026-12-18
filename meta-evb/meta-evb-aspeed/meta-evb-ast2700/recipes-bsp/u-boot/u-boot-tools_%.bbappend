FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append = " \
    file://v1-0001-lib-ecdsa-Add-support-for-loading-ECDSA-pubkey.patch \
    file://0002-tools-add-lms-fit-signing.patch \
    file://0003-tools-build-lms-merkle-trees-with-multiple-threads.patch \
    file://0004-tools-reserve-fit-space-for-lms-signatures.patch \
    file://uboot-lms-keygen \
    "

# ami-fit-signing-select generates fallback LMS keys with uboot-lms-keygen.
# The wrapper adapts its "lms-sha256-hX-wY" argument to this lms-keygen.
do_install:append:class-native () {
    install -m 0755 ${B}/tools/lms-keygen ${D}${bindir}/uboot-lms-keygen-aspeed
    install -m 0755 ${UNPACKDIR}/uboot-lms-keygen ${D}${bindir}/uboot-lms-keygen
}
