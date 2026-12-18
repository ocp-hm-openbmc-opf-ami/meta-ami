FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

PROVIDES += "virtual/kernel"
# Every machine's linux-onetree.bbappend gets validate/generate for free;
# machines with no FLASH_LAYOUT_FILE set in local.conf keep the legacy layout.
inherit dynamic-flash-layout

# All machines in a vendor family share one kernel DTS layout convention
# (${ARCH} already resolves arm/arm64 per-machine via kernel-arch.bbclass),
# so declare the install destination once here instead of duplicating it in
# every machine's linux-onetree.bbappend. Relies on the "aspeed"/"nuvoton"
# MACHINEOVERRIDES tokens set by meta-aspeed/meta-nuvoton's machine includes.
FLASH_LAYOUT_DTSI_DEST:aspeed = "${S}/arch/${ARCH}/boot/dts/aspeed"
FLASH_LAYOUT_DTSI_DEST:nuvoton = "${S}/arch/${ARCH}/boot/dts/nuvoton"


LINUX_VERSION = "6.18.37"

KERNEL_VERSION_SANITY_SKIP = "1"

EXTRA_OEMAKE += "KCFLAGS=-DCONFIG_I3C_MCTP_HELPERS"

#KSRC = "git://git.ami.com/core/ami-bmc/base-tech/linux-lf.git;protocol=https;branch=onetree-dev-6.6"

# Include this as a comment only for downstream auto-bump
# SRC_URI = "git://git@github.com/intel-bmc/os.linux.kernel.openbmc.linux.git;protocol=ssh;branch=dev-6.1-intel"
SRC_URI = "git://git.ami.com/core/ami-bmc/base-tech/linux-lf.git;protocol=https;branch=onetree-dev-6.18 "

require linux-onetree.inc

# KBRANCH is added for devtool to checkout to the same branch as the linux-lf branch. This variable is only used by the devtool utility and must be updated whenever the linux-lf branch changes.
KBRANCH = "onetree-dev-6.18"

KBUILD_CFLAGS += "-ffile-prefix-map=${WORKDIR}=/usr/src/debug/${PN}/${PV}"
KBUILD_CFLAGS += "-ffile-prefix-map=${B}=/usr/src/debug/${PN}/${PV}"
SRCREV = "14968da450c25f928fdd08f5bbeb9829ae6b68f7"


do_compile:prepend(){
   # device tree compiler flags
   export DTC_FLAGS=-@
}

SRC_URI += "file://dts-ami/ \
	    file://Enable_I3C.cfg \
	    file://eth_over_usb.cfg \
 	    file://nfs_cifs.cfg \
	    file://bootlogo.cfg \
	    file://Enable_i2c_slave.cfg \
	    file://iptables.cfg \
            "

# Include the below cfg file to get the proper mounting of the SD card partitions in Slot 1.
#SRC_URI += " file://enable_regulators_SDcard.cfg \"
# However the power operation gpio pins gets conflict with the voltage regulator pins.
# So after enabling it adjust and handle the power control gpio pins based on the platform configurations.

SRC_URI_NM += "file://disable_nm_sensor.cfg \
               file://disable_smart.cfg \
               "
SRC_URI:append = "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-intelsipack', '', SRC_URI_NM, d)}"

SRC_USB_Gadget_Device = " file://USB-Port-B-as-Gadget-Device.cfg \
                        "

SRC_USB_HOST_Controller = " file://USB-Port-B-as-HOST-Controller.cfg "
SRC_URI:append = "${@bb.utils.contains('USB_Port_B_Function', 'Gadget-Device', SRC_USB_Gadget_Device, SRC_USB_HOST_Controller, d)}"

NETWORK_BONDING_SRC_URI += " file://bond.cfg \
                           "
SRC_URI += "${@bb.utils.contains('ENABLE_BONDING', 'network-bond', NETWORK_BONDING_SRC_URI,'', d)}"

SRC_URI:append = " ${@bb.utils.contains('ENABLE_COMMUNITY_MCTP_KERNEL_MODE', '1', ' file://Enable_MCTP_vdm.cfg ', '', d)}"

