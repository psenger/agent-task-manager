import SwiftUI

struct DiscoveredAgentDetailView: View {
    let agent: DiscoveredLaunchAgent
    let onSave: (AgentTask) -> Void

    @State private var viewModel = CreateEditTaskViewModel()

    var body: some View {
        VStack(spacing: 0) {
            TaskFormContent(viewModel: viewModel)

            Divider()

            HStack {
                Spacer()
                Button("Discard", role: .cancel) {
                    viewModel.populate(from: agent.draftAgentTask())
                }
                Button("Save") {
                    onSave(viewModel.buildTask(editing: agent.draftAgentTask()))
                }
                .disabled(!viewModel.isValid)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .navigationTitle(agent.label)
        .onAppear {
            viewModel.populate(from: agent.draftAgentTask())
        }
        .onChange(of: agent.id) {
            viewModel.populate(from: agent.draftAgentTask())
        }
    }
}

#Preview {
    DiscoveredAgentDetailView(
        agent: DiscoveredLaunchAgent(
            label: "com.example.myjob",
            plistURL: URL(fileURLWithPath: "/Users/dev/Library/LaunchAgents/com.example.myjob.plist"),
            programArguments: ["/usr/local/bin/claude", "-p", "run the prompt @task.md"],
            workingDirectory: "/Users/dev/project",
            stdoutPath: "/tmp/myjob.log",
            stderrPath: "/tmp/myjob.err",
            isLoaded: true,
            runAtLoad: true,
            keepAlive: false,
            startInterval: nil,
            startCalendarInterval: [["Hour": 9, "Minute": 30]]
        ),
        onSave: { _ in }
    )
    .frame(width: 620, height: 500)
}
