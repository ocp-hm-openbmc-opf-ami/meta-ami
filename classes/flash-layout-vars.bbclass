# Dynamic Flash Layout variables: parses/validates the selected flash layout
# YAML and exports its geometry (FLASH_<PART>_OFFSET/SIZE, FLASH_SIZE,
# FLASH_BOOT_ADDR, ...) into every recipe. INHERITed globally from
# meta-ami/conf/layer.conf so recipes that never inherit
# dynamic-flash-layout (PFR tools, fw-utils, secure-boot image generators)
# still see the same layout; it adds no tasks.

# FLASH_LAYOUT_FILE is the flash layout YAML to use, either relative to BBPATH
# (e.g. "conf/flash-layout/evb-ast2600.yaml") or absolute. It is selected per
# machine in the build's local.conf (see each layer's
# conf/templates/*/local.conf.sample) from the enabled image features, so this
# class has no machine- or feature-specific logic of its own.
#
# Left empty, nothing is exported and the legacy
# conf/machine/include/*-layout.inc FLASH_*_OFFSET/FLASH_*_SIZE/FLASH_SIZE
# values apply unchanged. When set, the YAML-derived values replace them.
FLASH_LAYOUT_FILE ??= ""
FLASH_ERASE_SECTOR_SIZE_KB ?= "64"

# CPU-visible base of the boot SPI flash (FMC CS0); turns the boot partition's
# offset into the address U-Boot loads the kernel/FIT from. Empty disables it.
FLASH_MMAP_BASE ?= ""
FLASH_MMAP_BASE:aspeed-g6 = "0x20000000"
FLASH_MMAP_BASE:aspeed-g7 = "0x100000000"
# NPCM8xx FIU0 CS0 direct-read window (arbel.h CONFIG_ENV_ADDR = 0x80000000 + env offset).
FLASH_MMAP_BASE:npcm8xx = "0x80000000"

# YAML top-level 'boot_partition' wins; otherwise 'kernel', then Intel's 'image-a'.
def flash_layout_boot_partition(layout_path, schema, device):
    names = [p['name'] for p in device['partitions']]
    wanted = schema.get('boot_partition')
    if wanted:
        if wanted not in names:
            bb.fatal("dynamic-flash-layout: '%s' boot_partition '%s' is not a partition of device '%s'" %
                     (layout_path, wanted, device['name']))
        return wanted
    for name in ('kernel', 'image-a'):
        if name in names:
            return name
    return None

def flash_layout_find(d):
    # Returns (layout_file, layout_path); layout_path is None when no YAML is
    # selected, in which case callers fall back to the legacy .inc values.
    layout_file = (d.getVar('FLASH_LAYOUT_FILE') or '').strip()
    if not layout_file:
        return layout_file, None
    if os.path.isabs(layout_file):
        layout_path = layout_file if os.path.isfile(layout_file) else None
    else:
        layout_path = bb.utils.which(d.getVar('BBPATH'), layout_file)
    if not layout_path:
        # Explicitly selected in local.conf, so a typo/missing layer must not
        # silently degrade to the legacy layout.
        bb.fatal("dynamic-flash-layout: FLASH_LAYOUT_FILE '%s' not found (relative to BBPATH or absolute)" % layout_file)
    return layout_file, layout_path

# [file-checksums] entry for the selected YAML: tasks re-run only when its
# content changes instead of on every build.
def flash_layout_file_checksums(d):
    layout_path = flash_layout_find(d)[1]
    return '%s:True' % layout_path if layout_path else ''

# Every recipe parses the YAML (global INHERIT), so keep one copy per parser
# process, refreshed whenever the file changes. Callers must not mutate it.
def flash_layout_load(d, layout_path):
    import yaml

    cache = globals().setdefault('_flash_layout_yaml_cache', {})
    key = (layout_path, os.stat(layout_path).st_mtime_ns)
    if key not in cache:
        with open(layout_path, 'r') as f:
            cache.clear()
            cache[key] = yaml.safe_load(f)
    return cache[key]

