#!/bin/bash
# Gradi Diktator.app bez Xcode-a (Command Line Tools + statički whisper.cpp).
# DIKTATOR_ARCH može biti arm64, x86_64 ili universal (podrazumevano: arhitektura Mac-a).
set -euo pipefail
cd "$(dirname "$0")"

CERT="${DIKTATOR_CERT:-Pichi Local Dev}"
APP="build/Diktator.app"
BIN="$APP/Contents/MacOS/Diktator"
ARCH="${DIKTATOR_ARCH:-$(uname -m)}"

if [ ! -f vendor/whisper/lib/libwhisper.a ]; then
  echo "Nedostaje whisper.cpp — pripremam ga (jednokratno, traje par minuta)…"
  DIKTATOR_ARCH="$ARCH" bash pripremi-whisper.sh
fi

# Proveri da biblioteke whisper.cpp podržavaju traženu arhitekturu.
case "$ARCH" in
  universal) POTREBNE=(arm64 x86_64) ;;
  arm64)     POTREBNE=(arm64) ;;
  x86_64)    POTREBNE=(x86_64) ;;
  *)
    echo "Nepoznata arhitektura: $ARCH (koristi arm64, x86_64 ili universal)" >&2
    exit 1
    ;;
esac

IMAM="$(lipo -archs vendor/whisper/lib/libwhisper.a 2>/dev/null || true)"
for A in "${POTREBNE[@]}"; do
  if ! echo " $IMAM " | grep -q " $A "; then
    echo "whisper.cpp biblioteke nemaju $A (imaju: ${IMAM:-nijednu})." >&2
    echo "Pripremi ih sa: DIKTATOR_ARCH=$ARCH bash pripremi-whisper.sh" >&2
    exit 1
  fi
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

FILES=($(find src -name '*.swift' | sort))

kompajliraj() {
  local A="$1"
  local IZLAZ="$2"
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$A-apple-macos13.0" \
    -I vendor/whisper/include \
    -import-objc-header src/Diktator-Bridging-Header.h \
    -o "$IZLAZ" \
    "${FILES[@]}" \
    -Xlinker -force_load -Xlinker vendor/whisper/lib/libggml-metal.a \
    -Xlinker -force_load -Xlinker vendor/whisper/lib/libggml-cpu.a \
    -Xlinker -force_load -Xlinker vendor/whisper/lib/libggml-blas.a \
    vendor/whisper/lib/libwhisper.a \
    vendor/whisper/lib/libggml.a \
    vendor/whisper/lib/libggml-base.a \
    -lc++ \
    -framework AppKit \
    -framework SwiftUI \
    -framework AVFoundation \
    -framework ApplicationServices \
    -framework Security \
    -framework ServiceManagement \
    -framework UserNotifications \
    -framework Metal \
    -framework MetalKit \
    -framework Accelerate \
    -framework Foundation
}

if [ "$ARCH" = "universal" ]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  echo "Kompajliram ${#FILES[@]} Swift fajlova za arm64…"
  kompajliraj arm64 "$TMP/Diktator-arm64"
  echo "Kompajliram ${#FILES[@]} Swift fajlova za x86_64…"
  kompajliraj x86_64 "$TMP/Diktator-x86_64"
  echo "Spajam u univerzalni izvršni fajl…"
  lipo -create "$TMP/Diktator-arm64" "$TMP/Diktator-x86_64" -output "$BIN"
  rm -rf "$TMP"
  trap - EXIT
else
  echo "Kompajliram ${#FILES[@]} Swift fajlova…"
  kompajliraj "$ARCH" "$BIN"
fi

cp Info.plist "$APP/Contents/Info.plist"
[ -f Resursi/AppIcon.icns ] && cp Resursi/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

if codesign --force --sign "$CERT" "$APP" 2>/dev/null; then
  echo "potpis: $CERT"
else
  codesign --force --sign - "$APP"
  echo "potpis: ad-hoc (dozvole će se tražiti ponovo posle svakog builda)"
fi

echo
echo "napravljeno: $(pwd)/$APP ($(lipo -archs "$BIN"))"
echo "pokreni:     open \"$(pwd)/$APP\""
