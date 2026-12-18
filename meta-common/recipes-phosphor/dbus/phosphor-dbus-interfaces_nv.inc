SRC_URI:prepend = " \
        file://nv/0004-phosphorus-debug-collector-package-integration.patch \
"

SRC_URI:append = " \
        file://nv/Asset.interface.yaml \
        file://nv/Version.interface.yaml \
        file://nv/Value.interface.yaml \
        file://nv/PowerSystemInputs.interface.yaml \
        file://nv/OperationalStatus.interface.yaml \
	file://nv/PortState.interface.yaml \
        file://nv/BootStatus.interface.yaml \
        file://nv/Update-all-meson-build-files.patch \
        file://nv/0006-Add-DeviceState.interface.yaml.patch \
        file://nv/0009-Add-csm-interfaces-for-state-manager.patch \
        file://nv/0010-nvidia-sync-changes-from-gb300nvl-ws-2506-branch.patch \
        file://nv/0011-Add-EMMC-dbus-properties.patch \
        file://nv/0012-Added-nsmd-related-changes-into-dbus.patch \
        file://nv/0013-Adding-changes-for-NSM-sync.patch \
        file://nv/0014-Add-ConflictingOperation-enum-to-Async-Status-interf.patch \
        file://nv/0015-Add-LLDP-Modes-and-RawFrame-dbus-interfaces.patch \
        file://nv/0016-Add-xyz-openbmc_project-Network-LLDP-dbus-interfaces.patch \
        file://nv/0017-Add-nsmd-dbus-interface-updates.patch \
        file://nv/0018-Add-nsmd-missing-dbus-interfaces-for-VRB-2605-12.patch \
        file://nv/0019-Add-missing-nsmd-dbus-interfaces.patch \
        file://nv/0019b-Add-com-nvidia-Software-base-for-non-NVIDIA-gpgpu.patch \
        file://nv/0020-Adding-nsmd-related-changes-for-VRB2605.25.04-tag.patch \
        file://nv/0021-Fix-DOTAuthState-meson-install-directives.patch \
        file://nv/0022-Add-nsmd-required-dbus-interfaces-VRB-2608-09.03.patch \
        file://nv/0023-Fix-missing-meson-install-directives.patch \
"

do_replace_files() {
    # Replace or add files to the ${S} directory, which is the source code directory cloned from git
    install -m 0644 ${UNPACKDIR}/nv/Asset.interface.yaml ${S}/yaml/xyz/openbmc_project/Inventory/Decorator/
    install -m 0644 ${UNPACKDIR}/nv/Version.interface.yaml ${S}/yaml/xyz/openbmc_project/Software/
    install -m 0644 ${UNPACKDIR}/nv/Value.interface.yaml ${S}/yaml/xyz/openbmc_project/Sensor/
    install -m 0644 ${UNPACKDIR}/nv/PowerSystemInputs.interface.yaml ${S}/yaml/xyz/openbmc_project/State/Decorator/
    install -m 0644 ${UNPACKDIR}/nv/OperationalStatus.interface.yaml ${S}/yaml/xyz/openbmc_project/State/Decorator/
    install -m 0644 ${UNPACKDIR}/nv/PortState.interface.yaml ${S}/yaml/xyz/openbmc_project/Inventory/Decorator/
    install -d ${S}/yaml/com/nvidia/RoT/
    install -m 0644 ${UNPACKDIR}/nv/BootStatus.interface.yaml ${S}/yaml/com/nvidia/RoT/
}
addtask replace_files after do_patch before do_configure

EXTRA_OEMESON += "-Ddata_com_nvidia=true"

