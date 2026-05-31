# Product Specification — cmux-o Kanban Task Manager

**Version:** 0.1 (Phase 1)  
**Date:** 2026-05-24  
**Author:** Philip Senger

---

## Overview

cmux-o is a native macOS application that manages Claude Code sub-agent sessions via a Kanban board and scheduler. It is a first-class cmux tool — it does not replace or replicate cmux, it extends it. All terminal rendering is handled by cmux (Ghostty/libghostty). cmux-o provides the task lifecycle management layer on top.

---

## Constraints

- **macOS only.** Integrates exclusively with cmux, which is macOS-only.
- **Single user, local only.** No network exposure, no multi-user support.
- **cmux must be running** for task launch and terminal control. The scheduler backend runs independently as a LaunchAgent.

---

## Architecture

### Platform

Native Swift / SwiftUI. See `docs/adr/001-ui-platform.md`.

### Components

**1. Kanban App (Swift/SwiftUI)**
- Native macOS window application
- Connects to cmux via Unix domain socket (`NWConnection` / Network.framework)
- Watches Claude JSONL transcripts via `FSEvents`
- Reads/writes SQLite database for task state
- Subscribes to `cmux events.stream` for real-time agent hook events

**2. Scheduler Daemon (LaunchAgent)**
- Runs as a macOS LaunchAgent — starts on login, persists in background
- Fires scheduled tasks via cron expressions stored in SQLite
- Handles catch-up-on-login for tasks marked opt-in
- Spawns `claude -p` subprocesses with correct `cwd`, env vars, and CLI flags
- Does not require cmux to be running to evaluate schedules

**3. SQLite Database**
- Single source of task definitions, run history, and events
- Shared between the Kanban App and the Scheduler Daemon
- Located at `~/Library/Application Support/cmux-o/cmux-o.db`

### Data Sources (Ground Truth Hierarchy)

1. **Claude JSONL transcript** (`~/.claude/projects/{encoded-cwd}/{session-id}.jsonl`) — authoritative source for session events, tool calls, and stop reason. Survives cmux restarts and backend crashes.
2. **cmux `events.stream`** — real-time supplementary layer for fast UI updates and notification events.
3. **SQLite** — task definitions, schedules, and aggregated run state.

cmux events drive UI responsiveness. JSONL is the fallback and tiebreaker. If they disagree, JSONL wins.

---

## Session Lifecycle

### Starting a Task

All tracked sessions must originate from cmux-o or a cmux-o wrapper script. Mid-session attachment is not supported in Phase 1.

**Launch flow:**
1. User creates or triggers a task in the Kanban.
2. Scheduler Daemon (or app) writes `.claude/settings.json` hooks for the target `cwd` — `PreToolUse`, `PostToolUse`, `Stop`, `Notification` hooks that feed into the cmux event stream.
3. A new cmux workspace is created, named after the task title.
4. `claude -p "<prompt>"` is spawned in that workspace with the configured CLI flags.
5. The session ID is captured from the JSONL transcript path and recorded in SQLite.
6. The Kanban card is created and moves to STARTING.

### Kanban States

```
BACKLOG → QUEUED → STARTING → RUNNING → DONE
                                      → FAILED
                                      → NEEDS_INPUT → RUNNING (after user responds)
```

| State | Description |
|---|---|
| BACKLOG | Defined but not scheduled. Manual trigger only. |
| QUEUED | Scheduled and waiting to run (time not yet reached). |
| STARTING | Process spawned, waiting for first event from session. |
| RUNNING | Session active and making progress. |
| NEEDS_INPUT | Claude sent a Notification hook — awaiting user input. |
| DONE | Session ended with `stop_reason: end_turn`. |
| FAILED | Session ended with `stop_reason: error` or non-zero exit. |

### NEEDS_INPUT Response (Phase 1)

When a card flips to NEEDS_INPUT:
- cmux-o fires an OS notification via `UNUserNotificationCenter`.
- The Kanban card surfaces the question text from the Notification hook payload.
- The user clicks the card — cmux-o calls `cmux workspace select <workspace-id>` to bring the session's cmux workspace to front.
- The user responds directly in the terminal.
- The card returns to RUNNING when the next tool event arrives.

