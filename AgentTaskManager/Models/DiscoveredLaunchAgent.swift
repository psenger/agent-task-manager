import Foundation

struct DiscoveredLaunchAgent: Identifiable, Hashable, Sendable {
    var id: String { label }
    let label: String
    let plistURL: URL
    let programArguments: [String]
    let workingDirectory: String?
    let stdoutPath: String?
    let stderrPath: String?
    let isLoaded: Bool

    // Scheduling
    let runAtLoad: Bool
    let keepAlive: Bool
    let startInterval: Int?
    let startCalendarInterval: [[String: Int]]?

    var executablePath: String {
        programArguments.first ?? ""
    }

    var commandSummary: String {
        programArguments.joined(separator: " ")
    }

    var scheduleDescription: String {
        var parts: [String] = []

        if runAtLoad { parts.append("Run at login") }
        if keepAlive { parts.append("Restart on exit") }

        if let interval = startInterval {
            if interval < 60 { parts.append("Every \(interval)s") }
            else if interval < 3600 { parts.append("Every \(interval / 60)m") }
            else { parts.append("Every \(interval / 3600)h") }
        }

        if let calendars = startCalendarInterval {
            let formatted = calendars.compactMap { calendarEntryDescription($0) }
            parts.append(contentsOf: formatted)
        }

        return parts.isEmpty ? "Manual" : parts.joined(separator: ", ")
    }

    private func calendarEntryDescription(_ entry: [String: Int]) -> String? {
        guard !entry.isEmpty else { return nil }
        let hour = entry["Hour"]
        let minute = entry["Minute"] ?? 0
        let weekday = entry["Weekday"]
        let day = entry["Day"]

        if let hour {
            let time = String(format: "%02d:%02d", hour, minute)
            if let weekday {
                let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
                let dayName = weekday < days.count ? days[weekday] : "Weekday \(weekday)"
                return "\(dayName) at \(time)"
            }
            if let day {
                return "Day \(day) at \(time)"
            }
            return "Daily at \(time)"
        }
        return entry.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: " ")
    }

    func draftAgentTask() -> AgentTask {
        let schedule: AgentSchedule = {
            if let interval = startInterval { return .interval(seconds: interval) }
            if let calendars = startCalendarInterval, !calendars.isEmpty {
                let entries = calendars.map {
                    CalendarSchedule(minute: $0["Minute"], hour: $0["Hour"],
                                     weekday: $0["Weekday"], day: $0["Day"], month: $0["Month"])
                }
                return .calendar(entries)
            }
            if runAtLoad { return .onLogin }
            return .manual
        }()

        return AgentTask(
            name: label,
            execution: .prompt(filePath: "", cliPath: programArguments.first ?? TaskExecution.defaultLLMCLIPath),
            workingDirectory: workingDirectory ?? "",
            stdoutPath: stdoutPath ?? "",
            stderrPath: stderrPath ?? "",
            schedule: schedule,
            isEnabled: isLoaded
        )
    }
}