# Byte offset (hex) of a YAML partition for recipes that bake flash addresses
# into code/scripts; 'default' keeps the legacy value when no YAML is selected
# or the layout has no such partition.
def flash_layout_offset_hex(d, name, default):
    if not d.getVar('FLASH_LAYOUT_ACTIVE'):
        return default
    offset_kb = d.getVar('FLASH_%s_OFFSET' % name.upper().replace('-', '_'))
    if not offset_kb:
        return default
    return '0x%08x' % (int(offset_kb) * 1024)

def flash_layout_devices(schema):
    # spi_devices is the current schema; a bare top-level 'partitions' list
    # (single implicit device) is accepted for backwards compatibility.
    devices = schema.get('spi_devices')
    if devices:
        return devices
    if schema.get('partitions'):
        return [schema]
    return []

def flash_layout_order_partitions(d, layout_path, device_name, partitions):
    # 'position' is a numeric slot index resolved independently of a
    # partition's physical order in the YAML list: 0 means "0th slot" and
    # -1 means "last slot" (translated below to len(partitions) - 1);
    # everything else is a literal index. This lets partitions be authored
    # in any order in the file while 'position' alone decides final layout.
    count = len(partitions)
    resolved = []
    slots_used = set()
    for part in partitions:
        name = part.get('name')
        if 'position' not in part:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' partition '%s' is missing required 'position' field" %
                      (layout_path, device_name, name))
        try:
            position = int(part.get('position'))
        except (TypeError, ValueError):
            bb.fatal("dynamic-flash-layout: '%s' device '%s' partition '%s' has non-integer position '%s'" %
                      (layout_path, device_name, name, part.get('position')))

        if position < -1:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' partition '%s' has invalid position %d (only 0..%d or -1 allowed)" %
                      (layout_path, device_name, name, position, count - 1))
        slot = (count - 1) if position == -1 else position
        if slot < 0 or slot >= count:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' partition '%s' position %d resolves to out-of-range slot %d (device has %d partitions)" %
                      (layout_path, device_name, name, position, slot, count))
        if slot in slots_used:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' has duplicate resolved position (slot %d, partition '%s')" %
                      (layout_path, device_name, slot, name))
        slots_used.add(slot)
        resolved.append((slot, part))

    if slots_used != set(range(count)):
        bb.fatal("dynamic-flash-layout: '%s' device '%s' partition positions do not form a complete 0..%d sequence" %
                  (layout_path, device_name, count - 1))

    resolved.sort(key=lambda item: item[0])
    return [part for _, part in resolved]

