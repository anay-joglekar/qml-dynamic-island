# Wallpaper, theme and workspaces

> **What it is**
>
> How the desktop looks, and getting between workspaces from the notch.

### Wallpaper (Super + Shift + P)
| Part | Behaviour |
|--|--|
| Panel | A carousel with search; opens on the applied one |
| Keys | Type to search, Left / Right, Enter applies |
| Folder | `~/.config/wallpapers`, files named by colour |
| Applying | `awww`; restored at login from `wallpaper-prefs.txt` |
| Also | `wp ` in search, 4 fingers right |

### Theme
| Part | Behaviour |
|--|--|
| Tokens | Everything comes from `theme/Theme.qml`; font Google Sans Flex |
| Palettes | Ten, monochrome active; saved in `theme-prefs.json`. There is no switcher in the shell |

### Workspaces
| Keys | Action |
|--|--|
| Super + W | Glance: current workspace and its apps |
| Super + Shift + W | Overview |
| Left / Right, A / D, Tab | Pick in the overview |
| Enter, 1 to 0 | Go there |
| Super + 1 to 0, Super + Tab, Super + D | Go to a workspace, next, workspace 10 |

### Screen extras
| Part | Behaviour |
|--|--|
| Cursor locator | Left Ctrl twice: a pulse round the pointer |
| Corners | Rounded black screen corners |

### Files
| File | Role |
|--|--|
| `island/WallpaperCarousel.qml`, `scripts/wp-thumbs.sh` | Wallpaper panel |
| `theme/Theme.qml`, `Icons.qml`, `MaterialIcon.qml` | Look |
| `island/WorkspaceState.qml`, `WorkspaceTabs.qml` | Workspaces |
| `osd/CursorLocator.qml`, `ScreenCorners.qml` | Extras |
