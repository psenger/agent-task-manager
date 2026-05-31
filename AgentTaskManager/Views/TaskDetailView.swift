import SwiftUI

struct TaskDetailView: View {
    let task: AgentTask
    @State private var viewModel: TaskDetailViewModel?

    var body: some View {
        Group {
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
    let task: AgentTask
    @Bindable var viewModel: TaskDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            taskSummaryHeader

            Divider()

            runHistoryList
        }
        .navigationTitle(task.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Run Now") {
                    viewModel.runNow()
                }
                .disabled(!task.isEnabled)
            }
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

    private var taskSummaryHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Schedule", value: task.scheduleDescription)
            LabeledContent("Working Directory", value: task.workingDirectory)
            LabeledContent("Task File", value: task.taskFilePath)
            LabeledContent("Output Log", value: task.stdoutPath)
        }
        .padding()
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
        taskFilePath: "/Users/dev/project/task.md",
        workingDirectory: "/Users/dev/project",
        stdoutPath: "/tmp/review.log",
        stderrPath: "/tmp/review.err",
        schedule: .calendar(CalendarSchedule(minute: 0, hour: 9))
    ))
    .frame(width: 620, height: 500)
}
