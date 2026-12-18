IMAGE_INSTALL:append = " bmc-init"
IMAGE_INSTALL:remove = " packagegroup-fsl-optee-imx "

OBMC_WEBUI = "webui-vue"
OBMC_IMAGE_EXTRA_INSTALL:append:nxp = " webui-vue phosphor-image-signing"

SPL_BINARY = ""
UBOOT_SUFFIX = "imx93-container"

python do_generate_static:prepend() {
    import os

    deploy_dir = d.getVar("DEPLOY_DIR_IMAGE")
    container_name = "imx-boot-%s-qspi.bin-flash_singleboot_flexspi" % d.getVar("MACHINE")
    container_path = os.path.join(deploy_dir, container_name)
    if not os.path.isfile(container_path):
        bb.fatal("Missing QSPI FlexSPI boot container: %s" % container_path)
    with open(container_path, "rb") as container:
        container.seek(0x400)
        if container.read(4) != b"FCFB":
            bb.fatal("QSPI boot container has no FlexSPI configuration block at 0x400: %s" % container_path)

    container_link = os.path.join(deploy_dir, "u-boot.imx93-container")
    if os.path.lexists(container_link):
        os.unlink(container_link)
    os.symlink(container_name, container_link)
}

python do_generate_static:append() {
    import glob
    import os

    deploy_dir = d.getVar("IMGDEPLOYDIR")
    current_name = d.getVar("IMAGE_NAME")
    image_link_name = d.getVar("IMAGE_LINK_NAME")
    current_prefix = os.path.join(deploy_dir, current_name + ".static.mtd")

    for artifact in glob.glob(os.path.join(deploy_dir, image_link_name + "-*.static.mtd*")):
        if not artifact.startswith(current_prefix):
            os.unlink(artifact)
}

do_generate_static[depends] += " imx-boot:do_deploy"
