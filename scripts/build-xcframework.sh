#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./scripts/build-xcframework.sh [--variant full|lite|all] [--small]
#
# Options:
#   --variant full|lite|all   Which XCFramework variant(s) to build (default: all)
#   --full                    Shorthand for --variant full
#   --lite                    Shorthand for --variant lite
#   --small                   Use `release-small` (opt-level = "z", panic = "abort") for the `full`
#                             variant too. The `lite` variant always uses `release-small` with
#                             nightly `-Z build-std=std,panic_abort` and `-C panic=immediate-abort`.
#
# Environment:
#   ABACUS_NIGHTLY            Nightly toolchain for the `lite` variant (default: pinned below).
#                             Changing it changes the Lite binary; bump it deliberately.

VARIANT="all"
SMALL_FULL=false
# Pinned so Lite builds are reproducible (build-std and panic=immediate-abort are unstable).
NIGHTLY="${ABACUS_NIGHTLY:-nightly-2026-11-28}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --variant)
            VARIANT="${2:-}"
            shift 2
            ;;
        --full)
            VARIANT="full"
            shift
            ;;
        --lite)
            VARIANT="lite"
            shift
            ;;
        --small)
            SMALL_FULL=true
            shift
            ;;
        -h|--help)
            sed -n '3,17p' "$0"
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

case "${VARIANT}" in
    full|lite|all) ;;
    *)
        echo "Invalid --variant '${VARIANT}' (expected: full, lite, or all)" >&2
        exit 1
        ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "==> Building abacus-swift XCFramework(s) for macOS and iOS (variant: ${VARIANT})"
echo "    Repository root: ${REPO_ROOT}"

REQUIRED_TARGETS=(
    "aarch64-apple-darwin"
    "x86_64-apple-darwin"
    "aarch64-apple-ios"
    "aarch64-apple-ios-sim"
    "x86_64-apple-ios"
)

if [[ "${VARIANT}" == "full" || "${VARIANT}" == "all" ]]; then
    for target in "${REQUIRED_TARGETS[@]}"; do
        if ! rustup target list --installed | grep -q "^${target}$"; then
            echo "==> Adding rustup target: ${target}"
            rustup target add "${target}"
        fi
    done
fi

if [[ "${VARIANT}" == "lite" || "${VARIANT}" == "all" ]]; then
    if ! rustup toolchain list | grep -q "^${NIGHTLY}"; then
        echo "==> Installing Rust ${NIGHTLY} with rust-src for AbacusLite..."
        rustup toolchain install "${NIGHTLY}" --profile minimal --component rust-src
    elif ! rustup component list --toolchain "${NIGHTLY}" --installed | grep -q "^rust-src"; then
        echo "==> Adding rust-src component to ${NIGHTLY}..."
        rustup component add rust-src --toolchain "${NIGHTLY}"
    fi
fi

