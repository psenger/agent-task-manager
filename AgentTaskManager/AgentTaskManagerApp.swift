import SwiftUI

@main
struct AgentTaskManagerApp: App {
    private let container = AppContainer()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(container.taskListViewModel)
        }
        .defaultSize(width: 900, height: 600)
    }
}
