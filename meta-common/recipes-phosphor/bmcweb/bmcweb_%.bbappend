FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

EXTRA_OEMESON:append = " \
    ${@bb.utils.contains_any('IMAGE_FEATURES', 'onetree-intel-pfr onetree-ami-pfr', ' -Dredfish-provisioning-feature=enabled', '', d)} \
    ${@bb.utils.contains('BBFILE_COLLECTIONS', 'evb-ast2600', ' -Dupdate_timeout=30','', d)} \
"

PACKAGECONFIG:append = " \
    redfish-dbus-log \
    redfish-dump-log \
"

# add "redfish-hostiface" group
GROUPADD_PARAM:${PN}:append = ";redfish-hostiface"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/bmcweb;branch=master;protocol=https;name=override;"
SRCREV_FORMAT = "override"
SRCREV_override = "f80e45286674d88d67635ec1d38d88acb74309b2"

DEPENDS += "phosphor-snmp"

# To get run time features during build time
python () {
    feats = d.getVar('EXTRA_IMAGE_FEATURES')
    meson_arg = " -Dextra_image_features='%s'" % feats
    d.setVar('EXTRA_OEMESON', d.getVar('EXTRA_OEMESON') + meson_arg)
    
    platform = d.getVar('BBFILE_COLLECTIONS')
    meson_arg = " -Dbbfile_collections='%s'" % platform
    d.setVar('EXTRA_OEMESON', d.getVar('EXTRA_OEMESON') + meson_arg)
    
    fstypes = d.getVar('IMAGE_FSTYPES')
    meson_arg = " -Dimage_fstypes='%s'" % fstypes
    d.setVar('EXTRA_OEMESON', d.getVar('EXTRA_OEMESON') + meson_arg)
}

# To update configuration using ODS tool
python () {
    for k in sorted(d.keys()):
        if k.startswith("BMCWEB_"):
            v = d.getVar(k)
            if v is None:
                continue
            # Normalize boolean values
            if v.lower() in ["true", "false"]:
                opt = v.lower()
            else:
                opt = v

            suffix = k[len("BMCWEB_"):]
            d.appendVar("EXTRA_OEMESON", f" -D{suffix}={opt}")
}

# Remove http-zstd from PACKAGECONFIG
PACKAGECONFIG:remove:pn-bmcweb = "http-zstd"
EXTRA_OEMESON:remove:pn-bmcweb = "-Dhttp-zstd=enabled"
EXTRA_OEMESON:remove:pn-bmcweb = "-Dhttp-zstd=disabled"

