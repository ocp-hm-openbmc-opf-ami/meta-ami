FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += " \
    file://0038-ipmi_pass-File-Validation.patch  \
    file://0001-Fix-for-Resource-leak.patch  \
    "

# Default admin IPMI password entry: installed only when allow-root-login is NOT enabled.
SRC_URI += "${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'allow-root-login', '', 'file://ipmi_pass_32;subdir=git/', d)}"
