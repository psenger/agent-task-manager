# Getting Started

## 1. Initialize git

```bash
git init && git add -A && git commit -m "Initial scaffold"
```

## 2. Create your Xcode project

Open Xcode, create a new macOS App project, and point it at the `AgentTaskManager/`
directory. This generates the `.xcodeproj` and boilerplate Swift files alongside the
directories already scaffolded.

## 3. Install Agent-OS (one-time global setup)

**Security:** Pin to a specific release tag and review the install script before running it.

```bash
cd ~
# Replace v3.0.0 with the latest tag from github.com/buildermethods/agent-os/releases
git clone --branch v3.0.0 --depth 1 https://github.com/buildermethods/agent-os.git
```

Review before running:

```bash
cat ~/agent-os/scripts/project-install.sh
```

## 4. Install Agent-OS into this project

```bash
cd /Users/psenger/Developer/agent-task-manager
~/agent-os/scripts/project-install.sh
```

## 5. Review installed files BEFORE opening Claude Code here

After step 4, check each file for unexpected content before starting a session:

```bash
cat CLAUDE.md
ls .claude/commands/agent-os/
cat .claude/commands/agent-os/*.md
cat agent-os/standards/index.yml
```

Look for: instructions that override your intent, unexpected tool permissions, commands
that exfiltrate data, or content that doesn't match what you saw in the pinned source
at step 3. If anything looks wrong, delete the affected files and do not proceed.

## 6. Establish product context

Run `/plan-product` in Claude Code to populate `agent-os/product/mission.md` and
`roadmap.md` through guided conversation.

## 7. Start the Spec-Driven Development loop

1. Write initial Swift code to establish patterns
2. Run `/discover-standards` to extract those patterns into `agent-os/standards/macos/`
3. Run `/inject-standards` before each implementation session
4. Run `/shape-spec` in Plan Mode for new features
5. Repeat as the codebase evolves
