FILESEXTRAPATHS:append:= "${THISDIR}/files:"

INITRAMFS_ROOTFS = "${TMPDIR}/work/${MACHINE}-openbmc-${TARGET_OS}/${INITRAMFS_IMAGE}/${PV}-${PR}/rootfs"

do_generate_static:append() {

    # Plain (non-verity) image-rofs is already packed generically by
    # flash_static_pack_partitions() from the YAML's rofs binary/offset/size;
    # only the verity variant needs packing here. The span must be derived
    # from rofs's own offset+size, not borrowed from FLASH_RWFS_OFFSET - that
    # only equaled rofs's end under the old fixed rofs-then-rwfs ordering and
    # breaks (inverted span) once the YAML reorders partitions.
    verity_image = d.getVar('DM_VERITY_IMAGE', True)
    if verity_image:
        rofs_offset = int(d.getVar('FLASH_ROFS_OFFSET', True))
        rofs_size = int(d.getVar('FLASH_ROFS_SIZE', True))
        _append_image(os.path.join(d.getVar('IMGDEPLOYDIR', True),
                                '%s.%s.verity' % (
                                    d.getVar('IMAGE_LINK_NAME', True),
                                    d.getVar('IMAGE_BASETYPE', True))),
                    rofs_offset, rofs_offset + rofs_size)
}

do_mk_static_symlinks:append() {
    if [ -f ${IMAGE_LINK_NAME}.${IMAGE_BASETYPE}.verity ]
    then
        ln -sf ${IMAGE_LINK_NAME}.${IMAGE_BASETYPE}.verity ${IMGDEPLOYDIR}/image-rofs
    else
        ln -sf ${IMAGE_LINK_NAME}.${IMAGE_BASETYPE} ${IMGDEPLOYDIR}/image-rofs
    fi
}

#have to run POSTPROCESS when verity enabled
deploy_verity_hash() {
    install -D -m 0755 \
        ${STAGING_VERITY_DIR}/${DM_VERITY_IMAGE}.${DM_VERITY_IMAGE_TYPE}.verity.env \
        ${INITRAMFS_ROOTFS}/dm-verity.env
}
IMAGE_POSTPROCESS_COMMAND += '${@bb.utils.contains("DM_VERITY_IMAGE", "obmc-phosphor-image", "deploy_verity_hash; ", "",d)}'

# Todo: Removed entity-manager to avoid build failure
OBMC_IMAGE_EXTRA_INSTALL:append = " \
                                  ipmitool \
                                  phosphor-sel-logger \
                                  phosphor-host-postd \
                                  phosphor-post-code-manager \
                                  default-fru \
                                  dbus-sensors  \
                                 "

clean_pubkey() {
    pubkeypath=$(find ${IMAGE_ROOTFS} -name publickey)
    if [ -n "$pubkeypath" ]; then
      rm -rf ${pubkeypath}
    fi
}

ROOTFS_POSTPROCESS_COMMAND += " clean_pubkey; "
inherit obmc-phosphor-image ${@bb.utils.contains("BBFILE_COLLECTIONS", "restricted", "obmc-phosphor-image-restricted", "",d)}
