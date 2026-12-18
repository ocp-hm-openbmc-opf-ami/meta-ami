#!/bin/sh
# EST enrollment / renewal agent for the BMC.
#
# Behaviour:
#   - No EST_SERVER configured  -> exit 0 (wait for user to configure & start).
#   - No/invalid certificate    -> generate key + enroll (/simpleenroll).
#   - Certificate near expiry    -> renew (/simplereenroll).
#   - Certificate still valid    -> nothing to do.
#
# The CSR subject (C/ST/L/O/OU/CN) is taken from the certificate currently
# managed by phosphor-certificate-manager (Server.Https), with optional
# per-field overrides from the config, and the issued certificate is installed
# back through that manager via Certs.Replace so Redfish/WebUI metadata stays
# consistent. If the certificate manager is unavailable the agent falls back to
# writing bmcweb's server.pem directly and restarting bmcweb.

set -eu

CONF="/etc/est/est-client.conf"
BMCWEB_CERT="/etc/ssl/certs/https/server.pem"
ESTCLIENT="/opt/libest/bin/estclient"
export LD_LIBRARY_PATH="/opt/libest/lib:${LD_LIBRARY_PATH:-}"

# phosphor-certificate-manager HTTPS server-certificate object.
CM_SERVICE="xyz.openbmc_project.Certs.Manager.Server.Https"
CM_OBJECT="/xyz/openbmc_project/certs/server/https/1"
CM_CERT_IFACE="xyz.openbmc_project.Certs.Certificate"
CM_REPLACE_IFACE="xyz.openbmc_project.Certs.Replace"

log() { echo "est-agent: $*"; }

AES_KEY_FILE="/etc/credstore.encrypted/AESKey"
AES_IV_FILE="/etc/credstore.encrypted/AESIV"

# Decrypt an AES-256-CBC + base64 value produced by est-config-daemon. The key
# and IV are stored base64-encoded in the files above (32- and 16-byte raw
# values). If the key files are absent or the value is not valid ciphertext
# (e.g. a password typed directly into the config file), the input is returned
# unchanged so manual/plaintext configuration still works.
decrypt_password() {
    _enc="$1"
    [ -n "$_enc" ] || { printf ''; return 0; }
    [ -r "$AES_KEY_FILE" ] && [ -r "$AES_IV_FILE" ] || {
        printf '%s' "$_enc"; return 0; }
    # hexdump (not od) for the raw->hex step: busybox od lacks -A/-t.
    _key=$(openssl base64 -d -A -in "$AES_KEY_FILE" 2>/dev/null |
        hexdump -v -e '/1 "%02x"')
    _iv=$(openssl base64 -d -A -in "$AES_IV_FILE" 2>/dev/null |
        hexdump -v -e '/1 "%02x"')
    if [ "${#_key}" -ne 64 ] || [ "${#_iv}" -ne 32 ]; then
        printf '%s' "$_enc"; return 0
    fi
    _plain=$(printf '%s' "$_enc" |
        openssl enc -d -aes-256-cbc -K "$_key" -iv "$_iv" -a -A 2>/dev/null) || {
        printf '%s' "$_enc"; return 0; }
    printf '%s' "$_plain"
}

[ -r "$CONF" ] || { log "no config at $CONF; nothing to do"; exit 0; }
# shellcheck disable=SC1090
. "$CONF"

# Master switch: EST must be enabled (default off) to enroll or renew.
case "${EST_ENABLED:-0}" in
    1 | true | TRUE | yes | YES | on | ON) : ;;
    *) log "EST is disabled (EST_ENABLED=${EST_ENABLED:-}); not enrolling"; exit 1 ;;
esac

# Not configured yet -> do not fail boot; wait for the user.
if [ -z "${EST_SERVER:-}" ]; then
    log "EST_SERVER not set; waiting for user configuration"
    exit 0
fi

