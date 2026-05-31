# Standards for Core Task Scheduler

The following standards apply to this work. Standard files are referenced in
`agent-os/standards/index.yml` but have not yet been written — populate them with
`/discover-standards` or `/inject-standards` as development progresses.

---

## global/tech-stack

**File:** `agent-os/standards/global/tech-stack.md` (not yet written)

Key constraints known from `agent-os/product/tech-stack.md`:
- Swift 6 strict concurrency
- SwiftUI
- macOS 14 (Sonoma) minimum deployment target
- Xcode 16+
- Swift Package Manager
- XCTest / Swift Testing
- Direct-download notarized DMG (no App Store sandbox)
- Sparkle 2 for auto-updates

---

## macos/view-patterns

**File:** `agent-os/standards/macos/view-patterns.md` (not yet written)

Applied in: TaskListView, CreateEditTaskView, TaskDetailView, ContentView

Key patterns expected:
- `NavigationSplitView` for sidebar + detail layout
- `List` with selection binding for task list
- `Form` for create/edit
- `NSOpenPanel` for file/directory selection (direct-download, no sandbox)
- SwiftUI preview required for every view

---

## macos/viewmodel-patterns

**File:** `agent-os/standards/macos/viewmodel-patterns.md` (not yet written)

Applied in: all ViewModels

Key patterns expected:
- `@Observable` (Swift 5.9+) preferred over `ObservableObject`
- `@MainActor` on all UI-bound ViewModels
- No business logic in views — delegate to ViewModel methods
- Services injected at init, not accessed via global singletons

---

## macos/data-persistence

**File:** `agent-os/standards/macos/data-persistence.md` (not yet written)

Applied in: AgentTaskRepository, RunHistoryService

Key decision for MVP: Codable JSON files in
`~/Library/Application Support/AgentTaskManager/`. No SwiftData — avoids migration
complexity for a list of simple structs.

---

## macos/app-distribution

**File:** `agent-os/standards/macos/app-distribution.md` (not yet written)

Applied in: entitlements, build configuration, deploy scripts

Key constraints:
- Hardened runtime required for notarization
- No App Store entitlements — direct-download build only
- `com.apple.security.automation.apple-events` may be needed if app sends Apple Events
- Code signing identity: Developer ID Application
- Notarization via `xcrun notarytool`
