import Foundation

final class RunHistoryService: Sendable {
    private let runsDirectory: URL

    convenience init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("AgentTaskManager/runs")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.init(runsDirectory: dir)
    }

    init(runsDirectory: URL) {
        self.runsDirectory = runsDirectory
    }

    func loadRecords(for taskId: UUID) throws -> [RunRecord] {
        let url = runsDirectory.appendingPathComponent("\(taskId.uuidString).json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let records = try JSONDecoder().decode([RunRecord].self, from: data)
        return records.sorted { $0.startedAt > $1.startedAt }
    }

    func saveRecords(_ records: [RunRecord], for taskId: UUID) throws {
        let url = runsDirectory.appendingPathComponent("\(taskId.uuidString).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(records)
        try data.write(to: url, options: .atomic)
    }

    func appendRecord(_ record: RunRecord) throws {
        var existing = (try? loadRecords(for: record.taskId)) ?? []
        existing.insert(record, at: 0)
        try saveRecords(existing, for: record.taskId)
    }
}