do_configure:append(){
    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-non-aen-support', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_AMI_NON_AEN_SUPPORT=y" >> ${B}/.config
    fi

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-non-aen-support', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_AMI_TIMER_INTERVAL_FOR_GET_LINK_STATUS=${NCSI_POLLING_INTERVAL}" >> ${B}/.config
    fi

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-manual-detect-support', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_AMI_MANUAL_DETECT=y" >> ${B}/.config
    fi

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-async-reset-support', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_AMI_ASYNC_RESET=y" >> ${B}/.config
    fi

    if ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-intel-oem-bmc2host', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_OEM_CMD_INTEL_BMC2HOST=y" >> ${B}/.config
    elif ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-intel-oem-bmc2host-oob', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_OEM_CMD_INTEL_BMC2NET=y" >> ${B}/.config
    elif ${@bb.utils.contains('EXTRA_IMAGE_FEATURES', 'onetree-network-ncsi-intel-oem-bmc2host-both', 'true', 'false', d)}; then
       echo "CONFIG_NCSI_OEM_CMD_INTEL_BOTH=y" >> ${B}/.config
    fi
}

# Replacing existing kernel_do_install() with the fix from commit, https://git.yoctoproject.org/poky/commit/meta/classes-recipe/kernel.bbclass?h=styhead&id=5533d33d1e3b9be299230530c8e6ac6d0968631f
# This function can be removed in next LF sync
#

kernel_do_install() {
        #
        # First install the modules
        #
        unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS MACHINE
        if (grep -q -i -e '^CONFIG_MODULES=y$' .config); then
                oe_runmake DEPMOD=echo MODLIB=${D}${nonarch_base_libdir}/modules/${KERNEL_VERSION} INSTALL_FW_PATH=${D}${nonarch_base_libdir}/firmware modules_install
                rm -f "${D}${nonarch_base_libdir}/modules/${KERNEL_VERSION}/build"
                rm -f "${D}${nonarch_base_libdir}/modules/${KERNEL_VERSION}/source"
                # Remove empty module directories to prevent QA issues
                [ -d "${D}${nonarch_base_libdir}/modules/${KERNEL_VERSION}/kernel" ] && find "${D}${nonarch_base_libdir}/modules/${KERNEL_VERSION}/kernel" -type d -empty -delete
        else
                bbnote "no modules to install"
        fi

        #
        # Install various kernel output (zImage, map file, config, module support files)
        #
        install -d ${D}/${KERNEL_IMAGEDEST}

        #
        # When including an initramfs bundle inside a FIT image, the fitImage is created after the install task
        # by do_assemble_fitimage_initramfs.
        # This happens after the generation of the initramfs bundle (done by do_bundle_initramfs).
        # So, at the level of the install task we should not try to install the fitImage. fitImage is still not
        # generated yet.
        # After the generation of the fitImage, the deploy task copies the fitImage from the build directory to
        # the deploy folder.
        #

        for imageType in ${KERNEL_IMAGETYPES} ; do
                if [ $imageType != "fitImage" ] || [ "${INITRAMFS_IMAGE_BUNDLE}" != "1" ] ; then
                        install -m 0644 ${KERNEL_OUTPUT_DIR}/$imageType ${D}/${KERNEL_IMAGEDEST}/$imageType-${KERNEL_VERSION}
                fi
        done

        install -m 0644 System.map ${D}/${KERNEL_IMAGEDEST}/System.map-${KERNEL_VERSION}
        install -m 0644 .config ${D}/${KERNEL_IMAGEDEST}/config-${KERNEL_VERSION}
        install -m 0644 vmlinux ${D}/${KERNEL_IMAGEDEST}/vmlinux-${KERNEL_VERSION}
        ! [ -e Module.symvers ] || install -m 0644 Module.symvers ${D}/${KERNEL_IMAGEDEST}/Module.symvers-${KERNEL_VERSION}

}


SRC_URI += "file://CVE-2026-74608.patch"

SRC_URI += "file://CVE-2026-74616.patch"

SRC_URI += "file://CVE-2026-74705.patch"

SRC_URI += "file://CVE-2026-74746.patch"

SRC_URI += "file://CVE-2026-80589.patch"

SRC_URI += "file://CVE-2026-80603.patch"

SRC_URI += "file://CVE-2026-93207.patch"

