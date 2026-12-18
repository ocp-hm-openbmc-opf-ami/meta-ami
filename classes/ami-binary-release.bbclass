# AMI Binary RPM Class
# This class provides common functionality for installing binary RPM packages
# Usage:
#   inherit ami-binary-release
#   RPM_NAME = "your-package-rpm-name"
#   RPM_NAME = "name1 name2"  # multiple names supported (fallback order)
#   EXPORT_DEV_RPM = "1"      # optional, exports {RPM_NAME}-dev and -staticdev to sysroot

# RPM_NAME supports a space-separated list of possible RPM names.
# All matching names will be fetched; during install the first found is used.
RPM_NAME ?= ""
EXPORT_DEV_RPM ?= "0"

# Explicitly declare sub-packages to include (space-separated sub-package names)
# e.g. SUB_PKG_RPM = "manager monitor dreport scripts"
SUB_PKG_RPM ?= "libs base"

# Standard settings for binary RPMs
AMI_RPMS_DIR = "${TOPDIR}/ami-binary-rpms"
FILESEXTRAPATHS:prepend := "${AMI_RPMS_DIR}:"

# Default empty SRC_URI, will be set dynamically by Python function
SRC_URI = ""

# Skip QA checks that typically fail for binary packages
INSANE_SKIP:${PN} += "already-stripped file-rdeps"

# Add required dependencies
# Use :append (not +=) so rpm-native is always present regardless of any
# DEPENDS:some-override += "..." usage in inheriting recipes.
DEPENDS:append = " rpm-native"

FILES:${PN} += "/*"

# Standard install function for main RPM
do_install() {
    install -d ${D}

    # Detect Yocto version: new versions set UNPACKDIR, old versions use WORKDIR
    use_old_compatibility_command=0
    if [ -n "${UNPACKDIR}" ]; then
        source_dir="${UNPACKDIR}"
    else
        source_dir="${WORKDIR}"
        use_old_compatibility_command=1
    fi

    extract_rpm() {
        local rpm_file="$1"
        if [ "${use_old_compatibility_command}" = "1" ]; then
            rpm2cpio "${rpm_file}" | (cd ${D} && cpio -idm --no-absolute-filenames)
        else
            rpm2cpio "${rpm_file}" | tar -xzf - --numeric-owner -C ${D}
        fi
    }

    # Extract main RPM — try each name in RPM_NAME (at least one must exist)
    local installed_main=0
    for rpm_name in ${RPM_NAME}; do
        if [ -f "${source_dir}/${rpm_name}-binary.rpm" ]; then
            extract_rpm "${source_dir}/${rpm_name}-binary.rpm"
            installed_main=1
        fi
    done

    # Extract sub-package RPMs (all RPM_NAME × SUB_PKG_RPM combinations, skip missing)
    for rpm_name in ${RPM_NAME}; do
        for subpkg in ${SUB_PKG_RPM}; do
            sub_rpm="${source_dir}/${rpm_name}-${subpkg}-binary.rpm"
            if [ -f "${sub_rpm}" ]; then
                extract_rpm "${sub_rpm}"
            fi
        done
    done
}

# Install dev and staticdev RPMs to sysroot if EXPORT_DEV_RPM is enabled
# At least one dev or staticdev RPM must be successfully extracted.
python do_populate_sysroot:append() {
    if d.getVar('EXPORT_DEV_RPM') != '1':
        return

    import subprocess
    import os

    unpackdir = d.getVar('UNPACKDIR')
    workdir = d.getVar('WORKDIR')
    use_old_compatibility_command = False
    if unpackdir:
        source_dir = unpackdir
    # Old Yocto versions (e.g. 2.4) don't set UNPACKDIR, so fall back to WORKDIR
    elif workdir:
        source_dir = workdir
        use_old_compatibility_command = True
    else:
        bb.fatal("Neither UNPACKDIR nor WORKDIR is set")
    sysroot_destdir = d.getVar('SYSROOT_DESTDIR')
    if not sysroot_destdir:
        bb.fatal("SYSROOT_DESTDIR is not set")
    rpm_names = (d.getVar('RPM_NAME') or '').split()

    installed = False
    for rpm_name in rpm_names:
        for suffix in ('dev', 'staticdev'):
            rpm_path = os.path.join(source_dir, f"{rpm_name}-{suffix}-binary.rpm")
            if not os.path.exists(rpm_path):
                continue
            bb.note(f"Installing {suffix} RPM {rpm_name}-{suffix}-binary.rpm to sysroot")
            os.makedirs(sysroot_destdir, exist_ok=True)
            if use_old_compatibility_command:
                cmd = f"cd {sysroot_destdir} && rpm2cpio {rpm_path} | cpio -idm --no-absolute-filenames"
            else:
                cmd = f"rpm2cpio {rpm_path} | tar -xzf - --numeric-owner -C {sysroot_destdir}"
            result = subprocess.run(cmd, shell=True, capture_output=True, text=True)
            if result.returncode != 0:
                bb.error(f"Failed to extract {suffix} RPM: {result.stderr}")
            else:
                installed = True

    if not installed:
        names_str = ' '.join(name + '-' + suffix for name in rpm_names for suffix in ('dev', 'staticdev'))
        bb.fatal("EXPORT_DEV_RPM=1 but no dev or staticdev RPM successfully extracted for any of: " + names_str)
}

