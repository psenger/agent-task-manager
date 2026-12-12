import Foundation
import Observation

enum CopyTaskError: LocalizedError, Equatable {
    case blankName
    case duplicateName
    case sourceMissing

    var errorDescription: String? {
        switch self {
        case .blankName: "Enter a name for the copy."
        case .duplicateName: "A managed task already uses this name."
        case .sourceMissing: "The original task is no longer available."
        }
    }
}

enum TaskSaveError: LocalizedError, Equatable {
    case changingEnabledState
    case enabledCommand

    var errorDescription: String? {
        switch self {
        case .changingEnabledState: "Wait for the task to finish enabling or disabling before saving."
        case .enabledCommand: "Turn off this task before editing."
        }
    }
}

@Observable
@MainActor
final class TaskListViewModel {
    var tasks: [AgentTask] = []
    var discoveredAgents: [DiscoveredLaunchAgent] = []
    var errorMessage: String?
    private var changingEnabledState: Set<AgentTask.ID> = []

    private let repository: AgentTaskRepository
    private let launchAgentService: LaunchAgentService

    init(repository: AgentTaskRepository, launchAgentService: LaunchAgentService) {
        self.repository = repository
        self.launchAgentService = launchAgentService
    }

    func load() {
        do {
            tasks = try repository.load()
        } catch {
            errorMessage = error.localizedDescription
        }
        Task {
            let managedLabels = Set(tasks.map { $0.plistLabel })
            let found = await launchAgentService.discoverExternalAgents(managedLabels: managedLabels)
            discoveredAgents = found
        }
    }


    func delete(_ task: AgentTask) {
        guard !isChangingEnabledState(task.id) else { return }
        Task {
            try? await launchAgentService.unload(task)
            try? await launchAgentService.uninstall(task)
            tasks.removeAll { $0.id == task.id }
            try? repository.save(tasks)
        }
    }

    func isChangingEnabledState(_ id: AgentTask.ID) -> Bool {
        changingEnabledState.contains(id)
    }

    func setEnabled(_ enabled: Bool, for task: AgentTask) {
        guard var updated = tasks.first(where: { $0.id == task.id }),
              updated.isEnabled != enabled,
              changingEnabledState.insert(task.id).inserted else { return }
        updated.isEnabled = enabled
        Task {
            defer { changingEnabledState.remove(task.id) }
            do {
                if enabled {
                    try await launchAgentService.enable(updated)
                } else {
                    try await launchAgentService.disable(updated)
                }
                do {
                    try persist(updated)
                } catch {
                    if enabled {
                        try? await launchAgentService.disable(updated)
                    } else {
                        try? await launchAgentService.enable(updated)
                    }
                    throw error
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func save(_ task: AgentTask) throws {
        guard !isChangingEnabledState(task.id) else { throw TaskSaveError.changingEnabledState }
        if let existing = tasks.first(where: { $0.id == task.id }),
           existing.execution.isCommand && existing.isEnabled {
            throw TaskSaveError.enabledCommand
        }
        try persist(task)
    }

    private func persist(_ task: AgentTask) throws {
        var updatedTasks = tasks
        if let index = updatedTasks.firstIndex(where: { $0.id == task.id }) {
            updatedTasks[index] = task
        } else {
            updatedTasks.append(task)
        }
        try repository.save(updatedTasks)
        tasks = updatedTasks
    }

    func copyNameError(for name: String) -> CopyTaskError? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return .blankName }

        let nameInUse = tasks.contains { task in
            task.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(trimmedName) == .orderedSame
        }
        return nameInUse ? .duplicateName : nil
    }

    func copyTask(_ sourceID: AgentTask.ID, named name: String) throws -> AgentTask {
        if let error = copyNameError(for: name) { throw error }
        guard var copy = tasks.first(where: { $0.id == sourceID }) else {
            throw CopyTaskError.sourceMissing
        }

        copy.id = UUID()
        copy.createdAt = Date()
        copy.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.isEnabled = false

        let updatedTasks = tasks + [copy]
        try repository.save(updatedTasks)
        tasks = updatedTasks
        return copy
    }
}
