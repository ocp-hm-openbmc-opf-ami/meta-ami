FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " \
	file://mctp-mmbi-assign-endpoint.sh \
	file://mctp-mmbi-assign-endpoint.service \
	file://mctp-mmbi-selftest.sh \
	"

EXTRA_OEMESON:append = " \
    -Dbuild-reactor=enabled \
    -Dbuild-mctp-i3c-daemon=disabled \
"

SYSTEMD_SERVICE:${PN}:append = " mctp-mmbi-assign-endpoint.service"

do_install:append () {
	# Assign the MCTP endpoint on mctpmmbi0 once mctpreactor is up
	install -d ${D}${libexecdir}/mctp
	install -m 0755 ${UNPACKDIR}/mctp-mmbi-assign-endpoint.sh ${D}${libexecdir}/mctp/mctp-mmbi-assign-endpoint.sh

	install -d ${D}${systemd_system_unitdir}
	install -m 0644 ${UNPACKDIR}/mctp-mmbi-assign-endpoint.service ${D}${systemd_system_unitdir}/mctp-mmbi-assign-endpoint.service

	# On-demand diagnostic for the TIP DDR shmem/doorbell round trip
	install -m 0755 ${UNPACKDIR}/mctp-mmbi-selftest.sh ${D}${libexecdir}/mctp/mctp-mmbi-selftest.sh
}