def flash_layout_validate_device(d, layout_path, device):
    device_name = device.get('name') or 'default'
    partitions = device.get('partitions') or []
    if not partitions:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' defines no partitions" % (layout_path, device_name))

    flash_size_kb = int(device.get('flash_size_kb', 0))
    if flash_size_kb <= 0:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' missing/invalid flash_size_kb" % (layout_path, device_name))

    # Size of the built image; partitions past it (e.g. PFR rc-img/stg-img) are runtime-only.
    image_size_kb = int(device.get('image_size_kb', flash_size_kb))
    if image_size_kb <= 0 or image_size_kb > flash_size_kb:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' image_size_kb (%d) must be > 0 and <= flash_size_kb (%d)" %
                  (layout_path, device_name, image_size_kb, flash_size_kb))

    erase_sector_size_kb = int(device.get('erase_sector_size_kb',
                                d.getVar('FLASH_ERASE_SECTOR_SIZE_KB')))

    # spi_bus/spi_cs name the physical controller (e.g. "fmc") and chip-select
    # (flash@N index) this device's partitions attach to. Dual-image/ABR
    # variants commonly reuse the *same* spi_bus at a different spi_cs
    # (e.g. fmc flash@0 "bmc" + flash@1 "alt-bmc"), rather than a second bus.
    spi_bus = device.get('spi_bus')
    if not spi_bus:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' missing required 'spi_bus' (physical SPI controller label, e.g. 'fmc')" %
                  (layout_path, device_name))
    try:
        spi_cs = int(device.get('spi_cs'))
    except (TypeError, ValueError):
        bb.fatal("dynamic-flash-layout: '%s' device '%s' missing/invalid 'spi_cs' (chip-select / flash@N index under spi_bus)" %
                  (layout_path, device_name))
    # Aspeed fmc/spi controllers expose at most 3 chip-selects (flash@0..flash@2).
    if spi_cs < 0 or spi_cs > 2:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' has invalid spi_cs %d (must be 0, 1, or 2)" %
                  (layout_path, device_name, spi_cs))

    partitions = flash_layout_order_partitions(d, layout_path, device_name, partitions)

    # Rule 1: partition resolved to position 0 must be fixed:true. Not
    # hardcoded to the literal name 'u-boot': a single-spi-abr device
    # concatenates a primary + alt set into one spi_devices entry, so the
    # anchor at slot 0 is still named 'u-boot' here, but the check itself is
    # name-agnostic so any layout's true first partition is protected.
    first = partitions[0]
    if not first.get('fixed') or first.get('position') != 0:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' partition at position 0 ('%s') must have fixed:true, position:0" %
                  (layout_path, device_name, first.get('name')))

    # Rule 2: partition resolved to position -1 (last slot) must be fixed:true.
    # Not hardcoded to the literal name 'reserved': single-spi-abr's true last
    # partition is 'alt-reserved' (the primary set's own 'reserved' sits in
    # the middle, not at slot -1), so the check only cares that whatever is
    # actually last is marked fixed.
    last = partitions[-1]
    if not last.get('fixed') or last.get('position') != -1:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' partition at position -1 ('%s') must have fixed:true, position:-1" %
                  (layout_path, device_name, last.get('name')))

    # Rule 3: derive contiguous offsets, enforce erase-sector alignment and total size.
    names_seen = set()
    offset = 0
    exported = []
    for part in partitions:
        name = part.get('name')
        if not name:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' has a partition with no name" % (layout_path, device_name))
        if name in names_seen:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' has duplicate partition '%s'" % (layout_path, device_name, name))
        names_seen.add(name)

        # A partition may use a finer erase granularity than the device
        # (e.g. 4 KB PFR key/reserved regions on a 64 KB-sector layout); it
        # must divide the device's so following partitions realign cleanly.
        sector_kb = int(part.get('erase_sector_size_kb', erase_sector_size_kb))
        if sector_kb <= 0 or erase_sector_size_kb % sector_kb != 0:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') erase_sector_size_kb (%d) must be > 0 and divide the device's (%d)" %
                      (name, device_name, sector_kb, erase_sector_size_kb))

        size_kb = int(part.get('size_kb', 0))
        if size_kb <= 0:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') has invalid size_kb" % (name, device_name))
        if size_kb % sector_kb != 0:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') size_kb (%d) is not a multiple of erase_sector_size_kb (%d)" %
                      (name, device_name, size_kb, sector_kb))

        # Unmapped hole before this partition (no DT node emitted for it).
        gap_kb = int(part.get('gap_before_kb', 0))
        if gap_kb < 0 or gap_kb % sector_kb != 0:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') gap_before_kb (%d) must be >= 0 and a multiple of erase_sector_size_kb (%d)" %
                      (name, device_name, gap_kb, sector_kb))
        offset += gap_kb
        if offset % sector_kb != 0:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') offset (%d) is not aligned to erase_sector_size_kb (%d)" %
                      (name, device_name, offset, sector_kb))

        # 'offset_kb' pins regions whose address is owned outside this build
        # (CPLD/HRoT-provisioned PFR regions, key stores): a reorder/resize
        # that would move them fails here instead of shipping a mismatch.
        if 'offset_kb' in part and int(part['offset_kb']) != offset:
            bb.fatal("dynamic-flash-layout: partition '%s' (device '%s') derives to offset %d KB (0x%x) but is pinned at offset_kb %d KB (0x%x)" %
                      (name, device_name, offset, offset * 1024, int(part['offset_kb']), int(part['offset_kb']) * 1024))

        exported.append({
            'name': name,
            'varname': name.upper().replace('-', '_'),
            'offset_kb': offset,
            'size_kb': size_kb,
            'binary': part.get('binary') or '',
            # Region name in an external manifest (e.g. Intel PFR
            # 'fit-image-a'), when it differs from the partition/DT label.
            'pfr_name': part.get('pfr_name') or name,
        })
        offset += size_kb

    if offset > flash_size_kb:
        bb.fatal("dynamic-flash-layout: '%s' device '%s' total partition size (%d KB) exceeds flash_size_kb (%d KB)" %
                  (layout_path, device_name, offset, flash_size_kb))

    for part in exported:
        if part['binary'] and part['offset_kb'] + part['size_kb'] > image_size_kb:
            bb.fatal("dynamic-flash-layout: '%s' device '%s' partition '%s' has a binary but ends at %d KB, past image_size_kb (%d KB)" %
                      (layout_path, device_name, part['name'], part['offset_kb'] + part['size_kb'], image_size_kb))

    return {
        'name': device_name,
        'spi_bus': spi_bus,
        'spi_cs': spi_cs,
        'flash_size_kb': flash_size_kb,
        'image_size_kb': image_size_kb,
        'layout_dtsi': device.get('layout_dtsi'),
        'partitions': exported,
    }

