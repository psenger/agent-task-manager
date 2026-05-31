# Product: Agent Task Manager

## What It Is

A native macOS desktop app for scheduling and monitoring Claude Code sub-agent tasks. Users define
a Claude Code prompt in a `task.md` file, configure when and where it runs, and the app manages
the LaunchAgent lifecycle, output capture, and result surfacing.

The app is not a general-purpose LaunchAgent manager. LaunchAgents are the execution primitive.
The product is the UX around running Claude Code agents reliably in the background.

## Target User

Developer or power user managing their own machine. Single-user, local only. No team or
multi-machine features in scope.

## The Core Mechanic

The user authors a `task.md` file (a Claude Code prompt) in their project directory. The app
wraps it in a LaunchAgent that runs:

```
claude -p "run the prompt @task.md"
```

with a user-defined working directory, stdout path, stderr path, and schedule. The app generates
the plist, loads it via `launchctl`, and monitors the results.

## Feature Build Order

1. **Notifications** — macOS notification on agent completion or failure (non-zero exit)
2. **Run history** — timestamp, exit code, log tail for each run; failure surfaced visually
3. **Retry policy** — on non-zero exit, retry N times before giving up
4. **Agent chaining** — exit 0 on one agent triggers the next

## Distribution

Direct-download notarized DMG only. Auto-updates via Sparkle 2.

## What Is Not In Scope (Yet)

- `task.md` authoring inside the app (user writes it in their own editor)
- AI-assisted plist generation
- Team features or shared agent definitions
- Multi-machine sync

---

## Decision Log

### Started as: "LaunchAgent manager to compete with LaunchControl"

The initial framing was a general-purpose LaunchAgent manager targeting developer/power users,
competing directly with LaunchControl (Soma-Zone).

LaunchControl is a mature, decade-old product that already covers enable/disable, editing,
creation, and debugging of LaunchAgents. Building the same thing with a fresher UI is a weak
competitive position.

**Changed when:** The real intent surfaced — the LaunchAgent management is a delivery mechanism
for running Claude Code sub-agents on a schedule. That reframes the product entirely. The
competition is not LaunchControl. The competition is the duct tape developers use today: cron
jobs, shell scripts, and manual agent runs.

### Mac App Store distribution dropped

The project originally targeted both Mac App Store and direct-download DMG. Initial research gave
a blanket "it's impossible" answer. A follow-up investigation produced a more precise picture:

**What is actually possible in a sandboxed App Store app:**
- `SMAppService` (macOS 13+) allows a sandboxed app to register and manage LaunchAgents
- LaunchAgent plists CAN reference external binaries like `/usr/local/bin/claude`

**The real blocker:**
The plist must be bundled inside the app at `Contents/Library/LaunchAgents/` at build time. You
cannot write new plists to `~/Library/LaunchAgents/` at runtime, and you cannot modify bundled
plists without breaking code signing. This limits an App Store app to a fixed, pre-defined set of
agent slots.

This product requires dynamic plist creation — every task the user creates is a new LaunchAgent
with its own CWD, output paths, and schedule. A fixed number of bundled slots is incompatible
with that model.

**Result:** Mac App Store track dropped. Direct-download notarized DMG is the sole distribution
channel. `tech-stack.md` updated accordingly. The decision is about dynamic plist creation, not
a blanket sandbox prohibition on LaunchAgents.

### Sparkle 2 chosen for auto-updates

Without the App Store, update delivery must be self-managed. Sparkle 2 is the standard
framework for this in the Mac ecosystem — appcast XML feed, background download, silent install.
Chosen over a manual "check for updates" flow because the target user (developers) expects
polished auto-update behavior and will not be suspicious of it.
