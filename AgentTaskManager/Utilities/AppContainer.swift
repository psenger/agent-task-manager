import Foundation

@MainActor
final class AppContainer {
    let repository: AgentTaskRepository
    let launchAgentService: LaunchAgentService
    let runHistoryService: RunHistoryService
    let notificationService: NotificationService
    let taskListViewModel: TaskListViewModel

    init() {
        repository = AgentTaskRepository()
        launchAgentService = LaunchAgentService()
        runHistoryService = RunHistoryService()
        notificationService = NotificationService()
        taskListViewModel = TaskListViewModel(
            repository: repository,
            launchAgentService: launchAgentService
        )
    }
}
