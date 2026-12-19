# qml-dynamic-island

A monochrome Hyprland desktop drawn almost entirely by one **QuickShell** (QML) process. A black notch at the top of the screen shows the clock at rest and grows into whatever you asked for: search, calendar, media, timers, notifications, the power menu, a password prompt. The lock screen is the shell's own.

Hyprland is configured in **Lua**.

## What is in it

| Part | What it does | Main keys |
|--|--|--|
| [Notch](docs/elements/notch.md) | Clock, volume and brightness, dictation, popups | `Super+Shift+H` |
| [Search](docs/elements/search.md) | Apps, calculator, clipboard, windows, web, tray | `Super+Space`, `Super+V` |
| [Files and shelf](docs/elements/files-and-shelf.md) | Find, rename and move files, keep copied files, convert them | `Super+E`, `Super+Shift+F` |
| [Quick notes](docs/elements/quick-notes.md) | Pinned notes and a box that writes into a Markdown vault | `Super+N` |
| [Quick glance](docs/elements/quick-glance.md) | Weather, Wi-Fi, VPN, Do Not Disturb | `Super+A` |
| [Calendar and tasks](docs/elements/calendar-and-tasks.md) | Google Calendar and Google Tasks | `Super+C`, `Super+Shift+T` |
| [Timer and alarms](docs/elements/timer-and-alarms.md) | Dial timer, Pomodoro, alarms | `Super+Shift+C`, `Super+Shift+A` |
| [Media player](docs/elements/media-player.md) | Controls, sources, visualiser | `Super+P` |
| [Notifications](docs/elements/notifications.md) | The shell is the notification daemon | `Super+Shift+N` |
| [Lock and sign-in](docs/elements/lock-and-sign-in.md) | Lock screen, glass clock, face unlock, password prompts | `Super+L` |
| [Power and battery](docs/elements/power-and-battery.md) | Power menu, battery states and alerts | `Super+X`, `Super+B` |
| [Wallpaper, theme, workspaces](docs/elements/wallpaper-theme-and-workspaces.md) | Wallpaper carousel, theme tokens, workspace overview | `Super+Shift+P`, `Super+W` |

All keys are in [docs/keybinds.md](docs/keybinds.md). How it is built, its IPC calls and the QML traps are in [docs/architecture.md](docs/architecture.md).

## Requirements

Built on Arch Linux. It was made for a 2880x1800 laptop with NVIDIA graphics and an external 1080p monitor.

| Needed for | Packages |
|--|--|
| The shell | `hyprland` `hypridle` `quickshell-git` (AUR) `qt6-svg` `qt6-multimedia` `qt6-5compat` `qt6-shadertools` `python` `jq` `curl` |
| Wallpaper, clipboard, keys | `awww` `cliphist` `wl-clipboard` `brightnessctl` `ddcutil` `playerctl` `wireplumber` `pipewire-pulse` `libnotify` |
| Network and Bluetooth | `networkmanager` `bluez-utils` `blueman` `wlctl-bin` (AUR) `proton-vpn-gtk-app` `kdeconnect` |
| Files and converter | `fzf` `udisks2` `bubblewrap` `imagemagick` `poppler` `libreoffice-fresh` |
| Media and visualiser | `python-numpy` `python-requests` |
| Screenshots and dictation | `hyprshot` `satty` `grim` `slurp` `apexshot` (AUR) `handy-bin` (AUR) |
| Apps the keys open | `kitty` `nautilus` `gnome-system-monitor` `wdisplays` |
| Face unlock (optional) | `howdy` (AUR) and your own PAM setup, which this repo does not contain |

Fonts: **JetBrainsMono Nerd Font** (`ttf-jetbrains-mono-nerd`) and **Google Sans Flex**, downloaded from Google Fonts into `~/.local/share/fonts`.

## Install

```bash
git clone https://github.com/anay-joglekar/qml-dynamic-island ~/hyprshell
cd ~/hyprshell
./install.sh                 # symlinks config/* into ~/.config, backing up what is there
hyprctl reload && qs -d -n
```

The shell expects to live at `~/hyprshell`.

Calendar and tasks need their own Python environment and a Google OAuth client you create yourself:

```bash
python -m venv config/gcontrol/venv
config/gcontrol/venv/bin/pip install google-api-python-client google-auth-oauthlib
# put your client_secret.json in config/gcontrol/, then:
config/gcontrol/reauth.sh
```

## Before you use it

| Setting | Where |
|--|--|
| Monitor names and positions | `config/hypr/modules/monitors.lua` |
| NVIDIA variables: remove them on other graphics | `config/hypr/modules/env.lua` |
| Wallpapers | `~/.config/wallpapers/`, none are included |
| Vault folder for quick notes | `config/quickshell/launcher/NoteState.qml` |
| Phone address for wireless debugging | `scripts/adb-autoconnect.sh`, `scripts/adb-usb-reconnect.sh` |

> **Security**
> - File search moves anything you delete to the Trash, folders included.
> - Keep unlocked (`Super+Shift+L`) stops the idle lock, so the screen stays open when you walk away.
> - Face unlock is convenience, not strong security.

The audit button on the quick glance panel opens a private maintenance script that is not included.

## Layout

```
config/    quickshell · hypr · scripts · fileutil · gcontrol   (symlinked into ~/.config)
scripts/   helpers the shell calls: files, notes, shelf, calculator, audio levels
docs/      one page per part, keys, architecture
```

## Credits

Built with [QuickShell](https://quickshell.org/) on [Hyprland](https://hypr.land/). Icons include Material Symbols and Nerd Fonts glyphs.

## Licence

MIT, see [LICENSE](LICENSE).
