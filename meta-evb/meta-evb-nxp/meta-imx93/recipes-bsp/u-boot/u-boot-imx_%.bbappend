# Allow U-Boot to search this layer’s files directory
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI += "file://custom-bmc-env.txt file://imx93-qspi-env.cfg"

do_configure:prepend() {
	if [ ! -f "${S}/configs/imx93_11x11_evk_qspi_defconfig" ]; then
		cp "${S}/configs/imx93_11x11_evk_defconfig" "${S}/configs/imx93_11x11_evk_qspi_defconfig"
		printf '%s\n' \
			'CONFIG_USE_DEFAULT_ENV_FILE=y' \
			'CONFIG_DEFAULT_ENV_FILE="board/freescale/imx93_evk/imx93_evk.env"' \
			>> "${S}/configs/imx93_11x11_evk_qspi_defconfig"
		install -m 0644 "${UNPACKDIR}/custom-bmc-env.txt" \
			"${S}/board/freescale/imx93_evk/imx93_evk.env"
	fi
	KCONFIG_CONFIG="${S}/configs/imx93_11x11_evk_qspi_defconfig" \
		"${S}/scripts/kconfig/merge_config.sh" -m \
		"${S}/configs/imx93_11x11_evk_qspi_defconfig" \
		"${UNPACKDIR}/imx93-qspi-env.cfg"
}
