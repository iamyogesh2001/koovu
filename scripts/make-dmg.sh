#!/bin/bash
# Build the drag-to-Applications disk image with the surreal installer window.
# Uses dist/Koovu.app. Does not sign or notarize; build.sh does that after.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/Koovu.app"
BG="assets/dmg-background.png"
STAGE="build/dmg-staging"
RW="build/Koovu-rw.dmg"
OUT="${1:-Koovu.dmg}"

# Finder window, in points. The background is exactly this size at 144 dpi.
WIN_X=180
WIN_Y=60
WIN_W=960
WIN_H=628
ICON=112
# Icon centers. The arrow in the background is drawn between these two.
APP_X=186
APP_Y=448
DROP_X=774
DROP_Y=448

if [ ! -d "$APP" ]; then
  echo "ERROR: $APP is missing. Build the app first." >&2
  exit 1
fi
if [ ! -f "$BG" ]; then
  echo "ERROR: $BG is missing. Run scripts/make_dmg_background.py first." >&2
  exit 1
fi

echo "→ staging the installer"
rm -rf "$STAGE"
mkdir -p "$STAGE/.background"
cp "$BG" "$STAGE/.background/background.png"
cp -R "$APP" "$STAGE/Koovu.app"
# A real shortcut to the Applications folder. An app icon gets a gray frame
# and Finder will not take a drop onto it.
ln -s /Applications "$STAGE/Applications"

hdiutil detach /Volumes/Koovu >/dev/null 2>&1 || true
rm -f "$RW"
echo "→ creating the writable disk image"
hdiutil create -volname Koovu -srcfolder "$STAGE" -ov -format UDRW "$RW" >/dev/null

echo "→ mounting"
ATTACH=$(hdiutil attach -readwrite -noverify -noautoopen "$RW")
DEVICE=$(echo "$ATTACH" | awk '/Apple_HFS|GUID_partition_scheme|disk image/{print $1; exit}')
# The mount point is the last field of the HFS line.
MOUNT=$(echo "$ATTACH" | awk '/\/Volumes\//{print $NF; exit}')
if [ -z "${MOUNT:-}" ] || [ ! -d "$MOUNT" ]; then
  echo "ERROR: could not mount $RW" >&2
  echo "$ATTACH" >&2
  exit 1
fi
echo "   mounted at $MOUNT ($DEVICE)"

# Keep the background folder out of the window.
chflags hidden "$MOUNT/.background" || true

echo "→ arranging the window"
osascript <<EOF
tell application "Finder"
  tell disk "Koovu"
    open
    delay 0.6
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    set the bounds of container window to {${WIN_X}, ${WIN_Y}, $((WIN_X + WIN_W)), $((WIN_Y + WIN_H))}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to ${ICON}
    set text size of viewOptions to 12
    set background picture of viewOptions to file ".background:background.png"
    set position of item "Koovu.app" of container window to {${APP_X}, ${APP_Y}}
    set position of item "Applications" of container window to {${DROP_X}, ${DROP_Y}}
    close
    open
    delay 0.8
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    set the bounds of container window to {${WIN_X}, ${WIN_Y}, $((WIN_X + WIN_W)), $((WIN_Y + WIN_H))}
    set viewOptions to the icon view options of container window
    set icon size of viewOptions to ${ICON}
    set background picture of viewOptions to file ".background:background.png"
    set position of item "Koovu.app" of container window to {${APP_X}, ${APP_Y}}
    set position of item "Applications" of container window to {${DROP_X}, ${DROP_Y}}
    update without registering applications
    delay 1
  end tell
end tell
EOF

sync
echo "→ compressing"
hdiutil detach "$MOUNT" >/dev/null
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$OUT" >/dev/null
rm -f "$RW" 
rm -rf "$STAGE"
echo "→ $OUT"
