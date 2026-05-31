# Core Task Scheduler — Shaping Notes

## Scope

Native macOS desktop app MVP that lets a developer schedule and monitor Claude Code sub-agent
tasks backed by LaunchAgents. Each task wraps a `claude -p "@task.md"` invocation in a
LaunchAgent plist with a user-defined CWD, stdout/stderr output paths, and schedule. The app
manages the full lifecycle: generate plist, load/unload via launchctl, track run history, surface
exit codes, and fire macOS notifications on completion.

## Decisions

- **Not a general-purpose LaunchAgent manager.** LaunchAgents are the execution primitive.
  The product is purpose-built for Claude Code sub-agent scheduling.
- **Single user, local only.** No team features, no cloud sync, no multi-machine.
- **Direct-download DMG only.** Mac App Store is ruled out: dynamic plist creation at runtime is
  incompatible with the App Store sandbox. The bundled-plist constraint of SMAppService prevents
  unlimited user-created tasks. See `agent-os/product/Product.md` for full rationale.
- **Sparkle 2 for auto-updates.** Standard for direct-download Mac apps. Target user (developers)
  expects polished background updates.
- **JSON persistence over SwiftData.** Tasks are simple structs; a Codable JSON file avoids
  migration complexity for MVP.
- **Exit codes are the monitoring hook.** Run history surfaces exit codes with visual
  pass/fail badging. Notifications fire on completion/failure.
- **Feature build order confirmed:** (1) notifications, (2) run history, (3) retry policy,
  (4) agent chaining. MVP covers 1 and 2.
- **task.md is user-authored.** The app does not edit the prompt file. It only wraps it.

## Context

- **Visuals:** None provided.
- **References:** Greenfield codebase — no existing implementations to reference.
- **Product alignment:** Confirmed against `agent-os/product/Product.md` and `tech-stack.md`.
  Swift 6, SwiftUI, macOS 14+, MVVM, direct-download DMG, Sparkle 2.

## Standards Applied

- `global/tech-stack` — Swift 6, SwiftUI, macOS 14+, SPM, XCTest/Swift Testing
- `macos/view-patterns` — NavigationSplitView, List, Form, toolbar patterns
- `macos/viewmodel-patterns` — @Observable, @MainActor for UI-bound ViewModels
- `macos/data-persistence` — JSON file in Application Support (not SwiftData for MVP)
- `macos/app-distribution` — notarized DMG, hardened runtime, no sandbox entitlements needed
