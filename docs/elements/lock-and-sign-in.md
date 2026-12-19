# Lock and sign-in

> **What it is**
>
> The shell's own lock screen, with a glass clock, face unlock and a password bar, plus the same Face ID notch on the desktop.

### Locking
| How | Notes |
|--|--|
| Super + L | The lock fades in over the desktop (0.35 s), then it locks; the clock fades in after |
| 5 min idle | Through `idle-lock.sh`; skipped while keep unlocked is on ([quick glance](quick-glance.md)). The same fade, played on the lock itself |
| Lid, sleep | Lock at once |
| Power menu | [power and battery](power-and-battery.md) |

### On the lock screen
| Part | Behaviour |
|--|--|
| Clock | Stacked glass digits over a lightly blurred wallpaper, always two digits |
| Notch | Padlock, battery, weather; it widens on hover |
| Chips | Timer, Do Not Disturb, keep-unlocked cup |
| Unlock | The clock fades, then the lock fades off the desktop (0.42 s) |

| Keys | Action |
|--|--|
| Enter or Space | Face unlock; the password bar if it fails |
| B / W | Battery / workspaces |
| Space, Delete or Backspace | A ringing alarm: snooze, stop |
| Password bar | Enter submit, Ctrl + R scan again, Esc cancel (desktop prompts) |

> **Sign-in paths**
>
> Face unlock is Howdy through the PAM service `hyprlock`; the password bar uses PAM `login`. On the desktop, a prompt shows the Face ID eyes in the notch, then a password bar if needed.

> **Watch out**
>
> - Test the lock only with a way back: `qs ipc call lock unlock`
> - A shader change is not picked up on reload: rename the `.qsb` file or restart the shell

### Files
| File | Role |
|--|--|
| `lock/Lock.qml`, `LockNotch.qml`, `veil.frag` | Lock screen, notch, fade (the shader is held still) |
| `lock/Clock.qml`, `GlassBlur.qml`, `blur.frag`, `glassclock.frag` | Glass clock |
| `island/AuthState.qml`, `AuthView.qml`, `FaceIdEyes.qml`, `AuthBar.qml` | Face ID and password prompts |
