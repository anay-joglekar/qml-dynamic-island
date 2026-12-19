# Power and battery

> **What it is**
>
> The power menu, and everything the shell does about the battery.

### Power menu (Super + X or Super + K)
| Key | Action |
|--|--|
| L | Lock |
| S | Sleep: the notch shrinks, the veil locks, then suspend |
| R / U | Restart / shut down: the same key again, or Enter |
| Esc | Take the question back, then close |

### Battery
| Part | Behaviour |
|--|--|
| Super + B | Clock / battery in the notch; the number pops out on hover |
| States | Normal, charging (bolt), paused at the charge limit (shield, 78% and up), critical |
| Plug or unplug | A 2 s glance |
| Alerts | Only: paused, 20% or less, 5% or less, full. The low ones are withdrawn when you plug in |

### Files
| File | Role |
|--|--|
| `island/PowerState.qml`, `PowerMenu.qml` | Menu and sequence |
| `island/BatteryGlyph.qml`, `BatteryMeter.qml` | The icon |
| `notifications/BatteryAlert.qml` | Alerts, state in `battery-state.json` |

> **Watch out**
>
> - The alert icons are copies of the glyph shapes: redraw them if `BatteryGlyph.qml` changes
> - The meter's digits still turn red at 5% or less when not charging
> - Test with `qs ipc call power sleepdry` (ends in an unlock) and `qs ipc call battery paused|low|critical|full`
