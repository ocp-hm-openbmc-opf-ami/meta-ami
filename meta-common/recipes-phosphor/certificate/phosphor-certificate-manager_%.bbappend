#PACKAGECONFIG:append = " asd-cert"
#PACKAGECONFIG[asd-cert] = "-Dconfig-asd=enabled,-Dconfig-asd=disabled"

PACKAGECONFIG:append = "${@' authority-cert' if (d.getVar('AUTHORITY_CERT') or '').upper() != 'FALSE' else ''}"
PACKAGECONFIG:append = "${@' bmcweb-cert' if (d.getVar('BMCWEBCERT') or '').upper() != 'FALSE' else ''}"
PACKAGECONFIG:remove = "${@'authority-cert' if (d.getVar('AUTHORITY_CERT') or '').upper() == 'FALSE' else ''}"
PACKAGECONFIG:remove = "${@'bmcweb-cert' if (d.getVar('BMCWEBCERT') or '').upper() == 'FALSE' else ''}"

SRC_URI = "git://git.ami.com/core/ami-bmc/one-tree/core/phosphor-certificate-manager.git;branch=master;protocol=https;name=override;"
SRCREV_FORMAT = "override"
SRCREV_override = "b6c23f13ba009df836f8268565870465adbbd80a"
