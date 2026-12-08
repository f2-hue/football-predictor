#!/usr/bin/env bash
# Install Football Predictor from a downloaded GitHub release (no root needed):
#   tar -xzf football-predictor-linux-x64.tar.gz && football-predictor/install-release.sh
# Afterwards the app updates itself (Settings -> Check for updates, or automatically at start-up).
#   football-predictor/install-release.sh --uninstall   removes it again
set -euo pipefail
APP_ID="com.ibnsheikh.football_predictor_app"
SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/.local/opt/football-predictor"
BIN="$HOME/.local/bin/football-predictor"
ICON="$HOME/.local/share/icons/hicolor/scalable/apps/$APP_ID.svg"
APPS="$HOME/.local/share/applications"
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$DEST"; rm -f "$BIN" "$ICON" "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop"
  update-desktop-database "$APPS" 2>/dev/null || true
  echo "Football Predictor removed."; exit 0
fi

[[ -x "$SRC/football_predictor_app" ]] || { echo "Run this script from the extracted football-predictor folder."; exit 1; }
if [[ "$SRC" != "$DEST" ]]; then
  rm -rf "$DEST.new"; mkdir -p "$(dirname "$DEST")"
  cp -r "$SRC" "$DEST.new"; rm -rf "$DEST"; mv "$DEST.new" "$DEST"
fi
mkdir -p "$(dirname "$BIN")" "$(dirname "$ICON")" "$APPS"
printf '#!/usr/bin/env bash\nexec "%s/football_predictor_app" "$@"\n' "$DEST" > "$BIN"; chmod +x "$BIN"
cp "$DEST/football-predictor.svg" "$ICON"
gtk-update-icon-cache -q -t "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
cat > "$APPS/$APP_ID.desktop" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Football Predictor
GenericName=Football match predictions
Comment=Daily predictions for the top European leagues and UEFA competitions
Exec=$DEST/football_predictor_app
Icon=$APP_ID
Terminal=false
Categories=Sports;Utility;
StartupNotify=true
StartupWMClass=$APP_ID
EOF
update-desktop-database "$APPS" 2>/dev/null || true
if [[ -d "$DESKTOP_DIR" ]]; then
  cp "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop"; chmod +x "$DESKTOP_DIR/$APP_ID.desktop"
  gio set "$DESKTOP_DIR/$APP_ID.desktop" metadata::trusted true 2>/dev/null || true
fi
echo "Football Predictor installed – find it in the applications menu or on the desktop."
