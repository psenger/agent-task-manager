# Core Task Scheduler — MVP Plan

## Status: CLOSED — 2026-05-31

Tasks 1–4, 6–8, and 11 completed. Tasks 5, 9, and 10 partially implemented — stubs exist but
the `DispatchSource` file watcher and notification wiring were not finished. Carried forward to
`agent-os/specs/2026-05-31-0900-run-history-and-notifications/`.

---

## Context

This is a greenfield implementation of the first major feature for Agent Task Manager: a native
macOS app that lets a developer schedule and monitor Claude Code sub-agent tasks via
LaunchAgents. Each task wraps a `claude -p "@task.md"` invocation in a LaunchAgent plist with
a user-defined CWD, stdout/stderr output paths, and schedule. The app manages the full lifecycle:
generate plist, load/unload via launchctl, track run history, and surface exit codes.

Distribution is direct-download notarized DMG only (Mac App Store is ruled out — dynamic plist
creation at runtime is incompatible with App Store sandboxing). See `agent-os/product/Product.md`
for full rationale.

Architecture is MVVM with Swift 6 strict concurrency. Views own no logic. ViewModels are
`@Observable` / `@MainActor`. Services handle domain operations. Repositories abstract
persistence.

---

## Task 1: Save Spec Documentation

Create `agent-os/specs/2026-05-30-2230-core-task-scheduler-mvp/` containing:
- `plan.md` — this full plan
- `shape.md` — shaping decisions from the brainstorm
- `standards.md` — applicable standards (stubs — index.yml references files not yet written)
- `references.md` — no existing code references; greenfield

---

## Task 2: AgentTask Model

File: `AgentTaskManager/Models/AgentTask.swift`

A `struct AgentTask: Identifiable, Codable, Hashable` with:
- `id: UUID`
- `name: String` — user-facing label
- `taskFilePath: String` — absolute path to the `task.md` prompt file
- `workingDirectory: String` — CWD for the claude process
- `stdoutPath: String` — StandardOutPath in the plist
- `stderrPath: String` — StandardErrorPath in the plist
- `claudeBinaryPath: String` — path to claude CLI (default: `/usr/local/bin/claude`)
- `schedule: AgentSchedule` — enum (see below)
- `isEnabled: Bool`
- `createdAt: Date`

`enum AgentSchedule: Codable` cases:
- `manual` — no automatic triggering; run on demand only
- `onLogin` — RunAtLoad: true, no timer
- `interval(seconds: Int)` — StartInterval
- `calendar(CalendarSchedule)` — StartCalendarInterval