SRC_URI += "file://CVE-2026-89634.patch"

SRC_URI += "file://CVE-2026-89541.patch"

SRC_URI += "file://CVE-2026-74327.patch"

SRC_URI += "file://CVE-2026-74566.patch"

SRC_URI += "file://CVE-2026-74331.patch"

SRC_URI += "file://CVE-2026-74329.patch"

SRC_URI += "file://CVE-2026-74308.patch"

SRC_URI += "file://CVE-2026-72379.patch"

SRC_URI += "file://CVE-2026-72396.patch"

SRC_URI += "file://CVE-2026-72349.patch"

SRC_URI += "file://CVE-2026-72256.patch"

SRC_URI += "file://CVE-2026-72218.patch"

SRC_URI += "file://CVE-2026-72219.patch"

SRC_URI += "file://CVE-2026-72132.patch"

SRC_URI += "file://CVE-2026-72155.patch"

SRC_URI += "file://CVE-2026-72106.patch"

SRC_URI += "file://CVE-2026-72096.patch"

SRC_URI += "file://CVE-2026-72068.patch"

SRC_URI += "file://CVE-2026-74683.patch"

SRC_URI += "file://CVE-2026-74694.patch"

SRC_URI += "file://CVE-2026-74657.patch"

SRC_URI += "file://CVE-2026-74673.patch"

SRC_URI += "file://CVE-2026-74619.patch"

SRC_URI += "file://CVE-2026-74636.patch"

SRC_URI += "file://CVE-2026-74599.patch"

SRC_URI += "file://CVE-2026-80660.patch"

SRC_URI += "file://CVE-2026-80636.patch"

SRC_URI += "file://CVE-2026-80744.patch"

SRC_URI += "file://CVE-2026-80742.patch"

SRC_URI += "file://CVE-2026-80733.patch"

SRC_URI += "file://CVE-2026-80730.patch"

SRC_URI += "file://CVE-2026-80906.patch"

SRC_URI += "file://CVE-2026-80876.patch"

SRC_URI += "file://CVE-2026-80824.patch"

SRC_URI += "file://CVE-2026-80830.patch"

SRC_URI += "file://CVE-2026-80837.patch"

SRC_URI += "file://CVE-2026-80793.patch"

SRC_URI += "file://CVE-2026-80808.patch"

SRC_URI += "file://CVE-2026-80792.patch"

SRC_URI += "file://CVE-2026-80781.patch"

SRC_URI += "file://CVE-2026-80918.patch"

SRC_URI += "file://CVE-2026-89765.patch"

SRC_URI += "file://CVE-2026-89756.patch"

SRC_URI += "file://CVE-2026-89753.patch"

SRC_URI += "file://CVE-2026-89749.patch"

SRC_URI += "file://CVE-2026-89710.patch"

SRC_URI += "file://CVE-2026-89640.patch"

SRC_URI += "file://CVE-2026-89595.patch"

SRC_URI += "file://CVE-2026-89550.patch"

SRC_URI += "file://CVE-2026-89551.patch"

SRC_URI += "file://CVE-2026-89548.patch"

SRC_URI += "file://CVE-2026-89549.patch"

SRC_URI += "file://CVE-2026-89547.patch"

SRC_URI += "file://CVE-2026-89540.patch"

SRC_URI += "file://CVE-2026-89538.patch"

SRC_URI += "file://CVE-2026-89515.patch"

SRC_URI += "file://CVE-2026-81007.patch"

SRC_URI += "file://CVE-2026-81002.patch"

SRC_URI += "file://CVE-2026-80963.patch"

SRC_URI += "file://CVE-2026-80977.patch"

SRC_URI += "file://CVE-2026-80952.patch"

SRC_URI += "file://CVE-2026-89998.patch"

SRC_URI += "file://CVE-2026-90203.patch"

SRC_URI += "file://CVE-2026-93046.patch"

SRC_URI += "file://CVE-2026-90062.patch"

SRC_URI += "file://CVE-2026-90003.patch"

SRC_URI += "file://CVE-2026-93189.patch"

SRC_URI += "file://CVE-2026-89997.patch"

SRC_URI += "file://CVE-2026-90329.patch"

