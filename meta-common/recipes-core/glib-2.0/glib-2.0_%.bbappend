FILESEXTRAPATHS:append := "${THISDIR}/${PN}:"

SRC_URI += " \ 
 	file://CVE-2025-7039.patch \
 	file://CVE-2025-13601.patch \
 	file://CVE-2025-14087.patch \
	file://CVE-2025-14512.patch \
	file://CVE-2025-6052.patch \
	"

SRC_URI += " \
	file://CVE-2026-58010.patch \
	file://CVE-2026-58011.patch \
	file://CVE-2026-58012.patch \
	file://CVE-2026-58013.patch \
	file://CVE-2026-58014.patch \
	file://CVE-2026-58015.patch \
	file://CVE-2026-58016.patch \
	file://CVE-2026-15588.patch \
	file://CVE-2026-86469.patch \
	"
