import SwiftUI

@available(iOS 17.0, *)
struct SafeRowsView: View {
    let rows: [Row]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: Row.ID?

    var body: some View {
        List(rows) { row in
            Button {
                selectedID = row.id
            } label: {
                Label {
                    Text(String(localized: "rows.open"))
                } icon: {
                    Image(systemName: "arrow.forward")
                }
            }
            .accessibilityLabel(Text(String(localized: "rows.open.accessibility")))
        }
        .animation(reduceMotion ? nil : .snappy, value: selectedID)
    }
}

struct Row: Identifiable {
    let id: UUID
}
