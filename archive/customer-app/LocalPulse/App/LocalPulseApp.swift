import SwiftUI
import SwiftData

@main
struct LocalPulseApp: App {
    @State private var environment: AppEnvironment

    init() {
        _environment = State(initialValue: AppEnvironment.bootstrap())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(environment.router)
        }
        .modelContainer(LocalStore.container)
    }
}
