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
        case .interval(let seconds): return "Every \(seconds)s"
        case .calendar(let cal): return cal.description
        }
    }
}

enum AgentSchedule: Codable, Hashable, Sendable {
    case manual
    case onLogin
    case interval(seconds: Int)
    case calendar(CalendarSchedule)
}

struct CalendarSchedule: Codable, Hashable, Sendable {
    var minute: Int?
    var hour: Int?
    var weekday: Int?
    var day: Int?
    var month: Int?

    var description: String {
        if let hour, let minute {
            return String(format: "Daily at %02d:%02d", hour, minute)
        }
        if let hour {
            return "Hourly at minute \(hour)"
        }
        return "Scheduled"
    }
}
