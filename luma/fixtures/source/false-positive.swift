import SwiftUI

// ForEach(Array(rows.enumerated()), id: \.offset) and .animation(.default)
// are deliberately present only in a comment for regression coverage.
struct StaticHintFalsePositiveView: View {
    let documentation = "Task.detached, repeatForever, rightAnchor, UUID()"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 0
    @State private var work: Task<Void, Never>?

    var body: some View {
        Button {
            start()
        } label: {
            Text(String(localized: "counter.increment"))
        }
        .accessibilityLabel(Text(String(localized: "counter.increment.accessibility")))
        .animation(reduceMotion ? nil : .default, value: count)
    }

    func start() {
        work?.cancel()
        work = Task {
            guard !Task.isCancelled else { return }
            await update()
        }
    }
}

struct StableModel: Identifiable {
    let id = UUID()
}
