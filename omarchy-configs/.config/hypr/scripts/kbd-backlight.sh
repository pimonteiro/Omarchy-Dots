#!/bin/bash
set -u

STATE_DIR="$HOME/.local/state/omarchy"
STATE_FILE="$STATE_DIR/kbd_backlight_level"
UID_VAL=$(id -u)
BRIGHTNESSCTL_DIR="/run/user/$UID_VAL/brightnessctl/leds"

# Discover device
device=""
for candidate in /sys/class/leds/*kbd_backlight*; do
  if [[ -e $candidate ]]; then
    device="$(basename "$candidate")"
    break
  fi
done

if [[ -z $device ]]; then
  exit 0
fi

SYSFS_DIR="/sys/class/leds/$device"
MAX_FILE="$SYSFS_DIR/max_brightness"
MAX_VAL=2
if [[ -f $MAX_FILE ]]; then
  MAX_VAL=$(cat "$MAX_FILE" 2>/dev/null || echo 2)
fi

save_state() {
  local cur
  if [[ -f "$SYSFS_DIR/brightness" ]]; then
    cur=$(cat "$SYSFS_DIR/brightness" 2>/dev/null || echo 0)
    # Only save non-zero brightness so we never record a blanked/suspended state as preferred
    if [[ $cur =~ ^[0-9]+$ ]] && (( cur > 0 )); then
      mkdir -p "$STATE_DIR"
      printf '%s\n' "$cur" > "$STATE_FILE"
      mkdir -p "$BRIGHTNESSCTL_DIR"
      printf '%s\n' "$cur" > "$BRIGHTNESSCTL_DIR/$device"
    fi
  fi
}

restore_state() {
  local target="$MAX_VAL"
  if [[ -f $STATE_FILE ]]; then
    local saved
    saved=$(cat "$STATE_FILE" 2>/dev/null || echo "")
    if [[ $saved =~ ^[0-9]+$ ]] && (( saved > 0 && saved <= MAX_VAL )); then
      target="$saved"
    fi
  fi

  # Apply brightness
  brightnessctl -d "$device" set "$target" >/dev/null 2>&1 || true

  # Ensure brightnessctl's saved cache has this non-zero value so any
  # 'brightnessctl -rd' (e.g. from omarchy-system-wake) will restore it
  mkdir -p "$BRIGHTNESSCTL_DIR"
  printf '%s\n' "$target" > "$BRIGHTNESSCTL_DIR/$device"

  # Background retry: Lenovo ThinkPad EC power transition may asynchronously reset
  # the LED controller shortly after wake. Re-verify after 500ms.
  (
    sleep 0.5
    local check_val
    check_val=$(cat "$SYSFS_DIR/brightness" 2>/dev/null || echo 0)
    if [[ $check_val != "$target" ]]; then
      brightnessctl -d "$device" set "$target" >/dev/null 2>&1 || true
      printf '%s\n' "$target" > "$BRIGHTNESSCTL_DIR/$device" 2>/dev/null || true
    fi
  ) >/dev/null 2>&1 &
}

case "${1:-restore}" in
  save)
    save_state
    ;;
  restore)
    restore_state
    ;;
  get)
    if [[ -f "$SYSFS_DIR/brightness" ]]; then
      cat "$SYSFS_DIR/brightness"
    fi
    ;;
  *)
    echo "Usage: $0 {save|restore|get}" >&2
    exit 1
    ;;
esac
