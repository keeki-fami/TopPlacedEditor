import SwiftUI
import SwiftData

@main struct MyApp: App {
    @State var isCompact = false
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: TextModel.self)
        .windowResizability(.contentSize)
        .windowLevel(.floating)
    }
}
