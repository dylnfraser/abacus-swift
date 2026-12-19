#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./scripts/build-xcframework.sh
#
# Builds Frameworks/Abacus.xcframework from rust/ and regenerates the UniFFI bindings in
# Sources/AbacusRS and Sources/AbacusFFI.

case "${1:-}" in
    "") ;;
    -h|--help)
        sed -n '3,7p' "$0"
        exit 0
        ;;
    *)
        echo "Unknown option: $1" >&2
        exit 1
        ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

PKG="abacus_ffi"
LIB_NAME="abacus_ffi"
PROFILE="release"
RS_DIR="Sources/AbacusRS"
FFI_DIR="Sources/AbacusFFI"
XCFW_NAME="Abacus.xcframework"

echo "==> Building abacus-swift XCFramework for macOS and iOS"
echo "    Repository root: ${REPO_ROOT}"

REQUIRED_TARGETS=(
    "aarch64-apple-darwin"
    "x86_64-apple-darwin"
    "aarch64-apple-ios"
    "aarch64-apple-ios-sim"
    "x86_64-apple-ios"
)

for target in "${REQUIRED_TARGETS[@]}"; do
    if ! rustup target list --installed | grep -q "^${target}$"; then
        echo "==> Adding rustup target: ${target}"
        rustup target add "${target}"
    fi
done

echo ""
echo "==> Compiling ${PKG} (profile: ${PROFILE})..."
(
    cd "${REPO_ROOT}/rust"
    for target in "${REQUIRED_TARGETS[@]}"; do
        echo "    Building ${PKG} for ${target}..."
        cargo build --locked \
            --profile "${PROFILE}" \
            --package "${PKG}" \
            --lib \
            --target "${target}"
    done
)

UNIVERSAL_DIR="${REPO_ROOT}/rust/target/universal/${PKG}"
mkdir -p "${UNIVERSAL_DIR}/macos" "${UNIVERSAL_DIR}/iossim" "${UNIVERSAL_DIR}/ios"

echo "==> Creating macOS universal static library..."
lipo -create \
    "${REPO_ROOT}/rust/target/aarch64-apple-darwin/${PROFILE}/lib${LIB_NAME}.a" \
    "${REPO_ROOT}/rust/target/x86_64-apple-darwin/${PROFILE}/lib${LIB_NAME}.a" \
    -output "${UNIVERSAL_DIR}/macos/lib${LIB_NAME}.a"

echo "==> Creating iOS Simulator universal static library..."
lipo -create \
    "${REPO_ROOT}/rust/target/aarch64-apple-ios-sim/${PROFILE}/lib${LIB_NAME}.a" \
    "${REPO_ROOT}/rust/target/x86_64-apple-ios/${PROFILE}/lib${LIB_NAME}.a" \
    -output "${UNIVERSAL_DIR}/iossim/lib${LIB_NAME}.a"

echo "==> Preparing iOS Device static library..."
cp "${REPO_ROOT}/rust/target/aarch64-apple-ios/${PROFILE}/lib${LIB_NAME}.a" \
    "${UNIVERSAL_DIR}/ios/lib${LIB_NAME}.a"

echo "==> Generating UniFFI Swift bindings into ${RS_DIR} and C headers into ${FFI_DIR}/include..."
BINDGEN_DIR="${UNIVERSAL_DIR}/bindgen"
rm -rf "${BINDGEN_DIR}"
mkdir -p "${BINDGEN_DIR}" "${REPO_ROOT}/${RS_DIR}" "${REPO_ROOT}/${FFI_DIR}/include"
(
    cd "${REPO_ROOT}/rust"
    cargo run --locked --package "${PKG}" --features bindgen --bin uniffi-bindgen -- \
        generate \
        --library "${REPO_ROOT}/rust/target/aarch64-apple-darwin/${PROFILE}/lib${LIB_NAME}.dylib" \
        --language swift \
        --no-format \
        --out-dir "${BINDGEN_DIR}"
)

cp "${BINDGEN_DIR}/${LIB_NAME}.swift" "${REPO_ROOT}/${RS_DIR}/"
cp "${BINDGEN_DIR}/${LIB_NAME}FFI.h" "${REPO_ROOT}/${FFI_DIR}/include/"
cp "${BINDGEN_DIR}/${LIB_NAME}FFI.modulemap" "${REPO_ROOT}/${FFI_DIR}/include/module.modulemap"

echo "==> Creating Frameworks/${XCFW_NAME}..."
rm -rf "${REPO_ROOT}/Frameworks/${XCFW_NAME}"
mkdir -p "${REPO_ROOT}/Frameworks"

xcodebuild -create-xcframework \
    -library "${UNIVERSAL_DIR}/macos/lib${LIB_NAME}.a" \
    -library "${UNIVERSAL_DIR}/iossim/lib${LIB_NAME}.a" \
    -library "${UNIVERSAL_DIR}/ios/lib${LIB_NAME}.a" \
    -output "${REPO_ROOT}/Frameworks/${XCFW_NAME}"

echo "==> Successfully created Frameworks/${XCFW_NAME}!"
