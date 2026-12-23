import SwiftUI

// Modern-API misuse. Every construct below is current-era SwiftUI that compiles
// but is wrong, so the analyzer must flag it rather than only catching legacy
// mistakes.

@Observable
final class MisownedModel {
    var rows: [String] = []
    var query = ""
}

final class LegacyStore: ObservableObject {
    @Published var rows: [String] = []
}

// nonisolated(unsafe) silently disables data-race checking.
nonisolated(unsafe) var sharedMutableCounter = 0

struct MisownedScreen: View {
    // An @Observable type owned with @StateObject.
    @StateObject private var model = MisownedModel()
    // A legacy ObservableObject owned with @State.
    @State private var store = LegacyStore()

    var body: some View {
        // NavigationView is superseded by NavigationStack / NavigationSplitView.
        NavigationView {
            ScrollView {
                LazyVStack {
                    ForEach(store.rows, id: \.self) { row in
                        Text(row)
                    }
                }
            }
            // scrollTargetBehavior with no scrollTargetLayout has no targets,
            // and neither symbol is availability-gated.
            .scrollTargetBehavior(.viewAligned)
            .navigationTitle("Feed")
            // The single-parameter onChange closure is deprecated.
            .onChange(of: model.query) { newValue in
                sharedMutableCounter += newValue.count
            }
        }
    }
}

struct MisobservedDetail: View {
    // @ObservedObject applied to an @Observable type.
    @ObservedObject var model: MisownedModel

    var body: some View {
        Text(model.query)
    }
}
