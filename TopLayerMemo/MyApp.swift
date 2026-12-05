import SwiftUI

@main struct MyApp: App {
    @State var isCompact = false
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
        .windowLevel(.floating)
    }
}
