import Foundation

final class AgentTaskRepository: Sendable {
    private let fileURL: URL

    convenience init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("AgentTaskManager")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.init(fileURL: dir.appendingPathComponent("tasks.json"))
    }

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    func load() throws -> [AgentTask] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([AgentTask].self, from: data)
    }

    func save(_ tasks: [AgentTask]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(tasks)
        try data.write(to: fileURL, options: .atomic)
    }
}
