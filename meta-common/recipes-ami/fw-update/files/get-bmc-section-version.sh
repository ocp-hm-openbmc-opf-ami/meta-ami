#!/bin/bash

# Script to get BMC section version
# Usage: get-bmc-section-version.sh <inventory_path>

PERSIST_DIR="/var/lib/phosphor-bmc-code-mgmt"
INVENTORY_PATH="$1"
OS_RELEASE_FILE="/etc/os-release"

echo "Getting BMC section version for: $INVENTORY_PATH" >&2

# Extract device name from inventory path (e.g., image-u-boot)
DEVICE_NAME=$(basename "$INVENTORY_PATH")
echo "Device name: $DEVICE_NAME" >&2

SECTION_NAME="${DEVICE_NAME#image_}"
SECTION_NAME="${SECTION_NAME#active_}"
if [[ "$SECTION_NAME" == backup_* ]]; then
    SECTION_NAME="alt-${SECTION_NAME#backup_}"
fi
SECTION_NAME="${SECTION_NAME//_/-}"

echo "Section name: $SECTION_NAME" >&2

# Validate that section exists in /proc/mtd for this inventory device
if ! grep -qE "\"${SECTION_NAME}\"$" /proc/mtd 2>/dev/null; then
    echo "Section '$SECTION_NAME' not found in /proc/mtd, skipping inventory" >&2
    echo "NA"
    exit 0
fi

# If section exists, inventory should be created; determine version source
VERSION_FILE="$PERSIST_DIR/$DEVICE_NAME"
echo "Checking version file: $VERSION_FILE" >&2

if [ -f "$VERSION_FILE" ]; then
    version=$(grep -E '^VERSION=' "$VERSION_FILE" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '"' | tr -d "'")
    if [ -n "$version" ] && [ "$version" != "NA" ]; then
        echo "BMC section version from $VERSION_FILE: $version" >&2
        echo "$version"
        exit 0
    fi
    echo "VERSION not found/valid in $VERSION_FILE, falling back to /etc/os-release" >&2
else
    echo "Version file not found: $VERSION_FILE, falling back to /etc/os-release" >&2
fi

# Fallback: read VERSION_ID from /etc/os-release
if [ -f "$OS_RELEASE_FILE" ]; then
    version=$(sed -n 's/^VERSION_ID=//p' "$OS_RELEASE_FILE" | head -n1 | tr -d '"' | tr -d "'")
else
    version=""
    echo "$OS_RELEASE_FILE not found, unable to read VERSION_ID" >&2
fi

echo "Checking $OS_RELEASE_FILE for VERSION_ID: $version" >&2
if [ -n "$version" ] && [ "$version" != "NA" ]; then
    echo "BMC section version from $OS_RELEASE_FILE VERSION_ID: $version" >&2
    echo "$version"
    exit 0
fi

# Last fallback so software object can still be created
echo "Using default version 'unknown' for $DEVICE_NAME" >&2
echo "unknown"
exit 0