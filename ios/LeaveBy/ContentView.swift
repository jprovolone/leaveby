import SwiftUI

/// The root of the app.
///
/// `MainView` owns the map, the trip sheet and the view model, so this stays a one
/// line wrapper that both the app and any preview can share.
struct ContentView: View {
    var body: some View {
        MainView()
    }
}
