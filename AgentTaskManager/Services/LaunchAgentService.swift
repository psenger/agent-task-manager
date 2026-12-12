import Foundation

enum LaunchAgentError: Error, LocalizedError {
    case plistWriteFailure(Error)
    case launchctlFailed(exitCode: Int32, output: String)
    case agentNotInstalled
    case invalidExecutable(String)

    var errorDescription: String? {
        switch self {
        case .plistWriteFailure(let err): return "Failed to write plist: \(err.localizedDescription)"
        case .launchctlFailed(let code, let out): return "launchctl failed (exit \(code)): \(out)"
        case .agentNotInstalled: return "Agent plist is not installed"
        case .invalidExecutable(let path): return "Choose an absolute path to an executable file. \(path) cannot be run."
        }
    }
}

actor LaunchAgentService {
    private let uid = getuid()

    private var launchAgentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
    }

    private func plistURL(for task: AgentTask) -> URL {
        launchAgentsDirectory.appendingPathComponent("\(task.plistLabel).plist")
    }

    func generatePlist(_ task: AgentTask) throws -> Data {
        var plist: [String: Any] = [
            "Label": task.plistLabel,
            "ProgramArguments": task.execution.programArguments,
            "WorkingDirectory": task.workingDirectory,
            "StandardOutPath": task.stdoutPath,
            "StandardErrorPath": task.stderrPath
        ]

        switch task.schedule {
        case .manual:
            break
        case .onLogin:
            plist["RunAtLoad"] = true
        case .interval(let seconds):
            plist["StartInterval"] = seconds
        case .calendar(let entries):
            let calendars = entries.map { entry in
                [
                    "Minute": entry.minute,
                    "Hour": entry.hour,
                    "Weekday": entry.weekday,
                    "Day": entry.day,
                    "Month": entry.month
                ].compactMapValues { $0 }
            }
            if calendars.count == 1 {
                plist["StartCalendarInterval"] = calendars[0]
            } else if !calendars.isEmpty {
                plist["StartCalendarInterval"] = calendars
            }
        }

        return try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    func install(_ task: AgentTask) throws {
        if case .command(let executablePath, _) = task.execution {
            var isDirectory: ObjCBool = false
            let files = FileManager.default
            guard executablePath.hasPrefix("/"),
                  files.fileExists(atPath: executablePath, isDirectory: &isDirectory),
                  !isDirectory.boolValue,
                  files.isExecutableFile(atPath: executablePath) else {
                throw LaunchAgentError.invalidExecutable(executablePath)
            }
        }

        do {
            let content = try generatePlist(task)
            try FileManager.default.createDirectory(at: launchAgentsDirectory, withIntermediateDirectories: true)
            try content.write(to: plistURL(for: task), options: .atomic)
        } catch {
            throw LaunchAgentError.plistWriteFailure(error)
        }
    }

    func enable(_ task: AgentTask) throws {
        try install(task)
        do {
            try load(task)
        } catch {
            try? uninstall(task)
            throw error
        }
    }

    func disable(_ task: AgentTask) throws {
        try unload(task)
        do {
            try uninstall(task)
        } catch {
            try? load(task)
            throw error
        }
    }

    func uninstall(_ task: AgentTask) throws {
        let url = plistURL(for: task)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    func load(_ task: AgentTask) throws {
        let url = plistURL(for: task)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LaunchAgentError.agentNotInstalled
        }
        try runLaunchctl(["bootstrap", "gui/\(uid)", url.path])
    }

    func unload(_ task: AgentTask) throws {
        let url = plistURL(for: task)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try runLaunchctl(["bootout", "gui/\(uid)", url.path])
    }

    func runNow(_ task: AgentTask) throws {
        try runLaunchctl(["kickstart", "-k", "gui/\(uid)/\(task.plistLabel)"])
    }

    func isLoaded(_ task: AgentTask) -> Bool {
        isLoaded(label: task.plistLabel)
    }

    func discoverExternalAgents(managedLabels: Set<String>) -> [DiscoveredLaunchAgent] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: launchAgentsDirectory,
            includingPropertiesForKeys: nil
        ) else { return [] }

        return urls
            .filter { $0.pathExtension == "plist" }
            .compactMap { url -> DiscoveredLaunchAgent? in
                guard
                    let data = try? Data(contentsOf: url),
                    let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                    let label = plist["Label"] as? String,
                    !managedLabels.contains(label)
                else { return nil }

                let args = plist["ProgramArguments"] as? [String] ?? []

                // KeepAlive can be a plain Bool or a conditions dict — treat either as true
                let keepAlive: Bool
                if let b = plist["KeepAlive"] as? Bool { keepAlive = b }
                else { keepAlive = plist["KeepAlive"] != nil }

                // StartCalendarInterval can be a single dict or an array of dicts
                let calendarIntervals: [[String: Int]]?
                if let single = plist["StartCalendarInterval"] as? [String: Int] {
                    calendarIntervals = [single]
                } else if let multi = plist["StartCalendarInterval"] as? [[String: Int]] {
                    calendarIntervals = multi
                } else {
                    calendarIntervals = nil
                }

                return DiscoveredLaunchAgent(
                    label: label,
                    plistURL: url,
                    programArguments: args,
                    workingDirectory: plist["WorkingDirectory"] as? String,
                    stdoutPath: plist["StandardOutPath"] as? String,
                    stderrPath: plist["StandardErrorPath"] as? String,
                    isLoaded: isLoaded(label: label),
                    runAtLoad: plist["RunAtLoad"] as? Bool ?? false,
                    keepAlive: keepAlive,
                    startInterval: plist["StartInterval"] as? Int,
                    startCalendarInterval: calendarIntervals
                )
            }
            .sorted { $0.label < $1.label }
    }

    private func isLoaded(label: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["list", label]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    @discardableResult
    private func runLaunchctl(_ args: [String]) throws -> String {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = args
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errOutput = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0 else {
            throw LaunchAgentError.launchctlFailed(
                exitCode: process.terminationStatus,
                output: [output, errOutput].filter { !$0.isEmpty }.joined(separator: "\n")
            )
        }
        return output
    }
}
