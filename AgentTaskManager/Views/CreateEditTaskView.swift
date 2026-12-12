import SwiftUI

struct CreateEditTaskView: View {
    let editingTask: AgentTask?
    let onSave: (AgentTask) throws -> Void
    let onCancel: () -> Void

    @State private var viewModel = CreateEditTaskViewModel()
    @State private var saveError: String?

    var body: some View {
        TaskFormContent(viewModel: viewModel, allowsTaskKindSelection: editingTask == nil, saveError: saveError)
            .navigationTitle(editingTask == nil ? "New Task" : "Edit Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .cancel) { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            try onSave(viewModel.buildTask(editing: editingTask))
                        } catch {
                            saveError = error.localizedDescription
                        }
                    }
                    .disabled(!viewModel.isValid)
                }
            }
            .onAppear {
                if let task = editingTask {
                    viewModel.populate(from: task)
                }
            }
    }
}

#Preview {
    NavigationStack {
        CreateEditTaskView(editingTask: nil) { _ in } onCancel: {}
    }
    .frame(width: 600, height: 600)
}
