import SwiftUI

struct ContentView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    @State private var selectedTask: AgentTask?

    var body: some View {
        NavigationSplitView {
            TaskListView(selection: $selectedTask)
        } detail: {
            if let task = selectedTask {
                TaskDetailView(task: task)
            } else {
                ContentUnavailableView(
                    "No Task Selected",
                    systemImage: "bolt.fill",
                    description: Text("Select a task or create a new one.")
                )
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(TaskListViewModel(
            repository: AgentTaskRepository(),
            launchAgentService: LaunchAgentService()
        ))
}
