# Pandore

An [Omarchy](https://omarchy.org) theme whose colors follow the wallpaper.

Nine wallpapers, nine palettes. Switch the wallpaper and, about two seconds later, your terminal, bar, borders,
Neovim, btop and every app Omarchy themes take the colors of the new image.

![Each wallpaper with its palette](docs/palettes.jpg)

![Pandore on the desktop](docs/preview.png)

## Install

```bash
git clone https://github.com/Voyd-star/omarchy-pandore.git
cd omarchy-pandore
./install.sh
```

The installer works for the current user only and never uses `sudo` (it may run `omarchy pkg add imagemagick` if
ImageMagick is missing). It installs:

| Where | What |
|---|---|
| `~/.config/omarchy/themes/pandore/` | the theme: wallpapers and one palette per wallpaper |
| `~/.local/bin/pandore-colors` | reads a wallpaper's colors and applies its palette |
| `~/.config/systemd/user/pandore-colors.{path,service}` | reapplies the palette when the wallpaper changes |
| `~/.local/bin/pandore-rotate`, `pandore-rotate.{timer,service}`, `~/.config/pandore/rotate.conf` | optional: changes the wallpaper on a timer |

The installer then asks whether to **change the wallpaper automatically**, and if so for which themes (only while
Pandore is the current theme, or whatever theme is active) and how often (15 min to 3 h). The colors follow every
change. If another timer already rotates your wallpaper, it offers to turn that one off so the two don't fight.

| Option | Effect |
|---|---|
| `--no-apply` | install without switching theme |
| `--rotate=no\|pandore\|all` | automatic wallpaper change, without asking |
| `--interval=1h` | how often (`15min`, `30min`, `1h`, `3h`… any systemd time) |
| `--uninstall` | remove everything (switch to another theme first) |

Rerun `./install.sh` at any time to change your answers.

## Use

- **Change wallpaper** with the background switcher or `omarchy theme bg next`. The colors follow.
- **Add your own wallpapers** with `omarchy theme bg install` (or drop images in
  `~/.config/omarchy/themes/pandore/backgrounds/`). Their palette is computed the first time they show up.
- **Tune the colors of one wallpaper**: edit `~/.config/omarchy/themes/pandore/palettes/<wallpaper>.toml` and delete
  its first line (`# auto: …`). A palette without that line is never recomputed, even by a reinstall.
- **Video wallpapers** keep the colors of the last image.

## How it works

Omarchy has no hook for a wallpaper change, but it repoints `~/.local/state/omarchy/current/background` every time.
A systemd user path unit watches that folder; when the wallpaper really changed and Pandore is the current theme,
`pandore-colors --follow` copies the wallpaper's palette into the theme's `colors.toml` and runs
`omarchy theme refresh`. Omarchy regenerates every app's colors from there.

A palette is computed once per wallpaper (`pandore-colors <image>`), from its 16 dominant colors:

- **background**: the hue of the image's shadows, very dark;
- **accent**: its most present vivid color (a tiny speck does not count; an almost grey image gets a pale tint
  of its own hue);
- **terminal colors**: standard hues, borrowing the image's own shade when one is close;
- every color is lightened until it reads: foreground at 7.5:1 contrast or more, accent at 4.5:1, the others at 3.2:1.

Each palette also carries the legacy `color0`…`color15` keys, for older third-party `theme-set` hooks.

Requirements: Omarchy, Python 3 (standard library only), ImageMagick, systemd.

## Known issue: an app that restarts on every theme change

Every wallpaper change refreshes the theme, so anything hooked on `theme-set` runs again. If you use a third-party
hook that restarts an app to retheme it (some Zen or Firefox hooks kill and relaunch the browser), that app will
restart at every wallpaper change. Disable that hook (rename it with a `.disabled` suffix in
`~/.config/omarchy/hooks/theme-set.d/`) and give the app a neutral theme instead.

## Credits

The wallpapers belong to their artists; see [CREDITS.md](CREDITS.md). The code is under the [MIT license](LICENSE),
which does not cover the images.
