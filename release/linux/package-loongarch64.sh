#!/usr/bin/env bash
# Build a Debian package for the local LoongArch machine, using its native glibc.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"

if [[ $(uname -s) != Linux || $(uname -m) != loongarch64 ]]; then
  echo "Run this script on a loongarch64 Debian machine." >&2
  exit 1
fi
for tool in cargo dpkg dpkg-query dpkg-deb desktop-file-validate; do
  command -v "$tool" >/dev/null || { echo "Required tool not found: $tool" >&2; exit 1; }
done
deb_arch="$(dpkg --print-architecture)"
if [[ $deb_arch != loong64 ]]; then
  echo "Expected Debian architecture loong64, got $deb_arch." >&2
  exit 1
fi
version="$(tr -d '\r\n' < VERSION)"
deb_version="$(printf '%s' "$version" | tr '-' '~')"
# A local build may need newer glibc symbols than the official release baseline.
glibc_floor="$(dpkg-query -W -f='${Version}' libc6)"
export CARGO_TARGET_DIR="$root/target"
target=loongarch64-unknown-linux-gnu
release="$CARGO_TARGET_DIR/$target/release"
bundle="$release/bundle"

cargo build --release --locked --target "$target" -p winc -p winc-pty
cargo xtask icons "$bundle/icons"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
deb="$workdir/deb"
mkdir -p "$deb/DEBIAN" "$deb/usr/share/doc/winc" "$bundle/deb"
install -Dm755 "$release/winc" "$deb/usr/bin/winc"
install -Dm755 "$release/winc-pty" "$deb/usr/bin/winc-pty"
install -Dm644 "$bundle/icons/winc.png" \
  "$deb/usr/share/icons/hicolor/256x256/apps/winc.png"
install -Dm644 release/linux/winc.desktop release/linux/winc-url-handler.desktop \
  -t "$deb/usr/share/applications"
desktop-file-validate "$deb/usr/share/applications/winc.desktop"
desktop-file-validate "$deb/usr/share/applications/winc-url-handler.desktop"
install -Dm644 release/linux/winc.xml "$deb/usr/share/mime/packages/winc.xml"
install -Dm644 crates/winc-app/assets/file-icons/project.svg \
  "$deb/usr/share/icons/hicolor/scalable/mimetypes/application-x-winc-project.svg"
install -Dm644 release/linux/file-manager/winc-open-file.desktop release/linux/file-manager/winc-open-folder.desktop \
  -t "$deb/usr/share/kio/servicemenus"
install -Dm644 release/linux/file-manager/*.nemo_action -t "$deb/usr/share/nemo/actions"
install -m644 LICENSE NOTICE "$deb/usr/share/doc/winc/"
cat > "$deb/DEBIAN/control" <<EOF
Package: winc
Version: $deb_version
Section: editors
Priority: optional
Architecture: $deb_arch
Maintainer: DEEIX-AI <41963680+Noxiven@users.noreply.github.com>
Homepage: https://winc.si
Depends: libc6 (>= $glibc_floor), libgcc-s1, fontconfig, libxkbcommon0, libxkbcommon-x11-0, libx11-6, libx11-xcb1, libxcb1, libxcursor1, libxi6, libxrandr2, libwayland-client0
Recommends: fonts-dejavu-core, poppler-utils, wl-clipboard
Description: A lighter, faster desktop code editor
 A native Rust editor with its own rendering engine, Git integration and terminal.
EOF
output="$bundle/deb/Winc-$version-linux-loongarch64.deb"
dpkg-deb --root-owner-group --build "$deb" "$output"
dpkg-deb --info "$output"
printf '\nDebian package: %s\n' "$output"