: "${EST_PORT:=8085}"
: "${EST_CACERT:=/etc/est/cacert.crt}"
: "${EST_CERT_DIR:=/var/lib/est}"
: "${EST_RENEW_DAYS:=30}"
: "${EST_COMMON_NAME:=}"
: "${EST_COUNTRY:=}"
: "${EST_STATE:=}"
: "${EST_LOCALITY:=}"
: "${EST_ORG:=}"
: "${EST_ORG_UNIT:=}"
: "${EST_EMAIL:=}"
: "${EST_SAN_DNS:=}"
: "${EST_SAN_IP:=}"
: "${EST_KEY_ALG:=rsa}"
: "${EST_KEY_BITS:=2048}"
: "${EST_KEY_CURVE:=prime256v1}"

mkdir -p "$EST_CERT_DIR"
KEY="$EST_CERT_DIR/device-key.pem"
CERT="$EST_CERT_DIR/device-cert.pem"
CSR="$EST_CERT_DIR/device.csr"
ISSUED="$EST_CERT_DIR/cert-0-0.pem"   # libest writes the issued cert here
BUNDLE="$EST_CERT_DIR/https-bundle.pem"

export EST_OPENSSL_CACERT="$EST_CACERT"

# The trust anchor is required to verify the server before enrolling.
if [ ! -r "$EST_CACERT" ]; then
    log "CA cert $EST_CACERT missing; cannot verify server. Provision it first."
    exit 1
fi

# --- helpers -------------------------------------------------------------

# True if busctl is present and the HTTPS cert object can be introspected.
have_cm() {
    command -v busctl >/dev/null 2>&1 || return 1
    busctl introspect "$CM_SERVICE" "$CM_OBJECT" >/dev/null 2>&1
}

# Extract one RDN value (e.g. CN) from an OpenSSL comma-separated subject.
dn_field() {
    # $1 = RDN key, $2 = subject string
    printf '%s\n' "$2" | tr ',' '\n' | sed -n "s/^[[:space:]]*$1=//p" | head -n1
}

# Subject of the currently managed HTTPS cert (empty if unavailable).
cm_subject() {
    busctl get-property "$CM_SERVICE" "$CM_OBJECT" \
        "$CM_CERT_IFACE" Subject 2>/dev/null | cut -d'"' -f2
}

USE_CM=0
have_cm && USE_CM=1

# --- derive CSR subject --------------------------------------------------

SUBJ_SRC=""
[ "$USE_CM" = 1 ] && SUBJ_SRC="$(cm_subject || true)"

# Per-field precedence: explicit config override > live cert DN > fallback.
C="${EST_COUNTRY:-$(dn_field C "$SUBJ_SRC")}"
ST="${EST_STATE:-$(dn_field ST "$SUBJ_SRC")}"
L="${EST_LOCALITY:-$(dn_field L "$SUBJ_SRC")}"
O="${EST_ORG:-$(dn_field O "$SUBJ_SRC")}"
OU="${EST_ORG_UNIT:-$(dn_field OU "$SUBJ_SRC")}"
CN="${EST_COMMON_NAME:-$(dn_field CN "$SUBJ_SRC")}"
[ -n "$CN" ] || CN="$(hostname)"

# Assemble a /-delimited subject from the non-empty components only.
subj="/"
[ -n "$C" ]  && subj="${subj}C=$C/"
[ -n "$ST" ] && subj="${subj}ST=$ST/"
[ -n "$L" ]  && subj="${subj}L=$L/"
[ -n "$O" ]  && subj="${subj}O=$O/"
[ -n "$OU" ] && subj="${subj}OU=$OU/"
[ -n "$EST_EMAIL" ] && subj="${subj}emailAddress=$EST_EMAIL/"
subj="${subj}CN=$CN"

# Build the SAN list: hostname is always included, plus configured DNS/IPs.
san="DNS:$(hostname)"
for d in $(echo "$EST_SAN_DNS" | tr ',' ' '); do
    [ -n "$d" ] && san="$san,DNS:$d"
done
for ip in $(echo "$EST_SAN_IP" | tr ',' ' '); do
    [ -n "$ip" ] && san="$san,IP:$ip"
done

# --- decide action -------------------------------------------------------

# True when $CERT's public key matches $KEY (works for RSA and EC).
cert_key_match() {
    _cp=$(openssl x509 -in "$CERT" -noout -pubkey 2>/dev/null) || return 1
    _kp=$(openssl pkey -in "$KEY" -pubout 2>/dev/null) || return 1
    [ -n "$_cp" ] && [ "$_cp" = "$_kp" ]
}

