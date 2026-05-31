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
    var intervalValue: Int = 1
    var intervalUnit: IntervalUnit = .hours
    var calendarGranularity: CalendarGranularity = .daily
    var calendarEntries: [CalendarEntry] = [CalendarEntry()]
    var isEnabled: Bool = false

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
            && !taskFilePath.isEmpty
            && !workingDirectory.isEmpty
            && !stdoutPath.isEmpty
            && !stderrPath.isEmpty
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
        taskFilePath = task.taskFilePath
        workingDirectory = task.workingDirectory
        stdoutPath = task.stdoutPath
        stderrPath = task.stderrPath
        claudeBinaryPath = task.claudeBinaryPath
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
            guard let first = entries.first else { return }
            if first.weekday != nil { calendarGranularity = .weekly }
            else if first.day != nil { calendarGranularity = .monthly }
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
    }

    func buildTask(editing existing: AgentTask? = nil) -> AgentTask {
        let schedule: AgentSchedule = switch scheduleType {
        case .manual: .manual
        case .onLogin: .onLogin
        case .interval: .interval(seconds: intervalUnit.toSeconds(intervalValue))
        case .calendar: .calendar(calendarEntries.map { buildCalendarSchedule($0) })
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
