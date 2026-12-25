inherit obmc-phosphor-signining

ROOTFS_POSTPROCESS_COMMAND:remove = "set_user_groupdo_populate_static_lic;"
ROOTFS_POSTPROCESS_COMMAND:append = " set_user_group do_populate_static_lic "


write_flash_size_to_file() {
    flash_size_kb="${FLASH_SIZE}"
    image_size_bytes=$(expr "${flash_size_kb}" \* 1024)
    image_size_hex=$(printf "0x%x" "${image_size_bytes}")
    fw_size_file="${IMAGE_ROOTFS}/etc/FWSize"

    if [ ! -d "${IMAGE_ROOTFS}/etc" ]; then
        echo "Directory ${IMAGE_ROOTFS}/etc does not exist. Creating it."
        mkdir -p "${IMAGE_ROOTFS}/etc"
    fi

    echo "${image_size_hex}" > "${fw_size_file}"
}

# Disable root login when debug-tweaks is not enabled
python __anonymous() {
    if not bb.utils.contains_any("EXTRA_IMAGE_FEATURES", ["debug-tweaks", "allow-root-login"], True, False, d):
        d.appendVar("EXTRA_USERS_PARAMS:pn-obmc-phosphor-image", " usermod -p \"!\" root;")
}

enable_radius_nsswitch() {
    sed -i 's/\(\(passwd\|group\):\s*\).*/\1files systemd ldap radius/' \
        "${IMAGE_ROOTFS}${sysconfdir}/nsswitch.conf"
    sed -i 's/\(shadow:\s*\).*/\1files ldap radius/' \
        "${IMAGE_ROOTFS}${sysconfdir}/nsswitch.conf"
    sed -i 's/enable-cache\s*passwd\s*yes/enable-cache            passwd          no/' ${IMAGE_ROOTFS}/etc/nscd.conf

}

ROOTFS_POSTPROCESS_COMMAND += "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-radius-client', 'enable_radius_nsswitch; ', '', d)}"

ROOTFS_POSTPROCESS_COMMAND += "write_flash_size_to_file; "

inherit qemu

# Generate fipsmodule.cnf at build time by running the target openssl under
# qemu-user, so no first-boot (run-postinsts) step is needed on the read-only rootfs.
do_rootfs[depends] += "qemu-native:do_populate_sysroot"

install_openssl_fips_module() {
    fips_so="${IMAGE_ROOTFS}${libdir}/ossl-modules/fips.so"
    [ -f "${fips_so}" ] || return 0

    install -d ${IMAGE_ROOTFS}${sysconfdir}/ssl
    OPENSSL_MODULES="${IMAGE_ROOTFS}${libdir}/ossl-modules" OPENSSL_CONF=/dev/null \
        ${@qemu_target_binary(d)} -L ${IMAGE_ROOTFS} \
        -E LD_LIBRARY_PATH=${IMAGE_ROOTFS}${libdir}:${IMAGE_ROOTFS}${base_libdir} \
        ${IMAGE_ROOTFS}${bindir}/openssl fipsinstall -module ${fips_so} \
        -out ${IMAGE_ROOTFS}${sysconfdir}/ssl/fipsmodule.cnf -provider_name fips \
        > ${T}/fipsinstall.log 2>&1 || {
            cat ${T}/fipsinstall.log
            bbfatal "openssl fipsinstall failed while building the image"
        }
}

ROOTFS_POSTPROCESS_COMMAND += "${@bb.utils.contains('OPENSSL_FIPS_SUPPORT', 'enabled', 'install_openssl_fips_module; ', '', d)}"

inherit obmc-onetree-apps
