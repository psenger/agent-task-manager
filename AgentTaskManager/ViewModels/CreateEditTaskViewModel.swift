import Foundation
import Observation

@Observable
@MainActor
final class CreateEditTaskViewModel {
    var name: String = ""
    var taskFilePath: String = ""
    var workingDirectory: String = ""
    var stdoutPath: String = ""
    var stderrPath: String = ""
    var claudeBinaryPath: String = "/usr/local/bin/claude"
    var scheduleType: ScheduleType = .manual
    var intervalSeconds: Int = 3600
    var calendarSchedule: CalendarSchedule = CalendarSchedule(minute: 0, hour: 9)
    var isEnabled: Bool = false

    enum ScheduleType: String, CaseIterable {
        case manual = "Manual"
        case onLogin = "On Login"
        case interval = "Interval"
        case calendar = "Calendar"
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !taskFilePath.isEmpty
            && !workingDirectory.isEmpty
            && !stdoutPath.isEmpty
            && !stderrPath.isEmpty
    }

    func populate(from task: AgentTask) {
        name = task.name
        taskFilePath = task.taskFilePath
        workingDirectory = task.workingDirectory
        stdoutPath = task.stdoutPath
        stderrPath = task.stderrPath
        claudeBinaryPath = task.claudeBinaryPath
        isEnabled = task.isEnabled
        switch task.schedule {
        case .manual: scheduleType = .manual
        case .onLogin: scheduleType = .onLogin
        case .interval(let s): scheduleType = .interval; intervalSeconds = s
        case .calendar(let c): scheduleType = .calendar; calendarSchedule = c
        }
    }

    func buildTask(editing existing: AgentTask? = nil) -> AgentTask {
        let schedule: AgentSchedule = switch scheduleType {
        case .manual: .manual
        case .onLogin: .onLogin
        case .interval: .interval(seconds: intervalSeconds)
        case .calendar: .calendar(calendarSchedule)
        }
        var task = AgentTask(
            name: name,
            taskFilePath: taskFilePath,
            workingDirectory: workingDirectory,
            stdoutPath: stdoutPath,
            stderrPath: stderrPath,
            claudeBinaryPath: claudeBinaryPath,
            schedule: schedule,
            isEnabled: isEnabled
        )
        if let existing {
            task.id = existing.id
            task.createdAt = existing.createdAt
        }
        return task
    }
}
