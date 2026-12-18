FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"


ALT_RMCPP_IFACE_ETH1 = "eth1"
SYSTEMD_SERVICE:${PN} += "${@bb.utils.contains('IMAGE_FEATURES', 'onetree-network-ncsi-support', \
                            '${PN}@${ALT_RMCPP_IFACE_ETH1}.service ${PN}@${ALT_RMCPP_IFACE_ETH1}.socket', \
                            '', d)}"
