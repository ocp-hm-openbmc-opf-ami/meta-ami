FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

S = "${UNPACKDIR}/git"

SRCREV = "a6994ee593343d93d9c9cc2166f25eaa76c01494"

LIC_FILES_CHKSUM = "file://LICENSE.md;md5=ed4cfe4688e1ac2cc2e6748766571949"

SRC_URI:remove = " \
    file://0001-CMakeLists.txt.patch \
    file://0002-create-libspdm.patch \
    file://0003-Add-libspdm.pc.in.patch \
"

SRC_URI:append = " \
    file://0001-CMakeLists.txt-pqc-4.0.0-rc-rebase.patch \
    file://0002-create-libspdm-pqc-4.0.0-rc-rebase.patch \
    file://0003-Add-libspdm.pc.in-pqc-4.0.0-rc-rebase.patch \
    file://0004-Certificate-buffer-overflow-fix-pqc-4.0.0-rc-rebase.patch \
    file://0005-S3M-Cert-Chain-verify-by-spdm-ignore-DICE-ext-pqc-4.0.0-rc-rebase.patch \
    file://0006-CMakeLists64.patch \
    file://0007-cryptlib_ext.patch \
    file://0008-Add-sample-SPDM-1.2-APIs-to-sign-CSR.patch \
    file://0009-openssllib-cross-sysroot.patch \
    file://0010-device-secret-lib-header-compat-shim.patch \
    file://0011-app-facing-macro-compat.patch \
    file://0012-cryptlib-ext-header-compat-shim.patch \
    file://0013-openssllib-fix-static-lib-buildpaths-qa.patch \
    file://0015-Accept-explicit-CA-FALSE-basic-constraints-in-leaf-cert.patch \
    file://0016-Make-certificate-length-checking-compatible-with-the.patch \
"

EXTRA_OECMAKE:remove = "${@bb.utils.contains('BBFILE_COLLECTIONS', 'ast2700-sdk-layer','-DARCH=arm','',d)}"
EXTRA_OECMAKE:append = " ${@bb.utils.contains('BBFILE_COLLECTIONS', 'ast2700-sdk-layer','-DARCH=aarch64','',d)}"
EXTRA_OECMAKE:remove = "${@bb.utils.contains('BBFILE_COLLECTIONS', 'ast2700-pfr-layer','-DARCH=arm','',d)}"
EXTRA_OECMAKE:append = " ${@bb.utils.contains('BBFILE_COLLECTIONS', 'ast2700-pfr-layer','-DARCH=aarch64','',d)}"
EXTRA_OECMAKE:remove = "${@bb.utils.contains('BBFILE_COLLECTIONS', 'amd-venice','-DARCH=arm','',d)}"
EXTRA_OECMAKE:append = " ${@bb.utils.contains('BBFILE_COLLECTIONS', 'amd-venice','-DARCH=aarch64','',d)}"
EXTRA_OECMAKE:remove = "${@bb.utils.contains('BBFILE_COLLECTIONS', 'npcm845','-DARCH=arm','',d)}"
EXTRA_OECMAKE:append = " ${@bb.utils.contains('BBFILE_COLLECTIONS', 'npcm845','-DARCH=aarch64','',d)}"

EXTRA_OECMAKE:append = " -DDISABLE_TESTS=1"
