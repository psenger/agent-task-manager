import Foundation

struct AgentTask: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var taskFilePath: String
    var workingDirectory: String
    var stdoutPath: String
    var stderrPath: String
    var claudeBinaryPath: String = "/usr/local/bin/claude"
    var schedule: AgentSchedule
    var isEnabled: Bool = false
    var createdAt: Date = Date()

    var plistLabel: String {
        "com.agentTaskManager.\(id.uuidString.lowercased())"
    }

    var scheduleDescription: String {
        switch schedule {
        case .manual: return "Manual"
        case .onLogin: return "On Login"
        case .interval(let seconds):
            if seconds < 3600 { return "Every \(seconds / 60)m" }
            return "Every \(seconds / 3600)h"
        case .calendar(let entries):
            return entries.map { $0.shortDescription }.joined(separator: ", ")
        }
    }
}

enum AgentSchedule: Codable, Hashable, Sendable {
    case manual
    case onLogin
    case interval(seconds: Int)
    case calendar([CalendarSchedule])
}

struct CalendarSchedule: Codable, Hashable, Sendable {
    var minute: Int?
    var hour: Int?
    var weekday: Int?
    var day: Int?
    var month: Int?

    private static let weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    var shortDescription: String {
        let time = hour.map { String(format: "%02d:%02d", $0, minute ?? 0) } ?? "?:??"
        if let weekday, weekday < Self.weekdayNames.count {
            return "\(Self.weekdayNames[weekday]) \(time)"
        }
        if let day { return "\(ordinal(day)) \(time)" }
        return time
    }

    private func ordinal(_ n: Int) -> String {
        switch n {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(n)th"
        }
    }
}