build_variant() {
    local pkg="$1"
    local lib_name="$2"
    local profile="$3"
    local rs_dir="$4"
    local ffi_dir="$5"
    local xcfw_name="$6"
    local use_nightly_build_std="$7"

    echo ""
    if [[ "${use_nightly_build_std}" == "true" ]]; then
        echo "==> Compiling ${pkg} (${NIGHTLY} release-small + build-std + panic=immediate-abort)..."
    else
        echo "==> Compiling ${pkg} (profile: ${profile})..."
    fi
    (
        cd "${REPO_ROOT}/rust"
        for target in "${REQUIRED_TARGETS[@]}"; do
            echo "    Building ${pkg} for ${target}..."
            if [[ "${use_nightly_build_std}" == "true" ]]; then
                RUSTFLAGS="-Z unstable-options -C panic=immediate-abort" \
                    cargo "+${NIGHTLY}" build --locked \
                    --profile "${profile}" \
                    --package "${pkg}" \
                    --lib \
                    --target "${target}" \
                    -Z build-std=std,panic_abort
            else
                cargo build --locked \
                    --profile "${profile}" \
                    --package "${pkg}" \
                    --lib \
                    --target "${target}"
            fi
        done
    )

    local universal_dir="${REPO_ROOT}/rust/target/universal/${pkg}"
    mkdir -p "${universal_dir}/macos" "${universal_dir}/iossim" "${universal_dir}/ios"

    echo "==> Creating macOS universal static library (${pkg})..."
    lipo -create \
        "${REPO_ROOT}/rust/target/aarch64-apple-darwin/${profile}/lib${lib_name}.a" \
        "${REPO_ROOT}/rust/target/x86_64-apple-darwin/${profile}/lib${lib_name}.a" \
        -output "${universal_dir}/macos/lib${lib_name}.a"

    echo "==> Creating iOS Simulator universal static library (${pkg})..."
    lipo -create \
        "${REPO_ROOT}/rust/target/aarch64-apple-ios-sim/${profile}/lib${lib_name}.a" \
        "${REPO_ROOT}/rust/target/x86_64-apple-ios/${profile}/lib${lib_name}.a" \
        -output "${universal_dir}/iossim/lib${lib_name}.a"

    echo "==> Preparing iOS Device static library (${pkg})..."
    cp "${REPO_ROOT}/rust/target/aarch64-apple-ios/${profile}/lib${lib_name}.a" \
        "${universal_dir}/ios/lib${lib_name}.a"

    echo "==> Generating UniFFI Swift bindings into ${rs_dir} and C headers into ${ffi_dir}/include..."
    local bindgen_dir="${universal_dir}/bindgen"
    rm -rf "${bindgen_dir}"
    mkdir -p "${bindgen_dir}" "${REPO_ROOT}/${rs_dir}" "${REPO_ROOT}/${ffi_dir}/include"
    (
        cd "${REPO_ROOT}/rust"
        cargo run --locked --package abacus_ffi --features bindgen --bin uniffi-bindgen -- \
            generate \
            --library "${REPO_ROOT}/rust/target/aarch64-apple-darwin/${profile}/lib${lib_name}.dylib" \
            --language swift \
            --no-format \
            --out-dir "${bindgen_dir}"
    )

    cp "${bindgen_dir}/${lib_name}.swift" "${REPO_ROOT}/${rs_dir}/"
    cp "${bindgen_dir}/${lib_name}FFI.h" "${REPO_ROOT}/${ffi_dir}/include/"
    cp "${bindgen_dir}/${lib_name}FFI.modulemap" "${REPO_ROOT}/${ffi_dir}/include/module.modulemap"

    echo "==> Creating Frameworks/${xcfw_name}..."
    rm -rf "${REPO_ROOT}/Frameworks/${xcfw_name}"
    mkdir -p "${REPO_ROOT}/Frameworks"

    xcodebuild -create-xcframework \
        -library "${universal_dir}/macos/lib${lib_name}.a" \
        -library "${universal_dir}/iossim/lib${lib_name}.a" \
        -library "${universal_dir}/ios/lib${lib_name}.a" \
        -output "${REPO_ROOT}/Frameworks/${xcfw_name}"

    echo "==> Successfully created Frameworks/${xcfw_name}!"
}

if [[ "${VARIANT}" == "full" || "${VARIANT}" == "all" ]]; then
    FULL_PROFILE="release"
    if [[ "${SMALL_FULL}" == true ]]; then
        FULL_PROFILE="release-small"
    fi
    build_variant "abacus_ffi" "abacus_ffi" "${FULL_PROFILE}" "Sources/AbacusRS" "Sources/AbacusFFI" "Abacus.xcframework" "false"
fi

if [[ "${VARIANT}" == "lite" || "${VARIANT}" == "all" ]]; then
    build_variant "abacus_lite_ffi" "abacus_lite_ffi" "release-small" "Sources/AbacusLiteRS" "Sources/AbacusLiteFFI" "AbacusLite.xcframework" "true"
fi
