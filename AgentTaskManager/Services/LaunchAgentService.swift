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
        case .calendar(let entries):
            scheduleXML = calendarScheduleXML(entries)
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

    private func calendarScheduleXML(_ schedules: [CalendarSchedule]) -> String {
        guard !schedules.isEmpty else { return "" }
        if schedules.count == 1 {
            return "\t<key>StartCalendarInterval</key>\n\t<dict>\n\(calendarEntryXML(schedules[0]))\t</dict>\n"
        }
        let dicts = schedules.map { "\t\t<dict>\n\(calendarEntryXML($0, indent: "\t\t\t"))\t\t</dict>" }.joined(separator: "\n")
        return "\t<key>StartCalendarInterval</key>\n\t<array>\n\(dicts)\n\t</array>\n"
    }

    private func calendarEntryXML(_ cal: CalendarSchedule, indent: String = "\t\t") -> String {
        var xml = ""
        if let minute = cal.minute { xml += "\(indent)<key>Minute</key>\n\(indent)<integer>\(minute)</integer>\n" }
        if let hour = cal.hour { xml += "\(indent)<key>Hour</key>\n\(indent)<integer>\(hour)</integer>\n" }
        if let weekday = cal.weekday { xml += "\(indent)<key>Weekday</key>\n\(indent)<integer>\(weekday)</integer>\n" }
        if let day = cal.day { xml += "\(indent)<key>Day</key>\n\(indent)<integer>\(day)</integer>\n" }
        if let month = cal.month { xml += "\(indent)<key>Month</key>\n\(indent)<integer>\(month)</integer>\n" }
        return xml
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
