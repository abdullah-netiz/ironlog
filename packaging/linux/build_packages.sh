#!/usr/bin/env bash
# Packs the Linux release build into dist/ as a .tar.gz and an AppImage.
# Run `flutter build linux --release` first.
# The AppImage step needs appimagetool: set APPIMAGETOOL to its path, and
# optionally APPIMAGE_RUNTIME to a downloaded runtime file to build offline.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
bundle="$root/build/linux/x64/release/bundle"
version="$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$root/pubspec.yaml")"
[[ -x "$bundle/ironlog" ]] || { echo "Run: flutter build linux --release" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$root/dist"

name="ironlog-$version-linux-x86_64"
mkdir "$work/$name"
cp -r "$bundle" "$work/$name/bundle"
cp -r "$root/packaging/icons" "$work/$name/icons"
cp "$here/install.sh" "$here/app.ironlog.desktop" "$work/$name/"
tar -C "$work" --owner=0 --group=0 -czf "$root/dist/$name.tar.gz" "$name"
echo "dist/$name.tar.gz"

tool="${APPIMAGETOOL:-$(command -v appimagetool || true)}"
if [[ -z "$tool" ]]; then
  echo "appimagetool was not found, so no AppImage was made." >&2
  exit 0
fi
dir="$work/IRONLOG.AppDir"
mkdir -p "$dir/usr"
cp -r "$bundle" "$dir/usr/bin"
cp "$here/app.ironlog.desktop" "$dir/"
cp "$root/packaging/icons/256.png" "$dir/app.ironlog.png"
ln -s app.ironlog.png "$dir/.DirIcon"
cat > "$dir/AppRun" <<'RUN'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/usr/bin/ironlog" "$@"
RUN
chmod +x "$dir/AppRun"
out="$root/dist/IRONLOG-$version-x86_64.AppImage"
ARCH=x86_64 "$tool" ${APPIMAGE_RUNTIME:+--runtime-file "$APPIMAGE_RUNTIME"} --no-appstream "$dir" "$out"
echo "dist/$(basename "$out")"
