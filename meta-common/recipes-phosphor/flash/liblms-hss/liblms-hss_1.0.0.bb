SUMMARY = "LMS/HSS (PQC) signature verification library"
DESCRIPTION = "Hash-based (LMS/HSS, RFC 8554 / NIST SP 800-208) signature \
verification library. Provides lms_hss_linux_verify() used by \
phosphor-software-manager to verify PQC-signed firmware update images. \
Uses OpenSSL for SHA-256."
HOMEPAGE = "https://example.ami.com/liblms-hss"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://LICENSE;md5=ec3ca0c5c621a18101bec4a0e09c4fe3"

DEPENDS = "openssl"

# Keep URI and revision aligned with phosphor-software-manager_%.bbappend.
SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/phosphor-bmc-code-mgmt;branch=main;protocol=https;name=override"
SRCREV_FORMAT = "override"
SRCREV_override = "4f1ebde775cdf454205e0054c4e4c0df4c17f3af"
S = "${WORKDIR}/git/bmc/liblms-hss/files/liblms-hss"

inherit meson pkgconfig

# Installs: liblms_hss.so* and lms_hss_verify.h (handled by meson install)
FILES:${PN} += "${libdir}/liblms_hss.so.*"
FILES:${PN}-dev += "${libdir}/liblms_hss.so ${includedir}/lms_hss_verify.h ${libdir}/pkgconfig/lms_hss.pc"
