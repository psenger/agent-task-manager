import Foundation

struct DiscoveredLaunchAgent: Identifiable, Sendable {
    var id: String { label }
    let label: String
    let plistURL: URL
    let programArguments: [String]
    let workingDirectory: String?
    let stdoutPath: String?
    let stderrPath: String?
    let isLoaded: Bool

    var executablePath: String {
        programArguments.first ?? ""
    }

    var commandSummary: String {
        programArguments.joined(separator: " ")
    }

    func draftAgentTask() -> AgentTask {
        AgentTask(
            name: label,
            taskFilePath: "",
            workingDirectory: workingDirectory ?? "",
            stdoutPath: stdoutPath ?? "",
            stderrPath: stderrPath ?? "",
            claudeBinaryPath: programArguments.first ?? "/usr/local/bin/claude",
            schedule: .manual,
            isEnabled: isLoaded
        )
    }
}
