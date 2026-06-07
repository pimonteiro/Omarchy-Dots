#!/bin/bash

# --- Configuration ---
LOCK_FILE="/tmp/webcam-stream.lock"
ICON=""
TOOLTIP_ON="Webcam: Active"
TOOLTIP_OFF="Webcam: Inactive"
TOOLTIP_TOGGLE="Click to toggle webcam"
WAYBAR_PID_SIGNAL="+10"

# --- 1. HANDLE TOGGLE (Action) ---
if [ "$1" == "toggle" ]; then
    if [ -f "$LOCK_FILE" ]; then
        # Running: Stop the pipeline
        PID=$(cat "$LOCK_FILE")
        
        # Check if the process is still running
        if pkexec /usr/bin/kill -0 $PID 2>/dev/null; then
            echo "Stopping webcam process $PID"
            # Kill the process
            pkexec /usr/bin/kill $PID
            echo "Process $PID killed"
        else
            echo "Process $PID is not running"
        fi
        
        # Remove the lock file
        echo "Removing lock file"
        pkexec /usr/local/bin/webcam-cleanup.sh
        echo "Lock file removed"
        
    else
        # Not running: Start the pipeline
        echo "Starting webcam"
        pkexec /usr/local/bin/start-webcam.sh
        echo "Webcam started"
    fi

    # Signal Waybar to refresh
    pkill -RTMIN$WAYBAR_PID_SIGNAL waybar
    exit
fi

# --- 2. DISPLAY STATUS (Default Action) ---
if [ -f "$LOCK_FILE" ]; then
    # Verify the process is still running
    PID=$(cat "$LOCK_FILE")
    if pkexec /usr/bin/kill -0 $PID 2>/dev/null; then
        STATUS_CLASS="webcam-on"
        STATUS_TEXT="$ICON  "
        TOOLTIP_FINAL="$TOOLTIP_ON - $TOOLTIP_TOGGLE"
    else
        # Process died but lock file exists, clean it up
        pkexec /usr/local/bin/webcam-cleanup.sh
        STATUS_CLASS="webcam-off"
        STATUS_TEXT="$ICON  "
        TOOLTIP_FINAL="$TOOLTIP_OFF - $TOOLTIP_TOGGLE"
    fi
else
    STATUS_CLASS="webcam-off"
    STATUS_TEXT="$ICON  "
    TOOLTIP_FINAL="$TOOLTIP_OFF - $TOOLTIP_TOGGLE"
fi

# Output valid JSON for Waybar
echo "{\"text\": \"$STATUS_TEXT\", \"tooltip\": \"$TOOLTIP_FINAL\", \"class\": \"$STATUS_CLASS\"}"