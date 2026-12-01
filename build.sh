#!/bin/bash
# Build, sign, and notarize Koovu.app + Koovu.dmg for distribution.
# Run on your Mac (Apple Silicon recommended for on-device engine).
set -euo pipefail
cd "$(dirname "$0")"

# --- one-time setup (only needed once per Mac) ---------------------------
# 1. Install your Developer ID Application certificate into Keychain Access
#    (from developer.apple.com/account/resources/certificates).
# 2. Store notarization credentials once:
#      xcrun notarytool store-credentials koovu-notary \
#        --apple-id "you@example.com" --team-id TEAMID --password APP_SPECIFIC_PW
#    (App-specific password from appleid.apple.com; team ID from
#    developer.apple.com/account under Membership.)
# ---------------------------------------------------------------------------

NOTARY_PROFILE="${KOOVU_NOTARY_PROFILE:-koovu-notary}"
SIGN_IDENTITY="${KOOVU_SIGN_IDENTITY:-}"

if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning \
    | grep "Developer ID Application" | head -1 \
    | sed -E 's/.*"(.*)"/\1/' || true)
fi
if [ -z "$SIGN_IDENTITY" ]; then
  echo "ERROR: no 'Developer ID Application' signing identity found in Keychain." >&2
  echo "       Install your certificate, or set KOOVU_SIGN_IDENTITY explicitly." >&2
  exit 1
fi
echo "→ signing identity: $SIGN_IDENTITY"

echo "→ setting up build environment"
python3 -m venv venv 2>/dev/null || true
source venv/bin/activate
pip install -q -r requirements.txt pyinstaller

echo "→ building Koovu.app (this takes a few minutes…)"
# --noupx: UPX-compressed binaries are the usual cause of
# "Koovu is damaged and can't be opened" on someone else's Mac.
pyinstaller --noconfirm --windowed --name Koovu --noupx \
  --icon assets/appicon.icns \
  --osx-bundle-identifier app.koovu.mac \
  --add-data "assets:assets" \
  --add-data "ui:ui" \
  --hidden-import account \
  --hidden-import HIServices \
  --hidden-import Quartz \
  --hidden-import WebKit \
  --hidden-import AVFoundation \
  --collect-submodules AVFoundation \
  --collect-submodules cryptography \
  --exclude-module mlx \
  --exclude-module mlx_whisper \
  --exclude-module torch \
  --exclude-module numba \
  koovu.py

# PyInstaller 6.x has no --osx-info-plist; merge our keys after the build.
PLIST="dist/Koovu.app/Contents/Info.plist"
plist_set() {
  local key="$1" type="$2" value="$3"
  if plutil -extract "$key" raw "$PLIST" &>/dev/null; then
    plutil -replace "$key" -"$type" "$value" "$PLIST"
  else
    plutil -insert "$key" -"$type" "$value" "$PLIST"
  fi
}
plist_set LSUIElement bool true
plist_set CFBundleDisplayName string Koovu
VERSION="$(sed -n 's/^APP_VERSION = "\(.*\)"$/\1/p' koovu.py)"
[[ -n "$VERSION" ]] || { echo "APP_VERSION not found in koovu.py"; exit 1; }
plist_set CFBundleShortVersionString string "$VERSION"
plist_set CFBundleVersion string "$VERSION"
plist_set NSMicrophoneUsageDescription string \
  "Koovu needs your microphone to hear your voice for dictation."
plist_set NSSpeechRecognitionUsageDescription string \
  "Koovu uses on-device speech recognition so your voice can stay on this Mac."
plist_set NSAppleEventsUsageDescription string \
  "Koovu may use automation as a fallback to insert transcribed text."
if ! plutil -extract NSMicrophoneUsageDescription raw "$PLIST" &>/dev/null; then
  echo "ERROR: NSMicrophoneUsageDescription missing from Info.plist" >&2
  exit 1
fi
echo "→ Info.plist OK (mic usage description present)"

echo "→ code signing inside-out (no --deep; --deep is what made the app look damaged)"
export SIGN_IDENTITY
python3 - <<'PY'
import os, subprocess, sys

root = "dist/Koovu.app"
identity = os.environ["SIGN_IDENTITY"]
macho_magic = (
    b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe",
    b"\xfe\xed\xfa\xcf", b"\xfe\xed\xfa\xce",
)

bins = []
for dirpath, _dirs, filenames in os.walk(root):
    for name in filenames:
        path = os.path.join(dirpath, name)
        try:
            with open(path, "rb") as f:
                magic = f.read(4)
        except OSError:
            continue
        if magic in macho_magic:
            bins.append(path)

# Deepest paths first so a framework's inner binaries are sealed
# before the framework bundle itself.
bins.sort(key=lambda p: p.count(os.sep), reverse=True)
main_exe = os.path.abspath(os.path.join(root, "Contents", "MacOS", "Koovu"))
for path in bins:
    if os.path.abspath(path) == main_exe:
        continue
    r = subprocess.run(
        ["codesign", "--force", "--timestamp", "--options", "runtime",
         "--sign", identity, path],
        capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write(r.stderr or r.stdout)
        sys.exit(r.returncode)

bundles = []
for dirpath, dirnames, _files in os.walk(root):
    for name in list(dirnames):
        if name.endswith((".framework", ".xpc", ".bundle", ".app")):
            bundles.append(os.path.join(dirpath, name))
bundles = [b for b in bundles if os.path.abspath(b) != os.path.abspath(root)]
bundles.sort(key=lambda p: p.count(os.sep), reverse=True)
for path in bundles:
    r = subprocess.run(
        ["codesign", "--force", "--timestamp", "--options", "runtime",
         "--sign", identity, path],
        capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write(f"{path}\n{r.stderr or r.stdout}")
        sys.exit(r.returncode)
print(f"signed {len(bins)} binaries and {len(bundles)} nested bundles")
PY
codesign --force --timestamp --options runtime \
  --entitlements entitlements.plist \
  --sign "$SIGN_IDENTITY" dist/Koovu.app

echo "→ verifying signature"
codesign --verify --deep --strict --verbose=2 dist/Koovu.app
spctl -a -t exec -vv dist/Koovu.app || true   # may still show "not notarized" until stapled below

echo "→ notarizing (this can take a few minutes)…"
rm -f dist/Koovu.zip
ditto -c -k --keepParent dist/Koovu.app dist/Koovu.zip
xcrun notarytool submit dist/Koovu.zip --keychain-profile "$NOTARY_PROFILE" --wait

echo "→ stapling notarization ticket to Koovu.app"
xcrun stapler staple dist/Koovu.app

echo "→ creating Koovu.dmg (drag-to-Applications installer)"
bash scripts/make-dmg.sh Koovu.dmg

echo "→ notarizing + stapling Koovu.dmg"
xcrun notarytool submit Koovu.dmg --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple Koovu.dmg

echo ""
echo "✅ Done! Signed + notarized."
echo "   App:  dist/Koovu.app"
echo "   DMG:  Koovu.dmg   ← upload this to your website"
echo ""
echo "Share with anyone — no 'unidentified developer' or malware warnings:"
echo "  1. Download Koovu.dmg → open → drag Koovu to Applications"
echo "  2. Open Koovu normally from Applications (double-click, no right-click needed)"
echo "  3. Grant Microphone + Accessibility when asked"
echo "     (Settings → Privacy & Security → add Koovu to each)"
echo ""
echo "SVG logo for your website: assets/icon.svg"
