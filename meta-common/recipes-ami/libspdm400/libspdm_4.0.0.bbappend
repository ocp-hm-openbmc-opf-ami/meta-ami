FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

S = "${UNPACKDIR}/git"

SRC_URI = "git://github.com/DMTF/libspdm.git;branch=main;protocol=https;tag=4.0.0-rc2"
SRCREV = "a6994ee593343d93d9c9cc2166f25eaa76c01494"

SRC_URI:append = " \
    file://0007-cryptlib_ext.patch \
    file://0008-Add-sample-SPDM-1.2-APIs-to-sign-CSR.patch \
    file://0010-device-secret-lib-header-compat-shim.patch \
    file://0011-app-facing-macro-compat.patch \
    file://0012-cryptlib-ext-header-compat-shim.patch \
    file://0015-Accept-explicit-CA-FALSE-basic-constraints-in-leaf-cert.patch \
    file://0016-Make-certificate-length-checking-compatible-with-the.patch \
"
BAK_SRC_URI:append = " \
"
LIBSPDM_CFLAGS:append = " -fPIC"

LIBSPDM_ABI_CFLAGS = "\
    -DLIBSPDM_DEBUG_ENABLE=0 \
    -DLIBSPDM_ENABLE_CAPABILITY_EVENT_CAP=0 \
    -DLIBSPDM_ENABLE_CAPABILITY_MEL_CAP=0 \
    -DLIBSPDM_ENABLE_CAPABILITY_GET_KEY_PAIR_INFO_CAP=0 \
    -DLIBSPDM_ENABLE_CAPABILITY_SET_KEY_PAIR_INFO_CAP=0 \
    -DLIBSPDM_HAL_PASS_SPDM_CONTEXT=1 \
    -DLIBSPDM_ENABLE_CAPABILITY_ENDPOINT_INFO_CAP=0 \
"

do_install:append () {
    cp -rf ${S}/os_stub/include ${D}/${includedir}/${BPN}/os_stub/
    cp -rf ${S}/os_stub/spdm_device_secret_lib_sample ${D}/${includedir}/${BPN}/os_stub/

    install -d ${D}${libdir}/pkgconfig
    libspdm_libs=""
    for archive in ${D}${libdir}/*.a; do
        libname=$(basename "$archive" .a)
        case "$libname" in
            *_null) continue ;;
        esac
        libspdm_libs="$libspdm_libs -l${libname#lib}"
    done
    cat > ${D}${libdir}/pkgconfig/libspdm.pc <<EOF
Name: libspdm
Description: DMTF's Reference Implementation of SPDM
Version: ${PV}
Libs: -L${libdir}${libspdm_libs} -lcrypto -lssl
Cflags: -I${includedir}/${BPN} -I${includedir}/${BPN}/hal -I${includedir}/${BPN}/os_stub -I${includedir}/${BPN}/os_stub/spdm_device_secret_lib_sample ${LIBSPDM_ABI_CFLAGS}
EOF
}

FILES:${PN} += "${includedir}/${BPN}/os_stub"
