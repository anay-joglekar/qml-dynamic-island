# Timer and alarms

> **What it is**
>
> One panel, two pages: a dial timer with Pomodoro, and alarms on a 24-hour dial.

### Timer (Super + Shift + C)
| Part | Behaviour |
|--|--|
| Dial | Loops: 15 s steps to 5 min, then minutes up to 3 h. Opens at 20 min |
| Running | -1m, +1m, Reset; a chip in the notch and on the lock screen |
| Ringing | Counts the overtime; Stop, +1m, Reset; the alarm sounds for at most 60 s |
| Toasts | Held while it runs, except its own and system priority ones |

| When | Keys |
|--|--|
| Setting | A / D 1 min (Shift x5), W / S or Up / Down 10, Tab mode, Enter start, P Pomodoro |
| Running | Space pause, A / D 1 min (Shift 5), R reset, Tab buttons, Enter press, Delete then Enter cancel |
| Ringing | Space +1m, Delete or Backspace stop, Tab pick, Enter press (Stop if none) |

### Alarms (Super + Shift + A)
| Part | Behaviour |
|--|--|
| Dial | A whole day, a dot per alarm; the plus in the middle |
| Ringing | Raises a muted or quiet output, then restores it. Missed after 10 min |
| Limit | Cannot wake the laptop from suspend |

| When | Keys |
|--|--|
| List | W / S or Up / Down alarms, A / D bin / alarm / switch, Tab buttons, Enter use, Space on / off, N or + new, Delete then Enter removes |
| Form | W A S D move, Tab too, Up / Down change, Enter save, Esc cancel |
| Form, time | Digits, Shift + Up / Down 5 min, P AM / PM, or drag the ring |
| Form, days | A / D pick, Space or Up / Down toggle, 1 to 7 Monday to Sunday |
| Ringing | Space or Esc snooze, Delete or Backspace stop, A / D or Tab pick, Enter press |
| Ringing, locked | Space snooze, Delete or Backspace stop |

Left / Right (or `,` `.`) switch the two pages, except inside the alarm form.

> **Watch out**
>
> A shell reload drops a running timer and silences a ringing alarm. Saved alarms stay.

### Files
| File | Role |
|--|--|
| `island/TimerState.qml`, `TimerView.qml`, `TimerPill.qml`, `TimerChip.qml` | Timer |
| `island/AlarmState.qml`, `AlarmView.qml`, `AlarmDial.qml`, `AlarmAdd.qml`, `AlarmDisc.qml`, `AlarmTimeBox.qml`, `alarms.js` | Alarms, stored in `~/.local/state/hyprshell-alarms.json` |
