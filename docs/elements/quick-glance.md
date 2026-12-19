# Quick glance

> **What it is**
>
> Super + A. Time, weather, the week, and the buttons for Wi-Fi, VPN, Do Not Disturb and the system audit.

### What it shows
| Part | Behaviour |
|--|--|
| Weather | Header and forecast, from `config/scripts/weather.sh`, refreshed every 15 min |
| Week strip | The seven days |
| Wi-Fi bars | Enter opens `wlctl` in a terminal |
| VPN shield | Enter opens Proton VPN |
| Bell | Do Not Disturb ([notifications](notifications.md)) |
| Stethoscope | Opens this month's system audit: a Claude Code session in kitty, `sys-audit-YYYY-MM`, resumed if unfinished (system audit). Replaced the keep-unlocked padlock 2026-12-08 |

### Keys
| Keys | Action |
|--|--|
| Super + A | Open / close |
| Tab / Shift + Tab, Enter | Pick an icon, use it |
| Super + Shift + L | Keep unlocked (its only key since the padlock button went; the notch cup shows it) |
| `qs ipc call net toggle` | The older widened notch with the connection icons; it has no key |

> **Keep unlocked**
>
> While on, the 5 min idle lock is skipped. Locking by hand, the lid and sleep still lock. It survives a shell reload and is gone after a logout or reboot. The notch shows a cup and 24-hour time.
> Security: the screen stays open when you walk away.

### Files
| File | Role |
|--|--|
| `island/WeatherHeader.qml`, `ForecastRow.qml`, `DayStrip.qml` | Weather and week |
| `island/NetState.qml`, `NetIcons.qml` | The four icons |
| `hyprshell/skills/system-audit/scripts/sys-audit-launch` | What the audit button runs |
| `island/KeepState.qml`, `hypr/scripts/idle-lock.sh`, `hypr/hypridle.conf` | Keep unlocked |