def flash_layout_validate(d, layout_path, schema):
    devices = flash_layout_devices(schema)
    if not devices:
        bb.fatal("dynamic-flash-layout: '%s' defines no spi_devices" % layout_path)

    validated = [flash_layout_validate_device(d, layout_path, device) for device in devices]

    # No two devices may claim the same physical (spi_bus, spi_cs); e.g. a
    # dual-image alt device must use a different spi_cs on the same spi_bus,
    # not silently collide with the primary device's chip-select.
    seen_bus_cs = {}
    for dev in validated:
        key = (dev['spi_bus'], dev['spi_cs'])
        if key in seen_bus_cs:
            bb.fatal("dynamic-flash-layout: '%s' devices '%s' and '%s' both target spi_bus '%s' spi_cs %d" %
                      (layout_path, seen_bus_cs[key], dev['name'], dev['spi_bus'], dev['spi_cs']))
        seen_bus_cs[key] = dev['name']

    return validated

python() {
    layout_file, layout_path = flash_layout_find(d)
    if not layout_path:
        return

    # Values below are computed at parse time; re-parse when the YAML changes.
    bb.parse.mark_dependency(d, layout_path)

    schema = flash_layout_load(d, layout_path)
    devices = flash_layout_validate(d, layout_path, schema)

    # The packed image size comes from the boot device's image_size_kb
    # (default flash_size_kb), so capacity changes need no separate
    # FLASH_SIZE edit. Set first: FLASH_SIZE feeds the flash-${FLASH_SIZE}
    # override, and the setVar()s below must clear the legacy
    # FLASH_*:flash-<size> values active under the final size.
    d.setVar('FLASH_LAYOUT_ACTIVE', '1')
    d.setVar('FLASH_LAYOUT_IMAGE_SIZE', str(devices[0]['image_size_kb']))
    d.setVar('FLASH_SIZE', d.getVar('FLASH_LAYOUT_IMAGE_SIZE'))
    # Opt-in for layouts that model every Intel PFR manifest region (pfr_name).
    if schema.get('pfr_manifest_sync'):
        d.setVar('FLASH_LAYOUT_PFR_MANIFEST_SYNC', '1')

    all_names = []
    all_dtsi = []
    for device in devices:
        for part in device['partitions']:
            d.setVar('FLASH_%s_OFFSET' % part['varname'], str(part['offset_kb']))
            d.setVar('FLASH_%s_SIZE' % part['varname'], str(part['size_kb']))
            if part['binary']:
                d.setVar('FLASH_%s_BINARY' % part['varname'], part['binary'])
            all_names.append(part['name'])
        if device['layout_dtsi']:
            all_dtsi.append(device['layout_dtsi'])
    d.setVar('FLASH_PARTITION_LIST', ' '.join(all_names))
    d.setVar('FLASH_LAYOUT_DTSI', ' '.join(all_dtsi))

    boot = flash_layout_boot_partition(layout_path, schema, devices[0])
    base = d.getVar('FLASH_MMAP_BASE')
    if boot and base:
        boot_part = next(p for p in devices[0]['partitions'] if p['name'] == boot)
        d.setVar('FLASH_BOOT_PARTITION', boot)
        d.setVar('FLASH_BOOT_ADDR', '0x%x' % (int(base, 16) + boot_part['offset_kb'] * 1024))
}
