FILESEXTRAPATHS:prepend := "${THISDIR}/gcc-source:"

# gcc, gcc-runtime and gcc-cross build from the shared tree patched only by gcc-source
SRC_URI += "file://CVE-2026-102010.patch"
