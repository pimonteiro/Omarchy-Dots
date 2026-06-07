#!/bin/bash

# 1. GET STATUS
STATUS_LOG=$(netbird status)

if echo "$STATUS_LOG" | grep -q "Management: Connected"; then
    IS_ONLINE=true
else
    IS_ONLINE=false
fi

# 2. HANDLE TOGGLE
if [ "$1" == "toggle" ]; then
    if [ "$IS_ONLINE" = true ]; then
        netbird down
    else
        netbird up
    fi
    pkill -RTMIN+8 waybar
    exit
fi

# 3. DISPLAY
# We output empty text "  " so the background image is visible without text on top.
if [ "$IS_ONLINE" = true ]; then
    echo '{"text": "  ", "tooltip": "Netbird: Connected", "class": "connected", "percentage": 100}'
else
    echo '{"text": "  ", "tooltip": "Netbird: Disconnected", "class": "disconnected", "percentage": 0}'
fi
