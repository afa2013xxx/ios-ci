import SwiftUI

@main
struct DemoApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var n = 0

    var body: some View {
        VStack(spacing: 18) {
            Text("Hello iOS")
                .font(.system(size: 40, weight: .bold))
            Text("count = \(n)")
                .font(.title2)
                .monospacedDigit()
            Button(" +1 ") { n += 1 }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(32)
    }
}
