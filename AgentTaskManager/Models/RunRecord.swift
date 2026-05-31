import Foundation

struct RunRecord: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var taskId: UUID
    var startedAt: Date
    var finishedAt: Date?
    var exitCode: Int32?
    var stdoutSnippet: String?

    var succeeded: Bool {
        exitCode == 0
    }

    var isRunning: Bool {
        finishedAt == nil
    }
}
