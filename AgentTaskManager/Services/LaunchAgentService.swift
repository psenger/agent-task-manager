import Foundation

enum LaunchAgentError: Error, LocalizedError {
    case plistWriteFailure(Error)
    case launchctlFailed(exitCode: Int32, output: String)
    case agentNotInstalled

    var errorDescription: String? {
        switch self {
        case .plistWriteFailure(let err): return "Failed to write plist: \(err.localizedDescription)"
        case .launchctlFailed(let code, let out): return "launchctl failed (exit \(code)): \(out)"
        case .agentNotInstalled: return "Agent plist is not installed"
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

    func generatePlist(_ task: AgentTask) -> String {
        var scheduleXML = ""
        switch task.schedule {
        case .manual:
            break
        case .onLogin:
            scheduleXML = "\t<key>RunAtLoad</key>\n\t<true/>\n"
        case .interval(let seconds):
            scheduleXML = "\t<key>StartInterval</key>\n\t<integer>\(seconds)</integer>\n"
        case .calendar(let cal):
            scheduleXML = calendarScheduleXML(cal)
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>Label</key>
        \t<string>\(task.plistLabel)</string>
        \t<key>ProgramArguments</key>
        \t<array>
        \t\t<string>\(task.claudeBinaryPath)</string>
        \t\t<string>-p</string>
        \t\t<string>run the prompt @\(URL(fileURLWithPath: task.taskFilePath).lastPathComponent)</string>
        \t</array>
        \t<key>WorkingDirectory</key>
        \t<string>\(task.workingDirectory)</string>
        \t<key>StandardOutPath</key>
        \t<string>\(task.stdoutPath)</string>
        \t<key>StandardErrorPath</key>
        \t<string>\(task.stderrPath)</string>
        \(scheduleXML)</dict>
        </plist>
        """
    }

    private func calendarScheduleXML(_ cal: CalendarSchedule) -> String {
        var entries = ""
        if let minute = cal.minute { entries += "\t\t<key>Minute</key>\n\t\t<integer>\(minute)</integer>\n" }
        if let hour = cal.hour { entries += "\t\t<key>Hour</key>\n\t\t<integer>\(hour)</integer>\n" }
        if let weekday = cal.weekday { entries += "\t\t<key>Weekday</key>\n\t\t<integer>\(weekday)</integer>\n" }
        if let day = cal.day { entries += "\t\t<key>Day</key>\n\t\t<integer>\(day)</integer>\n" }
        if let month = cal.month { entries += "\t\t<key>Month</key>\n\t\t<integer>\(month)</integer>\n" }
        return "\t<key>StartCalendarInterval</key>\n\t<dict>\n\(entries)\t</dict>\n"
    }

    func install(_ task: AgentTask) throws {
        let content = generatePlist(task)
        do {
            try content.write(to: plistURL(for: task), atomically: true, encoding: .utf8)
        } catch {
            throw LaunchAgentError.plistWriteFailure(error)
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
                return DiscoveredLaunchAgent(
                    label: label,
                    plistURL: url,
                    programArguments: args,
                    workingDirectory: plist["WorkingDirectory"] as? String,
                    stdoutPath: plist["StandardOutPath"] as? String,
                    stderrPath: plist["StandardErrorPath"] as? String,
                    isLoaded: isLoaded(label: label)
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
