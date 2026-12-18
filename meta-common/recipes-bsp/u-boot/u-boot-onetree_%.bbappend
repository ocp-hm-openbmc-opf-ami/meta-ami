FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append:onetree-sw-emmc = " file://sw-emmc-support.cfg"

# Shared source integration; keep Intel board DTS and existing CVE patches.
FILESEXTRAPATHS:prepend := "${@d.getVar('THISDIR') + '/files/lms:' if d.getVar('AMI_INTEL_AST2600_LMS') == '1' else ''}"

python __anonymous() {
    if d.getVar("AMI_INTEL_AST2600_LMS") != "1":
        return
    if d.getVar("MACHINE") != "intel-ast2600":
        bb.fatal("AMI_INTEL_AST2600_LMS is supported only for intel-ast2600")
    uboot_sign = d.getVar("UBOOT_SIGN_ENABLE") == "1"
    spl_sign = d.getVar("SPL_SIGN_ENABLE") == "1"
    # CONFIG_SPL_LMS_VERIFY makes SPL reject any U-Boot FIT without a key in
    # the SPL DTB, so an unsigned build would not boot.
    if not (uboot_sign or spl_sign):
        return
    # Resolve all existing overrides first, then append LMS after the Intel
    # CVE patches and the final configuration fragment after intel.cfg.
    uri = d.getVar("SRC_URI") or ""
    uri += " file://0001-BMC-side-verification-of-U-Boot-and-Kernel-FIT-Image.patch"
    uri += " file://0001-Host-side-signing-key-and-verification-tools.patch"
    uri += " file://0001-LMS-source-code.patch"
    uri += " file://enable-intel-ast2600-lms.cfg"
    if uboot_sign:
        uri += " file://enable-intel-ast2600-lms-uboot.cfg"
    if spl_sign:
        uri += " file://enable-intel-ast2600-lms-spl.cfg"
    d.setVar("SRC_URI", uri)
}
