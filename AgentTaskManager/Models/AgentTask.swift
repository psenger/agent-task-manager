import Foundation

struct AgentTask: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var execution: TaskExecution
    var workingDirectory: String
    var stdoutPath: String
    var stderrPath: String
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

enum TaskExecution: Codable, Hashable, Sendable {
    static let defaultLLMCLIPath = "/usr/local/bin/claude"

    case prompt(filePath: String, cliPath: String)
    case command(executablePath: String, arguments: [String])

    var isCommand: Bool {
        if case .command = self { return true }
        return false
    }

    var programArguments: [String] {
        switch self {
        case .prompt(let filePath, let cliPath):
            [cliPath, "-p", "run the prompt @\(URL(fileURLWithPath: filePath).lastPathComponent)"]
        case .command(let executablePath, let arguments):
            [executablePath] + arguments
        }
    }
}

extension AgentTask {
    private enum CodingKeys: String, CodingKey {
        case id, name, execution, workingDirectory, stdoutPath, stderrPath, schedule, isEnabled, createdAt
    }

    private struct LegacyPrompt: Decodable {
        let taskFilePath: String
        let claudeBinaryPath: String
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.execution) {
            execution = try values.decode(TaskExecution.self, forKey: .execution)
        } else {
            let prompt = try LegacyPrompt(from: decoder)
            execution = .prompt(filePath: prompt.taskFilePath, cliPath: prompt.claudeBinaryPath)
        }
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        workingDirectory = try values.decode(String.self, forKey: .workingDirectory)
        stdoutPath = try values.decode(String.self, forKey: .stdoutPath)
        stderrPath = try values.decode(String.self, forKey: .stderrPath)
        schedule = try values.decode(AgentSchedule.self, forKey: .schedule)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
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
