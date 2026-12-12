import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 48))
            Text("LeaveBy")
                .font(.title2.bold())
        }
        .padding()
    }
}
