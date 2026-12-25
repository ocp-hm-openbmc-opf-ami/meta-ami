/* Customizable cipher/algorithm configuration for Dropbear SSH.
 * Customers can override this file by providing their own version
 * via FILESEXTRAPATHS in their platform-specific bbappend. */

#define DROPBEAR_CURVE25519 0
#define DROPBEAR_DH_GROUP14_SHA256 0
#define DROPBEAR_KEXGUESS2 0
#define DROPBEAR_ED25519 0
#define DROPBEAR_RSA 0
#define DROPBEAR_AES128 0
#define DROPBEAR_SHA2_256_HMAC 0
#define DROPBEAR_ECC_256 0
#define OPENSSH_STRICT_KEX 0
#define DROPBEAR_SNTRUP761_OPENSSL 0
#define DROPBEAR_ECC 1