action="none"
if [ ! -s "$CERT" ] || [ ! -s "$KEY" ]; then
    action="enroll"
elif ! cert_key_match; then
    # A prior failed enroll can leave a new key beside an old cert; renew would
    # then abort with EST_ERR_CLIENT_INVALID_KEY, so re-enroll from scratch.
    log "device cert and key do not match; re-enrolling"
    action="enroll"
elif ! openssl x509 -checkend "$((EST_RENEW_DAYS * 86400))" -noout -in "$CERT"; then
    action="renew"
fi

if [ "$action" = "none" ]; then
    log "certificate valid and not near expiry; nothing to do"
    exit 0
fi

# --- generate key + CSR --------------------------------------------------

gen_key() {
    # Private key must never be group/world-readable; create it as 0600 from
    # the start (umask in a subshell) so there is no world-readable window.
    (
        umask 077
        case "$EST_KEY_ALG" in
            ec)    openssl ecparam -name "$EST_KEY_CURVE" -genkey -noout -out "$KEY" ;;
            rsa|*) openssl genrsa -out "$KEY" "$EST_KEY_BITS" ;;
        esac
    )
    chmod 0600 "$KEY"
}

gen_csr() {
    openssl req -new -key "$KEY" -out "$CSR" -subj "$subj" \
        -addext "subjectAltName=$san" \
        -addext "keyUsage=digitalSignature,keyEncipherment" \
        -addext "extendedKeyUsage=serverAuth"
}

case "$action" in
    enroll)
        log "enroll subj=$subj san=$san against $EST_SERVER:$EST_PORT"
        gen_key
        gen_csr
        AUTH=""
        [ -n "${EST_USER:-}" ]     && AUTH="-u $EST_USER"
        EST_PASSWORD_PLAIN="$(decrypt_password "${EST_PASSWORD:-}")"
        [ -n "$EST_PASSWORD_PLAIN" ] && AUTH="$AUTH -h $EST_PASSWORD_PLAIN"
        # shellcheck disable=SC2086
        "$ESTCLIENT" -e -s "$EST_SERVER" -p "$EST_PORT" $AUTH \
            -y "$CSR" --pem-output -o "$EST_CERT_DIR"
        ;;
    renew)
        log "renew subj=$subj against $EST_SERVER:$EST_PORT"
        # Re-enrollment builds its own CSR from the identity cert (-c); libest
        # rejects -y here. Reuse the existing device key to sign it via -x.
        "$ESTCLIENT" -r -s "$EST_SERVER" -p "$EST_PORT" \
            -c "$CERT" -k "$KEY" -x "$KEY" --pem-output -o "$EST_CERT_DIR"
        ;;
esac

[ -s "$ISSUED" ] || { log "enrollment produced no certificate ($ISSUED missing)"; exit 1; }
cp "$ISSUED" "$CERT"

# --- install -------------------------------------------------------------

# bmcweb needs the private key and certificate in one file.
cat "$KEY" "$CERT" > "$BUNDLE"
chmod 0600 "$BUNDLE"

if [ "$USE_CM" = 1 ] && \
   busctl call "$CM_SERVICE" "$CM_OBJECT" "$CM_REPLACE_IFACE" Replace s "$BUNDLE" 2>/dev/null; then
    log "certificate installed via certificate-manager (Replace)"
else
    log "certificate-manager unavailable; installing server.pem directly"
    install -d -m 0700 "$(dirname "$BMCWEB_CERT")"
    cp "$BUNDLE" "$BMCWEB_CERT"
    chmod 0600 "$BMCWEB_CERT"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl restart bmcweb || log "bmcweb restart failed (service present?)"
    fi
fi

# --- verify --------------------------------------------------------------

openssl x509 -in "$CERT" -noout -checkend 0 >/dev/null 2>&1 || \
    log "WARNING: installed certificate is already expired"
log "issued $(openssl x509 -in "$CERT" -noout -subject 2>/dev/null)"
log "issued SAN: $(openssl x509 -in "$CERT" -noout -ext subjectAltName 2>/dev/null | tr -d '\n' | sed 's/^[[:space:]]*//')"
log "done"