SRC_URI += "file://CVE-2026-89823.patch"

SRC_URI += "file://CVE-2026-90102.patch"

SRC_URI += "file://CVE-2026-89542.patch"

SRC_URI += "file://CVE-2026-89536.patch"

SRC_URI += "file://CVE-2026-90103.patch"

SRC_URI += "file://CVE-2026-90063.patch"

SRC_URI += "file://CVE-2026-68461.patch"
SRC_URI += "file://CVE-2026-74256.patch"
SRC_URI += "file://CVE-2026-74567.patch"
SRC_URI += "file://CVE-2026-72110.patch"
SRC_URI += "file://CVE-2026-74359.patch"
SRC_URI += "file://CVE-2026-74579.patch"
SRC_URI += "file://CVE-2026-72225.patch"
SRC_URI += "file://CVE-2026-74471.patch"
SRC_URI += "file://CVE-2026-74714.patch"
SRC_URI += "file://CVE-2026-72250.patch"
SRC_URI += "file://CVE-2026-74550.patch"
SRC_URI += "file://CVE-2026-72172.patch"
SRC_URI += "file://CVE-2026-72502.patch"
SRC_URI += "file://CVE-2026-72067.patch"
SRC_URI += "file://CVE-2026-72247.patch"
SRC_URI += "file://CVE-2026-72400.patch"
SRC_URI += "file://CVE-2026-74289.patch"
SRC_URI += "file://CVE-2026-72419.patch"
SRC_URI += "file://CVE-2026-72347.patch"
SRC_URI += "file://CVE-2026-74582.patch"
SRC_URI += "file://CVE-2026-74519.patch"
SRC_URI += "file://CVE-2026-72444.patch"
SRC_URI += "file://CVE-2026-74288.patch"
SRC_URI += "file://CVE-2026-74662.patch"
SRC_URI += "file://CVE-2026-80725.patch"
SRC_URI += "file://CVE-2026-53362.patch"
SRC_URI += "file://CVE-2026-53366.patch"
SRC_URI += "file://CVE-2026-74726.patch"
SRC_URI += "file://CVE-2026-72252.patch"
SRC_URI += "file://CVE-2026-72350.patch"
SRC_URI += "file://CVE-2026-72310.patch"
SRC_URI += "file://CVE-2026-74564.patch"
SRC_URI += "file://CVE-2026-72102.patch"
SRC_URI += "file://CVE-2026-74270.patch"
SRC_URI += "file://CVE-2026-74330.patch"
SRC_URI += "file://CVE-2026-72066.patch"
SRC_URI += "file://CVE-2026-72254.patch"
SRC_URI += "file://CVE-2026-72255.patch"
SRC_URI += "file://CVE-2026-72487.patch"

SRC_URI += "file://CVE-2026-90049.patch"

SRC_URI += "file://CVE-2026-89786.patch"

SRC_URI += "file://CVE-2026-90235.patch"

SRC_URI += "file://CVE-2026-90151.patch"

SRC_URI += "file://CVE-2026-90110.patch"

SRC_URI += "file://CVE-2026-74630.patch"

SRC_URI += "file://CVE-2026-74594.patch"

SRC_URI += "file://CVE-2026-80718.patch"

SRC_URI += "file://CVE-2026-80677.patch"

SRC_URI += "file://CVE-2026-80646.patch"

SRC_URI += "file://CVE-2026-74696.patch"

SRC_URI += "file://CVE-2026-74656.patch"

SRC_URI += "file://CVE-2026-74668.patch"

SRC_URI += "file://CVE-2026-74667.patch"

SRC_URI += "file://CVE-2026-74666.patch"

SRC_URI += "file://CVE-2026-74624.patch"

SRC_URI += "file://CVE-2026-74606.patch"

SRC_URI += "file://CVE-2026-74601.patch"

SRC_URI += "file://CVE-2026-74598.patch"

SRC_URI += "file://CVE-2026-80578.patch"

SRC_URI += "file://CVE-2026-80664.patch"

SRC_URI += "file://CVE-2026-80590.patch"

SRC_URI += "file://CVE-2026-52915.patch"

SRC_URI += "file://CVE-2026-23278.patch"
SRC_URI += " file://0001-netfilter-nf_tables-fix-implicit-fallthrough.patch "

