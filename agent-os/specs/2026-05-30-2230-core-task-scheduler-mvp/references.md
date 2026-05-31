# References for Core Task Scheduler

## Similar Implementations

No existing code references. The codebase is greenfield scaffolding — only `.gitkeep` files
exist in `AgentTaskManager/` subdirectories.

## External References

### launchd plist format
- `man launchd.plist` — authoritative reference for all plist keys
- Key keys: `Label`, `ProgramArguments`, `WorkingDirectory`, `StandardOutPath`,
  `StandardErrorPath`, `RunAtLoad`, `StartInterval`, `StartCalendarInterval`

### launchctl commands used
- `launchctl bootstrap gui/{uid} {plistPath}` — load a user agent
- `launchctl bootout gui/{uid} {plistPath}` — unload a user agent
- `launchctl kickstart -k gui/{uid}/{label}` — run now (kill existing if running)
- `launchctl list {label}` — check status; stdout includes `LastExitStatus`

### Foundation.Process
- Used to shell out to launchctl — `Process`, `Pipe`, `FileHandle`
- Captures stdout/stderr from launchctl for error surfacing

### UserNotifications
- `UNUserNotificationCenter` for macOS notification delivery
- `UNMutableNotificationContent` for notification payload
- `requestAuthorization(options:)` for permission on first launch

### DispatchSource for file watching
- `DispatchSource.makeFileSystemObjectSource(fileDescriptor:eventMask:queue:)`
- `DispatchSource.FileSystemEvent.write` to detect log file modifications
