import Foundation
import Observation

@Observable
@MainActor
final class CreateEditTaskViewModel {
    var name: String = ""
    var taskKind: TaskKind = .prompt
    var taskFilePath: String = ""
    var llmCLIPath = TaskExecution.defaultLLMCLIPath
    var executablePath = ""
    var arguments: [Argument] = []
    var workingDirectory: String = ""
    var stdoutPath: String = ""
    var stderrPath: String = ""
    var scheduleType: ScheduleType = .manual
    var intervalValue: Int = 1
    var intervalUnit: IntervalUnit = .hours
    var calendarGranularity: CalendarGranularity = .daily
    var calendarEntries: [CalendarEntry] = [CalendarEntry()]
    var isEnabled: Bool = false
    private var originalSchedule: (stored: AgentSchedule, form: AgentSchedule)?

    enum TaskKind: String, CaseIterable {
        case prompt = "LLM Prompt"
        case command = "Command or Script"
    }

    struct Argument: Identifiable {
        let id = UUID()
        var value = ""
    }

    struct CalendarEntry: Identifiable {
        var id = UUID()
        var time: Date = Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? Date()
        var weekday: Int = 2
        var day: Int = 1
    }

    enum ScheduleType: String, CaseIterable {
        case manual = "Manual"
        case onLogin = "On Login"
        case interval = "Interval"
        case calendar = "Calendar"
    }

    enum IntervalUnit: String, CaseIterable {
        case minutes = "Minutes"
        case hours = "Hours"

        func toSeconds(_ value: Int) -> Int {
            switch self {
            case .minutes: return value * 60
            case .hours: return value * 3600
            }
        }
    }

    enum CalendarGranularity: String, CaseIterable {
        case daily = "Daily"
        case weekly = "Weekly"
        case monthly = "Monthly"
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !workingDirectory.isEmpty
            && !stdoutPath.isEmpty
            && !stderrPath.isEmpty
            && (taskKind == .prompt ? !taskFilePath.isEmpty : commandValidationMessage == nil)
    }

    var commandValidationMessage: String? {
        guard executablePath.hasPrefix("/") else {
            return "Enter an absolute executable path, such as /bin/zsh."
        }
        guard !executablePath.utf8.contains(0), arguments.allSatisfy({ !$0.value.utf8.contains(0) }) else {
            return "Executable paths and arguments must contain valid text without null characters."
        }
        return nil
    }

    func addCalendarEntry() {
        calendarEntries.append(CalendarEntry())
    }

    func removeCalendarEntry(at index: Int) {
        guard calendarEntries.count > 1, calendarEntries.indices.contains(index) else { return }
        calendarEntries.remove(at: index)
    }

    func populate(from task: AgentTask) {
        name = task.name
        switch task.execution {
        case .prompt(let filePath, let cliPath):
            taskKind = .prompt
            taskFilePath = filePath
            llmCLIPath = cliPath
        case .command(let path, let values):
            taskKind = .command
            executablePath = path
            arguments = values.map { Argument(value: $0) }
        }
        workingDirectory = task.workingDirectory
        stdoutPath = task.stdoutPath
        stderrPath = task.stderrPath
        isEnabled = task.isEnabled
        switch task.schedule {
        case .manual:
            scheduleType = .manual
        case .onLogin:
            scheduleType = .onLogin
        case .interval(let s):
            scheduleType = .interval
            if s % 3600 == 0 { intervalValue = s / 3600; intervalUnit = .hours }
            else { intervalValue = max(1, s / 60); intervalUnit = .minutes }
        case .calendar(let entries):
            scheduleType = .calendar
            if entries.first?.weekday != nil { calendarGranularity = .weekly }
            else if entries.first?.day != nil { calendarGranularity = .monthly }
            else { calendarGranularity = .daily }
            calendarEntries = entries.map { cal -> CalendarEntry in
                var comps = DateComponents()
                comps.hour = cal.hour ?? 9
                comps.minute = cal.minute ?? 0
                var entry = CalendarEntry()
                entry.time = Calendar.current.date(from: comps) ?? entry.time
                entry.weekday = cal.weekday ?? 2
                entry.day = cal.day ?? 1
                return entry
            }
        }
        originalSchedule = (task.schedule, scheduleFromForm)
    }

    func buildTask(editing existing: AgentTask? = nil) -> AgentTask {
        let execution: TaskExecution = switch taskKind {
        case .prompt: .prompt(filePath: taskFilePath, cliPath: llmCLIPath)
        case .command: .command(executablePath: executablePath, arguments: arguments.map(\.value))
        }
        let schedule = scheduleFromForm
        var task = AgentTask(
            name: name,
            execution: execution,
            workingDirectory: workingDirectory,
            stdoutPath: stdoutPath,
            stderrPath: stderrPath,
            schedule: schedule,
            isEnabled: taskKind == .prompt && isEnabled
        )
        if let existing {
            task.id = existing.id
            task.createdAt = existing.createdAt
        }
        if let originalSchedule, originalSchedule.form == schedule {
            task.schedule = originalSchedule.stored
        }
        return task
    }

    private var scheduleFromForm: AgentSchedule {
        switch scheduleType {
        case .manual: .manual
        case .onLogin: .onLogin
        case .interval: .interval(seconds: intervalUnit.toSeconds(intervalValue))
        case .calendar: .calendar(calendarEntries.map { buildCalendarSchedule($0) })
        }
    }

    private func buildCalendarSchedule(_ entry: CalendarEntry) -> CalendarSchedule {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: entry.time)
        switch calendarGranularity {
        case .daily:
            return CalendarSchedule(minute: comps.minute, hour: comps.hour)
        case .weekly:
            return CalendarSchedule(minute: comps.minute, hour: comps.hour, weekday: entry.weekday)
        case .monthly:
            return CalendarSchedule(minute: comps.minute, hour: comps.hour, day: entry.day)
        }
    }
}
