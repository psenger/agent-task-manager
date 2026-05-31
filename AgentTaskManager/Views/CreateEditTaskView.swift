import SwiftUI

struct CreateEditTaskView: View {
    let editingTask: AgentTask?
    let onSave: (AgentTask) -> Void
    let onCancel: () -> Void

    @State private var viewModel = CreateEditTaskViewModel()

    var body: some View {
        TaskFormContent(viewModel: viewModel)
            .navigationTitle(editingTask == nil ? "New Task" : "Edit Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .cancel) { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(viewModel.buildTask(editing: editingTask))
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
