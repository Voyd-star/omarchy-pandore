#!/usr/bin/env bash
# Pandore — install (or remove) the theme and the service that makes its colors follow the wallpaper.
#
#   ./install.sh              install, then switch to Pandore
#   ./install.sh --no-apply   install without switching theme
#   ./install.sh --uninstall  remove everything this script installed (your other themes are untouched)
#
# Installs, for the current user only (no sudo):
#   ~/.config/omarchy/themes/pandore/                 the theme: 9 wallpapers, one palette per wallpaper
#   ~/.local/bin/pandore-colors                      computes a palette from a wallpaper and applies it
#   ~/.config/systemd/user/pandore-colors.{path,service}   reapplies the palette when the wallpaper changes
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DST="$HOME/.config/omarchy/themes/pandore"
BIN_DST="$HOME/.local/bin/pandore-colors"
UNIT_DIR="$HOME/.config/systemd/user"

say()  { printf '\033[1;35m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

if [[ ${1:-} == "--uninstall" ]]; then
  # Checked first, so a refusal leaves everything in place and working
  if [[ -d $THEME_DST && "$(omarchy theme current 2>/dev/null)" == "Pandore" ]]; then
    warn "Pandore is your current theme: switch to another one (omarchy theme switcher), then rerun --uninstall."
    exit 1
  fi
  systemctl --user disable --now pandore-colors.path 2>/dev/null || true
  rm -f "$UNIT_DIR/pandore-colors.path" "$UNIT_DIR/pandore-colors.service" "$BIN_DST"
  systemctl --user daemon-reload 2>/dev/null || true
  [[ -d $THEME_DST ]] && rm -r -- "$THEME_DST"
  rm -rf -- "$HOME/.local/state/pandore"
  say "Pandore removed."
  exit 0
fi

command -v omarchy >/dev/null 2>&1 || die "Omarchy not found: this theme is for Omarchy (https://omarchy.org)."
command -v python3 >/dev/null 2>&1 || die "python3 not found."
if ! command -v magick >/dev/null 2>&1; then
  say "Installing ImageMagick (needed to read the wallpapers' colors)…"
  omarchy pkg add imagemagick || die "Could not install ImageMagick: omarchy pkg add imagemagick"
fi

say "Theme → $THEME_DST"
mkdir -p "$THEME_DST/backgrounds" "$THEME_DST/palettes"
cp -f "$HERE"/theme/pandore/backgrounds/* "$THEME_DST/backgrounds/"
for palette in "$HERE"/theme/pandore/palettes/*.toml; do
  target="$THEME_DST/palettes/$(basename "$palette")"
  # a palette you tuned by hand (first line no longer "# auto") is kept
  if [[ -f $target && $(head -1 "$target") != "# auto"* ]]; then
    continue
  fi
  cp -f "$palette" "$target"
done
[[ -f $THEME_DST/colors.toml ]] || cp "$THEME_DST/palettes/1-deer-ring.toml" "$THEME_DST/colors.toml"

say "Script → $BIN_DST"
mkdir -p "$(dirname "$BIN_DST")"
install -m 755 "$HERE/bin/pandore-colors" "$BIN_DST"

say "Service → $UNIT_DIR/pandore-colors.{path,service}"
mkdir -p "$UNIT_DIR"
install -m 644 "$HERE/systemd/pandore-colors.path" "$HERE/systemd/pandore-colors.service" "$UNIT_DIR/"
systemctl --user daemon-reload
systemctl --user enable --now pandore-colors.path >/dev/null

# Palettes for wallpapers you added yourself (omarchy theme bg install)
PANDORE_THEME_DIR="$THEME_DST" python3 -I -B "$BIN_DST" --all >/dev/null

if [[ ${1:-} != "--no-apply" ]]; then
  say "Switching to Pandore…"
  omarchy theme set Pandore
fi

cat <<EOF

  Pandore is installed.
  • Change wallpaper (background switcher, or: omarchy theme bg next): the colors follow within ~2 s.
  • Add your own wallpapers: omarchy theme bg install — their palette is computed on first use.
  • Tune one wallpaper's colors: edit $THEME_DST/palettes/<wallpaper>.toml
    and delete its first line, so it is never recomputed.
  • Remove: ./install.sh --uninstall
EOF
