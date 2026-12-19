# Search

> **What it is**
>
> Super + Space. One line that launches apps and switches into calculator, clipboard, web, window, tray and wallpaper modes.

### Open it
| Keys | Opens |
|--|--|
| Super + Space | Search |
| Super + V | Clipboard |
| Super + E | File search ([files and shelf](files-and-shelf.md)) |
| Super + N | Quick note ([quick notes](quick-notes.md)) |
| Super + Shift + P, 4 fingers right | Wallpapers ([wallpaper theme and workspaces](wallpaper-theme-and-workspaces.md)) |

### Modes
| Type | Mode | Notes |
|--|--|--|
| (nothing) | Apps | Recents, results, a window count on open apps, mode icons on the right |
| `=` | Calculator | Math, units, money, dates, time (`scripts/calc.py`); Tab picks a category |
| `/` | Files | [files and shelf](files-and-shelf.md) |
| `ch ` | Clipboard | `cliphist`; Enter on an image previews, Enter again copies |
| `win ` | Windows | Every window |
| `ws ` | Web | |
| `g/ ` / `y/ ` | Google / YouTube | An empty line opens the site; the browser is focused |
| `tray ` | System tray | The shell hosts the tray; submenus are left out |
| `wp ` | Wallpapers | |
| two spaces | Quick note | [quick notes](quick-notes.md) |

### Keys
| Keys | Action |
|--|--|
| Up / Down, Enter | Pick, open. On an app with windows: focus the latest |
| Tab / Shift + Tab | Mode icons (apps), categories (calculator) |
| Shift + Enter | An app's windows or a tray menu under the row |
| Delete, then Enter | Uninstall an app, close a window, quit a tray item, remove a clipboard entry |
| Ctrl + Delete, then Enter | Clear the whole clipboard history |
| Ctrl + U, or the update button | Update the picked app when one is waiting; repo apps upgrade the whole system. With none waiting it clears the line |
| Backspace on an empty line | Leave the mode |
| Esc | Close the open list, then the search |

### How windows show
| Item | Rule |
|--|--|
| Count | Window class matched against the desktop file name, `StartupWMClass` and command |
| Hidden | Windows on special workspaces and private windows are not counted or listed |
| Panel | 2 rows when empty, up to 4 typed or expanded, then it scrolls |

> **Watch out**
>
> - Only private windows created as `New Private Tab - ...` are recognised; one opened straight to a page from a link shows in search
> - Delete arms "uninstall" only with the cursor at the end of the line, otherwise it edits text
> - Calculator: `15% of 80`, `2x3`, `$20 in eur`, `log10(1000)` give errors; `sin(30)` is radians; currency rates are fixed
> - Tiled windows shift as the result count changes
> - `qs ipc call launcher show` did not open the search in one test, `toggle` did

### Files
| File | Role |
|--|--|
| `launcher/LauncherState.qml` | Modes, results, actions |
| `island/LauncherView.qml`, `LauncherInputCapture.qml` | Drawing and keys |
| `launcher/windows.js` | Window matching and panel height |
| `launcher/TrayState.qml`, `tray.js` | Tray rows |
| `scripts/list-apps.py`, `clean-uninstall.sh`, `calc.py` | Apps, uninstall, calculator |
