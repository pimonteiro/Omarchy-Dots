#!/bin/bash

# CONFIGURATION
INTERFACE="/home/lazypad/Documents/wg0.conf"

# 1. GET STATUS
# We check if the interface exists and is UP using 'ip link' (no sudo needed for status)
if ip link show "wg0" > /dev/null 2>&1; then
    IS_ONLINE=true
else
    IS_ONLINE=false
fi

# 2. HANDLE TOGGLE
if [ "$1" == "toggle" ]; then
  (  
    if [ "$IS_ONLINE" = true ]; then
      sudo wg-quick down $INTERFACE > /dev/null 2>&1
    else
      sudo wg-quick up $INTERFACE > /dev/null 2>&1
    fi
    # Force Waybar to update immediately (Signal 9 for WireGuard to differ from Netbird's 8)
    pkill -RTMIN+9 waybar
  ) &
  exit 0
fi

# 3. DISPLAY
# Using the "Two Images" logic (or text if you prefer)
if [ "$IS_ONLINE" = true ]; then
    echo '{"text": "  ", "tooltip": "WireGuard: Connected", "class": "connected", "percentage": 100}'
else
    echo '{"text": "  ", "tooltip": "WireGuard: Disconnected", "class": "disconnected", "percentage": 0}'
fi