SRC_URI += "file://CVE-2026-72392.patch"
SRC_URI += "file://CVE-2026-80806.patch"
SRC_URI += "file://CVE-2026-68118.patch"
SRC_URI += "file://CVE-2026-74658.patch"
SRC_URI += "file://CVE-2026-74672.patch"
SRC_URI += "file://CVE-2026-98432.patch"
SRC_URI += "file://CVE-2026-99999.patch"
SRC_URI += "file://CVE-2026-64556.patch"
SRC_URI += "file://CVE-2026-68088.patch"
SRC_URI += "file://CVE-2026-64542.patch"
SRC_URI += "file://CVE-2026-64554.patch"
SRC_URI += "file://CVE-2026-64538.patch"
SRC_URI += "file://CVE-2026-64560.patch"
SRC_URI += "file://CVE-2026-68388.patch"
SRC_URI += "file://CVE-2026-68340.patch"
SRC_URI += "file://CVE-2026-68338.patch"
SRC_URI += "file://CVE-2026-68336.patch"
SRC_URI += "file://CVE-2026-68206.patch"
SRC_URI += "file://CVE-2026-68416.patch"
SRC_URI += "file://CVE-2026-68187.patch"
SRC_URI += "file://CVE-2026-68146.patch"
SRC_URI += "file://CVE-2026-68136.patch"
SRC_URI += "file://CVE-2026-68132.patch"
SRC_URI += "file://CVE-2026-68124.patch"
SRC_URI += "file://CVE-2026-68149.patch"
SRC_URI += "file://CVE-2026-68145.patch"
SRC_URI += "file://CVE-2026-89485.patch"

SRC_URI += "file://CVE-2026-52988-prereq01-b29b67c729de.patch"
SRC_URI += "file://CVE-2026-52988-prereq02-f6410d18c1e2.patch"
SRC_URI += "file://CVE-2026-74565.patch"
SRC_URI += "file://CVE-2026-52988-prereq04-8545f4ef9eae.patch"
SRC_URI += "file://CVE-2026-52988-prereq05-197a03f5fa9d.patch"
SRC_URI += "file://CVE-2026-52988-prereq06-7b32eba3fad8.patch"
SRC_URI += "file://CVE-2026-52988.patch"

SRC_URI += "file://CVE-2026-53005.patch"

SRC_URI += "file://CVE-2026-53078.patch"

SRC_URI += "file://CVE-2026-53392.patch"

SRC_URI += "file://CVE-2026-53400.patch"
SRC_URI += "file://CVE-2026-53400-prereq01-af6048e91305.patch"
SRC_URI += "file://CVE-2026-53400-prereq02-9ec02cc9a04e.patch"
SRC_URI += "file://CVE-2026-53400-prereq03-3351c5e77749.patch"

SRC_URI += "file://CVE-2026-63829.patch"

SRC_URI += "file://CVE-2026-63978.patch"

SRC_URI += "file://CVE-2026-64388.patch"

SRC_URI += "file://CVE-2026-64424.patch"

SRC_URI += "file://CVE-2026-64425.patch"

SRC_URI += "file://CVE-2026-64523.patch"

SRC_URI += "file://CVE-2026-64545.patch"

SRC_URI += "file://CVE-2026-64546.patch"

SRC_URI += "file://CVE-2026-64548.patch"

SRC_URI += "file://CVE-2026-68374.patch"

SRC_URI += "file://CVE-2026-72320.patch"

SRC_URI += "file://CVE-2026-72395.patch"

SRC_URI += "file://CVE-2026-72397.patch"

SRC_URI += "file://CVE-2026-72418.patch"

SRC_URI += "file://CVE-2026-72472.patch"

SRC_URI += "file://CVE-2026-72493.patch"

SRC_URI += "file://CVE-2026-74264.patch"

SRC_URI += "file://CVE-2026-74268.patch"

SRC_URI += "file://CVE-2026-74305.patch"

SRC_URI += "file://CVE-2026-74347.patch"

SRC_URI += "file://CVE-2026-74695.patch"

SRC_URI += "file://CVE-2026-74711.patch"

SRC_URI += "file://CVE-2026-80579.patch"

