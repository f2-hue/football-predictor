#!/usr/bin/env bash
# Install (or update) Football Predictor for the current user – no root needed.
#   linux/packaging/install.sh            install the existing release build
#   linux/packaging/install.sh --build    rebuild first, then install
#   linux/packaging/install.sh --uninstall
set -euo pipefail

APP_ID="com.ibnsheikh.football_predictor_app"   # must match APPLICATION_ID in linux/CMakeLists.txt
NAME="Football Predictor"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$(cd "$HERE/../.." && pwd)"
BUNDLE="$PROJECT/build/linux/x64/release/bundle"
DEST="$HOME/.local/opt/football-predictor"
BIN="$HOME/.local/bin/football-predictor"
ICON_DIR="$HOME/.local/share/icons/hicolor/scalable/apps"
APPS="$HOME/.local/share/applications"
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"

uninstall() {
  rm -rf "$DEST"
  rm -f "$BIN" "$ICON_DIR/$APP_ID.svg" "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop" "$APPS/football-predictor.desktop"
  update-desktop-database "$APPS" 2>/dev/null || true
  echo "Football Predictor removed (your saved predictions in ~/.local/share/$APP_ID were kept)."
}

if [[ "${1:-}" == "--uninstall" ]]; then uninstall; exit 0; fi

if [[ "${1:-}" == "--build" ]]; then
  export PATH="$HOME/development/flutter/bin:$PATH"
  (cd "$PROJECT" && flutter --no-version-check build linux --release)
fi

[[ -x "$BUNDLE/football_predictor_app" ]] || { echo "No release build found – run with --build"; exit 1; }

# 1) program files (copied, so cleaning/rebuilding the project never breaks the installed app)
rm -rf "$DEST.new"
mkdir -p "$(dirname "$DEST")"
cp -r "$BUNDLE" "$DEST.new"
rm -rf "$DEST"
mv "$DEST.new" "$DEST"

# 2) terminal command
mkdir -p "$(dirname "$BIN")"
cat > "$BIN" <<EOF
#!/usr/bin/env bash
exec "$DEST/football_predictor_app" "\$@"
EOF
chmod +x "$BIN"

# 3) icon
mkdir -p "$ICON_DIR"
cp "$HERE/football-predictor.svg" "$ICON_DIR/$APP_ID.svg"
gtk-update-icon-cache -q -t "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

# 4) applications-menu entry (file name = app id, so the dock groups the window correctly)
mkdir -p "$APPS"
rm -f "$APPS/football-predictor.desktop"   # older entry from the first install
cat > "$APPS/$APP_ID.desktop" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=$NAME
GenericName=Football match predictions
Comment=Daily predictions for the top European leagues and UEFA competitions
Exec=$DEST/football_predictor_app
Icon=$APP_ID
Terminal=false
Categories=Sports;Utility;
Keywords=football;soccer;predictions;betting;UEFA;Premier League;
StartupNotify=true
StartupWMClass=$APP_ID
EOF
update-desktop-database "$APPS" 2>/dev/null || true

# 5) desktop shortcut (GNOME "Desktop Icons" needs it executable + trusted)
if [[ -d "$DESKTOP_DIR" ]]; then
  cp "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop"
  chmod +x "$DESKTOP_DIR/$APP_ID.desktop"
  gio set "$DESKTOP_DIR/$APP_ID.desktop" metadata::trusted true 2>/dev/null || true
fi

echo "Installed $NAME:"
echo "  program   $DEST"
echo "  command   football-predictor"
echo "  menu      $APPS/$APP_ID.desktop"
echo "  desktop   $DESKTOP_DIR/$APP_ID.desktop"
