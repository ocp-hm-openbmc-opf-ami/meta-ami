FILESEXTRAPATHS:prepend:= "${THISDIR}/files:"

SRC_URI:append:intel-ast2600 = "${@bb.utils.contains('IMAGE_FSTYPES', 'intel-pfr', '', ' file://flash-layout-update.cfg  ', d)}"

# fw_printenv/fw_setenv default env must match U-Boot's, else Linux rewrites the SPI env without bootmmc.
SRC_URI:append:evb-ast2600:onetree-sw-emmc = " file://0006-emmc-support-bootarg.patch"
