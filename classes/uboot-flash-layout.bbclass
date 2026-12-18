# Keeps U-Boot's kernel/FIT flash address in sync with the dynamic flash layout.
#
# FLASH_BOOT_ADDR (FLASH_MMAP_BASE + YAML boot partition offset) is applied
# after do_configure, whatever form the machine's U-Boot uses:
#   - CONFIG_SPI_KERNEL_FIT_ADDR in .config (AST2700 ${fdtspiaddr})
#   - flash literals in CONFIG_BOOTCOMMAND in .config (cfg fragments)
#   - flash literals in the board header env / CONFIG_BOOTCOMMAND
#     (include/configs/<CONFIG_SYS_CONFIG_NAME>.h, aspeed-common.h), incl.
#     "fdt addr", "cp.b", "bootm" and "fdtspiaddr=/ftdspiaddr=" defaults, and
#     Nuvoton's "uimage_flash_addr=" default / "setenv uimage_flash_addr".
# Alternate/recovery/staging partition addresses are never touched. The built
# u-boot.bin is then verified so a stale boot address fails the build.
inherit dynamic-flash-layout

# Second CPU window of the boot flash (AST2600 also maps FMC CS0 at 0x0).
FLASH_MMAP_ALIAS ?= ""
FLASH_MMAP_ALIAS:aspeed-g6 = "0x0"

UBOOT_FLASH_HEADERS ?= "aspeed-common.h"
UBOOT_FLASH_HEADERS:npcm8xx = "arbel.h"

def uboot_flash_geometry(d):
    """Returns (windows, boot offset, protected offsets) or None."""
    import re

    boot_addr = d.getVar('FLASH_BOOT_ADDR')
    if not boot_addr:
        return None
    layout_file, layout_path = flash_layout_find(d)
    device = flash_layout_validate(d, layout_path, flash_layout_load(d, layout_path))[0]
    base = int(d.getVar('FLASH_MMAP_BASE'), 16)
    size = max(p['offset_kb'] + p['size_kb'] for p in device['partitions']) * 1024
    windows = [base]
    if d.getVar('FLASH_MMAP_ALIAS'):
        windows.append(int(d.getVar('FLASH_MMAP_ALIAS'), 16))
    boot_off = int(boot_addr, 16) - base
    protected = {0}
    for p in device['partitions']:
        if re.match(r'^(alt|rc-)|stg', p['name']):
            protected.add(p['offset_kb'] * 1024)
    protected.discard(boot_off)
    return [(w, w + size) for w in windows], boot_off, protected

def uboot_flash_offset(windows, value):
    for start, end in windows:
        if start <= value < end:
            return start, value - start
    return None, None

def uboot_flash_addr_re():
    return (r'((?:fdt addr|bootm|cp\.b|setenv uimage_flash_addr)\s+|(?:fdtspiaddr|ftdspiaddr|uimage_flash_addr)=)'
            r'(0x)?([0-9a-fA-F]{6,9})\b')

def uboot_flash_rewrite(text, geometry):
    import re

    windows, boot_off, protected = geometry
    changes = []

    def repl(m):
        value = int(m.group(3), 16)
        start, off = uboot_flash_offset(windows, value)
        if start is None or off == boot_off or off in protected:
            return m.group(0)
        new = '%x' % (start + boot_off)
        if any(c in 'ABCDEF' for c in m.group(3)):
            new = new.upper()
        changes.append('%s -> %s' % (m.group(3), new))
        return m.group(1) + (m.group(2) or '') + new

    return re.sub(uboot_flash_addr_re(), repl, text), changes

def uboot_flash_configs(d):
    import glob

    b = d.getVar('B')
    return [c for c in [os.path.join(b, '.config')] + sorted(glob.glob(os.path.join(b, '*', '.config')))
            if os.path.isfile(c)]

