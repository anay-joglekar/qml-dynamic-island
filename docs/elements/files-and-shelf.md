# Files and shelf

> **What it is**
>
> Find any file on the machine from the search line, keep files you copy on a shelf in the notch, and convert them.

### File search (Super + E or `/`)
| Part | Behaviour |
|--|--|
| Empty line | Pins, then Recent, mounted drives, System, and a Mount row per unmounted partition of 2 GB or more |
| Typing | `fzf` over the whole device, your files first. A line starting `/` or `~` is a path |
| Mount row | Mounts read-only; the search steps aside for the password or face prompt |
| Index | Built on entering the mode in RAM, deleted on leaving. No daemon |
| Panel | At most 4 rows |

| Keys | Action |
|--|--|
| Enter | Open the file, go into the folder |
| Shift + Enter | Expand / collapse a folder; on a top-level file, open its folder |
| Alt + Backspace | Back one folder |
| Ctrl + Backspace | Remove one name from a typed path |
| Ctrl + L | Select the text, or jump to the top |
| Ctrl + P / Ctrl + H | Pin / hidden files |
| Ctrl + C | Add to the shelf |
| Ctrl + Alt + C / Ctrl + Shift + C | Copy path / folder path |
| Delete, then Enter | Move to Trash |
| F2, then Enter | Rename in the row; Esc leaves the old name |
| Ctrl + M | Pick up to move; again or Esc puts it back |
| Enter on the top row / Ctrl + Enter on a folder | Put it in the folder on show / that folder |

### Rename and move
| Part | Behaviour |
|--|--|
| Rename | The name becomes a field in its row, the name without its extension picked. A refusal shows in red and the field stays |
| Move | The entry goes faint and a row on top says where Enter puts it. After, the panel is in the new folder with the entry selected |
| Rules | Never over an existing name; not the home folder or a whole drive; a folder never into itself; across drives copied first, the original removed after. No undo |
| Lists | Pins, Recent, open folders and search hits follow the new path |

### Shelf (Super + Shift + F)
| Part | Behaviour |
|--|--|
| Intake | Every file copied while the shell runs is taken, by path only; the file is never moved or copied |
| Layout | One folder per file type; paths show only inside a folder |
| Keeping | Until you dismiss it: one item, a folder, or Clear all |

| Keys | Action |
|--|--|
| Tab or Left / Right | Folders |
| Up / Down | Move |
| Enter | Open a folder; on a file, copy its path |
| Shift + Enter | Convert |
| Delete / Ctrl + Delete, then Enter | Remove the item / the folder from the shelf |

### Converter
| Part | Behaviour |
|--|--|
| Page | Only the file types the file can become, as icons. Enter converts |
| Result | Next to the original, never replacing one; added to the shelf, its path copied |
| Sandbox | `bubblewrap`: no network, no home folder, 120 s limit. Without `bwrap` nothing runs |
| Tools | Ten, one file each in `config/fileutil/tools/`: Markdown, text, Word, slides, sheets and images to PDF; Markdown to Word; PDF to text; images to JPG and PNG |
| New tool | Add one `.toml` file; no shell change |

> **Watch out**
>
> - Delete in file search trashes anything, folders included. Test only on throwaway files
> - Documents with macros were never tried in the converter; image to PDF makes a 72 dpi page the size of the picture

### Files
| File | Role |
|--|--|
| `launcher/FileState.qml`, `files.js`, `scripts/files.py` | File search; `files.py trash` is the only way it removes anything; `rename` and `move` never replace a file |
| `island/ShelfState.qml`, `ShelfView.qml`, `ShelfSlot.qml`, `scripts/shelf.py` | Shelf, stored in `~/.local/state/hyprshell/shelf.json` |
| `scripts/fileutil.py`, `config/fileutil/tools/` | Converter |
