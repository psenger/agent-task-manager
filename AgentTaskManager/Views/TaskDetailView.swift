import SwiftUI

struct TaskDetailView: View {
    let task: AgentTask
    @State private var viewModel: TaskDetailViewModel?

    var body: some View {
        ZStack {
            if let vm = viewModel {
                TaskDetailContentView(task: task, viewModel: vm)
            }
        }
        .onAppear {
            if viewModel == nil {
                viewModel = TaskDetailViewModel(
                    task: task,
                    runHistoryService: RunHistoryService(),
                    launchAgentService: LaunchAgentService()
                )
                viewModel?.loadHistory()
            }
        }
        .onChange(of: task.id) {
            viewModel = TaskDetailViewModel(
                task: task,
                runHistoryService: RunHistoryService(),
                launchAgentService: LaunchAgentService()
            )
            viewModel?.loadHistory()
        }
    }
}

private struct TaskDetailContentView: View {
    @Environment(TaskListViewModel.self) private var taskList
    let task: AgentTask
    @Bindable var viewModel: TaskDetailViewModel
    @State private var showingEdit = false

    var body: some View {
        VSplitView {
            taskForm
                .frame(minHeight: 220)

            runHistoryList
                .frame(minHeight: 120)
        }
        .navigationTitle(task.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Run Now") { viewModel.runNow() }
                    .disabled(!task.isEnabled)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showingEdit = true }
                    .disabled(task.execution.isCommand && (task.isEnabled || taskList.isChangingEnabledState(task.id)))
            }
        }
        .sheet(isPresented: $showingEdit) {
            NavigationStack {
                CreateEditTaskView(editingTask: task) { saved in
                    try taskList.save(saved)
                    showingEdit = false
                } onCancel: {
                    showingEdit = false
                }
            }
            .frame(minWidth: 520, minHeight: 560)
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

    private var taskForm: some View {
        Form {
            Section("Task") {
                LabeledContent("Name", value: task.name)
                switch task.execution {
                case .prompt(let filePath, _):
                    LabeledContent("Task File", value: filePath)
                case .command(let executablePath, _):
                    LabeledContent("Executable Path", value: executablePath)
                    if task.isEnabled {
                        Text("Turn off this task before editing.")
                            .foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Working Directory", value: task.workingDirectory)
                LabeledContent("Schedule", value: task.scheduleDescription)
                LabeledContent("Enabled", value: task.isEnabled ? "Yes" : "No")
            }
            Section("Output") {
                LabeledContent("Stdout Log", value: task.stdoutPath)
                LabeledContent("Stderr Log", value: task.stderrPath)
            }
            switch task.execution {
            case .prompt(_, let cliPath):
                Section("Advanced") {
                    LabeledContent("LLM CLI Path", value: cliPath)
                }
            case .command(_, let arguments) where !arguments.isEmpty:
                Section("Arguments") {
                    ForEach(arguments.indices, id: \.self) { index in
                        LabeledContent("Argument \(index + 1)",
                                       value: arguments[index].isEmpty ? "Empty argument" : arguments[index])
                    }
                }
            case .command:
                EmptyView()
            }
        }
        .formStyle(.grouped)
    }

    private var runHistoryList: some View {
        List(viewModel.runRecords) { record in
            RunRecordRow(record: record)
        }
        .listStyle(.inset)
        .overlay {
            if viewModel.runRecords.isEmpty {
                ContentUnavailableView("No Runs Yet", systemImage: "clock")
            }
        }
    }
}

private struct RunRecordRow: View {
    let record: RunRecord

    var body: some View {
        HStack {
            Image(systemName: record.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(record.succeeded ? .green : .red)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.startedAt, style: .date)
                    .font(.subheadline)
                if let code = record.exitCode {
                    Text("Exit \(code)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if let snippet = record.stdoutSnippet, !snippet.isEmpty {
                Text(snippet)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 200, alignment: .trailing)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    TaskDetailView(task: AgentTask(
        name: "Daily Review",
        execution: .prompt(filePath: "/Users/dev/project/task.md", cliPath: TaskExecution.defaultLLMCLIPath),
        workingDirectory: "/Users/dev/project",
        stdoutPath: "/tmp/review.log",
        stderrPath: "/tmp/review.err",
        schedule: .calendar([CalendarSchedule(minute: 0, hour: 9)])
    ))
    .environment(TaskListViewModel(repository: AgentTaskRepository(), launchAgentService: LaunchAgentService()))
    .frame(width: 620, height: 500)
}
