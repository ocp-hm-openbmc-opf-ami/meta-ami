# Native tools are not selected by MACHINEOVERRIDES (native clears them).
# Opt in explicitly; other platforms retain their own native patch stacks.
FILESEXTRAPATHS:prepend := "${@d.getVar('THISDIR') + '/files/lms:' if d.getVar('AMI_INTEL_AST2600_LMS') == '1' else ''}"

python __anonymous() {
    if d.getVar("AMI_INTEL_AST2600_LMS") != "1":
        return
    if d.getVar("MACHINE") != "intel-ast2600":
        bb.fatal("AMI_INTEL_AST2600_LMS is supported only for intel-ast2600")
    if bb.data.inherits_class("native", d):
        d.appendVar("SRC_URI", " file://0002-tools-add-liboqs-lms-fit-signing.patch"
                              " file://0003-tools-verify-required-spl-images.patch"
                              " file://0004-tools-build-lms-merkle-trees-with-multiple-threads.patch")
        d.appendVarFlag("do_install", "postfuncs", " ami_intel_lms_tools_install")
}

ami_intel_lms_tools_install() {
    install -m 0755 ${B}/tools/lms_keygen ${D}${bindir}/uboot-lms-keygen
    install -m 0755 ${B}/tools/fdt_add_pubkey ${D}${bindir}/uboot-fdt-add-pubkey
}
