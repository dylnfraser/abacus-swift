#!/usr/bin/env bash
set -euo pipefail

# Usage: ./scripts/package-release.sh VERSION
#
# Zips Frameworks/Abacus.xcframework into build/release/, computes its SwiftPM checksum, and points
# the remote binary target in Package.swift at the VERSION release asset. Run after
# ./scripts/build-xcframework.sh. Used by .github/workflows/release.yml.

VERSION="${1:?usage: $0 VERSION}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${REPO_ROOT}/build/release"
rm -rf "${OUT}"
mkdir -p "${OUT}"

(cd "${REPO_ROOT}/Frameworks" && ditto -c -k --sequesterRsrc --keepParent Abacus.xcframework "${OUT}/Abacus.xcframework.zip")
checksum="$(swift package --package-path "${REPO_ROOT}" compute-checksum "${OUT}/Abacus.xcframework.zip")"
echo "Abacus: ${checksum}"
sed -i '' -E "s/^(let abacusChecksum = )\"[^\"]*\"/\\1\"${checksum}\"/" "${REPO_ROOT}/Package.swift"
sed -i '' -E "s/^(let releaseVersion = )\"[^\"]*\"/\\1\"${VERSION}\"/" "${REPO_ROOT}/Package.swift"
grep -E '^let (releaseVersion|abacusChecksum)' "${REPO_ROOT}/Package.swift"
