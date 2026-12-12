#!/usr/bin/env bash
set -euo pipefail

# Usage: ./scripts/package-release.sh VERSION
#
# Zips Frameworks/*.xcframework into build/release/, computes their SwiftPM checksums, and points
# the remote binary targets in Package.swift at the VERSION release assets. Run after
# ./scripts/build-xcframework.sh. Used by .github/workflows/release.yml.

VERSION="${1:?usage: $0 VERSION}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${REPO_ROOT}/build/release"
rm -rf "${OUT}"
mkdir -p "${OUT}"

for name in Abacus AbacusLite; do
    (cd "${REPO_ROOT}/Frameworks" && ditto -c -k --sequesterRsrc --keepParent "${name}.xcframework" "${OUT}/${name}.xcframework.zip")
    checksum="$(swift package --package-path "${REPO_ROOT}" compute-checksum "${OUT}/${name}.xcframework.zip")"
    echo "${name}: ${checksum}"
    key="$(echo "${name}" | tr '[:upper:]' '[:lower:]')"
    sed -i '' -E "s/^(let ${key}Checksum = )\"[^\"]*\"/\\1\"${checksum}\"/" "${REPO_ROOT}/Package.swift"
done
sed -i '' -E "s/^(let releaseVersion = )\"[^\"]*\"/\\1\"${VERSION}\"/" "${REPO_ROOT}/Package.swift"
grep -E '^let (releaseVersion|abacusChecksum|abacusliteChecksum)' "${REPO_ROOT}/Package.swift"