SRC_URI += "file://CVE-2026-80580.patch"

SRC_URI += "file://CVE-2026-80604.patch"

SRC_URI += "file://CVE-2026-80637.patch"

SRC_URI += "file://CVE-2026-89520.patch"

SRC_URI += "file://CVE-2026-89545.patch"

SRC_URI += "file://CVE-2026-89561.patch"

SRC_URI += "file://CVE-2026-89564.patch"

SRC_URI += "file://CVE-2026-89632.patch"

SRC_URI += "file://CVE-2026-89633-prereq01-9eed72e9534b.patch"
SRC_URI += "file://CVE-2026-89633.patch"

SRC_URI += "file://CVE-2026-89995.patch"

SRC_URI += "file://CVE-2026-90002.patch"

SRC_URI += "file://CVE-2026-90013.patch"

SRC_URI += "file://CVE-2026-90104.patch"

SRC_URI += "file://CVE-2026-90146.patch"

SRC_URI += "file://CVE-2026-90149.patch"

SRC_URI += "file://CVE-2026-90234.patch"

SRC_URI += "file://CVE-2026-93287.patch"

SRC_URI += "file://CVE-2026-93288.patch"

SRC_URI += "file://CVE-2026-93787.patch"

SRC_URI += "file://CVE-2026-93801.patch"

SRC_URI += "file://CVE-2026-93817.patch"

SRC_URI += "file://CVE-2026-97417.patch"

SRC_URI += "file://CVE-2026-97555.patch"

SRC_URI += "file://CVE-2026-97562.patch"

SRC_URI += "file://CVE-2026-97575.patch"

SRC_URI += "file://CVE-2026-97576.patch"

SRC_URI += "file://CVE-2026-97608.patch"

SRC_URI += "file://CVE-2026-97940.patch"

SRC_URI += "file://CVE-2026-98017.patch"

SRC_URI += "file://CVE-2026-98041.patch"

SRC_URI += "file://CVE-2026-98073.patch"

SRC_URI += "file://CVE-2026-98096.patch"

SRC_URI += "file://CVE-2026-98169.patch"

SRC_URI += "file://CVE-2026-98171.patch"

SRC_URI += "file://CVE-2026-98173.patch"

SRC_URI += "file://CVE-2026-98174.patch"

SRC_URI += "file://CVE-2026-98175.patch"

SRC_URI += "file://CVE-2026-98260.patch"

SRC_URI += "file://CVE-2026-98261.patch"

SRC_URI += "file://CVE-2026-98276.patch"

SRC_URI += "file://CVE-2026-98320.patch"

SRC_URI += "file://CVE-2026-98374.patch"

SRC_URI += "file://CVE-2026-98485.patch"

SRC_URI += "file://CVE-2026-98493-prereq01-8fbfa861dfd4.patch"

SRC_URI += "file://CVE-2026-98493.patch"

SRC_URI += "file://CVE-2025-38730.patch"

SRC_URI += "file://CVE-2026-63858.patch"

SRC_URI += "file://CVE-2026-63979.patch"

SRC_URI += "file://CVE-2026-68399.patch"

SRC_URI += "file://CVE-2026-89537.patch"

SRC_URI += "file://CVE-2026-89631.patch"

SRC_URI += "file://CVE-2026-89638.patch"

SRC_URI += "file://CVE-2026-89709.patch"

SRC_URI += "file://CVE-2026-97565.patch"

SRC_URI += "file://CVE-2026-90315.patch"

SRC_URI += "file://CVE-2026-53091-prereq01-7fb4c1967011.patch"

SRC_URI += "file://CVE-2026-53091.patch"

SRC_URI += "file://CVE-2026-89795-prereq01-1d7be6ff21ed.patch"

SRC_URI += "file://CVE-2026-89795.patch"

SRC_URI += "file://CVE-2026-90237-prereq01-07919126ecfc.patch"

SRC_URI += "file://CVE-2026-90237-prereq02-6e6f2b9b3375.patch"

SRC_URI += "file://CVE-2026-90237-prereq03-7970d6aaf710.patch"

SRC_URI += "file://CVE-2026-90237-prereq04-dcb0f9aefdd6.patch"

