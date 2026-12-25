#!/bin/bash
# Jednokratna priprema whisper.cpp: klonira, gradi statičke biblioteke sa Metalom
# i kopira ih u vendor/whisper (koji se ne commituje).
# DIKTATOR_ARCH može biti arm64, x86_64 ili universal (obe arhitekture spojene).
set -euo pipefail
cd "$(dirname "$0")"

VER="${WHISPER_VER:-v1.9.5}"
SRC="${WHISPER_SRC:-/tmp/whisper-cpp-$VER}"
ARCH="${DIKTATOR_ARCH:-$(uname -m)}"

if ! command -v cmake >/dev/null 2>&1; then
  echo "Nedostaje cmake. Instaliraj ga sa: brew install cmake" >&2
  exit 1
fi

if [ ! -d "$SRC/.git" ]; then
  git clone --depth 1 --branch "$VER" https://github.com/ggml-org/whisper.cpp "$SRC"
fi

# Gradi whisper.cpp za jednu arhitekturu i vraća putanju do build foldera.
gradi_za() {
  local A="$1"
  local B="$SRC/build-$A"
  local DODATNO=()

  # Na x86_64 ne koristimo -march=native: tada bi paket radio samo na istom
  # procesoru na kome je građen (ili bi cross-build pao tražeći CPU domaćina).
  # AVX2/FMA/F16C/BMI2 imaju svi Intel Macovi koji podržavaju macOS 13.
  if [ "$A" = "x86_64" ]; then
    DODATNO=(
      -DGGML_NATIVE=OFF
      -DGGML_SSE42=ON
      -DGGML_F16C=ON
      -DGGML_FMA=ON
      -DGGML_BMI2=ON
      -DGGML_AVX=ON
      -DGGML_AVX2=ON
    )
  fi

  cmake -S "$SRC" -B "$B" \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED_LIBS=OFF \
    -DWHISPER_BUILD_EXAMPLES=OFF \
    -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_SERVER=OFF \
    -DGGML_METAL=ON \
    -DGGML_METAL_EMBED_LIBRARY=ON \
    -DGGML_BLAS=ON \
    -DGGML_BLAS_VENDOR=Apple \
    -DCMAKE_OSX_ARCHITECTURES="$A" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    ${DODATNO[@]+"${DODATNO[@]}"}

  cmake --build "$B" -j"$(sysctl -n hw.ncpu)"
}

mkdir -p vendor/whisper/lib vendor/whisper/include
cp "$SRC"/include/*.h vendor/whisper/include/
cp "$SRC"/ggml/include/*.h vendor/whisper/include/

kopiraj() {
  local B="$1"
  cp "$B/src/libwhisper.a" vendor/whisper/lib/
  cp "$B"/ggml/src/*.a vendor/whisper/lib/ 2>/dev/null || true
  cp "$B/ggml/src/ggml-metal/libggml-metal.a" vendor/whisper/lib/
  cp "$B/ggml/src/ggml-blas/libggml-blas.a" vendor/whisper/lib/
}

if [ "$ARCH" = "universal" ]; then
  for A in arm64 x86_64; do
    echo
    echo "== whisper.cpp za $A =="
    gradi_za "$A"
  done

  echo
  echo "== spajam biblioteke u univerzalne =="
  spoji() {
    local IME="$1"
    local ARM="$2"
    local X86="$3"
    lipo -create "$ARM" "$X86" -output "vendor/whisper/lib/$IME"
    echo "  $IME: $(lipo -archs "vendor/whisper/lib/$IME")"
  }

  spoji libwhisper.a \
    "$SRC/build-arm64/src/libwhisper.a" \
    "$SRC/build-x86_64/src/libwhisper.a"
  for LIB in libggml.a libggml-base.a libggml-cpu.a; do
    spoji "$LIB" \
      "$SRC/build-arm64/ggml/src/$LIB" \
      "$SRC/build-x86_64/ggml/src/$LIB"
  done
  spoji libggml-metal.a \
    "$SRC/build-arm64/ggml/src/ggml-metal/libggml-metal.a" \
    "$SRC/build-x86_64/ggml/src/ggml-metal/libggml-metal.a"
  spoji libggml-blas.a \
    "$SRC/build-arm64/ggml/src/ggml-blas/libggml-blas.a" \
    "$SRC/build-x86_64/ggml/src/ggml-blas/libggml-blas.a"
else
  gradi_za "$ARCH"
  kopiraj "$SRC/build-$ARCH"
fi

echo
echo "whisper.cpp je spreman u app/vendor/whisper."
