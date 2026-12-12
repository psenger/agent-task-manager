import SwiftUI

struct CopyTaskView: View {
    @Environment(TaskListViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name = ""
    @State private var saveError: String?

    let sourceID: AgentTask.ID
    let onSave: (AgentTask) -> Void

    var body: some View {
        let nameError = viewModel.copyNameError(for: name)
        VStack(alignment: .leading, spacing: 16) {
            Text("Copy Task")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                TextField("Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .onChange(of: name) { saveError = nil }

                if let message = nameError?.localizedDescription ?? saveError {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Copy", action: createCopy)
                    .keyboardShortcut(.defaultAction)
                    .disabled(nameError != nil)
            }
        }
        .padding(24)
        .frame(width: 400)
        .defaultFocus($nameFocused, true)
    }

    private func createCopy() {
        do {
            onSave(try viewModel.copyTask(sourceID, named: name))
        } catch {
            saveError = error.localizedDescription
        }
    }
}

#Preview {
    CopyTaskView(sourceID: UUID()) { _ in }
        .environment(TaskListViewModel(
            repository: AgentTaskRepository(),
            launchAgentService: LaunchAgentService()
        ))
}
