FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " \
	file://mctp_ext_options.json \
	"

do_install:append () {
	# Override JSON config with scm-npcm845 platform-specific version
	install -d ${D}${datadir}/mctp
	install -m 0644 ${UNPACKDIR}/mctp_ext_options.json ${D}${datadir}/mctp/mctp_ext_options.json
}
