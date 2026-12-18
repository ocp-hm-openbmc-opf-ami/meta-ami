# Select each stage independently. Keep RSA as the default SPL selector for
# configurations which only supplied the original Kernel FIT selector.
SPL_SIGN_ALGORITHM ?= "rsa"
SPL_RSA_FIT_SIGN_NUMBITS ?= "2048"
AMI_LMS_FALLBACK_KEYDIR ?= "${AMIBASE}/meta-common/recipes-bsp/u-boot/files/lms"

def ami_lms_key_base(d, keydir_var, keyname_var):
    import os
    import re

    keydir = d.getVar(keydir_var) or ""
    keyname = d.getVar(keyname_var) or ""
    if not os.path.isabs(keydir):
        bb.fatal("%s must be an absolute directory for LMS signing" % keydir_var)
    if keyname in (".", "..") or not re.fullmatch(r"[A-Za-z0-9_.-]{1,120}", keyname):
        bb.fatal("%s must be a valid LMS key name" % keyname_var)
    return os.path.join(keydir, keyname)

def ami_lms_params_header(params):
    height, width = params.split("-")
    return (1, {"h5": 5, "h10": 6, "h15": 7, "h20": 8, "h25": 9}[height],
            {"w1": 1, "w2": 2, "w4": 3, "w8": 4}[width])

def ami_lms_key_files_present(base):
    import os

    return all(os.path.isfile(path) and not os.path.islink(path)
               for path in (base + ".priv", base + ".pub"))

def ami_lms_key_exists(base):
    import os

    for suffix in (".priv", ".pub"):
        try:
            os.lstat(base + suffix)
            return True
        except FileNotFoundError:
            continue
    return False

def ami_lms_select_key_bases(d, keydir_var, keyname_vars):
    if d.getVar(keydir_var):
        configured = [ami_lms_key_base(d, keydir_var, name) for name in keyname_vars]
        try:
            # Check an incomplete configured pair in place, so losing one
            # file does not silently change the trust anchor.
            if all(ami_lms_key_exists(base) for base in configured):
                return configured, False
        except OSError as error:
            bb.fatal("Cannot check the configured LMS key directory %s: %s" % (keydir_var, error))
    # mkimage accepts one directory per signing invocation. Keep configuration
    # and individual image keys together when falling back.
    return [ami_lms_key_base(d, "AMI_LMS_FALLBACK_KEYDIR", name) for name in keyname_vars], True

def ami_lms_add_key_check(d, tasks, keydir_var, keyname_vars):
    import os

    bases, fallback = ami_lms_select_key_bases(d, keydir_var, keyname_vars)
    keydir = d.getVar(keydir_var)
    tmpdir = d.getVar("TMPDIR")
    # A recipe can stage its configured keys under TMPDIR after parsing.
    staged = (fallback and keydir and os.path.commonpath((keydir, tmpdir)) == tmpdir)
    # Recheck key presence at each build. The private file is mutable state
    # and must not be added to the task checksum.
    d.setVar("BB_DONT_CACHE", "1")
    known_keys = not staged and all(ami_lms_key_files_present(base) for base in bases)
    for task in tasks:
        if known_keys:
            for base in dict.fromkeys(bases):
                d.appendVarFlag(task, "file-checksums", " %s.pub:True" % base)
        else:
            # A late or newly generated public key is unknown until the task
            # runs. Avoid reusing artifacts signed with another key.
            d.setVarFlag(task, "nostamp", "1")

