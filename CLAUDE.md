# agent-task-manager — Claude Code Instructions

## Project Overview

A native macOS desktop application built with Swift and SwiftUI, distributed via the
Mac App Store and as a notarized direct-download DMG.

## Repo Pattern

Single Repo

## Architecture

MVVM with SwiftUI. Views own no logic — all state and business logic lives in
ViewModels (`@Observable` or `ObservableObject`). Services handle domain operations.
Repositories abstract persistence (SwiftData / Core Data / file system).

See `docs/architecture/` for Architecture Decision Records.

## Agent-OS Integration

This project uses [Agent-OS v3](https://github.com/buildermethods/agent-os) (Builder Methods).

Key commands:
- `/plan-product` — Establish product context (mission, roadmap, tech stack)
- `/discover-standards` — Extract coding patterns into documented standards
- `/inject-standards` — Deploy relevant standards into current context
- `/shape-spec` — Create a feature spec in Plan Mode

Standards: `agent-os/standards/`
Specs: `agent-os/specs/`
Product context: `agent-os/product/`

## Project Structure

```
AgentTaskManager/        # Main app target
├── Views/               # SwiftUI views
├── ViewModels/          # @Observable / ObservableObject view models
├── Models/              # Data models (structs / classes)
├── Services/            # Business logic
├── Repositories/        # Data persistence and access
├── Utilities/           # Extensions and helpers
└── Resources/           # Assets.xcassets, localizations, Info.plist
AgentTaskManagerTests/   # Unit tests
AgentTaskManagerUITests/ # UI tests
agent-os/                # Agent-OS integration
docs/                    # Architecture, API docs, runbooks
deploy/                  # CI/CD scripts and workflows
.github/workflows/       # GitHub Actions
```

## Key Conventions

- Swift 6 strict concurrency — use `@MainActor` for UI-bound ViewModels
- SwiftUI previews required for every view
- No business logic in views — delegate to ViewModels and Services
- Repositories are the only layer that touches persistence directly

## Distribution

- Mac App Store: requires sandbox entitlements + App Review
- Direct download: notarized + stapled DMG via `deploy/scripts/`
- Signing and notarization configured in `deploy/ci/`

## Environment Variables

Copy `.env.example` to `.env` and fill in values. Never commit `.env`.

## Getting Started

1. Open `AgentTaskManager.xcodeproj` in Xcode 16+
2. Select the `AgentTaskManager` scheme
3. Press `Cmd+R` to build and run
4. Tests: `Cmd+U`
