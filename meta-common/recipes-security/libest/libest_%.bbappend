# Enable libest by applying the OpenSSL 3.x compatibility patches from
# https://github.com/cisco/libest/issues/104 and clearing the upstream
# SKIP_RECIPE guard that disables the meta-security base recipe.

FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI += " \
    file://0001-Fix-duplicate-AM_INIT_AUTOMAKE.patch \
    file://0001-Add-OpenSSL-3.0-compatibility-for-FIPS-APIs.patch \
"

# Patches now provide OpenSSL 3.x support, so the recipe no longer needs skipping.
SKIP_RECIPE[libest] = ""

# Install libEST under /opt/libest (matches the LD_LIBRARY_PATH the enrollment
# agent uses). Relocate the autotools dir vars: setting only --prefix is not
# enough because BitBake passes --bindir/--libdir explicitly.
prefix = "/opt/libest"
exec_prefix = "/opt/libest"
bindir = "${exec_prefix}/bin"
libdir = "${exec_prefix}/lib"
includedir = "${prefix}/include"

# OpenSSL lives in the target sysroot's /usr, independent of the relocated prefix.
EXTRA_OECONF = " \
    --with-ssl-dir=${STAGING_DIR_HOST}/usr \
    --disable-pthreads \
"

# Ship all installed binaries and the shared library from the relocated dirs.
FILES:${PN} = "${bindir}/* ${libdir}/libest-3.2.0p.so"
FILES:${PN}-dev += "${includedir}"
