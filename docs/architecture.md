# Architecture

> **Summary**
>
> How the island shell is put together: layers, folders, the notch's modes, IPC, and the traps that have cost time.

### 1. Layers
| Layer | What | Where |
|--|--|--|
| Hyprland | Compositor, configured in **Lua**; `hyprland.lua` requires `modules/*` | `config/hypr/` |
| QuickShell | One QML process (`qs -d -n`) drawing the notch, search, notifications, popups and lock | `config/quickshell/` |
| Glue | Keybinds call `qs ipc call <target> <fn>` | `config/hypr/scripts/`, `scripts/` |
| Google | `gcontrol.py` with its own venv, git-ignored tokens | `config/gcontrol/` |
| Idle | `hypridle`: 5 min to `idle-lock.sh`; lid and sleep lock at once | `config/hypr/hypridle.conf` |

Autostart: `awww-daemon`, `qs -d -n`, `hypridle`, `apexshot daemon`, `cliphist` watchers, `blueman-applet`, `mpris-proxy`, `handy`.

### 2. Folders in `config/quickshell/`
| Folder | Role |
|--|--|
| `shell.qml` | Entry: all IPC handlers, the scrim, Esc, and the keys of most panels |
| `island/` | The notch, every panel and its state |
| `launcher/` | Search, file, note and tray state, plus their rules in `.js` |
| `lock/` | Lock screen |
| `notifications/` | Daemon and battery alerts |
| `bar/` | Media, levels and system state kept from the old bar |
| `osd/` | Cursor locator, screen corners |
| `theme/` | `Theme.qml` tokens, icons. Never hardcode colour, font or radius |
| `anim/` | `Smooth`, `Springy`, `Bouncy` |

Helpers in `hyprshell/scripts/`: `files.py`, `notes.py`, `shelf.py`, `fileutil.py`, `calc.py`, `list-apps.py`, `clean-uninstall.sh`, `art-color.py`, `sink-level.py`, `mic-level.py`, `wp-thumbs.sh`. Weather: `config/scripts/weather.sh`.

### 3. State kept on disk
| File | Holds |
|--|--|
| `config/quickshell/theme-prefs.json`, `wallpaper-prefs.txt`, `launcher-recent.json`, `battery-state.json` | Theme, wallpaper, recents, battery alerts |
| `~/.local/state/hyprshell/dnd`, `task-list`, `shelf.json` | Do Not Disturb, last task list, shelf |
| `~/.local/state/hyprshell-alarms.json` | Alarms |
| `$XDG_RUNTIME_DIR/hyprshell-keep-unlocked`, `qs-files` | Keep unlocked flag, file search index |

### 4. The notch's modes
| Piece | Behaviour |
|--|--|
| Modes | `base`, `weather`, `calendar` (pages calendar and tasks, plus day view), `search`, `power`, `notifs`, `timer` (pages timer and alarms), `media`, `osd`, `notif`, `workspace`, `auth` |
| Entry | `IslandState.requestMode`; `_closers` and `_closed` unwind the old mode |
| Per screen | Each `Island` mirrors `mode` and `wantMode`; mirrors update after `onIsFocusedChanged` |
| Face ID first | While `AuthState.open` other modes are refused; `deferForAuth(key, fn)` queues panel, popup or toast |
| Panel IPC | Every opener is wrapped in `deferForAuth` |
| Held toasts | During media, timer and calendar; the timer's own and priority ones pass (`toastHeldFor`) |
| Monitor switch | Focus gain re-syncs to `wantMode` in a `Qt.callLater` |
| Size | 36 px tall on every monitor; width follows content |

A new panel needs: a mode in `IslandState`, a `_closers` entry, a `_closed` call on close, and `deferForAuth` on its hotkey.

### 5. IPC (`qs ipc call <target> <fn>`)
| Target | Main functions |
|--|--|
| `island` | `hide` `expand` `workspaces` `workspacesOverview` `calendar` `battery` |
| `launcher` | `toggle` `show` `hide` `clip` `files` `wallpaper` `showWrite` |
| `calendar` | `open` `close` `day` `search` `status` |
| `tasks` | `toggle` `open` `close` |
| `timer` / `alarm` | `toggle` `open` `close` `status`; timer `start(min)` `pause` `resume` `cancel`; alarm `snooze` `stop` |
| `notifs` / `notifcenter` | `dismiss` `dnd` `status` / `toggle` `open` `close` |
| `shelf` | `toggle` `close` `status` |
| `net` | `toggle` `wifi` `vpn` `dnd` `status` |
| `power` | `toggle` `open` `close` `sleep` `lock` `reboot` `shutdown` `ask` |
| `lock` | `lock` `lockSmooth` `unlock` `isLocked` `refocus` |
| `keepunlocked` | `toggle` `on` `off` `status` |
| `bar` / `osd` / `cursor` | `media` `mediaNext` `mediaPrevious` / `vol` `bri` / `find` |

Test hooks also exist: `auth`, `battery` events, `power sleepdry`, and many on `tasks`, `calendar` and `shelf`. Submaps: `mediaplayer` and `powermenu`.

> **QML traps**
>
> - `qml` is Qt5; use `qml6`
> - A `readonly` property cannot take a `Behavior`
> - An inline `component` can fail on hot reload ("X is not a type"): give it its own file
> - `layer.enabled` renders at logical size: soft on the 2x screen. Use `CornerCut`, or set `layer.textureSize`
> - Large text drawn the default way gets faceted curves: use `Text.CurveRendering`
> - A compiled shader is cached by file name until the shell restarts
> - `ShapePath` has no `visible`; `MaterialIcon` uses `WindingFill`, so holes run the opposite way
> - A `color` read back is never `!==` a bare string
