# Command and script tasks

- Extend the local task scheduler to run executables and scripts alongside Claude prompt files.
- Command tasks take one executable path and one value per argument. Users can choose an interpreter explicitly for scripts that need one.
- Use **LLM CLI Path** for prompt tasks and identify Claude as the current runner. Codex support is outside this feature.
- Keep task identity, schedules, output paths, and copy behavior across task kinds. Existing saved prompts remain readable. Discovered LaunchAgents keep their existing import behavior.