---

## Kanban Board

### Columns

| Column | Contains |
|---|---|
| Backlog | Tasks with no schedule, not yet triggered |
| Scheduled | Tasks with a future scheduled time or recurring schedule |
| Running | Tasks in STARTING, RUNNING, or NEEDS_INPUT state |
| Done | Completed tasks (DONE or FAILED) |

### Card Face (visible without opening)

- Title
- Project name (derived from `cwd` basename)
- Elapsed time
- Last activity line (most recent JSONL event description)
- Progress bar (from cmux `set-progress` if available)
- NEEDS_INPUT indicator (prominent, with question preview)

### Card Detail View (on click)

- Structured event timeline (human-readable: file reads, bash runs, edits, waits)
- Raw JSONL output (collapsible)
- Task metadata: model, effort, schedule, cwd, session ID
- Run history for recurring tasks

### Board Filtering

Default view: all tasks across all projects.  
Project filter: narrows board to tasks matching a specific `cwd`.  
Project name is derived from `cwd` basename automatically.

---

## Task Definition

### Required Fields

| Field | Description |
|---|---|
| Title | Human-readable name for the card |
| Prompt | The prompt passed to `claude -p` |
| Working directory | `cwd` for the claude subprocess |

### Optional Fields (Main Form)

| Field | Description | Default |
|---|---|---|
| Model | `--model` flag | System default |
| Schedule | Cron expression or one-time datetime | None (Backlog) |

### Optional Fields (Advanced Panel)

| Field | CLI Flag | Default |
|---|---|---|
| Effort level | `--effort` | Unset |
| Max budget (USD) | `--max-budget-usd` | Unset |
| Permission mode | `--permission-mode` | default |
| Allowed tools | `--allowedTools` | Unset |
| Disallowed tools | `--disallowedTools` | Unset |
| Append system prompt | `--append-system-prompt` | Unset |
| Additional directories | `--add-dir` | Unset |
| Create git worktree | `--worktree` | Off |

### Scheduling Fields

| Field | Description | Default |
|---|---|---|
| Schedule | Cron expression or one-time datetime | None |
| Retry on failure | Retry the task if it exits with error | Off |
| Max retries | Number of retry attempts | 3 |
| Catch up if missed | Fire once on login if a scheduled run was missed | Off |

---

## Scheduler

- Schedules stored as cron expressions in SQLite.
- One-time runs are cron entries that mark themselves done after firing once.
- Manual trigger (no schedule) keeps the task in Backlog until the user hits Run.
- Simple intervals (every 4 hours) are stored as equivalent cron expressions.
- Catch-up on login is opt-in per task. Default: do not catch up.
- Retry-on-failure is opt-in per task with configurable max retries.
- The Scheduler Daemon runs as a LaunchAgent (`RunAtLoad: true`) so it starts on login without user action.

---

## cmux Integration

| Action | cmux API |
|---|---|
| Create workspace for task | `cmux new-workspace --name "<task title>"` |
| Launch claude in workspace | `cmux new-pane` + subprocess spawn |
| Focus workspace on NEEDS_INPUT | `cmux select-workspace <id>` |
| Fire OS notification | `cmux notify --title "..." --body "..."` or `UNUserNotificationCenter` |
| Read screen state | `cmux read-screen` |
| Stream agent events | `cmux rpc events.stream` |

---

## Data Retention

- Completed and failed tasks retained for **30 days** by default.
- Retention period is a global setting (0 = keep forever).
- Task definitions (not runs) are never auto-purged unless the user deletes them.
- JSONL transcripts on disk are managed by Claude Code, not cmux-o.

---

## Out of Scope (Phase 1)

- Mid-session task attachment (retroactive hook injection is not possible)
- Quick-reply from Kanban card (user responds via cmux terminal directly)
- iMessage, Calendar, Email integrations
- Multi-user or remote access
- Windows or Linux support
- MCP server configuration per task (Phase 2 candidate)
- Plugin system
