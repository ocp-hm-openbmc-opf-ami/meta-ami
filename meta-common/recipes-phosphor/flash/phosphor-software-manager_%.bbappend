FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += "git://git.ami.com/core/ami-bmc/one-tree/core/phosphor-bmc-code-mgmt;branch=main;protocol=https;name=override;"
SRCREV_FORMAT = "override"
SRCREV_override = "4f1ebde775cdf454205e0054c4e4c0df4c17f3af"

# Intel PFR changes
EXTRA_OEMESON += "-Dfwupd-script=enabled"

SYSTEMD_SERVICE:${PN}-updater += "fwupd@.service"

EXTRA_OEMESON += "${@bb.utils.contains('IMAGE_FSTYPES', 'intel-pfr', '-Dpfr-update=enabled', '', d)}"
EXTRA_OEMESON += "${@bb.utils.contains('IMAGE_FSTYPES', 'intel-secboot', '-Dpfr-update=enabled', '', d)}"

# Non PFR changes
AMI_NON_PFR = "enabled"
AMI_NON_PFR = "${@'disabled' if (bb.utils.contains('IMAGE_FSTYPES', 'intel-pfr', True, False, d) or bb.utils.contains('IMAGE_FEATURES', 'onetree-ami-pfr', True, False, d)) else 'enabled'}"
EXTRA_OEMESON:append = " -Dami-non-pfr=${AMI_NON_PFR}"
PACKAGECONFIG:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-bios-update', ' flash_bios ','', d)}"
PACKAGECONFIG:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-image-sign', ' verify_signature ','', d)}"

DEPENDS:append = " libpldm"
DEPENDS:remove = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-pldm', 'libpldm', '', d)}"
DEPENDS:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-pldm', ' ot-libpldm', '', d)}"

DEPENDS:remove = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-nvidiasipack', 'libpldm', '', d)}"
DEPENDS:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-nvidiasipack', ' pldm', '', d)}"

# The mirrored source requires liblms_hss unconditionally in meson.build.
# Shared-library runtime dependencies are generated for the linked packages.
DEPENDS:append = " liblms-hss"

RDEPENDS:${PN}-updater:append = " libpldm"
RDEPENDS:${PN}-updater:remove = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-pldm', 'libpldm', '', d)}"
RDEPENDS:${PN}-updater:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-pldm', ' ot-libpldm', '', d)}"

RDEPENDS:${PN}-updater:remove = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-nvidiasipack', 'libpldm', '', d)}"
RDEPENDS:${PN}-updater:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-nvidiasipack', ' pldm', '', d)}"

# NVIDIA's libpldm still uses the original symbol name crc32()
# libpldm renamed it to pldm_edac_crc32() in 0004 patch via the PACKAGE_HEADER_CRC32 macro. 
CXXFLAGS:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-nvidiasipack', ' -Dpldm_edac_crc32=crc32', '', d)}"

# Disable Manager mode and force legacy Updater service
EXTRA_OEMESON:append = " -Dsoftware-update-dbus-interface=disabled"

# Explicit D-Bus service assignments for legacy mode
DBUS_SERVICE:${PN}-version = "xyz.openbmc_project.Software.Version.service"
DBUS_SERVICE:${PN}-updater = "xyz.openbmc_project.Software.BMC.Updater.service"

PACKAGECONFIG[software-update-dbus-interface] = ""

FILES:${PN}-updater:append = "${bindir}/inband-fwupd.sh"
FILES:${PN}-updater:append = " ${bindir}/fwupd-reboot-decision.sh"
FILES:${PN}-updater:append = " ${libexecdir}/phosphor-code-mgmt/pldm-bundle-extraction-tool"

OPTIONAL_IMAGES = "image-bios,image-cpld,image-pldm,image-raid,image-psu,image-nvme"
EXTRA_OEMESON += "${@bb.utils.contains('IMAGE_FSTYPES', 'intel-pfr', '','-Dfwupd-script=enabled', d)}"
EXTRA_OEMESON += "${@bb.utils.contains('IMAGE_FSTYPES', 'intel-pfr', '','-Doptional-images=${OPTIONAL_IMAGES}', d)}"
EXTRA_OEMESON += "${@' -Dfwupd-intel-features=disabled ' if d.getVar('INITRAMFS_IMAGE') else ' -Dfwupd-intel-features=enabled '}"
EXTRA_OEMESON:append = "${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-sw-emmc', ' -Dsw-emmc=enabled', '', d)}"
do_install:append () {
    install -m 0755 ${S}/bmc/ami-scripts/inband-fwupd.sh ${D}${bindir}/inband-fwupd.sh
    install -m 0755 ${S}/bmc/ami-scripts/fwupd-reboot-decision.sh ${D}${bindir}/fwupd-reboot-decision.sh
    install -m 0644 ${S}/bmc/ami-scripts/fwupdinband@.service ${D}${systemd_unitdir}/system/fwupd@.service
    install -m 0644 ${S}/bmc/ami-scripts/reboot-guard-enable.service ${D}${systemd_unitdir}/system/reboot-guard-enable.service
    install -m 0644 ${S}/bmc/ami-scripts/reboot-guard-disable.service ${D}${systemd_unitdir}/system/reboot-guard-disable.service
}
