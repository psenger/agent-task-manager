# Contributing to Agent Task Manager

## Open an issue

Search [existing issues](https://github.com/psenger/agent-task-manager/issues)
before opening a new one. Use the **Bug report** form for unexpected behavior
and **Feature request** for a change you'd like to see. For scheduling problems,
include the task type, schedule, and any relevant stdout or stderr lines.
Remove credentials, private paths, and sensitive prompt text before sharing.

## Build and test locally

Use macOS 14 or later and Xcode 16 or later. To test prompt tasks, install
Claude Code and sign in.

```sh
make run
make test
```

`make run` builds, verifies, and opens the app. `make test` runs the unit
tests. To run the full suite, including the window-launch UI test, select
the **AgentTaskManager** scheme in Xcode and press **⌘U**.

For changes to task scheduling, use a disposable working directory and a
command such as `/bin/echo`. Check that the task runs with the intended
trigger and writes to its configured logs. Turn off the test task afterward
to unregister its LaunchAgent.

## Open a pull request

1. Create a branch from `main` and keep the change focused.
2. Follow the existing SwiftUI, view model, and service patterns. When you
   change target settings, keep `project.yml` and the checked-in Xcode project
   in sync.
3. Run `make test` for code changes. Include any relevant manual checks,
   especially for changes to the task form or LaunchAgent lifecycle.
4. Open a pull request against `main`. Describe what changed, how you tested
   it, and link the issue if there is one. Include a screenshot when the
   interface changes.

Use `make dmg` to create a local disk image. For distribution builds, follow
the [signing and notarization runbook](docs/runbooks/sign-and-notarize-macos.md).
