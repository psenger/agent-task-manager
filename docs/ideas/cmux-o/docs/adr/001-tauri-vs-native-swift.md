# ADR-001: UI Platform — Tauri vs Native Swift/SwiftUI

**Date:** 2026-05-24  
**Status:** Proposed  
**Decider:** Philip Senger

---

## Context

The Kanban/scheduler app needs a persistent macOS UI that can:

- Render a Kanban board and scheduler (Phase 1)
- Ring bells and fire OS notifications
- Control cmux panes via Unix domain socket
- Watch JSONL files on disk
- Eventually (Phase 2+) integrate with iMessage, Calendar, and Email

The two credible options are **Tauri** (Rust backend + React/WebView frontend) and **Native Swift/SwiftUI**.

---

## Why Tauri Was Recommended (and Why Those Reasons Were Wrong)

The initial Tauri push rested on three false premises:

1. **"The README implied web tech familiarity"** — The README was written by Claude in a prior session. It reflects Claude's defaults, not the user's preferences. It cannot be used to infer anything about the user's technology inclinations.

2. **"8 Electron apps means Tauri is the right fit"** — Experience with a tool is not a signal that the tool is correct for a new project. This was rationalization, not reasoning.

3. **"xterm.js is needed for the embedded terminal"** — cmux handles all terminal rendering. This project has no embedded terminal requirement in Phase 1. The primary technical advantage of Tauri over Swift does not apply.

---

## Honest Case FOR Native Swift

### Phase 1 does not need an embedded terminal

cmux handles all terminal rendering. The Kanban is a data-driven UI: columns, cards, forms, a timeline list. SwiftUI is excellent at exactly this. The xterm.js advantage of Tauri does not apply.

### Phase 2 integrations are dramatically cleaner in Swift

| Feature | Swift | Tauri |
|---|---|---|
| OS notifications | `UNUserNotificationCenter` — native | `tauri-plugin-notification` — works |
| Menu bar + dock badge | `NSStatusItem`, `NSDockTile` — native | Tauri plugin — works |
| Calendar | `EventKit` — native | AppleScript via `std::process::Command` — fragile |
| Email | `MessageUI` / SMTP — native | AppleScript or SMTP lib — works |
| iMessage | `Messages.framework` (private, restricted) | AppleScript `tell application "Messages"` — same limitation |
| Focus / window raise | `NSApplication.activate` — native | Tauri window API — works |

Phase 2 native integrations are first-class in Swift and bolted on in Tauri.

### No WebView dependency

Tauri uses macOS's system WKWebView — not Chromium, but still a full browser engine running for a Kanban board and some forms. A native Swift app has zero web runtime overhead for a persistent background process.

### The Rust/C experience maps directly to Swift

The user has 8 years of C and multiple Rust programs. Swift's systems-level thinking is closer to C than JavaScript is. The SwiftUI learning curve is real, but the backend logic (socket I/O, file watching, process management) is familiar territory.

---

## Honest Case FOR Tauri

1. React UI development is faster than SwiftUI for someone whose primary UI experience is web-based.
2. The Rust backend for socket and filesystem work is immediately familiar.
3. The ecosystem around Tauri + xterm.js is well-documented if an embedded terminal becomes a Phase 2 requirement.
4. If Windows or Linux support is ever wanted, Tauri gets it for free.

---

## The Flaw in the Tauri Recommendation

The push toward Tauri assumed the xterm.js embedded terminal was necessary for Phase 1. It is not — cmux owns the terminal. Once that assumption is removed, Tauri's primary advantage over Swift disappears for Phase 1, and Swift is meaningfully better for Phase 2.

---

## Recommendation (Revised)

**Native Swift/SwiftUI** if the user is willing to invest 1-2 weeks in SwiftUI fundamentals. The Phase 2 native integration story is cleaner, the runtime overhead is lower, and a Kanban board is a well-suited use case for SwiftUI's declarative data-driven model.

**Tauri** if the user wants to ship Phase 1 faster using skills they already have at full speed, and is comfortable accepting that Phase 2 native integrations will require AppleScript bridges rather than direct framework access.

---

## Decision

Pending user input. Both are technically sound. The choice is a tradeoff between time-to-Phase-1 (Tauri wins) and long-term native integration quality (Swift wins).