SRC_URI += "file://CVE-2026-90237-prereq05-47980b6dbf83.patch"

SRC_URI += "file://CVE-2026-90237-prereq06-9e37388b8070.patch"

SRC_URI += "file://CVE-2026-90237-prereq07-6031487d4e27.patch"

SRC_URI += "file://CVE-2026-90237-prereq08-ac46f3f35b6e.patch"

SRC_URI += "file://CVE-2026-90237-prereq09-fe97fd540a03.patch"

SRC_URI += "file://CVE-2026-90237-prereq10-e3cd138e5607.patch"

SRC_URI += "file://CVE-2026-90237-prereq11-b8b09dc2bf35.patch"

SRC_URI += "file://CVE-2026-90237-prereq12-57f940017a77.patch"

SRC_URI += "file://CVE-2026-90237-prereq13-be57dd9c1c17.patch"

SRC_URI += "file://CVE-2026-90237-prereq14-6fb421bd07f1.patch"

SRC_URI += "file://CVE-2026-90237-prereq15-397c8300972f.patch"

SRC_URI += "file://CVE-2026-90237-prereq16-26fb502773bc.patch"

SRC_URI += "file://CVE-2026-90237-prereq17-5de6c8ad0bcc.patch"

SRC_URI += "file://CVE-2026-90237-prereq18-d4beefc90a66.patch"

SRC_URI += "file://CVE-2026-90237.patch"

SRC_URI += "file://CVE-2026-64572.patch"
SRC_URI += "file://CVE-2026-89784.patch"

SRC_URI += "file://CVE-2026-89787.patch"

SRC_URI += "file://CVE-2026-89802.patch"

SRC_URI += "file://CVE-2026-89816.patch"

SRC_URI += "file://CVE-2026-89933.patch"

SRC_URI += "file://CVE-2026-89982.patch"

SRC_URI += "file://CVE-2026-89983.patch"

SRC_URI += "file://CVE-2026-89996.patch"

SRC_URI += "file://CVE-2026-90019.patch"

SRC_URI += "file://CVE-2026-90054.patch"

SRC_URI += "file://CVE-2026-90061.patch"

SRC_URI += "file://CVE-2026-90125.patch"

SRC_URI += "file://CVE-2026-90135.patch"

SRC_URI += "file://CVE-2026-90148.patch"

SRC_URI += "file://CVE-2026-90150.patch"

SRC_URI += "file://CVE-2026-90267.patch"

SRC_URI += "file://CVE-2026-90303.patch"

SRC_URI += "file://CVE-2026-90318.patch"

SRC_URI += "file://CVE-2026-90334.patch"

SRC_URI += "file://CVE-2026-90335.patch"

SRC_URI += "file://CVE-2026-90336.patch"

SRC_URI += "file://CVE-2026-90337.patch"

SRC_URI += "file://CVE-2026-92494.patch"

SRC_URI += "file://CVE-2026-92499.patch"

SRC_URI += "file://CVE-2026-92500.patch"

SRC_URI += "file://CVE-2026-93117.patch"

SRC_URI += "file://CVE-2026-93163.patch"

SRC_URI += "file://CVE-2026-93172.patch"

SRC_URI += "file://CVE-2026-93182.patch"

SRC_URI += "file://CVE-2026-93200.patch"

SRC_URI += "file://CVE-2026-93206.patch"

SRC_URI += "file://CVE-2026-93231.patch"

SRC_URI += "file://CVE-2026-93243.patch"

SRC_URI += "file://CVE-2026-93283.patch"

SRC_URI += "file://CVE-2026-93825.patch"

SRC_URI += "file://CVE-2026-97480.patch"

SRC_URI += "file://CVE-2026-97481.patch"

SRC_URI += "file://CVE-2026-97503.patch"

SRC_URI += "file://CVE-2026-97505.patch"

SRC_URI += "file://CVE-2026-97558.patch"

SRC_URI += "file://CVE-2026-97561.patch"

SRC_URI += "file://CVE-2026-97563.patch"

SRC_URI += "file://CVE-2026-97597.patch"

SRC_URI += "file://CVE-2026-97598.patch"

SRC_URI += "file://CVE-2026-97901.patch"

SRC_URI += "file://CVE-2026-97906.patch"

