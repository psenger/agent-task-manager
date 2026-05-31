# ADR-002: Hook Injection Strategy

**Date:** 2026-05-24  
**Status:** Decided  
**Decider:** Philip Senger

---

## Context

Claude Code hooks (`PreToolUse`, `PostToolUse`, `Stop`, `Notification`) must be active in a session for cmux-o to receive lifecycle events. Hooks are configured in `.claude/settings.json` files and are read at session start — they cannot be injected into a running session.

Three locations exist where hooks can be configured:

| Location | Scope | Owned by |
|---|---|---|
| `~/.claude/settings.json` | Global — every Claude session on the machine | User |
| `<project>/.claude/settings.json` | Project — sessions run inside that directory | Project |
| `--settings <file-or-json>` CLI flag | Per-invocation — only the session being launched | cmux-o |

---

## Rejected: Project-level `.claude/settings.json`

**The user is not comfortable with cmux-o writing to project-level settings files.**

Consequences of this approach:
- cmux-o would silently modify files inside the user's project directories.
- Those changes appear in `git status` and pollute commits if not gitignored.
- Different projects may already have `.claude/settings.json` files with their own hooks — cmux-o would need to merge, risk overwriting, and manage conflicts.
- Removing cmux-o would require manually cleaning up settings files across all previously-used projects.
- **This option is rejected.**

---

## Rejected: Global `~/.claude/settings.json`

Consequences of this approach:
- Every Claude session on the machine fires hooks to cmux-o, including sessions the user started manually with no intention of Kanban tracking.
- The cmux-o daemon must be running or all hook `curl` calls fail silently on every Claude session everywhere.
- Creates noise: orphan events from untracked sessions must be filtered continuously.
- User's existing global hooks would need to be merged with cmux-o hooks without clobbering them.
- **This option is viable as a fallback but undesirable as the primary mechanism.**

---

## Chosen: `--settings` CLI Flag (Per-invocation JSON)

The `claude` CLI accepts `--settings <file-or-json>` — a JSON string or path to a temporary settings file loaded for that session only. cmux-o passes hook configuration at launch time:

```
claude -p "<prompt>" \
  --settings '{"hooks": {"PreToolUse": [...], "PostToolUse": [...], "Stop": [...], "Notification": [...]}}' \
  --cwd <working-dir> \
  ...other flags
```

**Consequences (all positive):**
- No project files are modified.
- No global settings are touched.
- Hooks are scoped exactly to the session cmux-o launched — zero side effects.
- If cmux-o is not running, only cmux-o-launched sessions are affected, not the user's other Claude sessions.
- No merge conflicts with existing settings files.
- Clean uninstall — removing cmux-o leaves zero artifacts in settings files.

**One constraint:** The `--settings` flag merges with (does not replace) `~/.claude/settings.json` and project-level settings. If the user already has hooks configured globally, both sets of hooks fire. cmux-o must handle duplicate or unexpected events gracefully.

---

## Decision

Use `--settings` with an inline JSON string for all cmux-o-launched sessions. Do not write to project-level or global settings files under any circumstances.
