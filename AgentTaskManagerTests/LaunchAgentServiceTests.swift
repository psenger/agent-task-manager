import Testing
@testable import AgentTaskManager

@Suite("LaunchAgentService — plist generation")
struct LaunchAgentServiceTests {
    let service = LaunchAgentService()

    private func makeTask(schedule: AgentSchedule) -> AgentTask {
        AgentTask(
            name: "Test Task",
            taskFilePath: "/Users/test/project/task.md",
            workingDirectory: "/Users/test/project",
            stdoutPath: "/tmp/test.log",
            stderrPath: "/tmp/test.err",
            schedule: schedule
        )
    }

    @Test func plistContainsLabel() async {
        let task = makeTask(schedule: .manual)
        let plist = await service.generatePlist(task)
        #expect(plist.contains(task.plistLabel))
        #expect(plist.contains("com.agentTaskManager."))
    }

    @Test func plistContainsProgramArguments() async {
        let task = makeTask(schedule: .manual)
        let plist = await service.generatePlist(task)
        #expect(plist.contains("/usr/local/bin/claude"))
        #expect(plist.contains("-p"))
        #expect(plist.contains("task.md"))
    }

    @Test func plistContainsWorkingDirectory() async {
        let task = makeTask(schedule: .manual)
        let plist = await service.generatePlist(task)
        #expect(plist.contains("WorkingDirectory"))
        #expect(plist.contains("/Users/test/project"))
    }

    @Test func plistContainsOutputPaths() async {
        let task = makeTask(schedule: .manual)
        let plist = await service.generatePlist(task)
        #expect(plist.contains("StandardOutPath"))
        #expect(plist.contains("/tmp/test.log"))
        #expect(plist.contains("StandardErrorPath"))
        #expect(plist.contains("/tmp/test.err"))
    }

    @Test func manualScheduleHasNoTrigger() async {
        let task = makeTask(schedule: .manual)
        let plist = await service.generatePlist(task)
        #expect(!plist.contains("RunAtLoad"))
        #expect(!plist.contains("StartInterval"))
        #expect(!plist.contains("StartCalendarInterval"))
    }

    @Test func onLoginScheduleHasRunAtLoad() async {
        let task = makeTask(schedule: .onLogin)
        let plist = await service.generatePlist(task)
        #expect(plist.contains("RunAtLoad"))
        #expect(plist.contains("<true/>"))
    }

    @Test func intervalScheduleHasStartInterval() async {
        let task = makeTask(schedule: .interval(seconds: 3600))
        let plist = await service.generatePlist(task)
        #expect(plist.contains("StartInterval"))
        #expect(plist.contains("3600"))
    }

    @Test func calendarScheduleHasStartCalendarInterval() async {
        let cal = CalendarSchedule(minute: 30, hour: 9)
        let task = makeTask(schedule: .calendar([cal]))
        let plist = await service.generatePlist(task)
        #expect(plist.contains("StartCalendarInterval"))
        #expect(plist.contains("<key>Hour</key>"))
        #expect(plist.contains("<integer>9</integer>"))
        #expect(plist.contains("<key>Minute</key>"))
        #expect(plist.contains("<integer>30</integer>"))
    }

    @Test func multipleCalendarEntriesGenerateArray() async {
        let entries = [CalendarSchedule(minute: 0, hour: 9), CalendarSchedule(minute: 0, hour: 17)]
        let task = makeTask(schedule: .calendar(entries))
        let plist = await service.generatePlist(task)
        #expect(plist.contains("<array>"))
        #expect(plist.contains("<integer>9</integer>"))
        #expect(plist.contains("<integer>17</integer>"))
    }
}
