# Run History and Notifications — Plan

## Context

Carried forward from `agent-os/specs/2026-05-30-2230-core-task-scheduler-mvp/`. The core
task scheduler scaffolding is complete and builds cleanly. Two features were stubbed but not
implemented:

1. **Run history file watcher** — `RunHistoryService` has load/save/append but no mechanism
   to detect when a LaunchAgent run completes. The `DispatchSource` file watcher described in
   the previous spec was not built. As a result, `TaskDetailView` always shows "No Runs Yet"
   regardless of whether the agent has run.

2. **Notification wiring** — `NotificationService` is written but never called. Authorization
   is never requested on launch and `notifyCompletion()` is never invoked when a run finishes.

Branch: `feature/run-history-and-notifications`

---

## How Run Detection Works

launchd writes to the `StandardOutPath` file when the agent process produces output. The most
reliable way to detect run completion from outside the process is:

1. **Watch the stdout log file** with `DispatchSource.makeFileSystemObjectSource` on the file
   descriptor, listening for `.write` events
2. **On write event**, read `launchctl list {label}` — the output includes `"LastExitStatus"`
   which is 0 while running and the actual exit code after completion
3. **Distinguish "still running" from "completed"** by tracking whether the process PID in
   `launchctl list` has changed or disappeared between events

The approach: poll `launchctl list` on each write event and compare the `"PID"` field. When
`"PID"` disappears from the output, the run has ended. At that point read `"LastExitStatus"`,
capture the last 50 lines of the stdout file, and persist a `RunRecord`.

---

## Task 1: DispatchSource File Watcher in RunHistoryService

File: `AgentTaskManager/Services/RunHistoryService.swift`

Add an internal `FileWatcher` actor that:
- Opens the stdout file path with `open(path, O_EVTONLY)`
- Creates a `DispatchSource.makeFileSystemObjectSource` with `.write` event mask on a
  background queue
- On each event, calls back to `RunHistoryService` to check run completion

`RunHistoryService` becomes an `actor` (currently a `final class`) and gains:

```swift
func startWatching(_ task: AgentTask, onCompletion: @Sendable @escaping (RunRecord) -> Void)
func stopWatching(_ taskId: UUID)
func stopAll()
```

Run completion detection logic (called on each file write event):

```swift
private func checkCompletion(task: AgentTask, watcher: FileWatcher) async
```

1. Call `launchctl list {label}` and parse stdout as a plist dictionary
2. If the output contains no `"PID"` key and contains `"LastExitStatus"`:
   - The run has ended
   - Read `lastExitStatus` from the dict
   - Tail the last 50 lines of the stdout file
   - Build a `RunRecord` with `finishedAt: Date()`, `exitCode`, `stdoutSnippet`
   - Call `onCompletion(record)`
   - Stop watching (one record per run cycle)
3. If `"PID"` is present, the run is still in progress — do nothing

Helper: `parseLaunchctlList(_ output: String) -> [String: Any]?`
The output of `launchctl list {label}` is a plist dict. Parse with
`PropertyListSerialization`.

Helper: `tailLines(_ url: URL, count: Int) -> String`
Read the file, split on newlines, take the last `count` lines.

---

## Task 2: Wire RunHistoryService into AppContainer

File: `AgentTaskManager/Utilities/AppContainer.swift`

On init, after loading tasks from the repository, start watching all enabled tasks:

```swift
for task in tasks where task.isEnabled {
    runHistoryService.startWatching(task) { [weak self] record in
        Task { @MainActor in
            try? self?.runHistoryService.appendRecord(record)
            self?.notificationService.notifyCompletion(
                taskName: task.name,
                exitCode: record.exitCode ?? -1
            )
        }
    }
}
```

When `TaskListViewModel.setEnabled(_:for:)` enables a task, also call
`runHistoryService.startWatching`. When disabling, call `runHistoryService.stopWatching`.

Update `TaskListViewModel` to accept `runHistoryService` as a dependency and call
`startWatching`/`stopWatching` at the right moments.

---

## Task 3: Notification Authorization on Launch

File: `AgentTaskManager/AgentTaskManagerApp.swift`

Add `.task` modifier on the `WindowGroup` scene body to call
`notificationService.requestAuthorization()` once on first launch:

```swift
.task {
    await container.notificationService.requestAuthorization()
}
```

Pass `notificationService` through `AppContainer` (already exists there).

---

## Task 4: TaskDetailView Run History Refresh

File: `AgentTaskManager/Views/TaskDetailView.swift`
File: `AgentTaskManager/ViewModels/TaskDetailViewModel.swift`

Currently `TaskDetailViewModel` creates its own `RunHistoryService` instance. It should use
the shared one from `AppContainer` (injected via environment or init).

Add a `refresh()` method to `TaskDetailViewModel` that reloads run records. Call it:
- On `.onAppear`
- When the app becomes active (`NotificationCenter` → `NSApplication.didBecomeActiveNotification`)

This ensures the detail view reflects runs that completed while the app was in the background.

---

## Verification

1. Create a task pointing at a real `task.md` in a test directory with valid stdout/stderr paths
2. Enable the task and click "Run Now"
3. Within a few seconds, `TaskDetailView` should show a new `RunRecord` with a timestamp and
   exit code — green badge for exit 0, red for non-zero
4. A macOS notification should appear: "Task Completed" or "Task Failed (exit N)"
5. On first launch after a clean install, the app should request notification permission
6. Quit and relaunch — run history persists, new runs continue to be detected

---

## Files Modified

- `AgentTaskManager/Services/RunHistoryService.swift` — rewrite as actor with file watcher
- `AgentTaskManager/Utilities/AppContainer.swift` — wire up watching on enabled tasks
- `AgentTaskManager/ViewModels/TaskListViewModel.swift` — start/stop watching on toggle
- `AgentTaskManager/ViewModels/TaskDetailViewModel.swift` — use shared service, add refresh
- `AgentTaskManager/Views/TaskDetailView.swift` — trigger refresh on appear/active
- `AgentTaskManager/AgentTaskManagerApp.swift` — request notification auth on launch
