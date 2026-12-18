#!/bin/sh

ACLOSSFILE=/tmp/ACLost

if [ "$(fw_printenv -n por_rst 2>/dev/null || true)" = "true" ]; then
    touch "$ACLOSSFILE"
fi
