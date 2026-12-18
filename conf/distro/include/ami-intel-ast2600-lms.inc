# Opt in from an intel-ast2600 build's local.conf:
# require conf/distro/include/ami-intel-ast2600-lms.inc
# Defaults only: preserve values already set by layer.conf or local.conf.
# Set shared signing policy in conf/layer.conf; later explicit overrides still apply.
# Private/public key directories retain the existing layer/local.conf values.
AMI_INTEL_AST2600_LMS ?= "1"
INHERIT += "ami-fit-signing-select"

SPL_BINARY ?= "spl/u-boot-spl.bin"
UBOOT_SIGN_ENABLE ?= "0"
SPL_SIGN_ENABLE ?= "0"
UBOOT_FITIMAGE_ENABLE ?= "0"
FIT_SIGN_INDIVIDUAL ?= "0"

FIT_HASH_ALG ?= "sha256"
UBOOT_SIGN_ALGORITHM ?= "lms"
LMS_FIT_SIGN_PARAMS ?= "h15-w8"
RSA_FIT_SIGN_NUMBITS ?= "2048"
UBOOT_SIGN_KEYNAME ?= "lms"

UBOOT_FIT_HASH_ALG ?= "sha256"
SPL_SIGN_ALGORITHM ?= "lms"
SPL_LMS_FIT_SIGN_PARAMS ?= "h15-w8"
SPL_RSA_FIT_SIGN_NUMBITS ?= "2048"
SPL_SIGN_KEYNAME ?= "lms"
