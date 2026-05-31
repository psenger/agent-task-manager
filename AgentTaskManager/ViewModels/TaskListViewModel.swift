import Foundation
import Observation

@Observable
@MainActor
final class TaskListViewModel {
    var tasks: [AgentTask] = []
    var discoveredAgents: [DiscoveredLaunchAgent] = []
    var errorMessage: String?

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

    func adopt(_ discovered: DiscoveredLaunchAgent) -> AgentTask {
        discovered.draftAgentTask()
    }

    func delete(_ task: AgentTask) {
        Task {
            try? await launchAgentService.unload(task)
            try? await launchAgentService.uninstall(task)
            tasks.removeAll { $0.id == task.id }
            try? repository.save(tasks)
        }
    }

    func setEnabled(_ enabled: Bool, for task: AgentTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].isEnabled = enabled
        let updated = tasks[index]
        Task {
            do {
                if enabled {
                    try await launchAgentService.install(updated)
                    try await launchAgentService.load(updated)
                } else {
                    try await launchAgentService.unload(updated)
                    try await launchAgentService.uninstall(updated)
                }
                try repository.save(tasks)
            } catch {
                tasks[index].isEnabled = !enabled
                errorMessage = error.localizedDescription
            }
        }
    }

    func save(_ task: AgentTask) {
        if let index = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[index] = task
        } else {
            tasks.append(task)
        }
        try? repository.save(tasks)
    }
}
