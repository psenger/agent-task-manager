# ADR-001: UI Platform — Tauri vs Electron vs Native Swift/SwiftUI

**Date:** 2026-05-24  
**Status:** Proposed  
**Decider:** Philip Senger

---

## Context

This app is:

- **macOS-only.** It integrates with cmux, which is a macOS-only application built on Ghostty (libghostty). There is no cross-platform requirement.
- **A persistent background process.** It runs as a LaunchAgent and must stay resident with low overhead.
- **cmux-integrated.** All terminal rendering is handled by cmux/Ghostty. This app does not render a terminal. Communication with cmux is via a Unix domain socket.
- **Phase 2 requires deep macOS integration.** Planned features include Calendar, Email, iMessage, OS notifications, dock badge, menu bar, and window focus control.

The UI tech stack is undecided. The evaluation criteria are technical debt and long-term fitness for the full roadmap.

---

## Options Evaluated

### Option A: Native Swift / SwiftUI

**What it is:** macOS-native app written entirely in Swift. UI in SwiftUI. System access via Apple frameworks directly.

**Phase 1 fit:**
- SwiftUI's declarative, data-driven model is well-suited to a Kanban board (columns, cards, state transitions).
- Unix domain socket communication via POSIX or `NWConnection` — native.
- JSONL file watching via `FSEvents` / `DispatchSource` — native and efficient.
- `Process` API for spawning `claude` subprocesses — native.

**Phase 2 fit:**

| Feature | API | Notes |
|---|---|---|
| OS notifications | `UNUserNotificationCenter` | Native, full-featured |
| Menu bar | `NSStatusItem` | Native |
| Dock badge | `NSDockTile` | Native |
| Calendar | `EventKit` | Native, read/write |
| Email (compose) | `MFMailComposeViewController` | Native |
| Email (send direct) | SMTP via `Network.framework` or third-party | Straightforward |
| iMessage | `Messages.framework` (private/restricted) or AppleScript | Same limitation on all platforms |
| Window focus | `NSApplication.activate` | Native |

Every Phase 2 feature is a first-class macOS API call. No bridges, no AppleScript workarounds (except iMessage, which has the same restriction on all platforms).

**Risks:**
- SwiftUI learning curve if unfamiliar.
- Smaller open-source ecosystem compared to web tech.

**Technical debt introduced:** None specific to platform choice.

---

### Option B: Tauri (Rust backend + web frontend)

**What it is:** Native macOS window backed by the system WKWebView. Rust process handles backend logic. Frontend is any web framework.

**Phase 1 fit:**
- Rust is capable for socket I/O, file watching, and process management.
- Web frontend renders the Kanban UI in a WKWebView — a full browser engine running persistently for a data-driven UI that has no web-only requirements.
- WKWebView adds overhead that serves no purpose for this app.

**Phase 2 fit:**

| Feature | Approach | Notes |
|---|---|---|
| OS notifications | `tauri-plugin-notification` | Works, wraps native API |
| Menu bar | `tauri-plugin-positioner` + custom | Works, more setup |
| Dock badge | Rust ObjC bindings or plugin | Works, requires FFI |
| Calendar | Rust → ObjC FFI → `EventKit` | Possible but non-trivial |
| Email | SMTP lib or AppleScript via `std::process::Command` | AppleScript is fragile |
| iMessage | AppleScript via `std::process::Command` | Same restriction as Swift |
| Window focus | Tauri window API | Works |

Phase 2 macOS integrations require either Tauri plugins (where they exist), Rust-ObjC FFI bindings (complex), or AppleScript shell-outs (fragile). Every macOS-specific feature adds an integration layer that Native Swift does not.

**Technical debt introduced:** WKWebView overhead for no benefit; bridge layers for every macOS-specific Phase 2 feature.

---

### Option C: Electron (Node.js backend + web frontend)

**What it is:** Native macOS window backed by a bundled Chromium engine (~200MB). Node.js handles backend logic. Frontend is any web framework.

**Phase 1 fit:**
- Node.js is capable for socket I/O, file watching (`fs.watch`), and process management (`child_process`).
- Ships a full Chromium browser for a Kanban UI. Chromium receives frequent security CVEs requiring app updates.
- Highest memory footprint of the three options — a material concern for a persistent LaunchAgent.

**Phase 2 fit:**
Same as Tauri but with Node.js native modules instead of Rust FFI. Same bridge-layer problem for macOS-specific APIs. Adds Chromium security update burden on top.

**Technical debt introduced:** Chromium shipping + security update burden; bridge layers for every macOS-specific Phase 2 feature; highest ongoing maintenance cost.

---

## Comparison Summary

| Criterion | Native Swift | Tauri | Electron |
|---|---|---|---|
| Phase 1 UI fit | Good | Good | Good |
| Phase 1 backend fit | Good | Good | Good |
| Phase 2 macOS integrations | First-class | Bridge layers required | Bridge layers required |
| Persistent background overhead | Minimal | WKWebView engine running | Chromium engine running |
| Security update burden | OS handles | WKWebView (OS-managed) | Chromium CVEs (manual) |
| Cross-platform | No | Yes | Yes |
| Technical debt (Phase 2) | None | Medium | High |

---

## Recommendation

**Native Swift/SwiftUI.**

This app is macOS-only by definition (it wraps cmux, which is macOS-only). It runs persistently as a LaunchAgent. Phase 2 requires deep macOS integration. For all three of those constraints, Native Swift is the correct platform. It introduces no bridge layers, no WebView overhead, and no ongoing Chromium security debt.

Tauri is a sound choice if cross-platform matters or if shipping Phase 1 faster in a more familiar stack outweighs Phase 2 integration cost. Electron has no meaningful advantage over Tauri for this project and introduces more debt.

---

## Decision

**Native Swift / SwiftUI.** Chosen 2026-05-24.

cmux communication via Unix domain socket uses `NWConnection` (Network.framework) — native Swift, no bridge layer required.
