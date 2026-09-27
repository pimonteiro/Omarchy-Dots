#!/bin/bash
# Reconcile clamshell display mode and restore keyboard backlight on lid open
/home/lazypad/.config/hypr/scripts/kbd-backlight.sh restore >/dev/null 2>&1 || true
omarchy-hyprland-monitor-clamshell >/dev/null 2>&1 || true
