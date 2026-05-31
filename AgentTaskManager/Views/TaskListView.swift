import SwiftUI

struct TaskListView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    @Binding var selection: AgentTask?
    @State private var showingCreate = false
    @State private var adoptingTask: AgentTask?

    var body: some View {
        @Bindable var viewModel = viewModel
        List(selection: $selection) {
            if !viewModel.tasks.isEmpty {
                Section("My Tasks") {
                    ForEach(viewModel.tasks) { task in
                        TaskRowView(task: task)
                            .tag(task)
                    }
                }
            }

            if !viewModel.discoveredAgents.isEmpty {
                Section("Discovered") {
                    ForEach(viewModel.discoveredAgents) { agent in
                        DiscoveredAgentRow(agent: agent) {
                            adoptingTask = viewModel.adopt(agent)
                        }
                    }
                }
            }
        }
        .navigationTitle("Agent Tasks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingCreate = true
                } label: {
                    Label("Add Task", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateEditTaskView(editingTask: nil)
        }
        .sheet(item: $adoptingTask) { draft in
            CreateEditTaskView(editingTask: draft)
        }
        .onAppear {
            viewModel.load()
        }
        .alert("Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

private struct TaskRowView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    let task: AgentTask

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(task.name)
                    .font(.headline)
                Text(task.scheduleDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { task.isEnabled },
                set: { viewModel.setEnabled($0, for: task) }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 2)
    }
}

private struct DiscoveredAgentRow: View {
    let agent: DiscoveredLaunchAgent
    let onAdopt: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.label)
                    .font(.headline)
                Text(agent.commandSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if agent.isLoaded {
                Text("Running")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
            Button("Adopt") { onAdopt() }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    TaskListView(selection: .constant(nil))
        .environment(TaskListViewModel(
            repository: AgentTaskRepository(),
            launchAgentService: LaunchAgentService()
        ))
        .frame(width: 280, height: 400)
}
