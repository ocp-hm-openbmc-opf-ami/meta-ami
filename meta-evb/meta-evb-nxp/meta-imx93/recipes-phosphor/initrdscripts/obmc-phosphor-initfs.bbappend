FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# Run ROFS and the read-write overlay from RAM; ami-sync persists the overlay
# to the rwfs partition so full-flash updates never rewrite the live root.
SRC_URI:append = " file://init-options"

do_install:append() {
    install -m 0644 ${UNPACKDIR}/init-options ${D}/init-options
}
