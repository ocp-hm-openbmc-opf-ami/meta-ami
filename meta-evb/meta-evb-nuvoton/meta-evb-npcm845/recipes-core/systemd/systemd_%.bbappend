FILESEXTRAPATHS:prepend:evb-npcm845 := "${THISDIR}/${PN}:"

SRC_URI:append:evb-npcm845 = " \
    file://85-persistent-net.rules \
    file://0001-coredump-make-pidfd-F-optional-on-kernels-without-F-.patch \
"

do_install:append:evb-npcm845() {
	install -m 0644 ${UNPACKDIR}/85-persistent-net.rules ${D}${sysconfdir}/udev/rules.d/
}
