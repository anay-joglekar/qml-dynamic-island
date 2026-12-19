# Notifications

> **What it is**
>
> The shell is the notification daemon: toasts drop from the notch, and everything is kept in a history.

### Toasts
| Part | Behaviour |
|--|--|
| Time | 5 s on screen |
| Dismiss | Super + Backspace, again for the next |
| Held | While the media player is open, a timer runs or the calendar is open |
| Lock | Nothing pops from the start of a lock until 1 s after the unlock reveal; it all goes to the history |
| Priority | Critical and the System category get through a timer, a calendar and Do Not Disturb |

### History (Super + Shift + N)
| Part | Behaviour |
|--|--|
| Layout | One icon and a count per app; up to 60 kept |
| Read all | Dims everything and clears the waiting number |

| Keys | Action |
|--|--|
| Up / Down, Enter | Pick, open a stack |
| Delete / Ctrl + Delete, then Enter | Remove one / the stack |
| Tab, Enter | Read all, then the Clear all bins (Enter, Enter) |
| Esc | Back, then close |

### Do Not Disturb
| Part | Behaviour |
|--|--|
| Switch | The bell on [quick glance](quick-glance.md), or `qs ipc call notifs dnd` |
| Shown as | Red struck bell left and waiting number right, in the notch and on the lock screen |
| Saved | `~/.local/state/hyprshell/dnd` |

> **Watch out**
>
> Any edit that reloads the shell empties the history. Check `qs ipc call notifs status` first.

### Files
| File | Role |
|--|--|
| `notifications/Notifs.qml` | Daemon, priority, DND, history |
| `island/NotifToast.qml` | The toast |
| `island/NotifCenterState.qml`, `NotifCenterView.qml` | History |
| `notifications/BatteryAlert.qml` | Battery alerts ([power and battery](power-and-battery.md)) |