# Set PROVIDES, RPROVIDES and SRC_URI dynamically
python __anonymous() {
    pn = d.getVar('PN')
    if not pn or not pn.endswith('-binary'):
        return

    original_pn = pn[:-7]  # Remove "-binary"

    # Early exit: not the preferred provider — clear class-level vars to avoid unnecessary builds
    preferred_provider = d.getVar(f'PREFERRED_PROVIDER_{original_pn}')
    if preferred_provider != pn:
        d.setVar('SRC_URI', '')
        d.setVar('DEPENDS', '')
        # Also clear the :append flag set by the class so rpm-native doesn't leak through
        d.delVarFlag('DEPENDS', 'append')
        d.setVar('RDEPENDS:' + pn, '')
        d.setVar('RPROVIDES:' + pn, '')
        # Also clear any OVERRIDES-specific variants so they don't leak through
        for override in (d.getVar('OVERRIDES') or '').split(':'):
            if override:
                d.setVar(f'SRC_URI:{override}', '')
                d.setVar(f'DEPENDS:{override}', '')
                d.setVar(f'RDEPENDS:{pn}:{override}', '')
                d.setVar(f'RPROVIDES:{pn}:{override}', '')
        return

    rpm_names = (d.getVar('RPM_NAME') or '').split()
    if not rpm_names:
        return

    # Set PROVIDES and RPROVIDES
    provides = d.getVar('PROVIDES') or ""
    if original_pn not in provides.split():
        d.appendVar('PROVIDES', f' {original_pn}')

    existing_rprovides = d.getVar('RPROVIDES:' + pn) or ""
    if original_pn not in existing_rprovides.split():
        d.appendVar('RPROVIDES:' + pn, ' ' + original_pn)

    # Generate SRC_URI: iterate all RPM_NAME values
    import os
    rpm_dir = d.getVar('AMI_RPMS_DIR')
    export_dev = d.getVar('EXPORT_DEV_RPM')
    sub_pkgs = (d.getVar('SUB_PKG_RPM') or '').split()

    src_uri_list = []
    found_any_main = False
    for rpm_name in rpm_names:
        # Main RPM
        main_fname = f"{rpm_name}-binary.rpm"
        if os.path.exists(os.path.join(rpm_dir, main_fname)):
            src_uri_list.append(f"file://{main_fname};unpack=no")
            found_any_main = True

        # Sub-package RPMs
        for subpkg in sub_pkgs:
            fname = f"{rpm_name}-{subpkg}-binary.rpm"
            if os.path.exists(os.path.join(rpm_dir, fname)):
                src_uri_list.append(f"file://{fname};unpack=no")

        # Dev and staticdev RPMs
        if export_dev == "1":
            for suffix in ('dev', 'staticdev'):
                fname = f"{rpm_name}-{suffix}-binary.rpm"
                if os.path.exists(os.path.join(rpm_dir, fname)):
                    src_uri_list.append(f"file://{fname};unpack=no")

    # Fail only if none of the RPM_NAME entries has a main RPM
    if not found_any_main:
        bb.fatal("No main RPM found for any of: %s (searched in %s)" % (
            " ".join(rpm_names), rpm_dir))

    d.setVar('SRC_URI', " ".join(src_uri_list))
}