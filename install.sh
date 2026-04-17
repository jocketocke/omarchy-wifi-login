#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

BIN_SRC="$SCRIPT_DIR/bin/omarchy-captive-portal"
BIN_DST="$HOME/.local/bin/omarchy-captive-portal"

LIB_SRC="$SCRIPT_DIR/lib/captive-proxy.py"
LIB_DIR="$HOME/.local/lib/omarchy-captive-portal"
LIB_DST="$LIB_DIR/captive-proxy.py"

WAYBAR_SCRIPT_SRC="$SCRIPT_DIR/waybar/captive-portal.sh"
WAYBAR_SCRIPT_DST="$HOME/.config/waybar/scripts/captive-portal.sh"

WAYBAR_CONFIG="$HOME/.config/waybar/config.jsonc"
WAYBAR_STYLE="$HOME/.config/waybar/style.css"

echo "Installing omarchy-captive-portal..."

mkdir -p "$HOME/.local/bin"
mkdir -p "$LIB_DIR"
mkdir -p "$HOME/.config/waybar/scripts"

cp "$BIN_SRC" "$BIN_DST"
chmod +x "$BIN_DST"
echo "  Installed: $BIN_DST"

cp "$LIB_SRC" "$LIB_DST"
chmod +x "$LIB_DST"
echo "  Installed: $LIB_DST"

cp "$WAYBAR_SCRIPT_SRC" "$WAYBAR_SCRIPT_DST"
chmod +x "$WAYBAR_SCRIPT_DST"
echo "  Installed: $WAYBAR_SCRIPT_DST"

if [ -f "$WAYBAR_CONFIG" ]; then
    python3 - "$WAYBAR_CONFIG" <<'PYEOF'
import json
import re
import sys
import shutil

path = sys.argv[1]

with open(path) as f:
    raw = f.read()

def strip_jsonc_comments(text):
    result = []
    i = 0
    in_string = False
    while i < len(text):
        if text[i] == '"' and (i == 0 or text[i-1] != '\\'):
            in_string = not in_string
            result.append(text[i])
            i += 1
        elif not in_string and text[i:i+2] == '//':
            while i < len(text) and text[i] != '\n':
                i += 1
        elif not in_string and text[i:i+2] == '/*':
            i += 2
            while i < len(text) and text[i:i+2] != '*/':
                i += 1
            i += 2
        else:
            result.append(text[i])
            i += 1
    return ''.join(result)

cleaned = strip_jsonc_comments(raw)
cleaned = re.sub(r',\s*([}\]])', r'\1', cleaned)

try:
    config = json.loads(cleaned)
except json.JSONDecodeError as e:
    print(f"  WARNING: {path} is not valid JSON (after stripping comments): {e}")
    print("  Skipping waybar config patching.")
    sys.exit(0)

changed = False

needs_module_block = True
if "custom/captive-portal" in config:
    block = config["custom/captive-portal"]
    if isinstance(block, dict) and "exec" in block:
        needs_module_block = False

if needs_module_block:
    config["custom/captive-portal"] = {
        "exec": "~/.config/waybar/scripts/captive-portal.sh",
        "return-type": "json",
        "on-click": "omarchy-captive-portal off",
        "interval": 5
    }
    changed = True
    print("  Added waybar module config block")

def inject_module(cfg, label=""):
    global changed
    for modules_key in ("modules-left", "modules-center", "modules-right"):
        if modules_key not in cfg:
            continue
        modules = cfg[modules_key]
        if isinstance(modules, list) and "custom/captive-portal" not in modules:
            for i, m in enumerate(modules):
                if m == "network":
                    modules.insert(i, "custom/captive-portal")
                    changed = True
                    print(f"  Added module to {label}{modules_key} (before network)")
                    break
            else:
                modules.append("custom/captive-portal")
                changed = True
                print(f"  Added module to {label}{modules_key} (end)")

for bar_key in config:
    if isinstance(config[bar_key], dict):
        inject_module(config[bar_key], f"{bar_key}.")

inject_module(config)

if changed:
    shutil.copy2(path, path + ".bak")
    print(f"  Backup: {path}.bak")
    new_json = json.dumps(config, indent=2, ensure_ascii=False)
    lines = new_json.split('\n')
    for i in range(len(lines)):
        if lines[i].rstrip().endswith('{') and i + 1 < len(lines) and lines[i+1].strip() == '':
            continue
    with open(path, 'w') as f:
        f.write(new_json)
        f.write('\n')
    print("  Wrote updated waybar config")
else:
    print("  Waybar config already up to date")
PYEOF
else
    echo "  No waybar config found at $WAYBAR_CONFIG, skipping."
fi

if [ -f "$WAYBAR_STYLE" ]; then
    if ! grep -q '#custom-captive-portal' "$WAYBAR_STYLE" 2>/dev/null; then
        printf '\n#custom-captive-portal.active {\n    color: #f38ba8;\n    margin-right: 4px;\n}\n' >> "$WAYBAR_STYLE"
        echo "  Added waybar style"
    else
        echo "  Waybar style already added"
    fi
fi

echo ""
echo "Done! Restart waybar to activate the module."
echo ""
echo "Usage:"
echo "  omarchy-captive-portal on [--browser BROWSER]   Start proxy + open browser"
echo "  omarchy-captive-portal off                      Stop proxy"
echo "  omarchy-captive-portal status                   Show current state"
echo "  omarchy-captive-portal debug                    Diagnostic info"
