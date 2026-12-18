#!/bin/sh
TSIG_KEY_DIR="/etc/dns.d/"
NSUPDATE_LOCK_FILE="/run/nsupdate-process.lock"

if [ -f "/etc/interface/net_config.sh" ]; then
    source /etc/interface/net_config.sh
else
    echo "net_config.sh is not found..."
fi

if [ "${NSUPDATE_PROTOCOL:-udp}" = "udp" ]; then
    NSUPDATE="timeout -s 9 3 nsupdate"
else
    NSUPDATE="timeout -s 9 3 nsupdate -v"
fi

get_iface_from_file() {
    echo "$1" | awk -F[_-] '{print $4}'
}

read_use_tsig() {
    iface="$1"
    config_file="$2"

    awk -v iface="$iface" '
        $0 == "[" iface "]" {inblock=1; next}
        inblock && /^\[.*\]/ {inblock=0}
        inblock && /UseTSIG/ {split($0, a, "="); print a[2]}
    ' "$config_file"
}

load_tsig_values() {
    key_file="$1"
    unset TSIG_KEY_NAME TSIG_KEY_METHOD TSIG_KEY_SECRET

    eval "$(
        awk -F": " '
            /filename:/ {split($2,a,"+"); val = substr(a[1],2,length(a[1])-2); print "TSIG_KEY_NAME=\"" val "\""}
            /Algorithm/ {split($2, a, " "); val = substr(a[2],2,length(a[2])-2); gsub("_","-",val); val = tolower(val); print "TSIG_KEY_METHOD=\"" val "\""}
            /Key/ {print "TSIG_KEY_SECRET=\"" $2 "\""}
        ' "$key_file"
    )"

    if [ -z "${TSIG_KEY_METHOD:-}" ]; then
        eval "$(
            awk '
                /algorithm/ {val=substr($2,1, length($2)-1); gsub("_","-", val); print "TSIG_KEY_METHOD="tolower(val)}
                /key/ {split($2, a, "\""); print "TSIG_KEY_NAME="a[2]}
                /secret/ {split($2, a, "\""); print "TSIG_KEY_SECRET="a[2]}
            ' "$key_file"
        )"
    fi
}

run_nsupdate() {
    file_path="$1"
    tsig_key_file="$2"
    use_tsig="$3"

    if [ "$use_tsig" = "true" ]; then
        if [ ! -f "$tsig_key_file" ]; then
            echo "${file_path##*/}: TSIG key not found"
            return 1
        fi

        load_tsig_values "$tsig_key_file"
        set -- $NSUPDATE -y "$TSIG_KEY_METHOD:$TSIG_KEY_NAME:$TSIG_KEY_SECRET" "$file_path"
    else
        set -- $NSUPDATE "$file_path"
    fi

    echo "Running nsupdate for ${file_path##*/} (tsig=${use_tsig})"
    "$@"
    return $?
}

process_files() {
    (
        mode="$1"
        file_prefix="$2"
        config_file="$3"
        prev_key_suffix="$4"

        exec 9>"$NSUPDATE_LOCK_FILE"
        if [ "$mode" = "deregister" ]; then
            flock -x 9 || exit 1
        elif [ "$mode" = "register" ]; then
            echo "waiting for deregister lock to be released..."
            flock -x 9 || exit 1
        fi

        for file_path in "$file_prefix"*; do
            if [ ! -f "$file_path" ]; then
                continue
            fi

            iface="$(get_iface_from_file "$file_path")"
            use_tsig="$(read_use_tsig "$iface" "$config_file")"
            echo "UseTSIG: $use_tsig"

            if [ "$use_tsig" = "true" ]; then
                tsig_key_file="${TSIG_KEY_DIR}tsig_${iface}${prev_key_suffix}.private"

                if [ ! -f "$tsig_key_file" ]; then
                    echo "$iface No TSIG found..."
                    continue
                fi

            fi
            run_nsupdate "$file_path" "$tsig_key_file" "$use_tsig"
            if [ $? != 0 ]; then
                if [ "$NSUPDATE_PROTOCOL" = "auto" ]; then
                    if [ "$use_tsig" = "true" ]; then
                        timeout -s 9 3 nsupdate -y "$TSIG_KEY_METHOD:$TSIG_KEY_NAME:$TSIG_KEY_SECRET" "$file_path"
                    else
                        timeout -s 9 3 nsupdate "$file_path"
                    fi
                else
                    echo "nsupdate failed for $file_path"
                fi
            fi
        done

        if [ "$use_tsig" = "true" ]; then
            echo "Nsupdate updates TSIG..."
            if [ "$mode" = "register" ] && [ -f "${TSIG_KEY_DIR}tsig_${iface}_prev.private" ]; then
                diff -q "$tsig_key_file" "${TSIG_KEY_DIR}tsig_${iface}_prev.private"
                if [ $? != 0 ]; then
                    cp -f "$tsig_key_file" "${TSIG_KEY_DIR}tsig_${iface}_prev.private"
                fi
            fi

            if [ "$mode" = "register" ] && [ ! -f "${TSIG_KEY_DIR}tsig_${iface}_prev.private" ]; then
                cp "$tsig_key_file" "${TSIG_KEY_DIR}tsig_${iface}_prev.private"
            fi
        fi
    ) >/dev/null 2>&1 &
}

if [ "$1" = "deregister" ]; then
    if [ -n "$2" ]; then
        FILES="/etc/dns.d/nsupdate_tmp-del-$2"
    else
        FILES="/etc/dns.d/nsupdate_tmp-del"
    fi

    process_files "deregister" "$FILES" "/etc/dns.d/dns.conf.bak" "_prev"
elif [ "$1" = "register" ]; then
    if [ -n "$2" ]; then
        FILES="/etc/dns.d/nsupdate_tmp-add-$2"
    else
        FILES="/etc/dns.d/nsupdate_tmp-add"
    fi

    process_files "register" "$FILES" "/etc/dns.d/dns.conf" ""
else
    echo "Nsupdate does nothing..."
fi

# busctl set-property xyz.openbmc_project.Network /xyz/openbmc_project/network/dns xyz.openbmc_project.Network.DDNS SetInProgress b false
