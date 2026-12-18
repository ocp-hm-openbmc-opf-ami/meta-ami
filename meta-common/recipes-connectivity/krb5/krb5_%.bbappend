FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += " \
        file://CVE-2026-40355.patch \
        file://CVE-2026-11850.patch \
"

SRC_URI += "file://CVE-2026-107778.patch;striplevel=2"

SRC_URI += "file://CVE-2026-112322.patch;striplevel=2"

SRC_URI += "file://CVE-2026-71200.patch;striplevel=2"

SRC_URI += "file://CVE-2026-112321.patch;striplevel=2"

SRC_URI += "file://CVE-2026-112314.patch;striplevel=2"

SRC_URI += "file://CVE-2026-119079.patch;striplevel=2"

SRC_URI += "file://CVE-2026-112320.patch;striplevel=2"

SRC_URI += "file://CVE-2026-107708.patch;striplevel=2"