`struct CalendarSchedule: Codable` with optional `minute`, `hour`, `weekday`, `day`, `month`
(mirrors launchd's StartCalendarInterval dict).

The plist label is derived as `"com.agentTaskManager.\(id.uuidString.lowercased())"`.

---

## Task 3: LaunchAgentService

File: `AgentTaskManager/Services/LaunchAgentService.swift`

Protocol + actor implementation (`LaunchAgentServiceProtocol`, `LaunchAgentService`).

Responsibilities:
1. **generatePlist(_ task: AgentTask) -> String** — produces the XML plist string
2. **install(_ task: AgentTask) throws** — writes plist to `~/Library/LaunchAgents/{label}.plist`
3. **uninstall(_ task: AgentTask) throws** — removes plist from `~/Library/LaunchAgents/`
4. **load(_ task: AgentTask) throws** — calls `launchctl bootstrap gui/\(uid) {plistPath}`
5. **unload(_ task: AgentTask) throws** — calls `launchctl bootout gui/\(uid) {plistPath}`
6. **runNow(_ task: AgentTask) throws** — calls `launchctl kickstart -k gui/\(uid)/{label}`
7. **isLoaded(_ task: AgentTask) -> Bool** — checks `launchctl list {label}` exit code

Use `Foundation.Process` for all launchctl calls. Capture stdout/stderr. Map non-zero exit codes
to typed errors (`LaunchAgentError`).

The user id is obtained via `getuid()`.

---

## Task 4: AgentTaskRepository

File: `AgentTaskManager/Repositories/AgentTaskRepository.swift`

Protocol + implementation. Persists `[AgentTask]` to a JSON file in the app's Application
Support directory (`~/Library/Application Support/AgentTaskManager/tasks.json`).

Methods: `load() throws -> [AgentTask]`, `save(_ tasks: [AgentTask]) throws`

No SwiftData for MVP — a simple Codable JSON file is sufficient and avoids the migration
complexity of a full Core Data stack for a list of structs.

---

## Task 5: RunHistoryService + RunRecord Model

Files:
- `AgentTaskManager/Models/RunRecord.swift`
- `AgentTaskManager/Services/RunHistoryService.swift`

`struct RunRecord: Identifiable, Codable`:
- `id: UUID`
- `taskId: UUID`
- `startedAt: Date`
- `finishedAt: Date?`
- `exitCode: Int32?`
- `stdoutSnippet: String?` — last N lines of stdout for display

`RunHistoryService` watches stdout log files for each enabled task using `DispatchSource`
file descriptor watching. When a file modification is detected after a run starts, it reads the
last ~50 lines and captures them as the snippet. Exit code is obtained by calling
`launchctl list {label}` and parsing the `"LastExitStatus"` field.

Persists run records per task as JSON alongside tasks: `runs/{taskId}.json` in the same
Application Support directory.

---

## Task 6: TaskListViewModel + TaskListView

Files:
- `AgentTaskManager/ViewModels/TaskListViewModel.swift`
- `AgentTaskManager/Views/TaskListView.swift`

`@Observable @MainActor class TaskListViewModel`:
- `tasks: [AgentTask]`
- `func load()`
- `func delete(_ task: AgentTask)`
- `func toggle(enabled:for:)` — calls LaunchAgentService load/unload

`TaskListView`: a `List` of task rows. Each row shows name, schedule summary, enabled toggle,
last exit code badge (green/red). Toolbar: "Add Task" button. Selection navigates to detail.

SwiftUI preview required.

---

## Task 7: CreateEditTaskViewModel + CreateEditTaskView

Files:
- `AgentTaskManager/ViewModels/CreateEditTaskViewModel.swift`
- `AgentTaskManager/Views/CreateEditTaskView.swift`

Form-driven view covering all `AgentTask` fields. Schedule picker: segmented control for
manual / on-login / interval / calendar, with contextual fields per choice.

File path fields use `NSOpenPanel` for directory/file selection (no sandbox restrictions on
direct-download build).

On save: calls `LaunchAgentService.install()` + `load()` if enabled, persists via repository.

SwiftUI preview required.

---

## Task 8: TaskDetailViewModel + TaskDetailView

Files:
- `AgentTaskManager/ViewModels/TaskDetailViewModel.swift`
- `AgentTaskManager/Views/TaskDetailView.swift`

Shows task configuration summary, "Run Now" button, and run history list (timestamp, exit code
badge, expandable log snippet). Most recent run at the top.

SwiftUI preview required.

---

## Task 9: Notification Support

File: `AgentTaskManager/Services/NotificationService.swift`

Uses `UserNotifications` framework. On each run completion detected by `RunHistoryService`:
- Exit 0 → "Task completed" notification with task name
- Non-zero → "Task failed (exit {code})" notification with task name

Request authorization on first launch. Store authorization state in `UserDefaults`.

---

## Task 10: App Entry Point + Window Setup

Files:
- `AgentTaskManager/AgentTaskManagerApp.swift`
- `AgentTaskManager/Views/ContentView.swift`

`NavigationSplitView`: sidebar = `TaskListView`, detail = `TaskDetailView` or empty state.

Inject services and repository as environment objects or via a `AppContainer` dependency holder
passed through `.environment(_:)`.

Menu bar item is out of scope for MVP — standard window app only.

---

## Task 11: Unit Tests

File: `AgentTaskManagerTests/LaunchAgentServiceTests.swift`

Test plist generation for each schedule type (no process execution needed — just test the
generated XML string). Verify label format, ProgramArguments, WorkingDirectory, StandardOutPath,
StandardErrorPath, and schedule keys are correct.

Use `Swift Testing` (`@Test`, `#expect`).

---

## Verification

1. Build succeeds: `Cmd+B` in Xcode 16, zero warnings/errors
2. Create a task pointing at a real `task.md` in a test directory, with stdout/stderr paths and
   an interval schedule
3. Enable the task — verify the plist appears in `~/Library/LaunchAgents/` and
   `launchctl list | grep agentTaskManager` shows it loaded
4. "Run Now" — verify stdout log is written and a run record appears in TaskDetailView
5. Set a task to exit non-zero (e.g. point task.md at an invalid prompt) — verify red badge and
   failure notification
6. Disable the task — verify it's unloaded from launchd and plist is removed
7. Quit and relaunch app — verify tasks persist and enabled agents are still loaded

---

## Applicable Standards (Stubs)

Standards files are referenced in `agent-os/standards/index.yml` but not yet written. When
populated, these apply:
- `global/tech-stack` — Swift 6, SwiftUI, macOS 14+
- `macos/view-patterns` — NavigationSplitView, List, Form patterns
- `macos/viewmodel-patterns` — @Observable, @MainActor
- `macos/data-persistence` — file-based JSON over SwiftData for MVP
- `macos/app-distribution` — notarization, entitlements for direct-download
