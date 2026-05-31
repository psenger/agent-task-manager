import SwiftUI

enum TaskSelection: Hashable {
    case new
    case managed(AgentTask)
    case discovered(DiscoveredLaunchAgent)
}

struct ContentView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    @State private var selection: TaskSelection?

    var body: some View {
        NavigationSplitView {
            TaskListView(selection: $selection)
        } detail: {
            switch selection {
            case .new:
                CreateEditTaskView(editingTask: nil) { saved in
                    viewModel.save(saved)
                    selection = .managed(saved)
                } onCancel: {
                    selection = nil
                }
            case .managed(let task):
                TaskDetailView(task: task)
            case .discovered(let agent):
                DiscoveredAgentDetailView(agent: agent) { saved in
                    viewModel.save(saved)
                    selection = .managed(saved)
                }
            case nil:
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
