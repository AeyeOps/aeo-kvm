#!/bin/bash
# Turns the build outputs in dist/ into release assets in release/ (the v0.4.0 layout):
#   aeo-kvm-v<version>-<target>.tar.gz   linux-* and macos-*, one top-level <target>/ folder
#                                        with README, CHANGELOG, licenses, VERSION, COMMIT
#                                        (macOS also docs/macos-trigger-setup.md)
#   aeo-kvm-v<version>-windows-x64.exe   the self-installing Windows executable
#   LICENSE-aeo-kvm.txt, LICENSE-hidapi-bsd.txt
#   SHA256SUMS                           checksums of the archives and the .exe
# Usage: ./build/setup.sh --no-deploy && scripts/package-release.sh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"
VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' pyproject.toml)
COMMIT=$(git rev-parse HEAD)
OUT="$PROJECT_DIR/release"
HIDAPI_LICENSE="$PROJECT_DIR/third_party/hidapi/LICENSE-bsd.txt"
[ -n "$VERSION" ] || { echo "[ERROR] no version in pyproject.toml"; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
rm -rf "$OUT"
mkdir -p "$OUT"

sha256() {
    if command -v sha256sum &>/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

# Archive one staged folder without macOS metadata (AppleDouble files, xattrs).
make_tar() { # <archive> <folder>, run inside $STAGE
    if tar --version 2>/dev/null | grep -q bsdtar; then
        COPYFILE_DISABLE=1 tar --no-mac-metadata --no-xattrs -czf "$1" "$2"
    else
        tar -czf "$1" "$2"
    fi
}

packaged=0
for dir in dist/linux-* dist/macos-*; do
    [ -d "$dir" ] || continue
    target=$(basename "$dir")
    cp -Rp "$dir" "$STAGE/$target"
    cp README.md CHANGELOG.md "$STAGE/$target/"
    cp LICENSE "$STAGE/$target/LICENSE-aeo-kvm.txt"
    cp "$HIDAPI_LICENSE" "$STAGE/$target/LICENSE-hidapi-bsd.txt"
    printf '%s\n' "$VERSION" > "$STAGE/$target/VERSION"
    printf '%s\n' "$COMMIT" > "$STAGE/$target/COMMIT"
    case "$target" in
        macos-*) mkdir -p "$STAGE/$target/docs"; cp docs/macos-trigger-setup.md "$STAGE/$target/docs/" ;;
    esac
    (cd "$STAGE" && make_tar "$OUT/aeo-kvm-v$VERSION-$target.tar.gz" "$target")
    echo "[package] release/aeo-kvm-v$VERSION-$target.tar.gz"
    packaged=1
done

if [ -f dist/windows-x64/aeo-kvm-installer.exe ]; then
    cp dist/windows-x64/aeo-kvm-installer.exe "$OUT/aeo-kvm-v$VERSION-windows-x64.exe"
    echo "[package] release/aeo-kvm-v$VERSION-windows-x64.exe"
    packaged=1
fi

[ "$packaged" = "1" ] || { echo "[ERROR] nothing in dist/ to package (run ./build/setup.sh --no-deploy first)"; exit 1; }

cp LICENSE "$OUT/LICENSE-aeo-kvm.txt"
cp "$HIDAPI_LICENSE" "$OUT/LICENSE-hidapi-bsd.txt"
(cd "$OUT" && shopt -s nullglob && sha256 aeo-kvm-v*.tar.gz aeo-kvm-v*.exe > SHA256SUMS)
echo "[package] release/SHA256SUMS"
