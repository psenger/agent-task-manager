import Foundation
import Observation

@Observable
@MainActor
final class TaskDetailViewModel {
    var runRecords: [RunRecord] = []
    var errorMessage: String?

    private let task: AgentTask
    private let runHistoryService: RunHistoryService
    private let launchAgentService: LaunchAgentService

    init(task: AgentTask, runHistoryService: RunHistoryService, launchAgentService: LaunchAgentService) {
        self.task = task
        self.runHistoryService = runHistoryService
        self.launchAgentService = launchAgentService
    }

    func loadHistory() {
        runRecords = (try? runHistoryService.loadRecords(for: task.id)) ?? []
    }

    func runNow() {
        Task {
            do {
                try await launchAgentService.runNow(task)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
