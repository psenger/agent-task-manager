import SwiftUI

enum TaskSelection: Hashable {
    case new
    case managed(AgentTask.ID)
    case discovered(DiscoveredLaunchAgent)
}

struct ContentView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    @State private var selection: TaskSelection?
    @State private var taskToCopy: AgentTask?

    var body: some View {
        NavigationSplitView {
            TaskListView(selection: $selection)
        } detail: {
            switch selection {
            case .new:
                CreateEditTaskView(editingTask: nil) { saved in
                    try viewModel.save(saved)
                    selection = .managed(saved.id)
                } onCancel: {
                    selection = nil
                }
            case .managed(let id):
                if let task = viewModel.tasks.first(where: { $0.id == id }) {
                    TaskDetailView(task: task)
                        .toolbar {
                            ToolbarItem(placement: .primaryAction) {
                                Button("Copy Task…") { taskToCopy = task }
                            }
                        }
                } else {
                    emptySelection
                }
            case .discovered(let agent):
                DiscoveredAgentDetailView(agent: agent) { saved in
                    try viewModel.save(saved)
                    selection = .managed(saved.id)
                }
            case nil:
                emptySelection
            }
        }
        .sheet(item: $taskToCopy) { source in
            CopyTaskView(sourceID: source.id) { copy in
                taskToCopy = nil
                selection = .managed(copy.id)
            }
        }
    }

    private var emptySelection: some View {
        ContentUnavailableView(
            "No Task Selected",
            systemImage: "bolt.fill",
            description: Text("Select a task or create a new one.")
        )
    }
}

#Preview {
    ContentView()
        .environment(TaskListViewModel(
            repository: AgentTaskRepository(),
            launchAgentService: LaunchAgentService()
        ))
}
