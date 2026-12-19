# Notch

> **What it is**
>
> The black island at the top of every screen. It shows the clock at rest and grows into whatever panel or popup is needed.

### At rest
| Part | Behaviour |
|--|--|
| Clock | 12-hour with AM / PM. With keep unlocked on: 24-hour, and a cup in AM / PM's place ([quick glance](quick-glance.md)) |
| Hover | Date big, day small, red on Sunday |
| Chips | Running timer ([timer and alarms](timer-and-alarms.md)), red struck bell and waiting count under Do Not Disturb ([notifications](notifications.md)) |
| Size | 36 px tall on every monitor; the width follows its content |

### Popups
| Popup | When | Notes |
|--|--|--|
| Volume and brightness | Hardware keys, 3 fingers (volume), 4 fingers (brightness) | The notch widens. An external monitor's brightness goes over DDC (`hypr/scripts/brightness.sh`) |
| Dictation | Super + H (Handy) | Red dot and waveform, read from Handy's log and the mic level |
| New playback | A player starts | App icon, clock and live bars for about 3 s ([media player](media-player.md)) |
| Toast | A notification arrives | [notifications](notifications.md) |
| Face ID | A password or face prompt | Always wins over everything else ([lock and sign in](lock-and-sign-in.md)) |

### Keys
| Keys | Action |
|--|--|
| Super + Shift + H | Hide / show the notch |
| Super + B | Swap the clock for the battery ([power and battery](power-and-battery.md)) |
| Esc, click away | One step back, then close any panel |

> **One panel at a time**
>
> Modes: `base`, `weather`, `calendar`, `search`, `power`, `notifs`, `timer`, `media`, `osd`, `notif`, `workspace`, `auth`. Every request goes through `IslandState.requestMode`. Details in [Architecture](../architecture.md).

### Files
| File | Role |
|--|--|
| `island/Island.qml`, `IslandShape.qml`, `IslandState.qml` | The notch, its outline, the mode machine |
| `island/Clock.qml`, `FlipChar.qml` | The clock |
| `island/NotchSides.qml`, `TimerChip.qml`, `DndChip.qml` | Chips beside the clock |
| `island/OsdView.qml`, `bar/OsdState.qml` | Volume and brightness |
| `island/DictationState.qml`, `DictationView.qml`, `scripts/mic-level.py` | Dictation |
