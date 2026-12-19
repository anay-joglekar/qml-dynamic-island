# Customization

Colours, fonts, radii and timings live in `config/quickshell/theme/Theme.qml`. QuickShell reloads when you save.

| What | Where |
|--|--|
| Palette | `currentTheme` in `Theme.qml`: monochrome, tokyonight, catppuccin, gruvbox, nord, dracula, rosepine, everforest, crimson, ocean. There is no switcher in the shell; the choice is kept in `theme-prefs.json` |
| Fonts | `fontFamily` (Google Sans Flex), `iconFont` (JetBrainsMono Nerd Font) |
| Corners and sizes | `radiusWindow`, `radiusCard`, `radiusChip` and the `island...` values |
| Motion | `anim/`: `Smooth`, `Springy`, `Bouncy` |
| Icons | `theme/Icons.qml`, one SVG path each |
| Converter tools | one `.toml` file each in `config/fileutil/tools/` |

A shader change is not picked up on reload: rename the `.qsb` file or restart the shell.
