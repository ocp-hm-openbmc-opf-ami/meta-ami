LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/files/common-licenses/GPL-2.0-or-later;md5=fed54355545ffd980b814dab4a3b312c"

inherit pkgconfig meson

SRC_URI = "gitsm://github.com/AspeedTech-BMC/aspeed_app.git;protocol=https;branch=${BRANCH}"

PV = "1.0+git"

# Tag for v00.01.25+
SRCREV = "9ed338c9748eddfc774acd32ab0586e941c2b2fe"
BRANCH = "master"

S = "${WORKDIR}/git"

DEPENDS += "openssl python3-jsonschema-native python3-jinja2-native"
RDEPENDS:${PN} += "openssl"

EXTRA_OEMESON:append:aspeed-g7 = " \
    -Dotp-platform='ast2700' \
"

FILES:${PN}:append = " /usr/share/* "