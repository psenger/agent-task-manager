import SwiftUI

struct DiscoveredAgentDetailView: View {
    let agent: DiscoveredLaunchAgent
    let onSave: (AgentTask) throws -> Void

    @State private var viewModel = CreateEditTaskViewModel()
    @State private var saveError: String?

    var body: some View {
        VStack(spacing: 0) {
            TaskFormContent(viewModel: viewModel, saveError: saveError)

            Divider()

            HStack {
                Spacer()
                Button("Discard", role: .cancel) {
                    viewModel.populate(from: agent.draftAgentTask())
                    saveError = nil
                }
                Button("Save") {
                    do {
                        try onSave(viewModel.buildTask(editing: agent.draftAgentTask()))
                    } catch {
                        saveError = error.localizedDescription
                    }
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
            saveError = nil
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
