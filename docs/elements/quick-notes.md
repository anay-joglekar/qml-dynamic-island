# Quick notes

> **What it is**
>
> Super + N. Pinned notes one key away, and a box to type a note that saves into the vault.

### What it does
| Part | Behaviour |
|--|--|
| Opening | The pinned notes, with the plus picked. Two spaces in search also gets here |
| Pins | The file search's pins, vault Markdown notes only. A note opens in Obsidian in a new tab |
| New note | The first line names the file and is left out of it; saved in `notes/06-quick-notes` unless you choose another place |
| Add to a note | Checklist notes get `- [ ]` lines; other notes get a paragraph at the end. Existing text is never rewritten |
| Draft | Held in memory; Cancel drops it, and so does a shell reload |

### Keys
| Where | Keys | Action |
|--|--|--|
| Pins | Up / Down, Tab, Left / Right | Move |
| Pins | Enter | New note, find a note to pin, or open in Obsidian |
| Pins | Ctrl + P / Delete, then Enter | Unpin / move to Trash |
| Typing | Enter / Shift + Enter | Save / new line |
| Typing | Tab / Shift + Tab | Destination, Cancel, save |
| Typing | Ctrl + O or Super + E | Choose the place in the file finder, note kept |
| Typing | Esc, or Backspace on empty | Back to the pins |
| Choosing a place | Enter / Ctrl + Enter | Open or pick / pick the highlighted row |
| Choosing a place | Ctrl + O or Esc | Back to the note |

### Files
| File | Role |
|--|--|
| `launcher/NoteState.qml`, `notes.js` | State and rules |
| `scripts/notes.py` | List, create, append |
| `island/NoteBar.qml`, `NoteMirror.qml` | The box; the title turns red once there is a second line |
