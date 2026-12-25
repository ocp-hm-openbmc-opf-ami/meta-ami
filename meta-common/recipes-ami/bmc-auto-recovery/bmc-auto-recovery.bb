SUMMARY = "BMC Firmware Auto-Recovery (Single Image)"
DESCRIPTION = "Resets BMC auto-recovery U-Boot environment flags after a successful boot"
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://${AMIBASE}/COPYING.AMI;md5=65a69a674f34a9f30737c9f0abd4fc5c"

FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI = "file://bmc-auto-recovery.sh \
           file://bmc-auto-recovery.service"

inherit systemd

RDEPENDS:${PN} += "u-boot-fw-utils"

# Golden image name used for recovery when the current image fails to boot.
RECOVERY_BOOTFILE ?= "obmc-phosphor-image-${MACHINE}.static.mtd"

# Single-image design: U-Boot recovery disables HW ABR and rewrites SPI from offset 0
AUTO_RECOVERY_CONFLICTS = "onetree-dual-image onetree-dual-image-common-conf \
                           onetree-hw-failsafe-boot onetree-single-spi-abr onetree-sync-conf"

python __anonymous() {
    features = set(d.getVar('IMAGE_FEATURES').split())
    if 'onetree-bmc-auto-recovery' not in features:
        return
    conflicts = sorted(features & set(d.getVar('AUTO_RECOVERY_CONFLICTS').split()))
    if conflicts:
        bb.fatal("onetree-bmc-auto-recovery cannot be enabled together with: %s" % " ".join(conflicts))
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/bmc-auto-recovery.sh ${D}${bindir}/bmc-auto-recovery.sh
    sed -i -e 's|@RECOVERY_BOOTFILE@|${RECOVERY_BOOTFILE}|g' ${D}${bindir}/bmc-auto-recovery.sh
    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/bmc-auto-recovery.service ${D}${systemd_system_unitdir}/bmc-auto-recovery.service
}

SYSTEMD_SERVICE:${PN} = "bmc-auto-recovery.service"
SYSTEMD_AUTO_ENABLE:${PN} = "enable"
