#!/usr/bin/env bash
# Install Tabbed Changes (Herdr Code Review) into Herdr. Safe to re-run.
#
#   ./install.sh            copy the mod into Herdr and check it. No layout change: open the panel with
#                           herdr-app do pane.split --direction right --mod tabbed-changes
#   ./install.sh --layout   also build a ready-made layout from Herdr's own "main" layout (its Changes
#                           block points at this mod) and switch to it, so the tab bar's Changes button opens it
#
# Uses $HERDR_APP_HOME when set (default ~/.config/herdr-app). Your files are never overwritten without a copy:
# the old mod folder and any layout this script edits are backed up first.
set -eu

MOD=tabbed-changes
LAYOUT=tabbed-changes
HERE=$(cd "$(dirname "$0")" && pwd)
APP_HOME="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
WANT_LAYOUT=0
for arg in "$@"; do
  case "$arg" in
    --layout) WANT_LAYOUT=1 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done
command -v herdr-app >/dev/null 2>&1 || { echo "herdr-app is not on PATH (open Herdr once, or install its CLI)." >&2; exit 1; }
[ -d "$HERE/mods/$MOD" ] || { echo "run this from a checkout that contains mods/$MOD" >&2; exit 1; }
STAMP=$(date +%Y%m%d-%H%M%S)

# 1. The mod. Herdr writes gpui-kit.d.ts and jsconfig.json inside it, so those are left alone.
mkdir -p "$APP_HOME/mods" "$APP_HOME/backups"
DEST="$APP_HOME/mods/$MOD"
if [ -d "$DEST" ]; then
  tar -czf "$APP_HOME/backups/$MOD-$STAMP.tgz" -C "$APP_HOME/mods" "$MOD"
  echo "backed up the existing mod to $APP_HOME/backups/$MOD-$STAMP.tgz"
fi
mkdir -p "$DEST"
rsync -a --delete --exclude gpui-kit.d.ts --exclude jsconfig.json --exclude node_modules "$HERE/mods/$MOD/" "$DEST/"
echo "copied the mod to $DEST"
herdr-app check "$DEST"

if [ "$WANT_LAYOUT" = 0 ]; then
  cat <<EOF

Installed. No layout was changed. Open the panel with:
  herdr-app do pane.split --direction right --mod $MOD
Or run  ./install.sh --layout  to make it the tab bar's Changes panel.
EOF
  exit 0
fi

# 2. A layout: Herdr's own "main" (cloned on this Herdr version, so it is never out of date) with the Changes
#    block pointed at this mod. An existing layout of the same name is patched in place, after a backup.
TARGET="$APP_HOME/layouts/$LAYOUT.json"
if [ ! -f "$TARGET" ]; then
  herdr-app do layout.clone "{\"name\":\"main\",\"as\":\"$LAYOUT\"}" >/dev/null
  for _ in $(seq 40); do [ -f "$TARGET" ] && break; sleep 0.25; done
  [ -f "$TARGET" ] || { echo "Herdr did not create $TARGET" >&2; exit 1; }
else
  cp "$TARGET" "$TARGET.bak-$STAMP"
  echo "layout $LAYOUT already exists; backed it up to $TARGET.bak-$STAMP"
fi
python3 - "$TARGET" "$MOD" <<'PY'
import json, sys
path, mod = sys.argv[1], sys.argv[2]
layout = json.load(open(path))
swapped = already = 0
def walk(node):
    global swapped, already
    if isinstance(node, dict):
        content = node.get("content")
        if isinstance(content, dict) and "mod" in content:
            if content["mod"] == "changes":
                content["mod"] = mod; swapped += 1
            elif content["mod"] == mod and node.get("id") == "changes":
                already += 1
        for value in node.values():
            walk(value)
    elif isinstance(node, list):
        for value in node:
            walk(value)
walk(layout)
if swapped:
    json.dump(layout, open(path, "w"), indent=2)
    print(f"pointed {swapped} Changes block at {mod}")
elif already:
    print("the Changes block already uses " + mod)
else:
    sys.exit("no Changes block found in the layout; edit it by hand (see the README)")
PY
herdr-app do layout.switch "{\"name\":\"$LAYOUT\"}" >/dev/null
cat <<EOF

Installed and switched to the "$LAYOUT" layout. Click Changes in the tab bar.
Your other layouts are untouched; switch back any time with ⌘⇧L or: herdr-app do layout.switch '{"name":"main"}'
EOF
