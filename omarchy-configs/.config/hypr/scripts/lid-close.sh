#!/bin/bash
# Save keyboard backlight brightness before lid close / suspend and run Omarchy lid close logic
/home/lazypad/.config/hypr/scripts/kbd-backlight.sh save >/dev/null 2>&1 || true
omarchy-system-lid-close >/dev/null 2>&1 || true
