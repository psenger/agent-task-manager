import SwiftUI
import AppKit

struct CreateEditTaskView: View {
    @Environment(TaskListViewModel.self) private var listViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = CreateEditTaskViewModel()

    let editingTask: AgentTask?

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("Name", text: $viewModel.name)
                    pathField("Task File (.md)", path: $viewModel.taskFilePath, isDirectory: false)
                    pathField("Working Directory", path: $viewModel.workingDirectory, isDirectory: true)
                }

                Section("Output") {
                    pathField("Stdout Log", path: $viewModel.stdoutPath, isDirectory: false)
                    pathField("Stderr Log", path: $viewModel.stderrPath, isDirectory: false)
                }

                Section("Schedule") {
                    Picker("Type", selection: $viewModel.scheduleType) {
                        ForEach(CreateEditTaskViewModel.ScheduleType.allCases, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch viewModel.scheduleType {
                    case .interval:
                        Stepper("Every \(viewModel.intervalSeconds)s", value: $viewModel.intervalSeconds, in: 60...86400, step: 60)
                    case .calendar:
                        HStack {
                            Text("Hour")
                            TextField("Hour", value: Binding(
                                get: { viewModel.calendarSchedule.hour ?? 9 },
                                set: { viewModel.calendarSchedule.hour = $0 }
                            ), format: .number)
                            .frame(width: 50)
                            Text("Minute")
                            TextField("Minute", value: Binding(
                                get: { viewModel.calendarSchedule.minute ?? 0 },
                                set: { viewModel.calendarSchedule.minute = $0 }
                            ), format: .number)
                            .frame(width: 50)
                        }
                    default:
                        EmptyView()
                    }
                }

                Section("Advanced") {
                    TextField("Claude Binary Path", text: $viewModel.claudeBinaryPath)
                    Toggle("Enable on Save", isOn: $viewModel.isEnabled)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(editingTask == nil ? "New Task" : "Edit Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!viewModel.isValid)
                }
            }
        }
        .frame(minWidth: 480, minHeight: 520)
        .onAppear {
            if let task = editingTask {
                viewModel.populate(from: task)
            }
        }
    }

    private func save() {
        let task = viewModel.buildTask(editing: editingTask)
        listViewModel.save(task)
        dismiss()
    }

    @ViewBuilder
    private func pathField(_ label: String, path: Binding<String>, isDirectory: Bool) -> some View {
        HStack {
            TextField(label, text: path)
            Button("Browse") {
                let panel = NSOpenPanel()
                panel.canChooseFiles = !isDirectory
                panel.canChooseDirectories = isDirectory
                panel.allowsMultipleSelection = false
                if panel.runModal() == .OK, let url = panel.url {
                    path.wrappedValue = url.path
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}

#Preview {
    CreateEditTaskView(editingTask: nil)
        .environment(TaskListViewModel(
            repository: AgentTaskRepository(),
            launchAgentService: LaunchAgentService()
        ))
}
