import Foundation
import Testing
@testable import AgentTaskManager

@Suite("LaunchAgentService — plist generation")
struct LaunchAgentServiceTests {
    let service = LaunchAgentService()

    private func makeTask(schedule: AgentSchedule) -> AgentTask {
        AgentTask(
            name: "Test Task",
            execution: .prompt(filePath: "/Users/test/project/task.md", cliPath: TaskExecution.defaultLLMCLIPath),
            workingDirectory: "/Users/test/project",
            stdoutPath: "/tmp/test.log",
            stderrPath: "/tmp/test.err",
            schedule: schedule
        )
    }

    @Test func plistContainsLabel() async throws {
        let task = makeTask(schedule: .manual)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains(task.plistLabel))
        #expect(plist.contains("com.agentTaskManager."))
    }

    @Test func plistContainsProgramArguments() async throws {
        let task = makeTask(schedule: .manual)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("/usr/local/bin/claude"))
        #expect(plist.contains("-p"))
        #expect(plist.contains("task.md"))
    }

    @Test func plistContainsWorkingDirectory() async throws {
        let task = makeTask(schedule: .manual)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("WorkingDirectory"))
        #expect(plist.contains("/Users/test/project"))
    }

    @Test func plistContainsOutputPaths() async throws {
        let task = makeTask(schedule: .manual)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("StandardOutPath"))
        #expect(plist.contains("/tmp/test.log"))
        #expect(plist.contains("StandardErrorPath"))
        #expect(plist.contains("/tmp/test.err"))
    }

    @Test func manualScheduleHasNoTrigger() async throws {
        let task = makeTask(schedule: .manual)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(!plist.contains("RunAtLoad"))
        #expect(!plist.contains("StartInterval"))
        #expect(!plist.contains("StartCalendarInterval"))
    }

    @Test func onLoginScheduleHasRunAtLoad() async throws {
        let task = makeTask(schedule: .onLogin)
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("RunAtLoad"))
        #expect(plist.contains("<true/>"))
    }

    @Test func intervalScheduleHasStartInterval() async throws {
        let task = makeTask(schedule: .interval(seconds: 3600))
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("StartInterval"))
        #expect(plist.contains("3600"))
    }

    @Test func calendarScheduleHasStartCalendarInterval() async throws {
        let cal = CalendarSchedule(minute: 30, hour: 9)
        let task = makeTask(schedule: .calendar([cal]))
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("StartCalendarInterval"))
        #expect(plist.contains("<key>Hour</key>"))
        #expect(plist.contains("<integer>9</integer>"))
        #expect(plist.contains("<key>Minute</key>"))
        #expect(plist.contains("<integer>30</integer>"))
    }

    @Test func multipleCalendarEntriesGenerateArray() async throws {
        let entries = [CalendarSchedule(minute: 0, hour: 9), CalendarSchedule(minute: 0, hour: 17)]
        let task = makeTask(schedule: .calendar(entries))
        let plist = String(decoding: try await service.generatePlist(task), as: UTF8.self)
        #expect(plist.contains("<array>"))
        #expect(plist.contains("<integer>9</integer>"))
        #expect(plist.contains("<integer>17</integer>"))
    }

    @Test func commandPlistPreservesEachArgumentAndEscapesPaths() async throws {
        var task = makeTask(schedule: .interval(seconds: 300))
        let path = "/tmp/Script & Tools/my script.sh"
        let arguments = ["a b", "\"quoted\"", "&<>", "$HOME | *.md", "", "é"]
        task.execution = .command(executablePath: path, arguments: arguments)
        task.workingDirectory = "/tmp/Work & Data"

        let data = try await service.generatePlist(task)
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["ProgramArguments"] as? [String] == [path] + arguments)
        #expect(plist["WorkingDirectory"] as? String == task.workingDirectory)
        #expect(plist["StartInterval"] as? Int == 300)
    }

    @Test func legacyPromptKeepsInvocationAndIdentityAfterRoundTrip() async throws {
        let legacy = """
        {
          "id": "1DD97E95-200E-4544-82CA-8106973584CA",
          "name": "Legacy",
          "taskFilePath": "/tmp/tasks/legacy.md",
          "claudeBinaryPath": "/opt/homebrew/bin/claude",
          "workingDirectory": "/tmp/tasks",
          "stdoutPath": "/tmp/stdout",
          "stderrPath": "/tmp/stderr",
          "schedule": {"manual": {}},
          "isEnabled": true,
          "createdAt": 0
        }
        """
        let decoder = JSONDecoder()
        let task = try decoder.decode(AgentTask.self, from: Data(legacy.utf8))
        let saved = try decoder.decode(AgentTask.self, from: JSONEncoder().encode(task))
        #expect(saved == task)
        #expect(saved.id.uuidString == "1DD97E95-200E-4544-82CA-8106973584CA")
        #expect(saved.isEnabled)

        let data = try await service.generatePlist(saved)
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["ProgramArguments"] as? [String] ==
                ["/opt/homebrew/bin/claude", "-p", "run the prompt @legacy.md"])
    }

    @Test func refusesToInstallMissingRelativeOrDirectoryExecutable() async {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        for path in [missing, "zsh", "/tmp"] {
            var task = makeTask(schedule: .manual)
            task.execution = .command(executablePath: path, arguments: [])
            do {
                try await service.install(task)
                Issue.record("Installed an unusable command.")
            } catch LaunchAgentError.invalidExecutable(let rejected) {
                #expect(rejected == path)
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }
}
