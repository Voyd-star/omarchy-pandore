#!/usr/bin/env bash
# Pandore — install (or remove) the theme and the service that makes its colors follow the wallpaper.
#
#   ./install.sh                      install, ask about automatic wallpaper changes, then switch to Pandore
#   ./install.sh --no-apply           install without switching theme
#   ./install.sh --rotate=MODE        automatic wallpaper change without asking: no, pandore (only while Pandore is
#                                     the current theme) or all (whatever theme is active)
#   ./install.sh --interval=TIME      how often (systemd time: 15min, 30min, 1h, 3h…; default 1h)
#   ./install.sh --uninstall          remove everything this script installed (your other themes are untouched)
#
# Installs, for the current user only (no sudo):
#   ~/.config/omarchy/themes/pandore/                       the theme: 9 wallpapers, one palette per wallpaper
#   ~/.local/bin/pandore-colors                             computes a palette from a wallpaper and applies it
#   ~/.config/systemd/user/pandore-colors.{path,service}    reapplies the palette when the wallpaper changes
#   optional: ~/.local/bin/pandore-rotate, ~/.config/systemd/user/pandore-rotate.{timer,service},
#             ~/.config/pandore/rotate.conf                 changes the wallpaper on a timer
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DST="$HOME/.config/omarchy/themes/pandore"
BIN_DIR="$HOME/.local/bin"
UNIT_DIR="$HOME/.config/systemd/user"
CONF_DIR="$HOME/.config/pandore"

