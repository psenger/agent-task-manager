<div align="center">

<img src="docs/assets/agent-task-manager-icon.png" width="72" height="72" alt="">

# Agent Task Manager

**Run Claude Code prompts, commands, and scripts on a schedule.**

</div>

Give Agent Task Manager a Markdown prompt or an executable, a project folder,
and a schedule. It uses macOS LaunchAgents to run the task in that folder, even
when the app is closed. Output and errors go to log files you choose.

For example, save a prompt that reviews the week's commits and drafts a changelog,
then set it to run every Monday at 9 a.m. Tasks can run on demand, at login,
at a fixed interval, or on a daily, weekly, or monthly calendar schedule.

<p align="center">
  <img src="docs/assets/task-setup.png" width="680"
       alt="Task form showing a weekly changelog draft scheduled for Mondays at 9 a.m.">
</p>

## Install

Download the signed, notarized DMG from the [latest GitHub release](https://github.com/psenger/agent-task-manager/releases/latest).
Open the DMG and drag **Agent Task Manager** to **Applications**. The app runs
on Apple silicon and Intel Macs with macOS 14 (Sonoma) or later. Claude prompt
tasks require Claude Code to be installed and signed in.

## Build and run

`make run` builds and opens the app with Xcode 16 or later. To build in Xcode,
open the project, select the **AgentTaskManager** scheme and **My Mac**, then
press **⌘R**.

```sh
open AgentTaskManager.xcodeproj
```

`make help` lists the build, test, and packaging commands.

## Run your first task

```sh
demo_dir="$(mktemp -d /tmp/agent-task-demo.XXXXXX)"
printf '%s\n' 'Reply with the words Agent Task Manager is working.' > "$demo_dir/task.md"
printf '%s\n' "$demo_dir"
command -v claude
```

1. Click **Add Task** and name it **First run**. Choose the `task.md` you just
   created and use its folder as the **Working Directory**.
2. Set **Stdout Log** and **Stderr Log** to the full paths for `stdout.log` and
   `stderr.log` in that folder. Under **Advanced**, enter the path printed by
   `command -v claude` in **LLM CLI Path**.
3. Leave the schedule on **Manual** and **Enable on Save** off, then click **Save**.
   Turn on the task’s switch under **My Tasks** to register it with macOS.
4. Select the task, click **Run Now**, and open `stdout.log` to see the result.
   If Claude reports an error, check `stderr.log`.

## Project status

Agent Task Manager is in early development. Automatic run history and completion
notifications are still being built.

## Project structure

- [AgentTaskManager](AgentTaskManager/) contains the SwiftUI app, LaunchAgent
  service, and task persistence.
- [AgentTaskManagerTests](AgentTaskManagerTests/) covers LaunchAgent configuration.
- [AgentTaskManagerUITests](AgentTaskManagerUITests/) contains the window-launch test.
- [Product notes](agent-os/product/Product.md) explain the scope and feature plans.

## Agent-OS

This project uses [Agent-OS v3](https://github.com/buildermethods/agent-os).
Run `/plan-product` to establish product context, `/discover-standards` to extract
patterns, and `/shape-spec` in Plan Mode for new features.
