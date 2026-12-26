#!/usr/bin/env bash
# Installs IRONLOG for the current user. No root access needed.
#   ./install.sh              install, or update an existing copy
#   ./install.sh --uninstall  remove the app; your records are kept
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
app="$data/ironlog-app"            # program files only
records="$data/app.ironlog"        # your records; never touched here
launcher="$data/applications/app.ironlog.desktop"
command="$HOME/.local/bin/ironlog"

refresh() {
  command -v update-desktop-database >/dev/null && update-desktop-database -q "$data/applications" || true
  command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -qtf "$data/icons/hicolor" || true
}

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$app"
  rm -f "$launcher" "$command" "$data"/icons/hicolor/*/apps/app.ironlog.png
  refresh
  echo "IRONLOG was removed. Your records are still in $records"
  exit 0
fi

# Works from the release archive and from the source tree.
if [[ -x "$here/bundle/ironlog" ]]; then
  bundle="$here/bundle"; icons="$here/icons"
else
  root="$(cd "$here/../.." && pwd)"
  bundle="$root/build/linux/x64/release/bundle"; icons="$root/packaging/icons"
fi
if [[ ! -x "$bundle/ironlog" ]]; then
  echo "No release build found. Run: flutter build linux --release" >&2
  exit 1
fi

# Copy beside the old version first, so a failed copy leaves it working.
mkdir -p "$data/applications" "$HOME/.local/bin"
rm -rf "$app.new"
cp -r "$bundle" "$app.new"
rm -rf "$app"
mv "$app.new" "$app"

for png in "$icons"/*.png; do
  size="$(basename "$png" .png)"
  install -Dm644 "$png" "$data/icons/hicolor/${size}x${size}/apps/app.ironlog.png"
done
sed "s|^Exec=.*|Exec=\"$app/ironlog\"|" "$here/app.ironlog.desktop" > "$launcher"
ln -sfn "$app/ironlog" "$command"
refresh
echo "IRONLOG is installed. Open it from your applications menu."
