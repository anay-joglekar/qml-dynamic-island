import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "root:/bar"
import "root:/island"
import "root:/notifications"
import "root:/osd"
import "root:/lock"
import "root:/launcher"

// Shell entry point — one bar per screen + floating panels.
ShellRoot {
    // Top-centre widget — the notch. Replaces the old bar.
    // Old bar/ is kept on disk but no longer instantiated.
    // One per connected monitor (multi-monitor, 2026-10-04) — only the
    // currently-focused screen's copy runs the real mode machine (which now
    // lives in IslandState.qml, shared below, since there's no longer a
    // single `island` instance to reference directly); the rest just show
    // their screen number. See island/Island.qml's header comment.
    // Handy dictation state (Super+H) for the notch's recording visual — one instance, shared.
    DictationState { id: dictationState }

    Variants {
        model: Quickshell.screens
        Island { dictation: dictationState }
    }

    // App launcher — invisible keystroke capture only. What you actually
    // SEE is Island.qml's own LauncherView content, in the real island, via
    // the real Super+A-style expand. See island/LauncherInputCapture.qml.
    LauncherInputCapture {}

    // Island auth mode (Face ID / polkit) — the password-fallback bar, in its
    // own window so its input + click targets work (the island can't hold
    // keyboard focus). The PolkitAgent lives in island/AuthState.qml; this
    // replaces the old notifications/PolkitPill.qml.
    AuthBar {}

    IpcHandler {
        target: "island"
        function hide()   { IslandState.hidden = !IslandState.hidden }
        // Super+A — toggle the weather panel. From another mode this collapses
        // it back to the notch and re-expands as weather (IslandState.requestMode).
        function expand() {
            if (IslandState.deferForAuth("panel", () => expand())) return;   // Face ID first, then this
            if (IslandState.absorbActive) return;
            IslandState.requestMode(IslandState.mode === "weather" ? IslandState._exitTarget() : "weather");
        }
        // Super+W — per-monitor workspace glance (not absorb-gated: it's not
        // part of the mode machine at all, see WorkspaceState.qml/Island.qml's
        // wsGlanceHost).
        function workspaces() { WorkspaceState.toggle() }
        // Super+Shift+W — full all-workspaces overview (pin/unpin the
        // workspace-tabs stadium; Island watches the flag, same as before).
        function workspacesOverview() {
            if (IslandState.deferForAuth("panel", () => workspacesOverview())) return;
            if (!IslandState.absorbActive) WorkspaceState.toggleOverview();
        }
        // Super+C — the calendar, its own panel (island "calendar" mode), independent of the weather
        // panel; pressing it again closes it. A tap on the weather panel's date strip opens it too.
        function calendar() {
            if (IslandState.deferForAuth("panel", () => calendar())) return;
            if (CalState.open && CalState.page === 0) CalState.close();
            else if (CalState.open || !IslandState.absorbActive) CalState.show(0);       // from the task page it slides back to the calendar
        }
        // Super+B — swap the base notch content between the clock
        // and a battery icon+percentage meter (island/BatteryMeter.qml).
        function battery() { IslandState.toggleBaseBattery() }
    }

    // Island auth mode — IPC test / manual driver (the real flow is the
    // PolkitAgent in island/AuthState.qml). succeed/fail no-op a live request.
    IpcHandler {
        target: "auth"
        function scan()    { if (!IslandState.absorbActive) AuthState.scan() }
        function succeed() { AuthState.succeed() }
        function fail()    { AuthState.fail() }
        function password(){ AuthState.toPassword() }
        function cancel()  { AuthState.cancel() }
        function reset()   { AuthState.reset() }
    }

    // Backdrop for the expanded island panel. Full-screen on the Top layer (the
    // island itself is Overlay, above this), so a click anywhere outside the
    // panel — or Esc — collapses it, while the island keeps a top-only anchored
    // surface whose exclusiveZone actually pushes the window down.
    // Per-screen (multi-monitor) so it maps on whichever screen is actually
    // showing the expanded content — only ever the focused one, since that's
    // the only screen IslandState.expanded can mean anything on.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            visible: (IslandState.expanded || NetState.open || IslandState.mode === "workspace") && IslandState.focusedScreenName === modelData.name
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "qs-island-scrim"
            // While the launcher is open, LauncherInputCapture.qml holds
            // Exclusive focus (it needs real typing) — this scrim gives up its
            // own OnDemand claim then, so the two surfaces never both ask for
            // it. Escape is handled by that window's TextInput in that case.
            WlrLayershell.keyboardFocus: (visible && !LauncherState.open) ? WlrKeyboardFocus.OnDemand
                                                                          : WlrKeyboardFocus.None
            Item {
                anchors.fill: parent
                focus: visible && !LauncherState.open
                // the calendar drill-down eats the first dismiss — steps back to
                // the weather panel; a second one closes the panel itself.
                // (Media's own MediaState.pinned/Hyprland-submap cleanup on the
                // way out is handled centrally in IslandState.qml's requestMode().)
                function _dismiss() {
                    if (NetState.open) NetState.close();                                   // the network glance: Esc or a click away
                    else if (IslandState.mode === "workspace") WorkspaceState.overviewOpen = false;
                    else if (IslandState.mode === "timer" && TimerState.page === 1 && AlarmState.back()) { }     // a ringing alarm snoozes; out of its form
                    else if (IslandState.mode === "timer" && TimerState.page === 0 && TimerState.ringing) TimerState.stop();     // Esc silences a ringing timer
                    else if (IslandState.mode === "power" && PowerState.armed !== "") PowerState.armed = "";
                    else if (IslandState.mode === "timer" && TimerState.cancelAsk) TimerState.cancelAsk = false;
                    else if (NotifCenterState.armed || NotifCenterState.askClear) NotifCenterState.cancel();
                    else if (ShelfState.armed) ShelfState.cancel();
                    else if (IslandState.mode === "shelf" && ShelfState.back()) { }          // out of a folder, or off Clear all
                    else if (IslandState.mode === "notifs" && NotifCenterState.back()) { }   // inside a stack: back to the overview
                    else if (TasksState.menuOpen || TasksState.filterOpen || TasksState.doneOpen || TasksState.addListOpen || TasksState.addParentOpen) { TasksState.menuOpen = false; TasksState.filterOpen = false; TasksState.doneOpen = false; TasksState.addListOpen = false; TasksState.addParentOpen = false; }
                    else if (CalendarState.dayDelArmed) CalendarState.dayDelCancel();
                    else if (CalendarState.evCalOpen) CalendarState.evCalOpen = false;
                    else if (CalendarState.evTimeOpen) CalendarState.evTimeOpen = false;
                    else if (CalendarState.evAddOpen) CalendarState.evAddOpen = false;
                    else if (TasksState.delArmed) TasksState.delCancel();
                    else if (TasksState.searchOpen) TasksState.searchOpen = false;
                    else if (TasksState.pickingDate) TasksState.pickingDate = false;
                    else if (TasksState.addOpen) TasksState.addOpen = false;
                    else if (CalState.dayKey !== "") CalState.dayKey = "";
                    else if (CalState.searchOpen) CalState.searchOpen = false;
                    else if (CalState.open) CalState.open = false;
                    else if (MediaState.outputsOpen) MediaState.outputsOpen = false;   // the output list steps back to the player
                    else IslandState.requestMode(IslandState._exitTarget());
                }
                Keys.onEscapePressed: _dismiss()
                property int _repeatN: 0                       // timer dial: repeats of the held Left / Right
                Keys.onReleased: (event) => { if (!event.isAutoRepeat) _repeatN = 0; }
                // Notification center keyboard: Up/Down select, Delete arms the
                // delete-confirm, Enter commits it (Esc cancels, above).
                Keys.onPressed: (event) => {
                    // Workspace overview: Left / Right, A / D or Tab pick a workspace, Enter goes there, 1 to 0 go straight to one
                    if (IslandState.mode === "workspace") {
                        const wk = event.key;
                        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
                        if (wk === Qt.Key_Left || wk === Qt.Key_A || wk === Qt.Key_Backtab || (wk === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) WorkspaceState.step(-1);
                        else if (wk === Qt.Key_Right || wk === Qt.Key_D || wk === Qt.Key_Tab) WorkspaceState.step(1);
                        else if (wk === Qt.Key_Return || wk === Qt.Key_Enter) { if (!event.isAutoRepeat) WorkspaceState.go(WorkspaceState.pick); }
                        else if (wk >= Qt.Key_0 && wk <= Qt.Key_9) WorkspaceState.go(wk === Qt.Key_0 ? 10 : wk - Qt.Key_0);
                        else return;
                        event.accepted = true;
                        return;
                    }
                    // Power menu: its letters are Hyprland binds (the powermenu submap); Enter confirms an armed restart or power off
                    if (IslandState.mode === "power") {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat && PowerState.confirm()) event.accepted = true;
                        return;
                    }
                    // Timer: Left/Right set the minutes, faster the longer they are held (Shift: five times as many),
                    // Up/Down 10, Tab / Shift+Tab pick a mode in the top row (Pomodoro, 25m, 5m, 15m), Enter starts it, P starts a Pomodoro; while it runs: Enter or Space pause /
                    // resume, Tab / Shift+Tab pick Pause, Reset, Cancel, -1m or +1m and Enter does it (with none picked it pauses and
                    // resumes), Left / Right take or add a minute (Shift: five), R resets, Delete or Backspace cancel (Enter confirms);
                    // ringing: Space adds a minute, Delete or Backspace stop
                    // Calendar panel (two pages: Right goes to the tasks, Left back to the calendar). Calendar page: J / L
                    // page the months. Task page: Tab picks the view name, completed or filter button and Enter opens its menu;
                    // J / L cycle All tasks / each list.
                    if (CalState.open && IslandState.mode === "calendar") {
                        if (GoogleAuth.needed && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
                            // Google no longer accepts the sign-in and the "Sign in" pill shows: Enter signs in again (the browser opens)
                            if (!event.isAutoRepeat) GoogleAuth.signIn();
                            event.accepted = true;
                            return;
                        }
                        if (CalState.page === 0) {
                            if (CalState.dayKey !== "" && CalendarState.evAddOpen && !CalState.dayTasks) {
                                // the add-event form: Tab / Shift+Tab move between the name, the calendar, the time icon and all day; Enter
                                // saves from the name, opens the calendar menu on the calendar, the time-range picker on the time icon, toggles
                                // all day; Left / Right change the calendar and all day; printable keys type into the name; Esc cancels.
                                // The calendar menu: Up / Down, Enter picks. The time picker: Left / Right 15 minutes, Up / Down an hour, Tab
                                // switches the start and end carets, Enter or Esc returns
                                const ek = event.key, et = event.text, ef = CalendarState.evField;
                                const typed = et.length > 0 && et.charCodeAt(0) >= 32 && et.charCodeAt(0) !== 127
                                              && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
                                if (CalendarState.evCalOpen) {
                                    if (ek === Qt.Key_Up) CalendarState.evCalMove(-1);
                                    else if (ek === Qt.Key_Down) CalendarState.evCalMove(1);
                                    else if (ek === Qt.Key_Return || ek === Qt.Key_Enter) CalendarState.evCalPick();
                                    else return;
                                }
                                else if (CalendarState.evTimeOpen) {
                                    if (ek === Qt.Key_Left) CalendarState.evTimeMove(-15);
                                    else if (ek === Qt.Key_Right) CalendarState.evTimeMove(15);
                                    else if (ek === Qt.Key_Up) CalendarState.evTimeMove(60);
                                    else if (ek === Qt.Key_Down) CalendarState.evTimeMove(-60);
                                    else if (ek === Qt.Key_Tab || ek === Qt.Key_Backtab) CalendarState.evTimeEdge = 1 - CalendarState.evTimeEdge;
                                    else if (ek === Qt.Key_Return || ek === Qt.Key_Enter) CalendarState.evTimeOpen = false;
                                    else return;
                                }
                                else if (ek === Qt.Key_Return || ek === Qt.Key_Enter) {
                                    if (ef === 0 || ef === 5) CalendarState.evCommit();
                                    else if (ef === 1) CalendarState.evCalOpen = true;
                                    else if (ef === 2) CalendarState.evTimeOpen = true;
                                    else if (ef === 4) CalendarState.evAddOpen = false;
                                    else CalendarState.evCycle(1);
                                }
                                else if (ek === Qt.Key_Tab) CalendarState.evField = (ef + ((event.modifiers & Qt.ShiftModifier) ? 5 : 1)) % 6;
                                else if (ek === Qt.Key_Backtab) CalendarState.evField = (ef + 5) % 6;
                                else if ((ef === 1 || ef === 3) && (ek === Qt.Key_Left || ek === Qt.Key_Up)) CalendarState.evCycle(-1);
                                else if ((ef === 1 || ef === 3) && (ek === Qt.Key_Right || ek === Qt.Key_Down)) CalendarState.evCycle(1);
                                else if (ef === 0 && EditKeys.edit(CalendarState, "evText", "evTextSel", event)) { }      // typing, Ctrl+A / Backspace / W / U / C / X / V
                                else return;
                            }
                            else if (CalState.dayKey !== "") {
                                // a day: Left / Right (or Tab) switch between its events and its tasks; on the events Up / Down select an
                                // event, Backspace or Delete arms its deletion (Enter confirms, Esc cancels), N adds an event
                                // Tab on the events selects the add-event button (Enter opens the form); Tab on the tasks goes to the events
                                if (CalendarState.dayDelArmed && !CalState.dayTasks && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) CalendarState.dayDelCommit();
                                else if (!CalState.dayTasks && CalendarState.dayPlusSel && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) CalendarState.evAddOpen = true;
                                else if (event.key === Qt.Key_Left) CalState.dayTasks = false;
                                else if (event.key === Qt.Key_Right) CalState.dayTasks = true;
                                else if (event.key === Qt.Key_Tab) { if (CalState.dayTasks) CalState.dayTasks = false; else { CalendarState.dayDelArmed = false; CalendarState.dayPlusSel = !CalendarState.dayPlusSel; } }
                                else if (!CalState.dayTasks && event.key === Qt.Key_Up) CalendarState.dayRowMove(-1);
                                else if (!CalState.dayTasks && event.key === Qt.Key_Down) CalendarState.dayRowMove(1);
                                else if (!CalState.dayTasks && (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete)) CalendarState.dayDelArm();
                                else if (!CalState.dayTasks && event.key === Qt.Key_N) CalendarState.evAddOpen = true;
                                else return;
                            }
                            else if (CalState.searchOpen) {
                                // event search: typing filters, Up / Down pick a result, Enter opens its day, Esc closes
                                const sk = event.key;
                                if (sk === Qt.Key_Up) CalendarState.searchMove(-1);
                                else if (sk === Qt.Key_Down) CalendarState.searchMove(1);
                                else if (sk === Qt.Key_Return || sk === Qt.Key_Enter) CalendarState.searchEnter();
                                else if (EditKeys.edit(CalendarState, "searchText", "searchTextSel", event)) { }
                                else return;
                            }
                            else if (event.key === Qt.Key_Comma) {             // , to the events, . to the dates
                                CalState.toAgenda();
                                if (CalendarState.agendaSel < 0) CalendarState.agendaMove(1);      // show where the keys are now
                            }
                            else if (event.key === Qt.Key_Period) CalState.toGrid();
                            else if (event.key === Qt.Key_Tab) CalState.tabFocus((event.modifiers & Qt.ShiftModifier) ? -1 : 1);   // agenda, search, month grid
                            else if (event.key === Qt.Key_Backtab) CalState.tabFocus(-1);
                            else if (CalState.searchPick) {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) CalState.openSearch();
                                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) CalState.searchPick = false;
                                else return;
                            }
                            else if (CalState.gridFocus) {
                                // the month grid has the focus: W / S (or Up / Down) a week up or down, A / D a day left or right, J / L a
                                // month, Enter opens that date
                                if (event.key === Qt.Key_W || event.key === Qt.Key_Up) CalState.gridMove(-7);
                                else if (event.key === Qt.Key_S || event.key === Qt.Key_Down) CalState.gridMove(7);
                                else if (event.key === Qt.Key_A) CalState.gridMove(-1);
                                else if (event.key === Qt.Key_D) CalState.gridMove(1);
                                else if (event.key === Qt.Key_J) CalState.gridMonth(-1);
                                else if (event.key === Qt.Key_L) CalState.gridMonth(1);
                                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) CalState.gridEnter();
                                else if (event.key === Qt.Key_Right) CalState.page = 1;
                                else return;
                            }
                            else if (event.key === Qt.Key_Up) CalendarState.agendaMove(-1);          // the agenda has the focus: Up / Down step through today's events
                            else if (event.key === Qt.Key_Down) CalendarState.agendaMove(1);
                            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && CalendarState.agendaSel >= 0) CalState.openDay(TasksState.keyOf(new Date()));
                            else if (event.key === Qt.Key_J) CalState.monthOffset -= 1;
                            else if (event.key === Qt.Key_L) CalState.monthOffset += 1;
                            else if (event.key === Qt.Key_Right) CalState.page = 1;
                            else return;
                        } else if (TasksState.pickingDate) {
                            // the due-date calendar: arrows move a day / a week, J / L a month, Enter picks, Backspace clears, Esc goes back
                            const pk = event.key;
                            if (pk === Qt.Key_Left) TasksState.pickMove(-1);
                            else if (pk === Qt.Key_Right) TasksState.pickMove(1);
                            else if (pk === Qt.Key_Up) TasksState.pickMove(-7);
                            else if (pk === Qt.Key_Down) TasksState.pickMove(7);
                            else if (pk === Qt.Key_J) TasksState.pickMonthStep(-1);
                            else if (pk === Qt.Key_L) TasksState.pickMonthStep(1);
                            else if (pk === Qt.Key_Return || pk === Qt.Key_Enter) TasksState.pickCommit();
                            else if (pk === Qt.Key_Backspace) TasksState.pickClear();
                            else return;
                        } else if (TasksState.addListOpen || TasksState.addParentOpen) {
                            // the list / subtask-of drop-down of the add form: Up / Down move, Enter picks, Esc closes; in the subtask-of
                            // picker printable keys type into its search bar and Backspace removes
                            const dk = event.key, dt = event.text;
                            if (dk === Qt.Key_Up) TasksState.dropMove(-1);
                            else if (dk === Qt.Key_Down) TasksState.dropMove(1);
                            else if (dk === Qt.Key_Return || dk === Qt.Key_Enter) TasksState.dropPick();
                            else if (TasksState.addParentOpen && EditKeys.edit(TasksState, "addSearch", "addSearchSel", event)) { }
                            else return;
                        } else if (TasksState.addOpen) {
                            // the add-task form: Tab / Shift+Tab move between the name, the list token, the subtask-of token, the due-date
                            // icon and the repeat icon. Enter saves from the name, opens the list / subtask-of drop-down on its token, opens
                            // the calendar on the date, cycles repeat (none, daily, weekly); on the due date Left / Right move a day, Up / Down
                            // a week; Backspace clears; printable keys type into the name; Esc cancels
                            const ak = event.key, at = event.text, af = TasksState.addField;
                            const typed = at.length > 0 && at.charCodeAt(0) >= 32 && at.charCodeAt(0) !== 127
                                          && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
                            if (ak === Qt.Key_Return || ak === Qt.Key_Enter) {
                                if (af === 0 || af === 6) TasksState.addCommit();
                                else if (af === 5) TasksState.addOpen = false;
                                else if (af === 1) TasksState.addListOpen = true;
                                else if (af === 2) TasksState.addParentOpen = true;
                                else if (af === 3) TasksState.pickOpen();
                                else TasksState.addCycle(1);
                            }
                            else if (ak === Qt.Key_Tab) TasksState.addTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                            else if (ak === Qt.Key_Backtab) TasksState.addTab(-1);
                            else if (af === 3 && (ak === Qt.Key_Left || ak === Qt.Key_Right)) TasksState.addCycle(ak === Qt.Key_Right ? 1 : -1, 1);
                            else if (af === 3 && (ak === Qt.Key_Up || ak === Qt.Key_Down)) TasksState.addCycle(ak === Qt.Key_Down ? 1 : -1, 7);
                            else if (af === 4 && (ak === Qt.Key_Left || ak === Qt.Key_Up)) TasksState.addCycle(-1);
                            else if (af === 4 && (ak === Qt.Key_Right || ak === Qt.Key_Down)) TasksState.addCycle(1);
                            else if (af === 0 && EditKeys.edit(TasksState, "addText", "addTextSel", event)) { }
                            else if (ak === Qt.Key_Backspace) {
                                if (af === 0) TasksState.addText = TasksState.addText.slice(0, -1);
                                else if (af === 2) TasksState.addParentId = "";
                                else if (af === 3) TasksState.addDateOff = -1;
                                else if (af === 4) TasksState.addRepeat = 0;
                                else return;
                            }
                            else if (typed && af === 0) TasksState.addText += at;
                            else return;
                        } else if (event.key === Qt.Key_Tab) TasksState.headTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                        else if (event.key === Qt.Key_Backtab) TasksState.headTab(-1);
                        else if (TasksState.dropOpen) {
                            // a drop-down is open (view, completed or filter): Up / Down move, Enter picks, Esc closes
                            if (event.key === Qt.Key_Up) TasksState.dropMove(-1);
                            else if (event.key === Qt.Key_Down) TasksState.dropMove(1);
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) TasksState.dropPick();
                            else return;
                        } else {
                            // the task rows: Up / Down select a row, Backspace or Delete arms its deletion (Enter confirms, Esc cancels)
                            if (TasksState.searchOpen) {
                                // searching: printable keys type into the bar, Backspace removes, Up / Down select a result, Delete arms
                                // the selected one's deletion, Esc closes the bar
                                const sk = event.key, st = event.text;
                                if (TasksState.delArmed && (sk === Qt.Key_Return || sk === Qt.Key_Enter)) TasksState.delCommit();
                                else if (sk === Qt.Key_Return || sk === Qt.Key_Enter) {      // Enter edits the selected result, Ctrl+Enter completes it
                                    if (!event.isAutoRepeat) { if (event.modifiers & Qt.ControlModifier) TasksState.rowEnter(); else TasksState.rowEdit(); }
                                }
                                else if (sk === Qt.Key_Up) TasksState.rowMove(-1);
                                else if (sk === Qt.Key_Down) TasksState.rowMove(1);
                                else if (sk === Qt.Key_Delete) TasksState.delArm();
                                else if (EditKeys.edit(TasksState, "searchText", "searchTextSel", event)) { }
                                else return;
                            }
                            else if (TasksState.delArmed) {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) TasksState.delCommit();
                                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) TasksState.rowMove(event.key === Qt.Key_Down ? 1 : -1);
                                else return;
                            }
                            else if (event.key === Qt.Key_Up) TasksState.rowMove(-1);
                            else if (event.key === Qt.Key_Down) TasksState.rowMove(1);
                            else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) TasksState.delArm();
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                // on a header button (picked with Tab) it opens it; on a selected task, Enter opens it to edit (name,
                                // date, repeat, subtask of), Ctrl+Enter completes it and its subtasks (a held key does nothing more),
                                // Shift+Enter goes into the subtasks and back
                                if (TasksState.headSel > 0) TasksState.headEnter();
                                else if (event.isAutoRepeat) { }
                                else if (event.modifiers & Qt.ControlModifier) TasksState.rowEnter();
                                else if (event.modifiers & Qt.ShiftModifier) TasksState.rowShiftEnter();
                                else TasksState.rowEdit();
                            }
                            else if (event.key === Qt.Key_J) TasksState.cycle(-1);
                            else if (event.key === Qt.Key_L) TasksState.cycle(1);
                            else if (event.key === Qt.Key_Left) CalState.page = 0;
                            else return;
                        }
                        event.accepted = true;
                        return;
                    }
                    // Network glance: Tab / Shift+Tab pick Wi-Fi, VPN or Do Not Disturb, Enter does the picked one
                    if (NetState.open && IslandState.mode === "base") {
                        const nk = event.key, nbig = (event.modifiers & Qt.ShiftModifier) !== 0;
                        if (nk === Qt.Key_Tab) NetState.cycle(nbig ? -1 : 1);
                        else if (nk === Qt.Key_Backtab) NetState.cycle(-1);
                        else if (nk === Qt.Key_Return || nk === Qt.Key_Enter) NetState.activate();
                        else return;
                        event.accepted = true;
                        return;
                    }
                    if (IslandState.mode === "timer") {
                        const k = event.key, big = (event.modifiers & Qt.ShiftModifier) !== 0;
                        const enter = k === Qt.Key_Return || k === Qt.Key_Enter;
                        // two pages, timer and alarms: Left / Right, or , and . (a ringing alarm and the alarm's label keep them).
                        // On the timer page W A S D do what the arrows did
                        const sideArrow = !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && (k === Qt.Key_Left || k === Qt.Key_Right);
                        if ((sideArrow || k === Qt.Key_Comma || k === Qt.Key_Period) && !(TimerState.page === 1 && AlarmState.holdsKeys)) {
                            TimerState.cancelAsk = false;
                            TimerState.page = (k === Qt.Key_Right || k === Qt.Key_Period) ? 1 : 0;
                            event.accepted = true;
                            return;
                        }
                        if (TimerState.page === 1) { if (AlarmState.key(event)) event.accepted = true; return; }
                        const way = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) ? k : TimerState.arrow(k);
                        if (TimerState.ringing) {
                            // ringing: Enter does the picked button (Stop when none is picked), Tab picks Stop, +1m or Reset, Space and Delete stop it
                            if (enter) TimerState.activateRing();
                            else if (k === Qt.Key_Tab) TimerState.cycleRing(big ? -1 : 1);
                            else if (k === Qt.Key_Backtab) TimerState.cycleRing(-1);
                            else if (k === Qt.Key_Space) { if (!event.isAutoRepeat) TimerState.snooze(); }     // as on a ringing alarm
                            else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) TimerState.stop();
                            else return;
                        } else if (TimerState.phase === "idle") {
                            if (way === Qt.Key_Left || way === Qt.Key_Right) {
                                // a fresh press moves one minute; held, the repeats speed up: 1, 2, 3, then 5 at a time
                                _repeatN = event.isAutoRepeat ? _repeatN + 1 : 0;
                                const step = (_repeatN < 8 ? 1 : _repeatN < 20 ? 2 : _repeatN < 36 ? 3 : 5) * (big ? 5 : 1);
                                TimerState.adjust(way === Qt.Key_Right ? step : -step);
                            }
                            else if (way === Qt.Key_Up)    TimerState.adjust(10);
                            else if (way === Qt.Key_Down)  TimerState.adjust(-10);
                            else if (k === Qt.Key_Tab) TimerState.cycleMode(big ? -1 : 1);     // Shift+Tab may arrive as Tab with Shift or as Backtab
                            else if (k === Qt.Key_Backtab) TimerState.cycleMode(-1);
                            else if (enter) { TimerState.startSelected(); TimerState.tuck(); }
                            else if (k === Qt.Key_P) { TimerState.startPomodoro(); TimerState.tuck(); }
                            else return;
                        } else {
                            if (TimerState.cancelAsk) {          // Enter cancels the timer; any other key leaves the question (and does its job)
                                if (enter) { if (!event.isAutoRepeat) TimerState.cancel(); event.accepted = true; return; }
                                if (k === Qt.Key_Delete || k === Qt.Key_Backspace) { event.accepted = true; return; }
                                TimerState.cancelAsk = false;
                            }
                            if (k === Qt.Key_Space) TimerState.toggleRun();
                            else if (enter) TimerState.activateRun();
                            else if (k === Qt.Key_Tab) TimerState.cycleRun(big ? -1 : 1);
                            else if (k === Qt.Key_Backtab) TimerState.cycleRun(-1);
                            else if (way === Qt.Key_Left)  TimerState.addSeconds(big ? -300 : -60);
                            else if (way === Qt.Key_Right) TimerState.addSeconds(big ? 300 : 60);
                            else if (k === Qt.Key_R)     TimerState.reset();
                            else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) TimerState.askCancel();
                            else return;
                        }
                        event.accepted = true;
                        return;
                    }
                    // Super+A panel: Tab / Shift+Tab pick the Wi-Fi, VPN or DND icon beside the time, Enter does the picked one
                    if (IslandState.mode === "weather") {
                        if (event.key === Qt.Key_Tab) NetState.paneTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                        else if (event.key === Qt.Key_Backtab) NetState.paneTab(-1);
                        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && NetState.paneSel > 0) NetState.activate(NetState.paneSel);
                        else return;
                        event.accepted = true;
                        return;
                    }
                    // File shelf: among the folders Left / Right or Tab pick one (Tab also reaches Clear all) and Enter opens
                    // it; inside, Up / Down pick a file and Left goes back. Backspace arms removing the pick from the shelf
                    // (inside a folder, Ctrl+Backspace the whole folder), Enter confirms
                    if (IslandState.mode === "shelf") {
                        if (event.key === Qt.Key_Up) ShelfState.moveSel(-1);
                        else if (event.key === Qt.Key_Down) ShelfState.moveSel(1);
                        else if (event.key === Qt.Key_Left) ShelfState.move(-1);
                        else if (event.key === Qt.Key_Right) ShelfState.move(1);
                        else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) ShelfState.cycle(-1);
                        else if (event.key === Qt.Key_Tab) ShelfState.cycle(1);
                        else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) ShelfState.arm((event.modifiers & Qt.ControlModifier) !== 0);
                        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier)) ShelfState.openConvert();     // the file's conversions
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) ShelfState.enter();
                        else return;
                        event.accepted = true;
                        return;
                    }
                    if (IslandState.mode !== "notifs") return;
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) NotifCenterState.tabStep(event.key === Qt.Key_Backtab ? -1 : 1);     // Read all, the clear-all bins
                    else if (event.key === Qt.Key_Up)   NotifCenterState.move(-1);
                    else if (event.key === Qt.Key_Down) NotifCenterState.move(1);
                    else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) { if (event.modifiers & Qt.ControlModifier) NotifCenterState.armAll(); else NotifCenterState.arm(); }      // Backspace acts as Delete
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) NotifCenterState.enter();
                    else return;
                    event.accepted = true;
                }
                TapHandler {
                    onTapped: if (IslandState.mode !== "shelf") parent._dismiss()      // a click away leaves the file shelf open
                }
            }
        }
    }

    // Cursor locator — single full-screen overlay, same pattern as
    // BatteryAlert. Trigger: qs ipc call cursor find
    CursorLocator {}

    // Decorative rounded screen corners — permanently mapped, purely
    // visual, matches the notch's own black fill (osd/ScreenCorners.qml).
    ScreenCorners {}

    // Notification daemon (via Notifs singleton) — toasts render in the
    // island's own "notif" mode (island/NotifToast.qml). No history panel
    // (the author: "I don't even want a notification panel" — removed 2026-09-12).
    // No left calendar/tasks bubble either any more — Super+C now opens the
    // island's own month calendar (island/AgendaView.qml, the "calendar"
    // function below) instead of the old Google-synced LeftCenter panel.

    // Polkit auth is now the island's `auth` mode — AuthBar {} above + the
    // PolkitAgent in island/AuthState.qml. (notifications/PolkitPill.qml retired.)

    // Battery alerts → desktop notifications: ≤5 % low · ≥80 % health · 100 % full.
    BatteryAlert {}

    // QuickShell lock screen (hyprlock replacement). Lock via:  qs ipc call lock lock
    Lock { id: lockScreen }
    Binding { target: Notifs; property: "lockHold"; value: lockScreen.holdNotifs }
    Binding { target: OsdState; property: "lockHold"; value: lockScreen.holdNotifs }

    // Media player toast controls — the only thing left under this target
    // now that the old bar (BarState.qml and everything it drove: workspace-
    // number toggle, pill disperse, battery/clock level cycling, the modal
    // action-center nav) is gone. Kept as "bar" rather than renamed, since
    // that's still what the author's fish aliases / muscle memory might expect —
    // rename later if it's ever confusing.
    IpcHandler {
        target: "bar"
        function media() {                                   // Super+P — pin/collapse the media player
            if (IslandState.deferForAuth("panel", () => media())) return;
            MediaState.toggle();
        }
        // Up/Down while the toast is open (mediaplayer submap) — cycle which
        // player it shows, when more than one exists. No-op with 0/1 players.
        function mediaNext()     { MediaState.selectNext() }
        function mediastate(): string { return "index=" + MediaState.index + " count=" + MediaState.count + " accent=" + MediaState.artAccent + " color=" + MediaState.artColor + " art=" + String(MediaState.artUrl).slice(0, 50); }      // for testing
        function mediaPrevious() { MediaState.selectPrevious() }
    }

    // No history panel any more (removed 2026-09-12) — just the manual
    // dismiss escape hatch for the live toast, mainly useful for testing a
    // persistent one without waiting for a real trigger to clear it.
    IpcHandler {
        target: "notifs"
        function dismiss() { Notifs.flashDismiss() }
        function dnd() { Notifs.dnd = !Notifs.dnd }
        function status(): string { return "dnd=" + Notifs.dnd + " mode=" + Notifs.notifyMode + " history=" + Notifs.history.length }
    }

    // External lock trigger (keybind / hypridle):  qs ipc call lock lock
    IpcHandler {
        target: "lock"
        // immediate (hypridle, lid, before sleep); a no-op while the screen is already locked, so the last-moment lock before a suspend does
        // not restart the veil the power menu's sleep has just drawn. During a sweep it still locks at once (a lid closing mid-sweep)
        function lock() { if (!lockScreen.locked) lockScreen.doLock(false) }
        function lockSmooth() { lockScreen.lockSmooth() }         // Super+L / power menu: screenshot first, blur fades in
        function unlock() { lockScreen.forceUnlock() }   // escape hatch if auth misbehaves
        function isLocked(): bool { return lockScreen.locked }
        // hypridle's after_sleep_cmd — see lock/Lock.qml's reclaimFocus()
        // for why Enter/Space need this specifically after a real suspend.
        function refocus() { lockScreen.reclaimFocus() }
    }

    // Notification center — island "notifs" mode (island/NotifCenterView.qml).
    IpcHandler {
        target: "notifcenter"
        function toggle() { if (IslandState.deferForAuth("panel", () => toggle())) return; NotifCenterState.toggle(); }
        function open()   { if (IslandState.deferForAuth("panel", () => open())) return; NotifCenterState.open = true; }
        function close()  { NotifCenterState.close(); }
    }

    // Calendar panel, absolute open / close (Super+C toggles through `island calendar`); status prints the page and mode
    IpcHandler {
        target: "calendar"
        function tabfocus() { if (CalState.open && CalState.page === 0 && CalState.dayKey === "") CalState.tabFocus(1); }
        function search() { if (CalState.open && CalState.page === 0) CalState.openSearch(); }
        function searchtype(t: string) { if (CalState.searchOpen) CalendarState.searchText = t; }
        function searchmove(n: int) { CalendarState.searchMove(n); }
        function searchenter() { if (CalState.searchOpen) CalendarState.searchEnter(); }
        function searchstatus(): string { return "open=" + CalState.searchOpen + " loaded=" + CalendarState.searchLoaded + " error=" + CalendarState.searchError + " all=" + CalendarState.searchAll.length + " results=" + CalendarState.searchResults.length + " sel=" + CalendarState.searchSel + " day=" + CalState.dayKey + " daySel=" + (CalendarState.daySelKey !== ""); }
        function open()  { if (!IslandState.absorbActive) CalState.show(0); }
        function close() { CalState.close(); }
        function day(key: string) { if (!IslandState.absorbActive) CalState.openDay(key); }      // "YYYY-MM-DD"
        function daytab() { if (CalState.dayKey !== "") CalState.dayTasks = !CalState.dayTasks; }
        // the Google sign-in prompt, for testing without touching Google: authreport feeds an answer as gcontrol would give it (a list or
        // {"error":"auth"}), authphase sets the button's state ("", "waiting", "failed"), authstate says what it is
        function authreport(json: string) { GoogleAuth.report(JSON.parse(json)); }
        function authphase(p: string) { GoogleAuth.phase = p; }
        function authpreview(on: bool) { GoogleAuth.setPreview(on); }      // holds the pill until `authpreview false`
        function authstate(): string { return "needed=" + GoogleAuth.needed + " phase=" + GoogleAuth.phase + " url=" + GoogleAuth.url; }
        function status(): string { return "day=" + CalState.dayKey + " open=" + CalState.open + " page=" + CalState.page + " mode=" + IslandState.mode + " toast=" + (Notifs.currentToast ? Notifs.currentToast.summary : "none"); }
    }

    // Network glance (no key now): the base notch widens with the signal bars and the Proton VPN shield, until pressed again (island/NetState.qml).
    IpcHandler {
        target: "net"
        function toggle() { if (NetState.open || !IslandState.absorbActive) NetState.toggle(); }
        function vpn()    { NetState.activate(2); }
        function wifi()   { NetState.activate(1); }
        function dnd()    { NetState.activate(3); }
        function tab()    { NetState.cycle(1); }
        function status(): string { return "bars=" + NetState.bars + " vpnOn=" + NetState.vpnOn + " open=" + NetState.open + " sel=" + NetState.sel + " dnd=" + Notifs.dnd; }
    }

    // File shelf — Super+Shift+F, island "shelf" mode: takes the files on the clipboard and lists them.
    IpcHandler {
        target: "shelf"
        function toggle() {
            if (IslandState.deferForAuth("panel", () => toggle())) return;
            if (ShelfState.open || !IslandState.absorbActive) ShelfState.toggle();
        }
        function close()  { ShelfState.close(); }
        function move(n: int) { ShelfState.move(n); }
        function clearAsk() { ShelfState.armClear(); }
        function removeAsk() { ShelfState.arm(false); }
        function open_()    { if (!ShelfState.inside) ShelfState.enter(); }      // into the picked folder only: never copies
        function back()     { ShelfState.back(); }
        function confirm()  { ShelfState.commit(); }
        function convert() { ShelfState.openConvert(); }          // Shift+Enter
        function convrun()  { ShelfState.convEnter(); }
        function convmove(n: int) { ShelfState.convMove(n); }
        function status(): string { return "open=" + ShelfState.open + " added=" + ShelfState.added + " total=" + ShelfState.total + " tabs=" + ShelfState.groups.map(g => g.type + ":" + g.files.length).join(",") + " tab=" + ShelfState.tab + " inside=" + ShelfState.inside + " onClear=" + ShelfState.onClear + " sel=" + ShelfState.sel + " armed=" + (ShelfState.armKind || "no") + " error=" + ShelfState.error + " conv=" + ShelfState.converting + " cacts=" + ShelfState.convActions.map(a => a.output + (a.missing ? "!" : "")).join(",") + " csel=" + ShelfState.convSel + " cbusy=" + ShelfState.convBusy + " cres=" + (ShelfState.convResult ? (ShelfState.convResult.ok ? "ok:" + ShelfState.convResult.path : "err") : "") + " convexts=" + Object.keys(ShelfState.convExts).length; }
    }

    // Timer — Super+Shift+C, island "timer" mode (island/TimerView.qml). start(m) sets the minutes and starts.
    IpcHandler {
        target: "timer"
        function toggle() {
            if (IslandState.deferForAuth("panel", () => toggle())) return;
            if (TimerState.open || !IslandState.absorbActive) TimerState.toggle();
        }
        function open() {
            if (IslandState.deferForAuth("panel", () => open())) return;
            if (!IslandState.absorbActive) TimerState.show();
        }
        function close()  { TimerState.close(); }
        function start(minutes: int) { TimerState.setMinutes(minutes); TimerState.start(); }
        function pause()  { TimerState.pause(); }
        function resume() { TimerState.resume(); }
        function cancel() { TimerState.cancel(); }
        function status(): string { return TimerState.phase + " runSel=" + TimerState.runSel + " left=" + Math.round(TimerState.leftSec) + " total=" + Math.round(TimerState.totalSec) + " start=" + Math.round(TimerState.startSec) + " panelH=" + TimerState.panelH + " over=" + Math.round(TimerState.overSec); }
    }

    // Alarms — Super+Shift+A, the timer panel's second page (island/AlarmView.qml).
    IpcHandler {
        target: "alarm"
        function toggle() {
            if (IslandState.deferForAuth("panel", () => toggle())) return;
            if (TimerState.open || !IslandState.absorbActive) AlarmState.toggle();
        }
        function open() {
            if (IslandState.deferForAuth("panel", () => open())) return;
            if (!IslandState.absorbActive) AlarmState.show();
        }
        function close()  { TimerState.close(); }
        function snooze() { AlarmState.snooze(); }
        function stop()   { AlarmState.stop(); }
        function status(): string { return "view=" + AlarmState.view + " count=" + AlarmState.alarms.length + " sel=" + AlarmState.sel + " ringing=" + AlarmState.ringIds.length + " " + AlarmState.nextText; }
    }

    // Task list — Super+Shift+T, island "tasks" mode (island/TasksView.qml).
    IpcHandler {
        target: "tasks"
        function toggle() {
            if (IslandState.deferForAuth("panel", () => toggle())) return;
            if (TasksState.open || !IslandState.absorbActive) TasksState.toggle();
        }
        function open() {
            if (IslandState.deferForAuth("panel", () => open())) return;
            if (!IslandState.absorbActive) TasksState.show();
        }
        function close()  { TasksState.close(); }
        // the two drop-down menus (the funnel and the check buttons) and picking a row of the open one
        function view()   { if (TasksState.open) TasksState.menuOpen = !TasksState.menuOpen; }
        function tab()    { if (TasksState.open) TasksState.headTab(1); }
        function enter()  { if (TasksState.open) TasksState.headEnter(); }
        function filter() { if (TasksState.open) TasksState.filterOpen = !TasksState.filterOpen; }
        function add() { if (TasksState.open) TasksState.addOpen = !TasksState.addOpen; }
        // row selection and the delete confirm, for testing (rowsel n selects the n-th row, delarm arms it, delcancel cancels)
        function rowsel(i: int) { const a = TasksState.selectable; if (TasksState.open && a.length > i) { TasksState.delArmed = false; TasksState.selTid = a[i].tid; } }
        function delarm() { TasksState.delArm(); }
        function preview(i: int): string { const a = TasksState.selectable; if (!TasksState.open || a.length <= i) return ""; const id = a[i].tid; TasksState.previewDone(id); return id; }
        function previewundo(id: string) { TasksState.previewUndo(id); }
        function subtasks() { if (TasksState.open) TasksState.rowShiftEnter(); }                    // as Shift+Enter
        function formfield(n: int) { if (TasksState.addOpen) TasksState.addField = n; else if (CalendarState.evAddOpen) CalendarState.evField = n; }
        function pickmonth(n: int) { if (TasksState.pickingDate) TasksState.pickMonthStep(n); }
        // the day view's events, for testing: evadd opens the add form, evsel n selects the n-th event, evdelarm arms its delete, evdelcancel cancels
        function evadd() { if (CalState.dayKey !== "") CalendarState.evAddOpen = !CalendarState.evAddOpen; }
        function evsel(i: int) { const a = CalendarState.daySelectable; if (a.length > i) { CalendarState.dayDelArmed = false; CalendarState.daySelKey = a[i].key; } }
        function evdelarm() { CalendarState.dayDelArm(); }
        function panetab() { NetState.paneTab(1); }
        function plussel() { if (CalState.dayKey !== "") CalendarState.dayPlusSel = !CalendarState.dayPlusSel; }
        function gridfocus() { if (CalState.open && CalState.page === 0 && CalState.dayKey === "") CalState.gridToggle(); }
        function gridmove(n: int) { CalState.gridMove(n); }
        function evcal() { if (CalendarState.evAddOpen) CalendarState.evCalOpen = !CalendarState.evCalOpen; }
        function evtime() { if (CalendarState.evAddOpen) CalendarState.evTimeOpen = !CalendarState.evTimeOpen; }
        function evdelcancel() { CalendarState.dayDelCancel(); }
        function agendasel(i: int) { CalendarState.agendaSel = i; }
        function search(t: string) { if (!TasksState.open) return; TasksState.searchOpen = t !== "-"; if (t !== "" && t !== "-") TasksState.searchText = t; }      // "-" closes it
        // add-form pickers for testing: addpick 1 opens the list drop-down, 2 the subtask-of one, 0 closes them
        function addpick(n: int) { if (!TasksState.addOpen) return; TasksState.addListOpen = n === 1; TasksState.addParentOpen = n === 2; }
        function delcancel() { TasksState.delCancel(); }
        // editing, for testing: edit opens the selected task in the form (Enter), complete completes it (Ctrl+Enter), commit saves the form,
        // selid picks a row by its task's name, key sends a key to the name field through EditKeys (left right home end delete backspace
        // ctrl+a ctrl+left ctrl+right ctrl+backspace ctrl+u, or text:abc), formstate says what the form holds
        function edit() { if (TasksState.open) TasksState.rowEdit(); }
        function complete() { if (TasksState.open) TasksState.rowEnter(); }
        function commit() { if (TasksState.addOpen) TasksState.addCommit(); }
        function addcycle(d: int, step: int) { if (TasksState.addOpen) TasksState.addCycle(d, step); }
        function addtab(d: int) { if (TasksState.addOpen) TasksState.addTab(d); }
        function selid(name: string): string { const t = TasksState.tasks.find((x) => x.title === name); if (!t) return "none"; TasksState.delArmed = false; TasksState.selTid = t.id; return t.id; }
        function key(name: string) {
            if (!TasksState.addOpen) return;
            const ks = { left: Qt.Key_Left, right: Qt.Key_Right, home: Qt.Key_Home, end: Qt.Key_End, "delete": Qt.Key_Delete, backspace: Qt.Key_Backspace, a: Qt.Key_A, u: Qt.Key_U };
            let ev;
            if (name.indexOf("text:") === 0) ev = { key: 0, modifiers: 0, text: name.slice(5) };
            else {
                const parts = name.split("+"), k = parts.pop();
                ev = { key: ks[k], modifiers: parts.indexOf("ctrl") >= 0 ? Qt.ControlModifier : 0, text: "" };
            }
            EditKeys.edit(TasksState, "addText", "addTextSel", ev);
        }
        function formstate(): string { return "text=" + TasksState.addText + " cur=" + TasksState.addTextCur + " sel=" + TasksState.addTextSel + " field=" + TasksState.addField + " edit=" + TasksState.editId + " off=" + TasksState.addDateOff + " repeat=" + TasksState.addRepeat + " parent=" + TasksState.addParentId + " summary=" + TasksState.addSummary; }
        function pickdate() { if (TasksState.addOpen) { TasksState.addField = 1; if (TasksState.pickingDate) TasksState.pickingDate = false; else TasksState.pickOpen(); } }
        function expand(): string { const t = TasksState.tasks.find((x) => !x.done && TasksState.tasks.some((c) => !c.done && c.parent === x.id)); if (!t) return "none"; TasksState.toggleExpand(t.id); return t.title + " -> " + !!TasksState.expanded[t.id]; }      // first task with subtasks
        function done()   { if (TasksState.open) TasksState.doneOpen = !TasksState.doneOpen; }
        function pick(i: int) { if (TasksState.dropOpen) TasksState.dropPick(i); }
    }

    // Power menu — Super+X / Super+K, island "power" mode (island/PowerMenu.qml).
    // The direct action functions are kept for scripted use (`qs ipc call
    // power shutdown`, etc.) — PowerMenu.qml's buttons call the underlying
    // systemctl/lock commands directly rather than through these.
    IpcHandler {
        target: "power"
        function toggle() { if (IslandState.deferForAuth("panel", () => toggle())) return; PowerState.toggle(); }
        function open()   { if (IslandState.deferForAuth("panel", () => open())) return; PowerState.open = true; }
        function close()  { PowerState.close(); }
        function hide()     { PowerState.close(); }
        function sleep()    { PowerState.run("sleep"); }          // the notch shrinks, the screen locks smoothly, then it suspends
        function sleepdry() { PowerState.run("dry"); }            // the same without the suspend: it unlocks again (for testing)
        function lock()     { PowerState.close(); Quickshell.execDetached(["sh", "-c", "sleep 0.35; qs ipc call lock lockSmooth"]); }   // after the menu has closed, so it is not in the picture
        function reboot()   { PowerState.run("reboot"); }
        function shutdown() { PowerState.run("shutdown"); }
        function ask(kind: string): void { if (kind === "reboot" || kind === "shutdown") PowerState.ask(kind); }     // the menu's R and U: twice
    }

    // Volume / brightness OSD — explicit IPC lets keys always show the OSD even
    // when the value is already at 0% or 100% (property change won't fire then).
    IpcHandler {
        target: "osd"
        function vol(dir: string) { OsdState.showVol(dir) }
        function bri(dir: string) { OsdState.showBri(dir) }
    }

    // Cursor locator (osd/CursorLocator.qml) — double-tap Ctrl and shake-to-
    // find both call this instead of wl-find-cursor directly.
    IpcHandler {
        target: "cursor"
        function find() { CursorLocatorState.find() }
    }

    // Raycast-style global launcher.  Toggle:  qs ipc call launcher toggle
    // Lives in island/LauncherView.qml + LauncherInputCapture.qml (see
    // Island.qml's LauncherView instance for why it's split that way).
    // launcher/GlobalSearch.qml, the old standalone version this replaced,
    // is deleted — LauncherState below drives both the same way.
    IpcHandler {
        target: "keepunlocked"
        function toggle(): void { KeepState.toggle() }
        function on(): void { KeepState.set(true) }
        function off(): void { KeepState.set(false) }
        function status(): string { return "on=" + KeepState.on }
    }
    IpcHandler {
        target: "launcher"
        // Guarded like expand()/workspaces(): opening the launcher while the
        // island is drained into the bezel maps an invisible focus-grabbing
        // window with no visible UI (Island's onOpenChanged bails on absorb).
        function toggle()    { if (IslandState.deferForAuth("panel", () => toggle())) return; if (!IslandState.absorbActive) LauncherState.toggle() }
        function show()      { if (IslandState.deferForAuth("panel", () => show())) return; if (!IslandState.absorbActive) LauncherState.show() }
        function hide()      { LauncherState.hide() }
        function updatesRefresh() { LauncherState.refreshUpdates() }
        function clip()      { if (IslandState.deferForAuth("panel", () => clip())) return; if (!IslandState.absorbActive) LauncherState.showClip() }
        function wallpaper() { if (IslandState.deferForAuth("panel", () => wallpaper())) return; if (!IslandState.absorbActive) LauncherState.showWallpaper() }
        function files()     { if (IslandState.deferForAuth("panel", () => files())) return; if (!IslandState.absorbActive) LauncherState.showFiles() }
        function showWrite() { if (IslandState.deferForAuth("panel", () => showWrite())) return; if (!IslandState.absorbActive) LauncherState.showWrite() }
    }
}