def ami_lms_check_key_pair(base, params):
    import fcntl
    import os
    import struct

    # Use the native signer's stable lock when reading the key pair. Another
    # task may be generating it or advancing the private key's LMS state.
    lock = os.open(base + ".priv.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    with os.fdopen(lock, "rb") as lockfile:
        fcntl.flock(lockfile, fcntl.LOCK_SH)
        priv, pub = base + ".priv", base + ".pub"
        if not os.path.lexists(priv) and not os.path.lexists(pub):
            return False
        if not ami_lms_key_files_present(base):
            bb.fatal("Incomplete or invalid LMS key pair at %s.{priv,pub}; restore the complete pair" % base)
        if os.path.getsize(priv) != 64 or os.path.getsize(pub) != 60:
            bb.fatal("Invalid LMS key sizes at %s.{priv,pub}; expected 64 and 60 bytes" % base)
        with open(pub, "rb") as public_file:
            header = public_file.read(12)
        if header != struct.pack(">III", *ami_lms_params_header(params)):
            bb.fatal("LMS public key %s does not match %s" % (pub, params))
    return True

def ami_lms_prepare_key(d, base, params, fallback):
    import os
    import subprocess

    keydir, keyname = os.path.split(base)
    try:
        if fallback:
            os.makedirs(keydir, mode=0o700, exist_ok=True)
        if ami_lms_check_key_pair(base, params):
            return
        if not fallback:
            bb.fatal("Configured LMS key pair at %s.{priv,pub} disappeared during preparation" % base)

        keygen = os.path.join(d.getVar("STAGING_BINDIR_NATIVE"), "uboot-lms-keygen")
        result = subprocess.run([keygen, keydir, keyname, "lms-sha256-" + params],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        # The native tool refuses to replace either file. If another task won
        # the race to generate the same key, accept its complete, valid pair.
        if not ami_lms_check_key_pair(base, params):
            bb.fatal("Failed to generate LMS key at %s: %s" % (base, result.stdout.strip()))
        if result.returncode == 0:
            bb.note("Generated LMS key pair at %s.{priv,pub} (%s)" % (base, params))
    except OSError as error:
        bb.fatal("Cannot prepare LMS key at %s: %s" % (base, error))

def ami_lms_prepare_keys(d, keydir_var, keyname_vars, params_var):
    import os

    bases, fallback = ami_lms_select_key_bases(d, keydir_var, keyname_vars)
    params = d.getVar(params_var).strip()
    for base in dict.fromkeys(bases):
        ami_lms_prepare_key(d, base, params, fallback)
    if fallback:
        keydir = os.path.dirname(bases[0])
        # The prefunc and the signing shell task share this task's datastore.
        d.setVar(keydir_var, keydir)
        bb.note("Using locally generated LMS keys in %s for %s" % (keydir, keydir_var))

def ami_lms_kernel_keynames(d):
    names = ("UBOOT_SIGN_KEYNAME",)
    if d.getVar("FIT_SIGN_INDIVIDUAL") == "1":
        names += ("UBOOT_SIGN_IMG_KEYNAME",)
    return names

python ami_kernel_lms_prepare_keys() {
    ami_lms_prepare_keys(d, "UBOOT_SIGN_KEYDIR", ami_lms_kernel_keynames(d), "LMS_FIT_SIGN_PARAMS")
}

python ami_spl_lms_prepare_key() {
    ami_lms_prepare_keys(d, "SPL_SIGN_KEYDIR", ("SPL_SIGN_KEYNAME",), "SPL_LMS_FIT_SIGN_PARAMS")
}

python __anonymous() {
    stages = (
        ("UBOOT_SIGN_ALGORITHM", "RSA_FIT_SIGN_NUMBITS", "LMS_FIT_SIGN_PARAMS",
         "FIT_SIGN_ALG", "FIT_SIGN_NUMBITS", "FIT_HASH_ALG",
         "FIT_GENERATE_KEYS", "UBOOT_SIGN_KEYNAME"),
        ("SPL_SIGN_ALGORITHM", "SPL_RSA_FIT_SIGN_NUMBITS", "SPL_LMS_FIT_SIGN_PARAMS",
         "UBOOT_FIT_SIGN_ALG", "UBOOT_FIT_SIGN_NUMBITS", "UBOOT_FIT_HASH_ALG",
         "UBOOT_FIT_GENERATE_KEYS", "SPL_SIGN_KEYNAME"),
    )
    valid_lms_params = {
        "%s-%s" % (height, width)
        for height in ("h5", "h10", "h15", "h20", "h25")
        for width in ("w1", "w2", "w4", "w8")
    }
    for selector, rsa_var, lms_var, algo_var, bits_var, hash_var, generate_var, key_var in stages:
        algorithm = (d.getVar(selector) or "").strip().lower()
        if algorithm not in ("rsa", "lms"):
            bb.fatal("%s must be one of: rsa, lms" % selector)
        if algorithm == "rsa":
            numbits = (d.getVar(rsa_var) or "").strip()
            if not numbits.isdigit() or int(numbits) < 2048:
                bb.fatal("%s must be an integer of at least 2048" % rsa_var)
            d.setVar(algo_var, "rsa%s" % numbits)
            d.setVar(bits_var, numbits)
        else:
            params = (d.getVar(lms_var) or "").strip()
            if params not in valid_lms_params:
                bb.fatal("%s must be h{5,10,15,20,25}-w{1,2,4,8}" % lms_var)
            if d.getVar(hash_var) != "sha256":
                bb.fatal("%s must be sha256 when %s=lms" % (hash_var, selector))
            d.setVar(algo_var, "lms-sha256-%s" % params)
            d.setVar(bits_var, "0")
            # The upstream key-generation tasks only create RSA key pairs.
            d.setVar(generate_var, "0")
        if not (d.getVar(key_var) or "").strip():
            bb.fatal("%s must be set for the selected FIT signing algorithm" % key_var)

    # AST2700 U-Boot uses its own copy of uboot-sign with the same task names.
    uboot = (bb.data.inherits_class("uboot-sign", d) or
             bb.data.inherits_class("uboot-sign-aspeed", d))
    uboot_task = "do_uboot_assemble_fitimage"
    if (d.getVar("UBOOT_SIGN_ENABLE") == "1" and
            d.getVar("UBOOT_SIGN_ALGORITHM").strip().lower() == "lms"):
        kernel_tasks = []
        if uboot and d.getVar("UBOOT_DTB_BINARY"):
            kernel_tasks.append(uboot_task)
        if (bb.data.inherits_class("kernel-fitimage", d) and
                "fitImage" in (d.getVar("KERNEL_IMAGETYPES") or "").split()):
            kernel_tasks.append("do_assemble_fitimage")
            if d.getVar("INITRAMFS_IMAGE"):
                kernel_tasks.append("do_assemble_fitimage_initramfs")
        # Phosphor images assemble and sign their own rootfs FIT with mkimage.
        if bb.data.inherits_class("obmc-phosphor-full-fitimage", d):
            kernel_tasks.append("do_image_fitimage_rootfs")
        if bb.data.inherits_class("obmc-phosphor-full-fitimage-optee", d):
            kernel_tasks.append("do_image_fitimage_rootfs_optee")
        if kernel_tasks:
            ami_lms_add_key_check(d, kernel_tasks, "UBOOT_SIGN_KEYDIR", ami_lms_kernel_keynames(d))
            for task in kernel_tasks:
                d.appendVarFlag(task, "prefuncs", " ami_kernel_lms_prepare_keys")

    if (uboot and d.getVar("SPL_SIGN_ENABLE") == "1" and
            d.getVar("SPL_SIGN_ALGORITHM").strip().lower() == "lms"):
        ami_lms_add_key_check(d, (uboot_task,), "SPL_SIGN_KEYDIR", ("SPL_SIGN_KEYNAME",))
        d.appendVarFlag(uboot_task, "prefuncs", " ami_spl_lms_prepare_key")
        d.appendVarFlag(uboot_task, "postfuncs", " ami_spl_lms_pack_dtb")
}

python ami_spl_lms_pack_dtb() {
    import os
    from pathlib import Path
    import re
    import shlex
    import subprocess
    import tempfile

    base = Path(d.getVar("B"))
    configs = (d.getVar("UBOOT_MACHINE") or "").split() if d.getVar("UBOOT_CONFIG") else [""]
    native = Path(d.getVar("STAGING_BINDIR_NATIVE"))
    required_node = "/signature/key-" + d.getVar("SPL_SIGN_KEYNAME")
    environment = os.environ.copy()
    environment["PATH"] = d.getVar("PATH") or environment.get("PATH", "")

    for config in configs:
        work = base / config
        spldir = work / d.getVar("SPL_DIR")
        dtb = spldir / d.getVar("SPL_DTB_BINARY")
        signed = spldir / d.getVar("SPL_DTB_SIGNED")
        nodtb = spldir / d.getVar("SPL_NODTB_BINARY")
        binary = work / d.getVar("SPL_BINARY")
        fit = work / d.getVar("UBOOT_FITIMAGE_BINARY")
        for path in (dtb, signed, nodtb, binary, fit):
            if not path.is_file():
                bb.fatal("Missing SPL LMS assembly output: %s" % path)

        # In this AST2600 source tree the limit is a board-header define,
        # emitted into u-boot.cfg. Newer trees may put it in .config instead.
        maximum = d.getVar("SPL_FIT_MAX_SIZE")
        if not maximum:
            for cfg in (work / "u-boot.cfg", work / ".config"):
                if cfg.is_file():
                    match = re.search(r"^(?:#define\s+CONFIG_SPL_MAX_SIZE\s+|CONFIG_SPL_MAX_SIZE=)"
                                      r"(0x[0-9a-fA-F]+|[0-9]+)\s*$", cfg.read_text(), re.M)
                    if match:
                        maximum = match.group(1)
                        break
        try:
            maximum = int(maximum, 0)
            if maximum <= 0:
                raise ValueError()
        except (TypeError, ValueError):
            bb.fatal("Cannot determine SPL size limit; set SPL_FIT_MAX_SIZE to the board limit")

        with tempfile.TemporaryDirectory(prefix="spl-lms-pack-", dir=spldir) as temp:
            packed = Path(temp) / "control.dtb"
            try:
                # mkimage reserves signature-sized growth space in both the
                # FIT and the key DTB. Discard unused key-DTB padding so SPL
                # still fits before the U-Boot FIT at offset 0x10000.
                subprocess.run([str(native / "dtc"), "-q", "-I", "dtb", "-O", "dtb",
                                "-o", str(packed), str(signed)], check=True)
                required = subprocess.check_output([str(native / "fdtget"), "-t", "s",
                                                   str(packed), required_node, "required"], text=True)
                if required.strip() != "image":
                    bb.fatal("SPL LMS public key must have required=\"image\"")
                checker = shlex.split(d.getVar("UBOOT_FIT_CHECK_SIGN"))
                subprocess.run(checker + ["-k", str(packed), "-f", str(fit)],
                               check=True, env=environment)
            except subprocess.CalledProcessError as error:
                bb.fatal("SPL LMS packed control-DTB verification failed: %s" % error)

            control = packed.read_bytes()
            code = nodtb.read_bytes()
            if len(code) + len(control) > maximum:
                bb.fatal("SPL with LMS public key is %d bytes, exceeding its %d-byte limit" %
                         (len(code) + len(control), maximum))
            dtb.write_bytes(control)
            signed.write_bytes(control)
            binary.write_bytes(code + control)
            bb.note("SPL with required LMS public key: %d / %d bytes" %
                    (binary.stat().st_size, maximum))
}
