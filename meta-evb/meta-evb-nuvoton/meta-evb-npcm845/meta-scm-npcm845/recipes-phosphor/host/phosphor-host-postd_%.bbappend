SNOOP_DEVICE = "npcm-bpc0"
POST_CODE_BYTES:scm-npcm845 = "1"
PACKAGECONFIG = "7seg"

SYSTEMD_SERVICE:${PN}:append = " postcode-7seg@.service postcode-7seg@seven_seg_disp_val.service"
FILES:${PN}:append = " ${systemd_system_unitdir}/postcode-7seg@.service"
