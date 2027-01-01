import SwiftUI

@main
struct RungReApp: App {
    @StateObject private var model = NavModel()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(model)
        }
    }
}
