# Calendar and tasks

> **What it is**
>
> One panel, two pages: the month with today's events, and Google Tasks. 

### Calendar (Super + C)
| Part | Behaviour |
|--|--|
| Agenda | Today's timed events, ended ones dim, the current one marked red; Canvas items left out |
| Month | Task-count badges; Enter opens a day |
| Day view | Events or tasks; add an event with a form and a time ruler; delete with tick / cross |
| Search | Events from 31 days back to 184 ahead; Enter opens the day |

| Where | Keys |
|--|--|
| Page | `,` events, `.` dates, Tab moves focus, J / L month, Right to tasks |
| Events | Up / Down, Enter opens the day |
| Dates | W S or Up / Down a week, A / D a day, Enter opens |
| Day | Left / Right events or tasks, Up / Down, Tab picks the plus, N new, Delete then Enter removes |
| Event form | Tab fields, arrows change, Enter saves or opens |
| Time picker | Left / Right 15 min, Up / Down 1 h, Tab start or end |

### Tasks (Super + Shift + T)
| Part | Behaviour |
|--|--|
| Header | View, add, search, completed, filter menus |
| Add / edit | Name with a real cursor, list, subtask of, due date, daily or weekly repeat |
| Writes | Shown at once, sent to Google, undone if it fails. Refreshed on open and every 5 min |
| Repeats | Kept as `[repeat: ...]` in the notes; the next one is made when you complete it here |

| Where | Keys |
|--|--|
| List | Up / Down, Enter edit, Ctrl + Enter complete, Shift + Enter subtasks |
| List | Delete then Enter removes, J / L previous / next list, Left to the calendar |
| Form | Tab fields, arrows change, Enter saves, Backspace clears |
| Due date | Arrows day or week, J / L month, Enter pick, Backspace clear |

> **Signing in**
>
> When Google refuses the saved sign-in, the panel shrinks to a small "re-auth" notch; Enter signs in again in the browser.

> **Watch out**
>
> - Never read or print `config/gcontrol/token-*.json` or `client_secret*.json`
> - The personal account is not read
> - A failed calendar call looks like an empty day
> - All completed tasks are fetched; limiting would drop old days from the badges

### Files
| File | Role |
|--|--|
| `island/CalState.qml`, `CalendarState.qml`, `AgendaView.qml`, `DayView.qml`, `DayList.qml`, `TimeRange.qml`, `CalSearch.qml` | Calendar |
| `island/TasksState.qml`, `TasksView.qml`, `DatePicker.qml` | Tasks |
| `island/GoogleAuth.qml`, `GoogleSignIn.qml` | Sign-in |
| `island/EditKeys.qml`, `editkeys.js` | Typing shortcuts in the fields |
| `config/gcontrol/gcontrol.py` | Talks to Google |