python do_apply_flash_boot_addr() {
    import re

    geometry = uboot_flash_geometry(d)
    if not geometry:
        bb.note("dynamic-flash-layout: FLASH_BOOT_ADDR unset (no YAML or FLASH_MMAP_BASE), U-Boot left as is")
        return
    boot_addr = d.getVar('FLASH_BOOT_ADDR')
    boot = d.getVar('FLASH_BOOT_PARTITION')

    configs = uboot_flash_configs(d)
    if not configs:
        bb.fatal("dynamic-flash-layout: no U-Boot .config under %s" % d.getVar('B'))

    headers = set(d.getVar('UBOOT_FLASH_HEADERS').split())
    for config in configs:
        with open(config) as f:
            lines = f.read().splitlines(True)
        changes = []
        for i, line in enumerate(lines):
            if line.startswith('CONFIG_SPI_KERNEL_FIT_ADDR='):
                new = 'CONFIG_SPI_KERNEL_FIT_ADDR=%s\n' % boot_addr
                if line != new:
                    changes.append(line.strip() + ' -> ' + boot_addr)
                    lines[i] = new
            elif line.startswith('CONFIG_BOOTCOMMAND='):
                lines[i], c = uboot_flash_rewrite(line, geometry)
                changes += c
            else:
                m = re.match(r'CONFIG_SYS_CONFIG_NAME="([^"]+)"', line)
                if m:
                    headers.add(m.group(1) + '.h')
        if changes:
            with open(config, 'w') as f:
                f.writelines(lines)
            bb.plain("dynamic-flash-layout: %s: boot '%s' at %s (%s)" %
                     (config, boot, boot_addr, ', '.join(changes)))

    for header in sorted(headers):
        path = os.path.join(d.getVar('S'), 'include', 'configs', header)
        if not os.path.isfile(path):
            continue
        with open(path) as f:
            text = f.read()
        text, changes = uboot_flash_rewrite(text, geometry)
        if changes:
            with open(path, 'w') as f:
                f.write(text)
            bb.plain("dynamic-flash-layout: %s: boot '%s' at %s (%s)" %
                     (header, boot, boot_addr, ', '.join(changes)))
}
do_apply_flash_boot_addr[vardeps] += "FLASH_BOOT_ADDR FLASH_MMAP_ALIAS UBOOT_FLASH_HEADERS"
addtask apply_flash_boot_addr after do_configure before do_compile

python do_verify_flash_boot_addr() {
    import glob
    import re

    geometry = uboot_flash_geometry(d)
    if not geometry:
        return
    windows, boot_off, protected = geometry
    boot_addr = d.getVar('FLASH_BOOT_ADDR')
    boot = d.getVar('FLASH_BOOT_PARTITION')

    # AST2700: ${fdtspiaddr} comes from CONFIG_SPI_KERNEL_FIT_ADDR at runtime.
    for config in uboot_flash_configs(d):
        with open(config) as f:
            m = re.search(r'^CONFIG_SPI_KERNEL_FIT_ADDR=(\S+)', f.read(), re.M)
        if m:
            if int(m.group(1), 16) != int(boot_addr, 16):
                bb.fatal("dynamic-flash-layout: %s has CONFIG_SPI_KERNEL_FIT_ADDR=%s but the YAML places '%s' at %s" %
                         (config, m.group(1), boot, boot_addr))
            bb.plain("dynamic-flash-layout: %s boots '%s' at %s" % (config, boot, boot_addr))
            return

    b = d.getVar('B')
    binaries = glob.glob(os.path.join(b, 'u-boot.bin')) + glob.glob(os.path.join(b, '*', 'u-boot.bin'))
    if not binaries:
        bb.fatal("dynamic-flash-layout: no u-boot.bin found under %s to verify" % b)

    pattern = re.compile(uboot_flash_addr_re().encode())
    for path in binaries:
        with open(path, 'rb') as f:
            offsets = set()
            for m in pattern.finditer(f.read()):
                start, off = uboot_flash_offset(windows, int(m.group(3), 16))
                if start is not None and off not in protected:
                    offsets.add(off)
        if not offsets:
            bb.warn("dynamic-flash-layout: %s has no literal flash boot address; cannot verify it boots '%s' at %s" %
                    (path, boot, boot_addr))
        elif offsets != {boot_off}:
            bb.fatal("dynamic-flash-layout: %s boots from flash offset(s) %s but the YAML places '%s' at offset 0x%x (%s)" %
                     (path, ', '.join('0x%x' % o for o in sorted(offsets)), boot, boot_off, boot_addr))
        else:
            bb.plain("dynamic-flash-layout: %s boots '%s' at %s" % (os.path.basename(path), boot, boot_addr))
}
addtask verify_flash_boot_addr after do_compile before do_deploy do_install
