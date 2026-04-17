#!/bin/bash
PID_FILE="/tmp/captive-portal-proxy.pid"

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    printf '{"text": "🔒", "tooltip": "Captive portal proxy active\\nClick to stop", "class": "active"}\n'
else
    printf '{"text": "", "tooltip": "", "class": ""}\n'
fi
