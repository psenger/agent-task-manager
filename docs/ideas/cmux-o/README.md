Philip,

Here are the architecture notes from our Claude Code Kanban conversation today.

---

# Claude Code Kanban Task Manager — Architecture Notes

Captured: May 24, 2026

---

## Overview

A native Mac app (or local web app) that fires off Claude Code agents, displays their status on a Kanban board, supports recurring and scheduled tasks, connects manual interactive sessions, and respects .claude directory hierarchy per project.

---

## Claude Code Lifecycle

### Session Modes

- Interactive: claude — reads stdin, outputs to terminal, blocks waiting for user input
- Non-interactive (print): claude -p "prompt" — runs prompt, exits when done

For automated tasks, use print mode. For gated/interactive tasks, use a PTY bridge.

### Directory Hierarchy (git-like)

~/.claude/settings.json <- global (always loaded)
~/projects/myapp/.claude/settings.json <- project (loaded if CWD is inside)

Claude Code walks up from the working directory and merges settings. Setting cwd per task automatically picks up the correct project settings.

### Hook Events

Hooks are shell commands configured in .claude/settings.json that fire at lifecycle points.

PreToolUse — Before any tool call (can block with exit code 2)
PostToolUse — After any tool call completes
Notification — When Claude sends a notification or awaits input
Stop — When the session ends (success or error)

Hook stdin payload (PreToolUse / PostToolUse):
{
"session_id": "abc123",
"tool_name": "Bash",
"tool_input": { "command": "npm test" },
"tool_response": "..."
}

Hook stdin payload (Stop):
{
"session_id": "abc123",
"stop_reason": "end_turn" | "error" | "max_tokens"
}

---

## Global Hook Injection

Inject into ~/.claude/settings.json so every Claude Code session — launched by the app or by hand — reports to the Kanban. The -d @- flag pipes stdin (the hook payload) as the POST body. Unknown session_id values become orphan cards — that's how manual sessions auto-attach to the Kanban.

{
"hooks": {
"PreToolUse": [{ "hooks": [{ "type": "command", "command": "curl -sf -X POST http://localhost:3847/hooks/pre-tool -H 'Content-Type: application/json' -d @-" }] }],
"PostToolUse": [{ "hooks": [{ "type": "command", "command": "curl -sf -X POST http://localhost:3847/hooks/post-tool -H 'Content-Type: application/json' -d @-" }] }],
"Stop": [{ "hooks": [{ "type": "command", "command": "curl -sf -X POST http://localhost:3847/hooks/stop -H 'Content-Type: application/json' -d @-" }] }],
"Notification": [{ "hooks": [{ "type": "command", "command": "curl -sf -X POST http://localhost:3847/hooks/notify -H 'Content-Type: application/json' -d @-" }] }]
}
}

---

## Architecture

Kanban UI (SwiftUI / Tauri / React)
WebSocket or IPC — live updates
|
v
Task Server (Node.js / Swift / Rust)
POST /hooks/pre-tool <- Claude Code hooks
POST /hooks/post-tool <- Claude Code hooks
POST /hooks/stop <- Claude Code hooks
POST /hooks/notify <- Claude Code hooks

Process Manager
spawn claude -p "..." with cwd + env
node-pty for interactive sessions

Scheduler (cron expressions per task)
SQLite (tasks, runs, events)

### Kanban States

QUEUED -> STARTING -> RUNNING -> [TOOL_USE] -> DONE
|
NEEDS_INPUT FAILED
|
User responds via PTY bridge
|
RUNNING

### Programmatic Launch

import { spawn } from "child_process";

function launchTask(task) {
const proc = spawn("claude", ["-p", task.prompt], {
cwd: task.workingDir,
env: { ...process.env, CLAUDE_TASK_ID: task.id },
stdio: ["pipe", "pipe", "pipe"],
});
proc.stdout.on("data", (chunk) => appendTaskLog(task.id, chunk.toString()));
proc.on("exit", (code) => { if (code !== 0) markTaskFailed(task.id); });
return proc;
}

---

## Interactive Sessions + Waiting for Input

### PTY Bridge

Use node-pty to spawn interactive sessions. Route keystrokes from the UI through the PTY:

Claude Code <-- PTY --> node-pty <-- IPC/WebSocket --> xterm.js in UI

### Detection of "Waiting for Input"

- Primary: Notification hook fires with the question Claude is asking
- Secondary: PTY output goes quiet while process is alive (3-second debounce)

### Interactive Card Flow

1. Notification hook fires -> card flips to NEEDS_INPUT
2. App plays sound, sends OS notification, surfaces window
3. User clicks card -> embedded terminal (xterm.js) opens
4. Keystrokes route through IPC -> PTY stdin -> Claude
5. Claude responds -> PTY stdout -> xterm.js renders live
6. Card returns to RUNNING

---

## Session Transcripts

Claude Code writes full transcripts to disk automatically:

~/.claude/projects/{url-encoded-cwd-path}/{session-id}.jsonl

Each line is a JSONL event: messages, tool calls, tool results, errors.

Reading in real time:
fs.watch(transcriptPath, () => {
// tail new lines, parse JSON, stream to UI
});

Timeline view per card:
* Session started 2:34pm
-> Read file: src/index.ts
-> Bash: npm test <- 12 tests passing
-> Edit: src/auth.ts <- 3 lines changed
* Waiting for input 2:35pm
-> "Should I update the lock file too?"
* Session resumed
-> Bash: npm install
* Done 2:37pm

---

## Native Mac App — Why It's Right

A browser tab cannot reliably surface itself, play sounds, or deep link. A native app can:

Deep link myapp://task/123 -> URL scheme in Info.plist, handle in AppDelegate
Ring a bell -> NSSound.beep() or custom sound file
Surface window to front -> NSApplication.shared.activate(ignoringOtherApps: true)
Rich notifications + actions -> UNUserNotificationCenter + UNNotificationAction
Menu bar with badge -> NSStatusItem
Dock badge -> NSApp.dockTile.badgeLabel = "3"

### Technology Options

Swift / SwiftUI — Best OS integration, smallest footprint, steepest curve
Tauri — Rust backend + web frontend, native APIs, much lighter than Electron
Electron — Easiest if JS/React, but ships 200MB Chromium — bad for a persistent background app

Recommendation: Swift/SwiftUI if comfortable. Tauri if you want to write the UI in React/web tech.

---

## Registering Tasks From Within a Session

Document a convention in CLAUDE.md:

## Task Registration
To register a new task with the Kanban, curl the task server:
curl -X POST http://localhost:3847/tasks -d '{"prompt":"...","cwd":"...","schedule":"..."}'

Or watch a drop directory (/tmp/claude-tasks/*.json) from a PostToolUse hook.

---

## Recommended Build Order

1. SQLite schema — tasks, runs, events tables
2. Hook receiver — four endpoints, orphan session detection
3. Process manager — spawn, stream logs, correlate with task ID
4. PTY bridge — node-pty + xterm.js for interactive sessions
5. JSONL transcript reader — fs.watch, parse, stream to UI
6. Kanban UI — columns per state, card timeline view
7. Scheduler — cron expressions stored in DB per task
8. Settings manager — read/write .claude/settings.json per project

---

## Key Primitives to Prototype First

The two hardest pieces — everything else is UI:

1. PTY bridge: node-pty spawn + xterm.js render + keystroke routing
2. JSONL transcript reader: tail, parse, stream structured events to UI

Nail these in isolation before building any interface.

---
Sent via Claude · May 24 2026

Sent from my Commodore 64
