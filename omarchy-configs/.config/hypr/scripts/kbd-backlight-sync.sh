#!/bin/bash
set -u

SCRIPT_DIR="/home/lazypad/.config/hypr/scripts"

# Restore on daemon launch / resume
"$SCRIPT_DIR/kbd-backlight.sh" restore >/dev/null 2>&1 || true

# Monitor systemd logind PrepareForSleep signal for suspend and resume events
stdbuf -oL dbus-monitor --system \
  "type='signal',sender='org.freedesktop.login1',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" 2>/dev/null | \
while IFS= read -r line; do
  if [[ "$line" == *"boolean true"* ]]; then
    # System is preparing for sleep / suspend
    "$SCRIPT_DIR/kbd-backlight.sh" save >/dev/null 2>&1 || true
  elif [[ "$line" == *"boolean false"* ]]; then
    # System has resumed from sleep / suspend
    "$SCRIPT_DIR/kbd-backlight.sh" restore >/dev/null 2>&1 || true
  fi
done
