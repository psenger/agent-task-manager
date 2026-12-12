# Implement command and script tasks

1. Add typed prompt and command configurations. Decode legacy prompt fields and preserve task identity and schedule.
2. Add **LLM Prompt** and **Command or Script** to the task form. Show only the fields for the selected type. Use **LLM CLI Path** for the Claude executable. Store new command tasks disabled and require disabling an active command task before editing. Complete the edit sheet save path and show storage failures in place.
3. Serialize LaunchAgent property lists with Foundation. Pass command arguments as an ordered array. Validate the executable before enabling and preserve the existing Claude invocation.
4. Verify legacy decoding and argument generation, command creation and editing, persistence through restart, disabled copies, invalid executable handling, and manual and scheduled launches with disposable scripts.