say()  { printf '\033[1;35m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

APPLY=1 UNINSTALL=0 ROTATE="" INTERVAL=""
for arg in "$@"; do
  case $arg in
    --no-apply) APPLY=0 ;;
    --uninstall) UNINSTALL=1 ;;
    --rotate=*) ROTATE=${arg#*=} ;;
    --interval=*) INTERVAL=${arg#*=} ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) die "Unknown option: $arg (see ./install.sh --help)" ;;
  esac
done
[[ -z $ROTATE || $ROTATE =~ ^(no|pandore|all)$ ]] || die "--rotate must be no, pandore or all"
[[ -z $INTERVAL || $INTERVAL =~ ^[0-9]+(s|min|h|d)$ ]] || die "--interval must look like 15min, 1h, 3h"

remove_rotation() {
  systemctl --user disable --now pandore-rotate.timer 2>/dev/null || true
  rm -f "$UNIT_DIR/pandore-rotate.timer" "$UNIT_DIR/pandore-rotate.service" "$BIN_DIR/pandore-rotate" "$CONF_DIR/rotate.conf"
  rmdir "$CONF_DIR" 2>/dev/null || true
}

if (( UNINSTALL )); then
  # Checked first, so a refusal leaves everything in place and working
  if [[ -d $THEME_DST && "$(omarchy theme current 2>/dev/null)" == "Pandore" ]]; then
    warn "Pandore is your current theme: switch to another one (omarchy theme switcher), then rerun --uninstall."
    exit 1
  fi
  systemctl --user disable --now pandore-colors.path 2>/dev/null || true
  rm -f "$UNIT_DIR/pandore-colors.path" "$UNIT_DIR/pandore-colors.service" "$BIN_DIR/pandore-colors"
  remove_rotation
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

say "Script → $BIN_DIR/pandore-colors"
mkdir -p "$BIN_DIR" "$UNIT_DIR"
install -m 755 "$HERE/bin/pandore-colors" "$BIN_DIR/pandore-colors"

say "Service → $UNIT_DIR/pandore-colors.{path,service}"
install -m 644 "$HERE/systemd/pandore-colors.path" "$HERE/systemd/pandore-colors.service" "$UNIT_DIR/"
systemctl --user daemon-reload
systemctl --user enable --now pandore-colors.path >/dev/null

# Palettes for wallpapers you added yourself (omarchy theme bg install)
PANDORE_THEME_DIR="$THEME_DST" python3 -I -B "$BIN_DIR/pandore-colors" --all >/dev/null

# ── Automatic wallpaper change (optional) ────────────────────────────────────────────────────────────────────────────
ask_yes() {   # ask_yes "question" → 0 for yes; defaults to no
  if command -v gum >/dev/null 2>&1; then gum confirm --default=false "$1"; else
    read -r -p "$1 [y/N] " reply; [[ $reply =~ ^[YyOo] ]]; fi
}
ask_choice() {   # ask_choice "question" option… → prints the chosen option
  local q=$1; shift
  if command -v gum >/dev/null 2>&1; then gum choose --header "$q" "$@"; else
    local i=1; printf '%s\n' "$q" >&2; for o in "$@"; do printf '  %d) %s\n' $i "$o" >&2; i=$((i + 1)); done
    read -r -p "> " n; [[ $n =~ ^[0-9]+$ && $n -ge 1 && $n -le $# ]] || n=1; printf '%s\n' "${!n}"; fi
}

if [[ -z $ROTATE ]]; then
  if [[ -t 0 ]]; then
    if ask_yes "Change the wallpaper automatically (the colors follow)?"; then
      choice=$(ask_choice "For which themes?" "Only while Pandore is the current theme" "Whatever theme is active")
      [[ $choice == Only* ]] && ROTATE=pandore || ROTATE=all
      if [[ -z $INTERVAL ]]; then
        INTERVAL=$(ask_choice "How often?" "1h" "30min" "15min" "3h")
      fi
    else
      ROTATE=no
    fi
  else
    ROTATE=keep                                                  # not interactive: leave the current setting alone
  fi
fi

if [[ $ROTATE == no ]]; then
  remove_rotation
elif [[ $ROTATE == pandore || $ROTATE == all ]]; then
  INTERVAL=${INTERVAL:-1h}
  # Another timer that already rotates the wallpaper would fight with this one
  others=()
  for unit in "$UNIT_DIR"/*.service /etc/systemd/user/*.service; do
    [[ -f $unit && $(basename "$unit") != pandore-rotate.service ]] || continue
    if [[ $(<"$unit") =~ theme-bg-next|theme\ bg\ next ]]; then
      timer="$(basename "${unit%.service}").timer"
      systemctl --user is-enabled "$timer" >/dev/null 2>&1 && others+=("$timer")
    fi
  done
  for timer in "${others[@]}"; do
    if [[ -t 0 ]] && ask_yes "$timer already changes your wallpaper. Turn it off, so only Pandore's rotation runs?"; then
      systemctl --user disable --now "$timer" && say "$timer turned off (systemctl --user enable --now $timer to restore it)"
    else
      warn "$timer also changes the wallpaper: the two will both run."
    fi
  done
  install -m 755 "$HERE/bin/pandore-rotate" "$BIN_DIR/pandore-rotate"
  install -m 644 "$HERE/systemd/pandore-rotate.service" "$UNIT_DIR/"
  sed "s/@INTERVAL@/$INTERVAL/g" "$HERE/systemd/pandore-rotate.timer" > "$UNIT_DIR/pandore-rotate.timer"
  mkdir -p "$CONF_DIR"
  printf 'SCOPE=%s\n' "$ROTATE" > "$CONF_DIR/rotate.conf"
  systemctl --user daemon-reload
  systemctl --user enable --now pandore-rotate.timer >/dev/null
  [[ $ROTATE == pandore ]] && scope="while Pandore is the current theme" || scope="whatever theme is active"
  say "Wallpaper changes every $INTERVAL, $scope."
fi

if (( APPLY )); then
  say "Switching to Pandore…"
  omarchy theme set Pandore
fi

cat <<EOF

  Pandore is installed.
  • Change wallpaper (background switcher, or: omarchy theme bg next): the colors follow within ~2 s.
  • Automatic change: ./install.sh --no-apply --rotate=no|pandore|all --interval=1h (or rerun ./install.sh to be asked).
  • Add your own wallpapers: omarchy theme bg install — their palette is computed on first use.
  • Tune one wallpaper's colors: edit $THEME_DST/palettes/<wallpaper>.toml
    and delete its first line, so it is never recomputed.
  • Remove: ./install.sh --uninstall
EOF
