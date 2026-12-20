#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_NAME="social-darkroom"
INSTALL_RAW=0
BUILD_MAC_APP=0

for arg in "$@"; do
  case "$arg" in
    --install-raw) INSTALL_RAW=1 ;;
    --build-mac-app) BUILD_MAC_APP=1 ;;
    -h|--help)
      echo "Usage: ./install.sh [--install-raw] [--build-mac-app]"
      echo "  Symlinks $SKILL_NAME into local AI agent skill directories and verifies dependencies."
      exit 0
      ;;
  esac
done

chmod +x "$REPO_DIR/scripts/"*.py 2>/dev/null || true

link_skill() {
  local target_dir="$1"
  local link_path="$target_dir/$SKILL_NAME"
  mkdir -p "$target_dir"
  if [ -L "$link_path" ]; then
    ln -sfn "$REPO_DIR" "$link_path"
    echo "  [updated] $link_path -> $REPO_DIR"
  elif [ -e "$link_path" ]; then
    echo "  [skip] $link_path exists and is not a symlink (move or remove it first)"
  else
    ln -s "$REPO_DIR" "$link_path"
    echo "  [linked]  $link_path -> $REPO_DIR"
  fi
}

echo "Linking $SKILL_NAME across AI agent skill directories..."
link_skill "$HOME/.agents/skills"
[ -d "$HOME/.gemini/config" ] && link_skill "$HOME/.gemini/config/skills"
[ -d "$HOME/.claude" ] && link_skill "$HOME/.claude/skills"
[ -d "$HOME/.codex" ] && link_skill "$HOME/.codex/skills"

echo ""
echo "Checking dependencies..."
for cmd in python3 ffmpeg ffprobe; do
  if command -v "$cmd" >/dev/null 2>&1; then
    echo "  [ok] $cmd ($(command -v "$cmd"))"
  else
    echo "  [missing] $cmd  (macOS: brew install $cmd)"
  fi
done

if python3 -c "import PIL" 2>/dev/null; then
  echo "  [ok] Python Pillow"
else
  echo "  [missing] Python Pillow (install: pip3 install pillow)"
fi

echo ""
echo "Checking RAW / HEIC backends..."
command -v darktable-cli >/dev/null 2>&1 && echo "  [ok] darktable-cli (preferred 16-bit RAW)" || echo "  [info] darktable-cli not installed (optional: brew install --cask darktable)"
python3 -c "import rawpy" 2>/dev/null && echo "  [ok] rawpy" || echo "  [info] rawpy not installed (optional: ./install.sh --install-raw)"
command -v sips >/dev/null 2>&1 && echo "  [ok] macOS sips (zero-install HEIC/RAW fallback)" || echo "  [info] sips unavailable (non-macOS)"

if [ "$INSTALL_RAW" -eq 1 ]; then
  echo ""
  echo "Creating local .venv with pillow + rawpy..."
  python3 -m venv "$REPO_DIR/.venv"
  "$REPO_DIR/.venv/bin/pip" install --upgrade pip pillow rawpy
  echo "  [ok] Installed into $REPO_DIR/.venv (run scripts with .venv/bin/python3 for rawpy support)"
fi

if [ "$BUILD_MAC_APP" -eq 1 ]; then
  echo ""
  echo "Building native macOS app (Social Darkroom.app)..."
  "$REPO_DIR/macos/scripts/build_app.sh"
fi

echo ""
echo "Done! Launch UI anytime with:"
if [ -d "/Applications/Social Darkroom.app" ]; then
  echo "  open \"social-darkroom://open?folder=/path/to/photos\""
else
  echo "  python3 $REPO_DIR/scripts/studio_ui.py --folder /path/to/photos"
fi
