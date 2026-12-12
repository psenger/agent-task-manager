import Foundation
import Testing
@testable import AgentTaskManager

@MainActor
struct CopyTaskTests {
    private let source = AgentTask(
        name: "Daily Review",
        execution: .prompt(filePath: "/projects/review/prompt.md", cliPath: "/opt/homebrew/bin/claude"),
        workingDirectory: "/projects/review",
        stdoutPath: "/tmp/review.log",
        stderrPath: "/tmp/review.err",
        schedule: .calendar([
            CalendarSchedule(minute: 30, hour: 9, weekday: 2),
            CalendarSchedule(minute: 0, hour: 17, day: 1, month: 12)
        ]),
        isEnabled: true,
        createdAt: Date(timeIntervalSince1970: 0)
    )

    @Test func rejectsBlankNamesAndExistingNameVariants() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AgentTaskRepository(fileURL: storeURL(in: directory))
        let viewModel = makeViewModel(repository: repository)
        var existing = source
        existing.id = UUID()
        existing.name = "  Weekly Review\n"
        viewModel.tasks = [source, existing]

        for name in ["", " \t\n"] {
            #expect(throws: CopyTaskError.blankName) {
                try viewModel.copyTask(source.id, named: name)
            }
        }
        for name in ["Daily Review", " \tdAiLy ReViEw\n", "weekly review"] {
            #expect(throws: CopyTaskError.duplicateName) {
                try viewModel.copyTask(source.id, named: name)
            }
        }
        #expect(viewModel.tasks == [source, existing])
        #expect(try repository.load().isEmpty)
    }

    @Test func checksNameAvailabilityAgainAtSaveTime() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AgentTaskRepository(fileURL: storeURL(in: directory))
        let viewModel = makeViewModel(repository: repository)
        viewModel.tasks = [source]
        #expect(viewModel.copyNameError(for: "Copy") == nil)

        var existing = source
        existing.id = UUID()
        existing.name = "copy"
        viewModel.tasks.append(existing)

        #expect(throws: CopyTaskError.duplicateName) {
            try viewModel.copyTask(source.id, named: "Copy")
        }
        #expect(viewModel.tasks == [source, existing])
    }

    @Test func persistsDisabledCopyOfCurrentConfigurationWithFreshIdentityAndNoRuns() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AgentTaskRepository(fileURL: storeURL(in: directory))
        let runHistory = RunHistoryService(runsDirectory: directory)
        let viewModel = makeViewModel(repository: repository)
        var current = source
        current.execution = .prompt(filePath: "/projects/review/updated-prompt.md", cliPath: "/opt/homebrew/bin/claude")
        try repository.save([current])
        viewModel.tasks = try repository.load()

        let run = RunRecord(taskId: source.id, startedAt: Date(), exitCode: 0)
        try runHistory.appendRecord(run)

        let copy = try viewModel.copyTask(source.id, named: "  Review Copy \n")

        #expect(copy.id != source.id)
        #expect(copy.createdAt > source.createdAt)
        #expect(copy.name == "Review Copy")
        #expect(!copy.isEnabled)
        #expect(copy.execution == current.execution)
        #expect(copy.workingDirectory == current.workingDirectory)
        #expect(copy.schedule == current.schedule)
        #expect(copy.stdoutPath == current.stdoutPath)
        #expect(copy.stderrPath == current.stderrPath)
        #expect(viewModel.tasks == [current, copy])
        #expect(try repository.load() == [current, copy])
        #expect(try runHistory.loadRecords(for: source.id).map(\.id) == [run.id])
        #expect(try runHistory.loadRecords(for: copy.id).isEmpty)
    }

    @Test func failedWriteLeavesTasksIntactAndAllowsRetry() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = storeURL(in: directory)
        let repository = AgentTaskRepository(fileURL: fileURL)
        let viewModel = makeViewModel(repository: repository)
        viewModel.tasks = [source]

        try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: false)
        #expect(throws: (any Error).self) {
            try viewModel.copyTask(source.id, named: "Retry Copy")
        }
        #expect(viewModel.tasks == [source])

        try FileManager.default.removeItem(at: fileURL)
        try repository.save([source])
        let copy = try viewModel.copyTask(source.id, named: "Retry Copy")
        #expect(viewModel.tasks == [source, copy])
        #expect(try repository.load() == [source, copy])
    }

    @Test func createsEditsAndCopiesCommandAcrossRepositoryLoads() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AgentTaskRepository(fileURL: storeURL(in: directory))
        let list = makeViewModel(repository: repository)
        let form = CreateEditTaskViewModel()
        form.taskKind = .command
        form.name = "Weekly Script"
        form.workingDirectory = "/tmp/example work"
        form.stdoutPath = "/tmp/example.out"
        form.stderrPath = "/tmp/example.err"
        form.executablePath = "zsh"
        #expect(!form.isValid)

        form.executablePath = "/bin/zsh"
        form.arguments = ["script with spaces.sh", "a&b", ""].map { .init(value: $0) }
        #expect(form.isValid)
        let command = form.buildTask()
        #expect(!command.isEnabled)
        try list.save(command)

        list.tasks = try repository.load()
        let saved = try #require(list.tasks.first)
        #expect(saved == command)
        let editor = CreateEditTaskViewModel()
        editor.populate(from: saved)
        editor.arguments.append(.init(value: "$HOME"))
        let edited = editor.buildTask(editing: saved)
        try list.save(edited)
        #expect(edited.id == saved.id)
        #expect(try repository.load() == [edited])

        let copy = try list.copyTask(edited.id, named: "Second Script")
        #expect(copy.id != edited.id)
        #expect(copy.execution == edited.execution)
        #expect(!copy.isEnabled)
    }

    @Test func editingEnabledCommandLeavesSavedConfigurationIntact() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AgentTaskRepository(fileURL: storeURL(in: directory))
        let list = makeViewModel(repository: repository)
        var active = source
        active.execution = .command(executablePath: "/bin/echo", arguments: ["before"])
        try list.save(active)

        var updated = active
        updated.execution = .command(executablePath: "/bin/echo", arguments: ["after"])
        #expect(throws: TaskSaveError.enabledCommand) { try list.save(updated) }
        #expect(try repository.load() == [active])
    }

    private func makeViewModel(repository: AgentTaskRepository) -> TaskListViewModel {
        TaskListViewModel(repository: repository, launchAgentService: LaunchAgentService())
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    private func storeURL(in directory: URL) -> URL {
        directory.appendingPathComponent("tasks.json")
    }
}
