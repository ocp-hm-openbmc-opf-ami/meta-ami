#! /bin/bash

set -euo pipefail
#set -x # Debug mode

# ============================================================================
# Configuration
# ============================================================================

# usbg-mgmt backend
usbg_port="porta"
usbg_svc="com.ami.usb.gadget.${usbg_port}"
usbg_base_path="/com/ami/usb/gadget"
usbg_base_if="com.ami.usb.gadget.Base"
usbg_gadget_if="com.ami.usb.gadget.Gadget"
usbg_profile="eth"

# ConfigFS backend
eth_conf_directory="/sys/kernel/config/usb_gadget/eth"
prefix=""
port_count=""
port_start=""

# ============================================================================
# usbg-mgmt backend (preferred)
# ============================================================================

usbg_mgmt_installed() {
    command -v busctl >/dev/null 2>&1 &&
        { systemctl is-enabled --quiet "usbg-mgmt@${usbg_port}.service" 2>/dev/null ||
            systemctl is-active --quiet "usbg-mgmt@${usbg_port}.service" 2>/dev/null; }
}

# usbg-mgmt@porta is Type=simple, so a "started" unit does not mean it owns
# its bus name yet - poll until a real D-Bus call succeeds.
usbg_wait_for_service() {
    local n=0
    while [[ $n -lt 50 ]]; do
        if busctl call "$usbg_svc" "$usbg_base_path" "$usbg_base_if" \
            FindGadgetByProfile s "$usbg_profile" >/dev/null 2>&1; then
            return 0
        fi
        n=$((n + 1))
        sleep 0.1
    done
    return 1
}

usbg_find_path() {
    busctl call "$usbg_svc" "$usbg_base_path" "$usbg_base_if" \
        FindGadgetByProfile s "$usbg_profile" 2>/dev/null | cut -d'"' -f2 || true
}

usbg_connect() {
    if ! usbg_wait_for_service; then
        echo >&2 "ERROR: ${usbg_svc} did not appear on the bus."
        exit 1
    fi

    local path
    path=$(usbg_find_path)
    if [[ -z $path ]]; then
        busctl call "$usbg_svc" "$usbg_base_path" "$usbg_base_if" \
            CreateGadget ssa{sv} "$usbg_profile" "" 1 callerTag s "create_usbeth.sh" >/dev/null
        path=$(usbg_find_path)
    fi
    if [[ -z $path ]]; then
        echo >&2 "create_usbeth.sh: no ${usbg_profile} gadget after create via usbg-mgmt"
        exit 1
    fi
    busctl call "$usbg_svc" "$path" "$usbg_gadget_if" Activate
}

usbg_disconnect() {
    local path
    path=$(usbg_find_path)
    if [[ -n $path ]]; then
        busctl call "$usbg_svc" "$path" "$usbg_gadget_if" Deactivate
    fi
}

# ============================================================================
# ConfigFS backend - manual ConfigFS gadget, used only when usbg-mgmt is absent
# ============================================================================

## Platform detection

detect_platform() {
    # AST2600
    if [ -e "/sys/bus/platform/devices/1e6a0000.usb-vhub" ]; then
        prefix="1e6a0000.usb-vhub:p"
        port_count=7
        port_start=1

        return 0
    fi

    # AST27xx node 0
    if [ -e "/sys/bus/platform/devices/12011000.usb-vhub" ] || [ -e "/sys/bus/platform/devices/12060000.usb-vhub" ]; then

        if [ -e "/sys/bus/platform/devices/12011000.usb-vhub" ]; then
            prefix="12011000.usb-vhub:p"  # For vHub-PHY or PCIe-xHCI-vHub
        fi

        if [ -e "/sys/bus/platform/devices/12060000.usb-vhub" ]; then
            prefix="12060000.usb-vhub:p"  # For PCIe-EHCI-vHub
        fi

        port_count=7
        port_start=1

        return 0
    fi

    # NPCM845
    if [ -e "/sys/bus/platform/devices/ci_hdrc.0" ]; then
        prefix="ci_hdrc."
        port_count=9
        port_start=0

        return 0
    fi

    return 1
}

## MAC address helpers

generate_random_mac() {
    # Read 6 bytes from /dev/urandom
    mac=$(dd if=/dev/urandom bs=1 count=6 2>/dev/null | hexdump -v -e '/1 "%02x"')

    # Set the locally administered bit and clear the multicast bit
    first_byte=$(printf '%02x' $(( (0x${mac:0:2} & 0xfe) | 0x02 )))
    # Reassemble the MAC address
    mac="${first_byte}:${mac:2:2}:${mac:4:2}:${mac:6:2}:${mac:8:2}:${mac:10:2}"

    echo "$mac"
}

