# agent-task-manager

A macOS desktop application built with Swift and SwiftUI.

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 16+

## Getting Started

1. Open `AgentTaskManager.xcodeproj` (or `.xcworkspace`) in Xcode
2. Select the `AgentTaskManager` scheme
3. Press `Cmd+R` to run

## Project Structure

```
AgentTaskManager/        # Main app target
├── Views/               # SwiftUI views
├── ViewModels/          # ObservableObject / @Observable view models
├── Models/              # Data models
├── Services/            # Business logic
├── Repositories/        # Data persistence and access
├── Utilities/           # Extensions and helpers
└── Resources/           # Assets, localizations
AgentTaskManagerTests/   # Unit tests (XCTest / Swift Testing)
AgentTaskManagerUITests/ # UI tests (XCUITest)
```

## Distribution

Targets: Mac App Store + direct download (notarized DMG).

## Agent-OS

This project uses [Agent-OS v3](https://github.com/buildermethods/agent-os).
Run `/plan-product` to establish product context, `/discover-standards` to extract
patterns, and `/shape-spec` in Plan Mode for new features.
