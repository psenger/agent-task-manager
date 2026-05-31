# Roadmap — cmux-o

**Date:** 2026-05-24

---

## Phase 1 — Core Kanban + Scheduler

**Goal:** A working Kanban board that tracks Claude Code sessions launched from cmux-o, with a persistent background scheduler.

### Build Order

Each step has a defined verification gate before moving to the next.

| # | Component | Verify |
|---|---|---|
| 1 | SQLite schema | Tasks, runs, events tables created; migrations run cleanly |
| 2 | cmux socket client | Can ping cmux, subscribe to `events.stream`, receive agent hook events |
| 3 | JSONL transcript reader | Tails a live session file, parses events, emits structured timeline entries |
| 4 | Scheduler Daemon (LaunchAgent) | Fires a test task on schedule; catch-up on login works; retry-on-failure works |
| 5 | Task launcher | Spawns `claude -p` in a new cmux workspace with correct flags and env; session ID captured from JSONL path |
| 6 | Kanban state machine | Card transitions through BACKLOG → STARTING → RUNNING → DONE/FAILED/NEEDS_INPUT driven by JSONL + cmux events |
| 7 | SwiftUI Kanban board | Four columns render correctly; cards show face data; filter by project works |
| 8 | Card detail view | Event timeline renders from JSONL; raw output collapsible |
| 9 | Task creation form | Main form + advanced panel; schedule picker; skill picker inserts `/skill-name` into prompt |
| 10 | NEEDS_INPUT flow | Notification fires; card updates; `cmux select-workspace` brings terminal to front |
| 11 | Data retention | 30-day default purge runs; configurable via settings |
| 12 | LaunchAgent installer | App installs/uninstalls itself as a LaunchAgent; starts on login |

### Phase 1 Definition of Done

- User can create a task with a prompt, cwd, model, and optional schedule.
- Task launches `claude -p` in a dedicated cmux workspace.
- Kanban card tracks the session through all states in real time.
- NEEDS_INPUT brings the cmux workspace to front via OS notification.
- Recurring tasks fire on schedule; catch-up on login works for opt-in tasks.
- Task history retained 30 days by default.
- App starts automatically on login via LaunchAgent.

---

## Phase 2 — TBD

Phase 2 scope is defined after Phase 1 ships, based on real usage.

**Known candidates (unordered, unprioritized):**

- Quick-reply from Kanban card for NEEDS_INPUT (vs jumping to terminal)
- iMessage notifications for task state changes
- Calendar integration
- Email notifications
- MCP server configuration per task
- Smarter task templates and prompt library

---

## Key Architectural Decisions

| Decision | Choice | ADR |
|---|---|---|
| UI Platform | Native Swift / SwiftUI | `docs/adr/001-ui-platform.md` |
| Hook injection | `--settings` inline JSON per invocation; never write project or global settings files | `docs/adr/002-hook-injection.md` |
| Session attachment | Must originate from cmux-o or wrapper (no mid-session attach in Phase 1) | PRODUCT_SPEC.md |
| Data source hierarchy | JSONL = ground truth, cmux events = real-time layer | PRODUCT_SPEC.md |
| Scheduler process | macOS LaunchAgent | PRODUCT_SPEC.md |
| Terminal rendering | cmux / Ghostty (cmux-o renders no terminal) | PRODUCT_SPEC.md |
| Task isolation | One cmux workspace per task | PRODUCT_SPEC.md |
| NEEDS_INPUT (Phase 1) | Jump to cmux workspace; user responds in terminal | PRODUCT_SPEC.md |