mac_decrement() {
    local addr="$1"
    IFS=":" read -r -a bytes <<< "$addr"

    bytes[5]=$(printf "%02x" $(( (0x${bytes[5]} - 1) & 0xff )))

    echo "${bytes[*]}" | tr ' ' ':'
}

is_valid_mac() {
    local addr="$1"
    first_byte=$(( 0x${addr:0:2} ))

    if [ $((first_byte & 1)) -eq 0 ] && [ $((first_byte & 2)) -ne 0 ]; then
        return 0
    else
        return 1
    fi
}

generate_and_validate_mac() {
    while :; do
        dev_mac=$(generate_random_mac)
        host_mac=$(mac_decrement "$dev_mac")

        if is_valid_mac "$host_mac"; then
            echo "Device MAC: $dev_mac"
            echo "Host MAC: $host_mac"
            break
        fi
    done
}

## Gadget lifecycle

create_eth() {
    # generate host_mac and dev_mac
    generate_and_validate_mac

    # create gadget
    mkdir "${eth_conf_directory}"
    cd "${eth_conf_directory}" || exit 1

    # Set USB gadget Vendor ID and Product ID
    echo 0x046b > idVendor
    echo 0xFFb0 > idProduct

    # Set USB gadget Class, SubClass, and Protocol
    echo 0x02 > bDeviceClass
    echo 0x00 > bDeviceSubClass
    echo 0x00 > bDeviceProtocol

    # Set device version
    echo 0x0100 > bcdDevice

    # Create strings directory and set serial number, manufacturer, and product name
    mkdir strings/0x409
    echo "American Megatrends Inc" > strings/0x409/manufacturer
    echo "Virtual Ethernet." > strings/0x409/product
    echo "1234567890" > strings/0x409/serialnumber

    # Create interface for ECM and configure it.
    mkdir functions/ecm.ami
    echo "$dev_mac" > functions/ecm.ami/dev_addr
    echo "$host_mac" > functions/ecm.ami/host_addr
    mkdir configs/c.2
    echo 0 > configs/c.2/MaxPower
    echo 0xC0 > configs/c.2/bmAttributes
    mkdir configs/c.2/strings/0x409

    # Rename
    echo hostusb0 > functions/ecm.ami/ifname

    # Create configuration for rndis
    mkdir functions/rndis.ami
    echo "$dev_mac" > functions/rndis.ami/dev_addr
    echo "$host_mac" > functions/rndis.ami/host_addr
    echo RNDIS > functions/rndis.ami/os_desc/interface.rndis/compatible_id
    echo 5162001 > functions/rndis.ami/os_desc/interface.rndis/sub_compatible_id
    mkdir configs/c.1
    echo 0 > configs/c.1/MaxPower
    echo 0xC0 > configs/c.1/bmAttributes
    mkdir configs/c.1/strings/0x409

    # Link ECM and RNDIS functions to their respective configurations
    ln -s functions/ecm.ami configs/c.2/
    ln -s functions/rndis.ami configs/c.1/
    ln -s configs/c.1 os_desc/c.1
}

connect_eth() {
    if [[ -f UDC && -n "$(cat UDC)" ]]; then
        return 0
    fi

    local port_index="$port_start"

    while (( port_index < port_start + port_count )); do
        local device="/sys/class/udc/${prefix}${port_index}/device"
        local gadget=""

        gadget=$(echo "$device"/gadget* 2>/dev/null | awk -F'/' '{print $NF}' || true)
        if [[ -n "$gadget" ]]; then
            local suspended_file="$device/$gadget/suspended"

            if [[ ! -e "$suspended_file" && -f UDC && -z "$(cat UDC)" ]]; then
                echo "${prefix}${port_index}" > UDC
                return 0
            fi
        fi

        port_index=$((port_index + 1))
    done

    return 0
}

disconnect_eth() {
    if [[ -f UDC && -n "$(cat UDC)" ]]; then
        echo "" > UDC
    fi
}

# ============================================================================
# main
# ============================================================================

usage() {
    echo >&2 "Usage: $(basename "$0") <connect|disconnect>"
    exit 1
}

main() {
    [[ $# -eq 1 ]] || usage
    local action="$1"
    case "$action" in
        connect | disconnect) ;;
        *) usage ;;
    esac

    if usbg_mgmt_installed; then
        "usbg_${action}"
        exit 0
    fi

    if [ ! -e "${eth_conf_directory}" ]; then
        create_eth
    else
        cd "${eth_conf_directory}" || { echo >&2 "WARNING: Failed to cd into ${eth_conf_directory}, skipping."; exit 0; }
    fi

    case "$action" in
        connect)
            if ! detect_platform; then
                echo >&2 "WARNING: Unsupported platform, skipping connect."
                exit 0
            fi
            connect_eth
            ;;
        disconnect)
            disconnect_eth
            ;;
    esac
}

main "$@"
