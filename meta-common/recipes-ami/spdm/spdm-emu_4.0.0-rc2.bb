SUMMARY = "DMTF SPDM Emulator (requester/responder)"
DESCRIPTION = "spdm-emu is DMTF's sample SPDM requester/responder emulator \
built on top of libspdm. This recipe links it against the libspdm recipe \
already provided by this layer (see spdm/libspdm.bbappend) instead of \
building libspdm's bundled submodule copy a second time."
HOMEPAGE = "https://github.com/DMTF/spdm-emu"
BUGTRACKER = "https://github.com/DMTF/spdm-emu/issues"
LICENSE = "BSD-3-Clause"
LIC_FILES_CHKSUM = "file://LICENSE.md;md5=ed4cfe4688e1ac2cc2e6748766571949"

inherit pkgconfig cmake systemd

FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI = " \
    git://github.com/DMTF/spdm-emu.git;protocol=https;branch=main;tag=${PV};name=spdmemu \
    git://github.com/DMTF/libspdm.git;protocol=https;nobranch=1;name=samplekeys;subpath=unit_test/sample_key;destsuffix=libspdm-sample-key \
    file://0001-cmake-skip-redundant-device-secret-lib-for-system-libspdm.patch \
    file://spdm-requester-emu.service \
"
SRCREV_spdmemu = "eff07cf69d55b9cae7c77557724114a4d9dd8720"
SRCREV_FORMAT = "spdmemu_samplekeys"

SRCREV_samplekeys = "a6994ee593343d93d9c9cc2166f25eaa76c01494"

S = "${UNPACKDIR}/git"

DEPENDS = "libspdm"

PACKAGECONFIG ??= "requester responder"
PACKAGECONFIG[requester] = ""
PACKAGECONFIG[responder] = ""
PACKAGECONFIG[debug] = ""
PACKAGECONFIG[mbedtls] = ",,mbedtls"

SPDM_EMU_TARGET = "${@bb.utils.contains('PACKAGECONFIG', 'debug', 'Debug', 'Release', d)}"
SPDM_EMU_CRYPTO = "${@bb.utils.contains('PACKAGECONFIG', 'mbedtls', 'mbedtls', 'openssl', d)}"

SPDM_EMU_ARCH = "${@'aarch64' if d.getVar('TARGET_ARCH') == 'aarch64' else 'arm'}"

EXTRA_OECMAKE = " \
    -DARCH=${SPDM_EMU_ARCH} \
    -DTOOLCHAIN=NONE \
    -DTARGET=${SPDM_EMU_TARGET} \
    -DCRYPTO=${SPDM_EMU_CRYPTO} \
    -DUSE_SYSTEM_LIBSPDM=ON \
    -DBUILD_VALIDATOR_SAMPLES=OFF \
    -DENABLE_SYSTEMD=OFF \
"

do_install() {
    if ${@bb.utils.contains('PACKAGECONFIG', 'requester', 'true', 'false', d)}; then
        install -d ${D}${bindir}
        install -m 0755 ${B}/bin/spdm_requester_emu ${D}${bindir}/
        install -d ${D}${systemd_system_unitdir}
        install -m 0644 ${UNPACKDIR}/spdm-requester-emu.service ${D}${systemd_system_unitdir}/
    fi

    if ${@bb.utils.contains('PACKAGECONFIG', 'responder', 'true', 'false', d)}; then
        install -d ${D}${bindir}
        install -m 0755 ${B}/bin/spdm_responder_emu ${D}${bindir}/
        install -d ${D}${systemd_system_unitdir}
        install -m 0644 ${S}/spdm_emu/spdm_responder_emu/spdm-responder-emu.service ${D}${systemd_system_unitdir}/
    fi

    install -d ${D}${datadir}/spdm-emu
    cp -r --no-preserve=ownership ${UNPACKDIR}/libspdm-sample-key/. ${D}${datadir}/spdm-emu/
    rm -rf ${D}${datadir}/spdm-emu/.git
}

PACKAGE_BEFORE_PN = "${PN}-requester ${PN}-responder"
SYSTEMD_PACKAGES = "${PN}-requester ${PN}-responder"

SUMMARY:${PN}-requester = "SPDM requester emulator binary"
FILES:${PN}-requester = " \
    ${bindir}/spdm_requester_emu \
    ${systemd_system_unitdir}/spdm-requester-emu.service \
"
SYSTEMD_SERVICE:${PN}-requester = "spdm-requester-emu.service"
SYSTEMD_AUTO_ENABLE:${PN}-requester = "disable"

SUMMARY:${PN}-responder = "SPDM responder emulator binary"
FILES:${PN}-responder = " \
    ${bindir}/spdm_responder_emu \
    ${systemd_system_unitdir}/spdm-responder-emu.service \
"
SYSTEMD_SERVICE:${PN}-responder = "spdm-responder-emu.service"
SYSTEMD_AUTO_ENABLE:${PN}-responder = "disable"

RDEPENDS:${PN} += "bash"
RDEPENDS:${PN} += "${@bb.utils.contains('PACKAGECONFIG', 'requester', '${PN}-requester', '', d)}"
RDEPENDS:${PN} += "${@bb.utils.contains('PACKAGECONFIG', 'responder', '${PN}-responder', '', d)}"

ALLOW_EMPTY:${PN}-requester = "1"
ALLOW_EMPTY:${PN}-responder = "1"