SRC_URI += "file://CVE-2026-97933.patch"

SRC_URI += "file://CVE-2026-97938.patch"

SRC_URI += "file://CVE-2026-97949.patch"

SRC_URI += "file://CVE-2026-97950.patch"

SRC_URI += "file://CVE-2026-97961.patch"

SRC_URI += "file://CVE-2026-97984.patch"

SRC_URI += "file://CVE-2026-97998.patch"

SRC_URI += "file://CVE-2026-98021.patch"

SRC_URI += "file://CVE-2026-98022.patch"

SRC_URI += "file://CVE-2026-98031.patch"

SRC_URI += "file://CVE-2026-98076.patch"

SRC_URI += "file://CVE-2026-98095.patch"

SRC_URI += "file://CVE-2026-98103.patch"

SRC_URI += "file://CVE-2026-98127.patch"

SRC_URI += "file://CVE-2026-98199.patch"

SRC_URI += "file://CVE-2026-98213.patch"

SRC_URI += "file://CVE-2026-98233.patch"

SRC_URI += "file://CVE-2026-98255.patch"

SRC_URI += "file://CVE-2026-98284.patch"

SRC_URI += "file://CVE-2026-98299.patch"

SRC_URI += "file://CVE-2026-98300.patch"

SRC_URI += "file://CVE-2026-98317.patch"

SRC_URI += "file://CVE-2026-98319.patch"

SRC_URI += "file://CVE-2026-98321.patch"

SRC_URI += "file://CVE-2026-98379.patch"

SRC_URI += "file://CVE-2026-98383.patch"

SRC_URI += "file://CVE-2026-98384.patch"

SRC_URI += "file://CVE-2026-98394.patch"

SRC_URI += "file://CVE-2026-98402.patch"

SRC_URI += "file://CVE-2026-98405.patch"

SRC_URI += "file://CVE-2026-98451.patch"

SRC_URI += "file://CVE-2026-98452.patch"

SRC_URI += "file://CVE-2026-98477.patch"

SRC_URI += "file://CVE-2026-98484.patch"

SRC_URI += "file://CVE-2026-98507.patch"

SRC_URI += "file://CVE-2026-98531.patch"

SRC_URI += "file://CVE-2026-98532.patch"

SRC_URI += "file://CVE-2026-98537.patch"

SRC_URI += "file://CVE-2026-98538.patch"

SRC_URI += "file://CVE-2026-98547.patch"

SRC_URI += "file://CVE-2026-98567.patch"

SRC_URI += "file://CVE-2026-98573.patch"

SRC_URI += "file://CVE-2026-98591.patch"

SRC_URI += "file://CVE-2026-98625.patch"

SRC_URI += "file://CVE-2026-98636.patch"

SRC_URI += "file://CVE-2026-98656.patch"

SRC_URI += "file://CVE-2026-98750.patch"

SRC_URI += "file://CVE-2026-98752.patch"

SRC_URI += "file://CVE-2026-98763.patch"

SRC_URI += "file://CVE-2026-98766.patch"

SRC_URI += "file://CVE-2026-98801.patch"

SRC_URI += "file://CVE-2026-98812.patch"

SRC_URI += "file://CVE-2026-98834.patch"

SRC_URI += "file://CVE-2026-98853.patch"

SRC_URI += "file://CVE-2026-98981.patch"

SRC_URI += "file://CVE-2026-90421-prereq01-0787e34b894b.patch"
SRC_URI += "file://CVE-2026-90421-prereq02-5e81d109f2e2.patch"
SRC_URI += "file://CVE-2026-90421.patch"

SRC_URI += "file://CVE-2026-98271-prereq01-e4a5b01e59f7.patch"
SRC_URI += "file://CVE-2026-98271.patch"

SRC_URI += "file://CVE-2026-98449.patch"

SRC_URI += "file://CVE-2026-98503-prereq01-550d00aa5819.patch"
SRC_URI += "file://CVE-2026-98503.patch"

SRC_URI += "file://CVE-2026-98628.patch"

SRC_URI += "file://CVE-2026-98747.patch"

SRC_URI += "file://CVE-2026-98816.patch"

SRC_URI += "file://CVE-2026-99288.patch"
